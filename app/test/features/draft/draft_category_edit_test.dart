import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/presentation/draft_review_screen.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// BR-14: mỗi lần người dùng đổi danh mục trên màn xác nhận phải được ghi
/// vào `ai_events` để suggester đếm được. Không cần bấm Lưu (BR-01 vẫn giữ:
/// sự kiện này không đụng `transactions`).
void main() {
  late AppDatabase db;
  late DraftRepositoryImpl drafts;

  setUp(() {
    db = AppDatabase.memory();
    drafts = DraftRepositoryImpl(db);
  });

  tearDown(() => db.close());

  Future<String> seedDraft() async {
    final created = await drafts.createFromCapture(
      [
        DraftItem(
          type: TxnType.expense,
          amount: 45000,
          occurredAt: DateTime.utc(2026, 12, 12),
          walletId: 'w1',
          categoryId: 'cat-old',
          merchant: 'Pho 24',
        ),
      ],
      'an pho 45k',
      'test',
    );
    return (created as Success<DraftView>).value.id;
  }

  testWidgets('BR-14: đổi danh mục ghi event edited_field, không đụng transactions',
      (tester) async {
    final draftId = await seedDraft();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DraftReviewScreen(draftId: draftId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dropdown = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const Key('draft-category-field')),
    );
    dropdown.onChanged!('cat-new');
    await tester.pumpAndSettle();

    final edits =
        (await db.select(db.aiEvents).get())
            .where(
              (e) => e.eventType == 'edited_field' && e.field == 'categoryId',
            )
            .toList();
    expect(edits, hasLength(1));
    expect(edits.single.before, 'cat-old');
    expect(edits.single.after, 'cat-new');
    expect((await db.select(db.transactions).get()), isEmpty);
  });

  testWidgets('màn xác nhận bản nháp có nút quay lại rõ ràng', (tester) async {
    final draftId = await seedDraft();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DraftReviewScreen(draftId: draftId),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('draft-review-back')), findsOneWidget);
  });
}
