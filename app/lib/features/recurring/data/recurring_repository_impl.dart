import 'package:drift/drift.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/recurring/domain/recurring_repository.dart';
import 'package:smartledger/features/recurring/domain/recurring_rule.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:uuid/uuid.dart';

class RecurringRepositoryImpl implements RecurringRepository {
  RecurringRepositoryImpl(this._db, {Clock? clock})
      : _clock = clock ?? const SystemClock();

  final sql.AppDatabase _db;
  final Clock _clock;
  static const _uuid = Uuid();

  @override
  Future<Result<RecurringRule>> create(RecurringRuleInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final id = _uuid.v7();
      await _db.into(_db.recurringRules).insert(
            sql.RecurringRulesCompanion.insert(
              id: id,
              walletId: input.walletId,
              type: input.type.dbValue,
              amount: input.amount,
              frequency: input.frequency.dbValue,
              nextRunAt: input.nextRunAt.toUtc().millisecondsSinceEpoch,
              createdAt: nowMs,
              updatedAt: nowMs,
              categoryId: Value(input.categoryId),
              transferWalletId: Value(input.transferWalletId),
              merchant: Value(input.merchant),
              note: Value(input.note),
              isActive: Value(input.isActive),
            ),
          );
      final row = await (_db.select(_db.recurringRules)
            ..where((r) => r.id.equals(id)))
          .getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tạo được giao dịch định kỳ.', e);
    }
  }

  @override
  Future<Result<List<RecurringRule>>> list({bool activeOnly = false}) async {
    try {
      final q = _db.select(_db.recurringRules)
        ..where((r) => r.deletedAt.isNull());
      if (activeOnly) q.where((r) => r.isActive.equals(true));
      q.orderBy([(r) => OrderingTerm(expression: r.nextRunAt)]);
      final rows = await q.get();
      return Success(rows.map(_toEntity).toList(growable: false));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tải được giao dịch định kỳ.', e);
    }
  }

  @override
  Future<Result<RecurringRule>> setActive(String id, bool active) async {
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final count = await (_db.update(_db.recurringRules)
            ..where((r) => r.id.equals(id) & r.deletedAt.isNull()))
          .write(sql.RecurringRulesCompanion(
        isActive: Value(active),
        updatedAt: Value(nowMs),
      ));
      if (count == 0) {
        return const Failure(FailureCode.notFound, 'Không tìm thấy quy tắc.');
      }
      final row = await (_db.select(_db.recurringRules)
            ..where((r) => r.id.equals(id)))
          .getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không cập nhật được giao dịch định kỳ.', e);
    }
  }

  @override
  Future<Result<void>> delete(String id) async {
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      await (_db.update(_db.recurringRules)
            ..where((r) => r.id.equals(id) & r.deletedAt.isNull()))
          .write(sql.RecurringRulesCompanion(
        deletedAt: Value(nowMs),
        updatedAt: Value(nowMs),
        isActive: const Value(false),
      ));
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không xoá được giao dịch định kỳ.', e);
    }
  }

  @override
  Future<Result<int>> applyDue() async {
    try {
      final now = _clock.now().toUtc();
      final nowMs = now.millisecondsSinceEpoch;
      final created = await _db.transaction<int>(() async {
        final rows = await (_db.select(_db.recurringRules)
              ..where(
                (r) =>
                    r.deletedAt.isNull() &
                    r.isActive.equals(true) &
                    r.nextRunAt.isSmallerOrEqualValue(nowMs),
              ))
            .get();
        var count = 0;
        for (final row in rows) {
          final rule = _toEntity(row);
          final due = RecurringSchedule.dueOccurrences(
            nextRunAt: rule.nextRunAt,
            now: now,
            frequency: rule.frequency,
          );
          if (due.isEmpty) continue;
          for (final at in due) {
            await _db.into(_db.transactions).insert(
                  sql.TransactionsCompanion.insert(
                    id: _uuid.v7(),
                    walletId: rule.walletId,
                    type: rule.type.dbValue,
                    amount: rule.amount,
                    occurredAt: at.millisecondsSinceEpoch,
                    createdAt: nowMs,
                    updatedAt: nowMs,
                    categoryId: Value(rule.categoryId),
                    transferWalletId: Value(rule.transferWalletId),
                    merchant: Value(rule.merchant),
                    note: Value(rule.note),
                    source: const Value('recurring'),
                  ),
                );
            count++;
          }
          var next = due.last;
          // Đẩy nextRunAt ra sau "now" để lần apply sau không tạo trùng.
          do {
            next = RecurringSchedule.nextRun(from: next, frequency: rule.frequency);
          } while (!next.isAfter(now));
          await (_db.update(_db.recurringRules)
                ..where((r) => r.id.equals(rule.id)))
              .write(sql.RecurringRulesCompanion(
            lastRunAt: Value(due.last.millisecondsSinceEpoch),
            nextRunAt: Value(next.millisecondsSinceEpoch),
            updatedAt: Value(nowMs),
          ));
        }
        return count;
      });
      return Success(created);
    } catch (e) {
      return Failure(FailureCode.db, 'Không áp dụng giao dịch định kỳ.', e);
    }
  }

  RecurringRule _toEntity(sql.RecurringRuleRow row) {
    return RecurringRule(
      id: row.id,
      walletId: row.walletId,
      categoryId: row.categoryId,
      type: TxnType.fromDb(row.type),
      amount: row.amount,
      transferWalletId: row.transferWalletId,
      merchant: row.merchant,
      note: row.note,
      frequency: RecurringFrequency.fromDb(row.frequency),
      nextRunAt: DateTime.fromMillisecondsSinceEpoch(row.nextRunAt, isUtc: true),
      lastRunAt: row.lastRunAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row.lastRunAt!, isUtc: true),
      isActive: row.isActive,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      deletedAt: row.deletedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row.deletedAt!, isUtc: true),
    );
  }
}
