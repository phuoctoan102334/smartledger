import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/domain/category_rule.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

/// BR-14: đề xuất được tính từ nhật ký sửa bản nháp, nhưng KHÔNG ghi rule.
void main() {
  late sql.AppDatabase db;
  late CategoryRepositoryImpl repo;
  late DraftRepositoryImpl drafts;
  final clock = FakeClock(DateTime.utc(2026, 12, 13, 10));

  setUp(() {
    db = sql.AppDatabase.memory();
    repo = CategoryRepositoryImpl(db, clock: clock);
    drafts = DraftRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<String> seedDraft({String? merchant, required String categoryId}) async {
    final created = await drafts.createFromCapture(
      [
        DraftItem(
          type: TxnType.expense,
          amount: 45000,
          occurredAt: DateTime.utc(2026, 12, 12),
          walletId: 'w1',
          categoryId: categoryId,
          merchant: merchant,
        ),
      ],
      'an pho 45k',
      'test',
    );
    return (created as Success<DraftView>).value.id;
  }

  test('BR-14: hai lần sửa cùng cửa hàng → có đề xuất, category_rules vẫn rỗng', () async {
    final d1 = await seedDraft(
      merchant: 'Quán phở Hà Nội',
      categoryId: 'cat-old',
    );
    final d2 = await seedDraft(
      merchant: 'Quán phở Hà Nội',
      categoryId: 'cat-old',
    );
    await drafts.recordEdit(d1, 'categoryId', 'cat-old', 'cat-food');
    await drafts.recordEdit(d2, 'categoryId', 'cat-old', 'cat-food');

    final suggestions = unwrap(await repo.ruleSuggestions());
    expect(suggestions, hasLength(1));
    expect(suggestions.single.merchant, 'Quán phở Hà Nội');
    expect(suggestions.single.categoryId, 'cat-food');
    expect(suggestions.single.count, 2);
    expect(suggestions.single.walletId, 'w1');

    // Điều cấm của BR-14: không tự tạo âm thầm.
    expect(unwrap(await repo.listRules()), isEmpty);
  });

  test('BR-14: sau khi người dùng chấp nhận thì không đề xuất lại', () async {
    final d1 = await seedDraft(merchant: 'Pho 24', categoryId: 'cat-old');
    final d2 = await seedDraft(merchant: 'Pho 24', categoryId: 'cat-old');
    await drafts.recordEdit(d1, 'categoryId', 'cat-old', 'cat-food');
    await drafts.recordEdit(d2, 'categoryId', 'cat-old', 'cat-food');

    final suggestion = unwrap(await repo.ruleSuggestions()).single;
    final input = suggestion.toInput();
    expect(input.origin, RuleOrigin.user);
    unwrap(await repo.createRule(input));

    expect(unwrap(await repo.ruleSuggestions()), isEmpty);
  });

  test('BR-14: một lần sửa hoặc sửa về hai danh mục thì không đề xuất', () async {
    final d1 = await seedDraft(merchant: 'Pho 24', categoryId: 'cat-old');
    await drafts.recordEdit(d1, 'categoryId', 'cat-old', 'cat-food');
    expect(unwrap(await repo.ruleSuggestions()), isEmpty);

    final d2 = await seedDraft(merchant: 'Pho 24', categoryId: 'cat-old');
    final d3 = await seedDraft(merchant: 'Pho 24', categoryId: 'cat-old');
    final d4 = await seedDraft(merchant: 'Pho 24', categoryId: 'cat-old');
    await drafts.recordEdit(d2, 'categoryId', 'cat-old', 'cat-drink');
    await drafts.recordEdit(d3, 'categoryId', 'cat-old', 'cat-food');
    await drafts.recordEdit(d4, 'categoryId', 'cat-old', 'cat-drink');
    expect(unwrap(await repo.ruleSuggestions()), isEmpty);
  });

  test('BR-14: bản nháp không có cửa hàng thì bỏ qua, không crash', () async {
    final d1 = await seedDraft(merchant: null, categoryId: 'cat-old');
    final d2 = await seedDraft(merchant: null, categoryId: 'cat-old');
    await drafts.recordEdit(d1, 'categoryId', 'cat-old', 'cat-food');
    await drafts.recordEdit(d2, 'categoryId', 'cat-old', 'cat-food');
    expect(unwrap(await repo.ruleSuggestions()), isEmpty);
  });
}
