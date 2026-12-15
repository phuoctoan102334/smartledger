import 'dart:async';

import 'package:drift/drift.dart' show TableOrViewStatements, Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/database/app_database.dart'
    show AppDatabase, TransactionDraftsCompanion;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/application/bulk_confirm.dart';
import 'package:smartledger/features/draft/domain/confirm_draft.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/draft/presentation/draft_list_screen.dart';
import 'package:smartledger/features/draft/presentation/draft_review_screen.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import '../../helpers/fake_clock.dart';

final _start = DateTime.utc(2026, 12, 11, 9, 0);

DraftItem _item({int amount = 45000}) => DraftItem(
  type: TxnType.expense,
  amount: amount,
  occurredAt: DateTime.utc(2026, 12, 10, 12),
  walletId: 'w1',
  categoryId: 'c1',
  merchant: 'Pho 24',
  note: 'an pho',
  confidence: const {'amount': 0.98, 'date': 0.95},
);

/// ConfirmDraft chậm để kiểm tra nút bị khoá trong lúc lô đang chạy.
class _SlowConfirm extends ConfirmDraft {
  _SlowConfirm(super.drafts, super.transactions, this.completer);

  final Completer<Result<Transaction>> completer;

  @override
  Future<Result<Transaction>> call(DraftView draft, {DraftItem? editedItem}) =>
      completer.future;
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late FakeClock clock;
  late DraftRepository drafts;
  late TransactionRepository transactions;

  ProviderContainer makeContainer({ConfirmDraft? confirm}) => ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      clockProvider.overrideWithValue(clock),
      if (confirm != null) confirmDraftProvider.overrideWithValue(confirm),
    ],
  );

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    clock = FakeClock(_start);
    container = makeContainer();
    addTearDown(container.dispose);
    drafts = container.read(draftRepositoryProvider);
    transactions = container.read(transactionRepositoryProvider);
  });

  Future<DraftView> createDraft({
    DraftStatus status = DraftStatus.created,
    DateTime? expiresAt,
  }) async {
    final created = await drafts.createFromCapture(
      [_item()],
      'an pho 45k',
      'parser-2.0+mode-a',
      expiresAt: expiresAt,
    );
    final draft = (created as Success<DraftView>).value;
    if (draft.status != status) {
      await (db.update(db.transactionDrafts)
            ..where((t) => t.id.equals(draft.id)))
          .write(
            TransactionDraftsCompanion(
              status: Value(status.dbValue),
            ),
          );
    }
    return (await drafts.byId(draft.id) as Success<DraftView>).value;
  }

  Future<String> insertRaw({
    required String id,
    required DraftStatus status,
    required int createdAt,
    int? expiresAt,
  }) async {
    await db
        .into(db.transactionDrafts)
        .insert(
          TransactionDraftsCompanion.insert(
            id: id,
            inputType: 'text',
            rawText: 'raw',
            status: Value(status.dbValue),
            expiresAt: Value(expiresAt),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    return id;
  }

  Future<DraftStatus> statusOf(String id) async =>
      (await drafts.byId(id) as Success<DraftView>).value.status;

  Future<int> transactionCount() async =>
      (await transactions.list() as Success<List<Transaction>>).value.length;

  Future<int> eventCount(String type) async =>
      (await db.aiEvents.select().get()).where((e) => e.eventType == type).length;

  Future<void> pumpWith(
    WidgetTester tester, {
    ProviderContainer? scope,
    String location = '/drafts',
    List<GoRoute>? routes,
  }) async {
    final router = GoRouter(
      initialLocation: location,
      routes:
          routes ??
          [
            GoRoute(
              path: '/drafts',
              builder: (context, state) => const DraftListScreen(),
            ),
          ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: scope ?? container,
        child: MaterialApp.router(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('FR-DRF-03: BulkConfirm - lưu hàng loạt qua ConfirmDraft', () {
    test(
      'FR-DRF-03: lưu tuần tự 2 draft canConfirm, bỏ qua failed, ghi ai_event confirmed',
      () async {
        final a = await createDraft();
        final b = await createDraft();
        final failed = await createDraft(status: DraftStatus.failed);

        final result = await container.read(bulkConfirmProvider)([
          a.id,
          b.id,
          failed.id,
        ]);

        expect(result, isA<BulkResult>());
        expect(result.saved, 2);
        expect(result.skipped, 1);
        expect(result.failed, 0);
        expect(await transactionCount(), 2);
        expect(await statusOf(a.id), DraftStatus.confirmed);
        expect(await statusOf(b.id), DraftStatus.confirmed);
        expect(await statusOf(failed.id), DraftStatus.failed);
        expect(await eventCount('confirmed'), 2);
      },
    );

    test(
      'FR-DRF-03: lỗi giữa lô (draft biến mất) không chặn các draft còn lại',
      () async {
        final a = await createDraft();
        final b = await createDraft();

        final result = await container.read(bulkConfirmProvider)([
          a.id,
          'draft-da-xoa',
          b.id,
        ]);

        expect(result.saved, 2);
        expect(result.skipped, 0);
        expect(result.failed, 1);
        expect(await transactionCount(), 2);
        expect(await statusOf(a.id), DraftStatus.confirmed);
        expect(await statusOf(b.id), DraftStatus.confirmed);
      },
    );

    testWidgets(
      'FR-DRF-03/BR-01: mở hộp thư hay lưu draft không canConfirm đều không ghi transactions',
      (tester) async {
        final failed = await createDraft(status: DraftStatus.failed);
        final extracting = await createDraft(status: DraftStatus.extracting);
        await pumpWith(tester);

        // BR-01: chỉ mở danh sách không được tự confirm.
        expect(await transactionCount(), 0);

        final result = await container.read(bulkConfirmProvider)([
          failed.id,
          extracting.id,
        ]);
        expect(result.saved, 0);
        expect(result.skipped, 2);
        expect(result.failed, 0);
        expect(await transactionCount(), 0);
      },
    );
  });

  group('FR-DRF-04: hết hạn và draftCountProvider', () {
    test(
      'FR-DRF-04: draftCountProvider purgeExpired rồi list - 31 ngày bị dọn, confirmed giữ lại',
      () async {
        final expired = await insertRaw(
          id: 'expired-31d',
          status: DraftStatus.created,
          createdAt: _start.subtract(const Duration(days: 31)).millisecondsSinceEpoch,
        );
        final confirmed = await insertRaw(
          id: 'old-confirmed',
          status: DraftStatus.confirmed,
          createdAt: _start.subtract(const Duration(days: 40)).millisecondsSinceEpoch,
          expiresAt: _start.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
        );
        final fresh = await createDraft();

        final count = await container.read(draftCountProvider.future);

        expect(count, 1);
        expect(await statusOf(expired), DraftStatus.discarded);
        expect(await statusOf(confirmed), DraftStatus.confirmed);
        expect(await statusOf(fresh.id), DraftStatus.created);
        expect(await transactionCount(), 0);
      },
    );
  });

  group('FR-DRF-03: UI hộp bản nháp', () {
    testWidgets(
      'FR-DRF-03: chọn tất cả chỉ chọn created|ready',
      (tester) async {
        final created = await createDraft();
        final ready = await createDraft(status: DraftStatus.ready);
        final failed = await createDraft(status: DraftStatus.failed);
        final confirmed = await createDraft(status: DraftStatus.confirmed);
        await pumpWith(tester);

        await tester.tap(find.byKey(const Key('drafts-select-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-select-all')));
        await tester.pumpAndSettle();

        bool checked(String id) => tester
            .widget<Checkbox>(find.byKey(Key('drafts-checkbox-$id')))
            .value!;
        expect(checked(created.id), isTrue);
        expect(checked(ready.id), isTrue);
        expect(find.byKey(Key('drafts-checkbox-${failed.id}')), findsNothing);
        expect(find.byKey(Key('drafts-checkbox-${confirmed.id}')), findsNothing);
        expect(await transactionCount(), 0);
      },
    );

    testWidgets(
      'FR-DRF-03: Lưu tất cả lưu các draft đã chọn và hiện SnackBar tổng kết',
      (tester) async {
        final a = await createDraft();
        final b = await createDraft();
        final failed = await createDraft(status: DraftStatus.failed);
        await pumpWith(tester);

        await tester.tap(find.byKey(const Key('drafts-select-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-select-all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-save-all')));
        await tester.pumpAndSettle();

        expect(await transactionCount(), 2);
        expect(await statusOf(a.id), DraftStatus.confirmed);
        expect(await statusOf(b.id), DraftStatus.confirmed);
        expect(await statusOf(failed.id), DraftStatus.failed);
        expect(await eventCount('confirmed'), 2);
        expect(find.byKey(const Key('drafts-bulk-summary')), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('drafts-bulk-summary')))
              .data,
          contains('2'),
        );
      },
    );

    testWidgets(
      'FR-DRF-03: Bỏ tất cả có hộp thoại xác nhận - huỷ không đổi, đồng ý đánh dấu discarded',
      (tester) async {
        final a = await createDraft();
        final b = await createDraft();
        await pumpWith(tester);

        await tester.tap(find.byKey(const Key('drafts-select-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-select-all')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('drafts-discard-all')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('drafts-discard-cancel')), findsOneWidget);
        await tester.tap(find.byKey(const Key('drafts-discard-cancel')));
        await tester.pumpAndSettle();
        expect(await statusOf(a.id), DraftStatus.created);
        expect(await statusOf(b.id), DraftStatus.created);

        await tester.tap(find.byKey(const Key('drafts-discard-all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-discard-confirm')));
        await tester.pumpAndSettle();

        expect(await statusOf(a.id), DraftStatus.discarded);
        expect(await statusOf(b.id), DraftStatus.discarded);
        expect(await eventCount('discarded'), 2);
        expect(await transactionCount(), 0);
      },
    );

    testWidgets(
      'FR-DRF-03: nút Lưu tất cả bị vô hiệu hoá trong lúc lô đang chạy',
      (tester) async {
        final a = await createDraft();
        final completer = Completer<Result<Transaction>>();
        container.dispose();
        container = makeContainer(
          confirm: _SlowConfirm(drafts, transactions, completer),
        );
        addTearDown(container.dispose);
        await pumpWith(tester);

        await tester.tap(find.byKey(const Key('drafts-select-mode')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-select-all')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('drafts-save-all')));
        await tester.pump();

        expect(
          tester.widget<IconButton>(find.byKey(const Key('drafts-save-all'))).onPressed,
          isNull,
        );
        expect(
          tester
              .widget<IconButton>(find.byKey(const Key('drafts-discard-all')))
              .onPressed,
          isNull,
        );

        completer.complete(const Failure<Transaction>(FailureCode.db));
        await tester.pumpAndSettle();
        expect(await statusOf(a.id), DraftStatus.created);
      },
    );

    testWidgets(
      'FR-DRF-04: mở hộp thư dọn draft hết hạn 31 ngày, giữ draft đã lưu',
      (tester) async {
        final expired = await insertRaw(
          id: 'expired-31d',
          status: DraftStatus.ready,
          createdAt: _start.subtract(const Duration(days: 31)).millisecondsSinceEpoch,
        );
        final confirmed = await insertRaw(
          id: 'old-confirmed',
          status: DraftStatus.confirmed,
          createdAt: _start.subtract(const Duration(days: 40)).millisecondsSinceEpoch,
        );
        await pumpWith(tester);

        expect(find.byKey(Key('draft-$expired')), findsNothing);
        expect(find.byKey(Key('draft-$confirmed')), findsOneWidget);
        expect(await statusOf(expired), DraftStatus.discarded);
        expect(await statusOf(confirmed), DraftStatus.confirmed);
      },
    );

    testWidgets(
      'FR-DRF-03/04: hiện icon loại input và chỉ hiện hạn dùng khi dưới 3 ngày',
      (tester) async {
        final soon = await createDraft(
          expiresAt: clock.now().add(const Duration(days: 2)),
        );
        final later = await createDraft(
          expiresAt: clock.now().add(const Duration(days: 31)),
        );
        final routes = [
          GoRoute(
            path: '/drafts/:id',
            builder: (context, state) =>
                DraftReviewScreen(draftId: state.pathParameters['id']!),
          ),
        ];

        await pumpWith(tester, location: '/drafts/${soon.id}', routes: routes);
        expect(find.byKey(const Key('draft-input-type-text')), findsOneWidget);
        expect(find.byKey(const Key('draft-expiry')), findsOneWidget);

        await pumpWith(tester, location: '/drafts/${later.id}', routes: routes);
        expect(find.byKey(const Key('draft-expiry')), findsNothing);
      },
    );
  });

  group('BR-04: xác nhận lần 2 cho khoản lớn', () {
    testWidgets(
      'BR-04: 60 triệu bấm Lưu hiện hộp xác nhận, chưa ghi transaction',
      (tester) async {
        final created = await drafts.createFromCapture(
          [_item(amount: 60000000)],
          'chuyen 60 trieu',
          'parser-2.0+mode-a',
        );
        final draft = (created as Success<DraftView>).value;
        await pumpWith(
          tester,
          location: '/drafts/${draft.id}',
          routes: [
            GoRoute(
              path: '/drafts/:id',
              builder: (context, state) =>
                  DraftReviewScreen(draftId: state.pathParameters['id']!),
            ),
          ],
        );

        await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('draft-save')));
        await tester.pump();
        expect(find.byKey(const Key('br04-confirm')), findsOneWidget);
        expect(await transactionCount(), 0);

        await tester.tap(find.byKey(const Key('br04-confirm')));
        await tester.pumpAndSettle();
        expect(await transactionCount(), 1);
      },
    );

    testWidgets('BR-04: huỷ hộp xác nhận thì không ghi transaction', (tester) async {
      final created = await drafts.createFromCapture(
        [_item(amount: 60000000)],
        'chuyen 60 trieu',
        'parser-2.0+mode-a',
      );
      final draft = (created as Success<DraftView>).value;
      await pumpWith(
        tester,
        location: '/drafts/${draft.id}',
        routes: [
          GoRoute(
            path: '/drafts/:id',
            builder: (context, state) =>
                DraftReviewScreen(draftId: state.pathParameters['id']!),
          ),
        ],
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('draft-save')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('br04-cancel')));
      await tester.pumpAndSettle();
      expect(await transactionCount(), 0);
      expect(await statusOf(draft.id), DraftStatus.ready);
    });

    testWidgets('BR-04: 45k lưu thẳng, không hiện hộp xác nhận', (tester) async {
      final draft = await createDraft();
      await pumpWith(
        tester,
        location: '/drafts/${draft.id}',
        routes: [
          GoRoute(
            path: '/drafts/:id',
            builder: (context, state) =>
                DraftReviewScreen(draftId: state.pathParameters['id']!),
          ),
        ],
      );
      await tester.drag(find.byType(ListView).first, const Offset(0, -1200));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('draft-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('br04-confirm')), findsNothing);
      expect(await transactionCount(), 1);
    });
  });
}
