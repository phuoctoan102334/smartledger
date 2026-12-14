import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/category/domain/category_rule.dart';
import 'package:smartledger/features/category/presentation/category_list_screen.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// BR-14: đề xuất hiển thị trên màn Danh mục và chỉ được ghi khi người dùng
/// bấm đồng ý — không tự tạo rule.
void main() {
  late AppDatabase db;
  late CategoryRepositoryImpl categories;
  late DraftRepositoryImpl drafts;

  setUp(() {
    db = AppDatabase.memory();
    categories = CategoryRepositoryImpl(db);
    drafts = DraftRepositoryImpl(db);
  });

  tearDown(() => db.close());

  Future<String> seedEditedDraft(String targetCategoryId) async {
    final created = await drafts.createFromCapture(
      [
        DraftItem(
          type: TxnType.expense,
          amount: 45000,
          occurredAt: DateTime.utc(2026, 12, 12),
          walletId: 'w1',
          categoryId: 'cat-old',
          merchant: 'Quán phở Hà Nội',
        ),
      ],
      'an pho 45k',
      'test',
    );
    final id = (created as Success<DraftView>).value.id;
    await drafts.recordEdit(id, 'categoryId', 'cat-old', targetCategoryId);
    return id;
  }

  testWidgets('BR-14: chấp nhận đề xuất thì mới tạo rule origin=user', (
    tester,
  ) async {
    final target =
        (await categories.list() as Success<List<Category>>).value.first.id;
    await seedEditedDraft(target);
    await seedEditedDraft(target);
    expect((await categories.listRules() as Success).value, isEmpty);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CategoryListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final accept = find.byKey(const Key('rule-suggestion-accept-0'));
    expect(accept, findsOneWidget);
    await tester.tap(accept);
    await tester.pumpAndSettle();

    final rules = (await categories.listRules() as Success).value;
    expect(rules, hasLength(1));
    expect(rules.single.pattern, 'Quán phở Hà Nội');
    expect(rules.single.categoryId, target);
    expect(rules.single.origin, RuleOrigin.user);
    expect(accept, findsNothing);
  });

  testWidgets('BR-14: có một lần sửa thì không hiện đề xuất', (tester) async {
    final target =
        (await categories.list() as Success<List<Category>>).value.first.id;
    await seedEditedDraft(target);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const CategoryListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rule-suggestion-accept-0')), findsNothing);
  });
}
