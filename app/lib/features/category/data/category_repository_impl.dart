import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/category/domain/category_repository.dart';
import 'package:smartledger/features/category/domain/category_rule.dart';
import 'package:smartledger/features/category/domain/category_rule_suggestion.dart';
import 'package:smartledger/features/category/domain/category_text.dart';
import 'package:uuid/uuid.dart';

/// Hiện thực Drift của [CategoryRepository] (FR-CAT-01, BR-06).
///
/// 11 danh mục mặc định do CSDL seed khi tạo mới — repository không tạo được
/// dòng `is_default`; mặc định chỉ ẩn/hiện, không sửa/không xoá.
class CategoryRepositoryImpl implements CategoryRepository {
  CategoryRepositoryImpl(this._db, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final sql.AppDatabase _db;
  final Clock _clock;

  @override
  Future<Result<Category>> create(CategoryInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final id = const Uuid().v7();
      await _db
          .into(_db.categories)
          .insert(
            sql.CategoriesCompanion.insert(
              id: id,
              name: input.name.trim(),
              kind: input.kind.dbValue,
              createdAt: nowMs,
              updatedAt: nowMs,
              icon: Value(input.icon),
              color: Value(input.color),
              parentId: Value(input.parentId),
              sortOrder: Value(input.sortOrder),
            ),
          );
      final row = await (_db.select(
        _db.categories,
      )..where((c) => c.id.equals(id))).getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tạo được danh mục.', e);
    }
  }

  @override
  Future<Result<Category>> update(String id, CategoryInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final existing = await _load(id);
      if (existing == null || existing.deletedAt != null) {
        return Failure(FailureCode.notFound, 'Không tìm thấy danh mục $id.');
      }
      if (existing.isDefault) {
        return Failure(
          FailureCode.validation,
          'Danh mục mặc định chỉ ẩn/hiện được, không sửa hoặc xoá.',
        );
      }
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final affected =
          await (_db.update(
            _db.categories,
          )..where((c) => c.id.equals(id) & c.deletedAt.isNull())).write(
            sql.CategoriesCompanion(
              name: Value(input.name.trim()),
              kind: Value(input.kind.dbValue),
              icon: Value(input.icon),
              color: Value(input.color),
              parentId: Value(input.parentId),
              sortOrder: Value(input.sortOrder),
              updatedAt: Value(nowMs),
            ),
          );
      if (affected == 0) {
        return Failure(FailureCode.notFound, 'Không tìm thấy danh mục $id.');
      }
      final row = await (_db.select(
        _db.categories,
      )..where((c) => c.id.equals(id))).getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không sửa được danh mục.', e);
    }
  }

  @override
  Future<Result<void>> setHidden(String id, bool hidden) async {
    try {
      final row = await _load(id);
      if (row == null) {
        return Failure(FailureCode.notFound, 'Không tìm thấy danh mục $id.');
      }
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      await (_db.update(
        _db.categories,
      )..where((c) => c.id.equals(id) & c.deletedAt.isNull())).write(
        sql.CategoriesCompanion(
          isHidden: Value(hidden),
          updatedAt: Value(nowMs),
        ),
      );
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không đổi được trạng thái ẩn.', e);
    }
  }

  @override
  Future<Result<void>> softDelete(String id) async {
    try {
      final row = await _load(id);
      if (row == null || row.deletedAt != null) {
        return Failure(FailureCode.notFound, 'Không tìm thấy danh mục $id.');
      }
      if (row.isDefault) {
        return Failure(
          FailureCode.validation,
          'Danh mục mặc định chỉ ẩn/hiện được, không sửa hoặc xoá.',
        );
      }
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      await (_db.update(
        _db.categories,
      )..where((c) => c.id.equals(id) & c.deletedAt.isNull())).write(
        sql.CategoriesCompanion(
          deletedAt: Value(nowMs),
          updatedAt: Value(nowMs),
          syncStatus: const Value(0),
        ),
      );
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không xoá được danh mục.', e);
    }
  }

  @override
  Future<Result<List<Category>>> list({bool includeHidden = false}) async {
    try {
      final c = _db.categories;
      var where = c.deletedAt.isNull();
      if (!includeHidden) where = where & c.isHidden.equals(false);
      final rows =
          await (_db.select(c)
                ..where((_) => where)
                ..orderBy([
                  (c) => OrderingTerm(expression: c.sortOrder),
                  (c) => OrderingTerm(expression: c.id),
                ]))
              .get();
      return Success(rows.map(_toEntity).toList(growable: false));
    } catch (e) {
      return Failure(FailureCode.db, 'Không liệt kê được danh mục.', e);
    }
  }

  @override
  Future<Result<List<CategoryRule>>> listRules() async {
    try {
      final r = _db.categoryRules;
      final rows =
          await (_db.select(r)
                ..where((x) => x.deletedAt.isNull())
                ..orderBy([
                  (x) => OrderingTerm.desc(x.priority),
                  (x) => OrderingTerm.desc(x.hitCount),
                  (x) => OrderingTerm.asc(x.id),
                ]))
              .get();
      return Success(rows.map(_ruleToEntity).toList(growable: false));
    } catch (e) {
      return Failure(FailureCode.db, 'Không liệt kê được quy tắc.', e);
    }
  }

  @override
  Future<Result<CategoryRule>> createRule(CategoryRuleInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final id = const Uuid().v7();
      await _db.into(_db.categoryRules).insert(
        sql.CategoryRulesCompanion.insert(
          id: id,
          createdAt: nowMs,
          updatedAt: nowMs,
          pattern: input.pattern.trim(),
          matchType: input.matchType.dbValue,
          categoryId: input.categoryId,
          walletId: Value(input.walletId),
          priority: Value(input.priority),
          origin: Value(input.origin.dbValue),
        ),
      );
      final row = await (_db.select(
        _db.categoryRules,
      )..where((r) => r.id.equals(id))).getSingle();
      return Success(_ruleToEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tạo được quy tắc.', e);
    }
  }

  @override
  Future<Result<void>> deleteRule(String id) async {
    try {
      final changed =
          await (_db.delete(
            _db.categoryRules,
          )..where((r) => r.id.equals(id))).go();
      if (changed == 0) {
        return const Failure(FailureCode.notFound, 'Không tìm thấy quy tắc.');
      }
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không xoá được quy tắc.', e);
    }
  }

  @override
  Future<Result<List<CategoryRuleSuggestion>>> ruleSuggestions() async {
    try {
      final edits =
          await (_db.select(_db.aiEvents)..where(
            (e) =>
                e.eventType.equals('edited_field') &
                e.field.equals('categoryId'),
          )).get();
      if (edits.isEmpty) return const Success(<CategoryRuleSuggestion>[]);

      // Đọc bản nháp một lần rồi tra theo id — không query N lần (§6.4 data layer).
      final drafts = await _db.select(_db.transactionDrafts).get();
      final draftById = {for (final draft in drafts) draft.id: draft};
      final observations = <CategoryEditObservation>[];
      for (final event in edits) {
        final draft = draftById[event.draftId];
        if (draft == null) continue;
        final items = jsonDecode(draft.extractedJson ?? '[]');
        if (items is! List || items.isEmpty || items.first is! Map) continue;
        final first = items.first as Map;
        final merchant = first['merchant'];
        if (merchant is! String || merchant.trim().isEmpty) continue;
        final wallet = first['walletId'];
        observations.add(
          CategoryEditObservation(
            eventId: event.id,
            merchant: merchant,
            previousCategoryId: event.before,
            categoryId: event.after ?? '',
            walletId: wallet is String ? wallet : null,
          ),
        );
      }

      final suggestions = const CategoryRuleSuggester().suggest(observations);
      if (suggestions.isEmpty) {
        return const Success(<CategoryRuleSuggestion>[]);
      }

      // Đã có rule cho đúng cửa hàng + danh mục thì không đề xuất lại.
      final existing = await listRules();
      if (existing case Failure(:final code, :final message)) {
        return Failure(code, message);
      }
      final rules = (existing as Success<List<CategoryRule>>).value;
      final pending =
          suggestions
              .where(
                (s) => !rules.any(
                  (r) =>
                      foldCategoryText(r.pattern) == foldCategoryText(s.merchant) &&
                      r.categoryId == s.categoryId,
                ),
              )
              .toList(growable: false);
      return Success(pending);
    } catch (e) {
      return Failure(
        FailureCode.db,
        'Không đọc được gợi ý quy tắc.',
        e,
      );
    }
  }

  CategoryRule _ruleToEntity(sql.CategoryRule row) => CategoryRule(
    id: row.id,
    pattern: row.pattern,
    matchType: RuleMatchTypeX.fromDb(row.matchType),
    categoryId: row.categoryId,
    walletId: row.walletId,
    priority: row.priority,
    origin: RuleOriginX.fromDb(row.origin),
    hitCount: row.hitCount,
  );

  Future<sql.Category?> _load(String id) => (_db.select(
    _db.categories,
  )..where((c) => c.id.equals(id))).getSingleOrNull();

  Category _toEntity(sql.Category row) => Category(
    id: row.id,
    name: row.name,
    kind: CategoryKind.fromDb(row.kind),
    icon: row.icon,
    color: row.color,
    parentId: row.parentId,
    isDefault: row.isDefault,
    isHidden: row.isHidden,
    sortOrder: row.sortOrder,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row.deletedAt!, isUtc: true),
    syncStatus: row.syncStatus,
    deviceId: row.deviceId,
  );
}
