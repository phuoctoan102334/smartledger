import 'package:drift/drift.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/budget/domain/budget.dart';
import 'package:smartledger/features/budget/domain/budget_repository.dart';
import 'package:uuid/uuid.dart';

/// Hiện thực Drift của [BudgetRepository] (FR-BUD-01, BR-02/06).
///
/// Mọi thao tác gói trong `try/catch` và trả `Result` — exception không ra
/// ngoài ranh giới repository (§6.4 luật 2). Đồng hồ tiêm vào được (lưu 6).
class BudgetRepositoryImpl implements BudgetRepository {
  BudgetRepositoryImpl(this._db, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final sql.AppDatabase _db;
  final Clock _clock;

  int get _nowMs => _clock.now().toUtc().millisecondsSinceEpoch;

  String? _normalizeCategoryId(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  Future<bool> _hasDuplicate({
    required String month,
    required String? categoryId,
    String? excludeId,
  }) async {
    final query = _db.select(_db.budgets)
      ..where((b) {
        var expr = b.month.equals(month) & b.deletedAt.isNull();
        expr = categoryId == null
            ? expr & b.categoryId.isNull()
            : expr & b.categoryId.equals(categoryId);
        if (excludeId != null) {
          expr = expr & b.id.equals(excludeId).not();
        }
        return expr;
      });
    return (await query.get()).isNotEmpty;
  }

  @override
  Future<Result<BudgetView>> create(BudgetInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final categoryId = _normalizeCategoryId(input.categoryId);
      if (await _hasDuplicate(month: input.month, categoryId: categoryId)) {
        return Failure(
          FailureCode.validation,
          'Đã có ngân sách cho tháng ${input.month}'
          '${categoryId == null ? ' (tổng)' : ''}.',
        );
      }
      final nowMs = _nowMs;
      final id = const Uuid().v7();
      await _db
          .into(_db.budgets)
          .insert(
            sql.BudgetsCompanion.insert(
              id: id,
              createdAt: nowMs,
              updatedAt: nowMs,
              month: input.month,
              limitAmount: input.limitAmount,
              categoryId: Value(categoryId),
              alertThresholds: Value(input.alertThresholds),
            ),
          );
      final row = await (_db.select(
        _db.budgets,
      )..where((b) => b.id.equals(id))).getSingle();
      return Success(_toView(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tạo được ngân sách.', e);
    }
  }

  @override
  Future<Result<BudgetView>> update(String id, BudgetInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final categoryId = _normalizeCategoryId(input.categoryId);
      if (await _hasDuplicate(
        month: input.month,
        categoryId: categoryId,
        excludeId: id,
      )) {
        return Failure(
          FailureCode.validation,
          'Đã có ngân sách cho tháng ${input.month}'
          '${categoryId == null ? ' (tổng)' : ''}.',
        );
      }
      final affected =
          await (_db.update(
            _db.budgets,
          )..where((b) => b.id.equals(id) & b.deletedAt.isNull())).write(
            sql.BudgetsCompanion(
              month: Value(input.month),
              limitAmount: Value(input.limitAmount),
              categoryId: Value(categoryId),
              alertThresholds: Value(input.alertThresholds),
              syncStatus: const Value(0),
              updatedAt: Value(_nowMs),
            ),
          );
      if (affected == 0) {
        return Failure(FailureCode.notFound, 'Không tìm thấy ngân sách $id.');
      }
      final row = await (_db.select(
        _db.budgets,
      )..where((b) => b.id.equals(id))).getSingle();
      return Success(_toView(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không sửa được ngân sách.', e);
    }
  }

  @override
  Future<Result<void>> softDelete(String id) async {
    try {
      final nowMs = _nowMs;
      // Đặt cả `updated_at` để BR-11 (xoá thắng sửa theo last-write-wins)
      // phân định đúng thứ tự khi đồng bộ.
      final affected =
          await (_db.update(
            _db.budgets,
          )..where((b) => b.id.equals(id) & b.deletedAt.isNull())).write(
            sql.BudgetsCompanion(
              deletedAt: Value(nowMs),
              updatedAt: Value(nowMs),
              syncStatus: const Value(0),
            ),
          );
      if (affected == 0) {
        return Failure(
          FailureCode.notFound,
          'Không tìm thấy ngân sách $id để xoá.',
        );
      }
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không xoá được ngân sách.', e);
    }
  }

  @override
  Future<Result<BudgetView?>> byId(String id) async {
    try {
      final row =
          await (_db.select(_db.budgets)
                ..where((b) => b.id.equals(id) & b.deletedAt.isNull()))
              .getSingleOrNull();
      return Success(row == null ? null : _toView(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không đọc được ngân sách.', e);
    }
  }

  @override
  Future<Result<List<BudgetView>>> list({bool includeArchived = false}) async {
    try {
      final b = _db.budgets;
      final stmt = _db.select(b)
        ..orderBy([
          (b) => OrderingTerm(expression: b.month, mode: OrderingMode.desc),
          (b) => OrderingTerm(expression: b.createdAt, mode: OrderingMode.desc),
        ]);
      if (!includeArchived) stmt.where((t) => t.deletedAt.isNull());
      final rows = await stmt.get();
      return Success(rows.map(_toView).toList(growable: false));
    } catch (e) {
      return Failure(FailureCode.db, 'Không liệt kê được ngân sách.', e);
    }
  }

  BudgetView _toView(sql.Budget row) => BudgetView(
    id: row.id,
    month: row.month,
    limitAmount: row.limitAmount,
    categoryId: row.categoryId,
    alertThresholds: row.alertThresholds,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row.deletedAt!, isUtc: true),
  );
}
