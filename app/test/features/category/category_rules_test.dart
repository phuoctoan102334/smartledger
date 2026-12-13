import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/data/category_resolver_impl.dart';
import 'package:smartledger/features/category/domain/category_rule.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

void main() {
  late sql.AppDatabase db;
  late CategoryRepositoryImpl repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    repo = CategoryRepositoryImpl(
      db,
      clock: FakeClock(DateTime.utc(2026, 12, 13, 10)),
    );
  });

  tearDown(() => db.close());

  test('FR-CAT-02: tạo rule và resolver dùng rule trước lịch sử', () async {
    final rule = unwrap(
      await repo.createRule(
        const CategoryRuleInput(
          pattern: 'phở',
          matchType: RuleMatchType.contains,
          categoryId: 'cat-food',
        ),
      ),
    );
    expect(rule.pattern, 'phở');
    expect(rule.origin, RuleOrigin.user);
    final listed = unwrap(await repo.listRules());
    expect(listed, hasLength(1));
    expect(listed.single.pattern, rule.pattern);
    expect(listed.single.categoryId, rule.categoryId);

    final resolver = CategoryResolverImpl(db);
    final resolved = unwrap(
      await resolver.resolve(merchant: 'Quán phở Hà Nội', note: '', walletId: 'w1'),
    );
    expect(resolved, 'cat-food');
  });

  test('FR-CAT-02: xoá rule thì resolver không còn dùng rule', () async {
    final rule = unwrap(
      await repo.createRule(
        const CategoryRuleInput(
          pattern: 'Pho 24',
          matchType: RuleMatchType.exact,
          categoryId: 'cat-food',
        ),
      ),
    );
    expect(await repo.deleteRule(rule.id), isA<Success<void>>());
    expect(unwrap(await repo.listRules()), isEmpty);

    final resolver = CategoryResolverImpl(db);
    expect(
      unwrap(await resolver.resolve(merchant: 'Pho 24', note: '', walletId: 'w1')),
      isNull,
    );
  });

  test('FR-CAT-02: rule không hợp lệ bị từ chối', () async {
    final empty = await repo.createRule(
      const CategoryRuleInput(
        pattern: '  ',
        matchType: RuleMatchType.contains,
        categoryId: 'cat-food',
      ),
    );
    expect(empty, isA<Failure<CategoryRule>>());

    final badRegex = await repo.createRule(
      const CategoryRuleInput(
        pattern: '[',
        matchType: RuleMatchType.regex,
        categoryId: 'cat-food',
      ),
    );
    expect(badRegex, isA<Failure<CategoryRule>>());
  });
}
