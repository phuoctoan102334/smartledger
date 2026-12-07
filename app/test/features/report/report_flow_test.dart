import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/features/report/presentation/category_report_screen.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import '../../helpers/fake_clock.dart';

/// FR-RPT-01/02: dashboard hiển thị số dư tích lũy, chi theo danh mục tháng này;
/// bấm danh mục mở màn drill-down đúng giao dịch trong tháng.
///
/// Seed qua repository thật (Drift in-memory) như luồng người dùng; đồng hồ cố
/// định 2026-12-04 để "tháng này" xác định (BR-03/BR-10, không `DateTime.now()`).
void main() {
  const foodCategoryId = '018f0000-0000-7000-8000-000000000001';
  const transportCategoryId = '018f0000-0000-7000-8000-000000000002';

  late AppDatabase db;
  late WalletRepositoryImpl walletRepo;
  late TransactionRepositoryImpl txnRepo;

  setUp(() {
    db = AppDatabase.memory();
    final clock = FakeClock(DateTime.utc(2026, 12, 4, 5));
    walletRepo = WalletRepositoryImpl(db, clock: clock);
    txnRepo = TransactionRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<void> pumpApp(WidgetTester tester) async {
    // Mobile (Android là mục tiêu v1): <600dp → thanh điều hướng dưới.
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(
            FakeClock(DateTime.utc(2026, 12, 4, 5)),
          ),
        ],
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpCategoryReport(
    WidgetTester tester, {
    required String month,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(
            FakeClock(DateTime.utc(2026, 12, 4, 5)),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CategoryReportScreen(categoryId: foodCategoryId, month: month),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<Wallet> createWallet() async {
    final result = await walletRepo.create(
      const WalletInput(name: 'Tiền mặt', type: WalletType.cash),
    );
    return switch (result) {
      Success(:final value) => value,
      Failure(:final message) => throw StateError(message ?? 'tạo ví lỗi'),
    };
  }

  Future<void> seedTransactions(String walletId) async {
    Future<void> add({
      required TxnType type,
      required int amount,
      required DateTime occurredAt,
      String? categoryId,
      String? note,
    }) async {
      final result = await txnRepo.create(
        TransactionInput(
          walletId: walletId,
          type: type,
          amount: amount,
          occurredAt: occurredAt,
          categoryId: categoryId,
          note: note,
        ),
      );
      if (result case Failure(:final message)) {
        throw StateError(message ?? 'tạo giao dịch lỗi');
      }
    }

    // Thu nhập tháng 12 + ba khoản chi tháng 12.
    await add(
      type: TxnType.income,
      amount: 1000000,
      occurredAt: DateTime.utc(2026, 12, 2, 9),
      note: 'lương tháng 12',
    );
    await add(
      type: TxnType.expense,
      amount: 45000,
      occurredAt: DateTime.utc(2026, 12, 3, 12),
      categoryId: foodCategoryId,
      note: 'cơm trưa',
    );
    await add(
      type: TxnType.expense,
      amount: 20000,
      occurredAt: DateTime.utc(2026, 12, 4, 7),
      categoryId: foodCategoryId,
      note: 'bún chả',
    );
    await add(
      type: TxnType.expense,
      amount: 12000,
      occurredAt: DateTime.utc(2026, 12, 3, 13),
      categoryId: transportCategoryId,
      note: 'đổ xăng',
    );
    // Chi tháng 11: vào số dư tích lũy nhưng không vào "tháng này".
    await add(
      type: TxnType.expense,
      amount: 30000,
      occurredAt: DateTime.utc(2026, 11, 20, 12),
      categoryId: foodCategoryId,
      note: 'hóa đơn cũ',
    );
  }

  Future<void> openDashboard(WidgetTester tester) async {
    await tester.tap(find.text('Tổng quan'));
    await tester.pumpAndSettle();
  }

  testWidgets('FR-RPT-01/02: dashboard tổng hợp và drill-down theo danh mục', (
    tester,
  ) async {
    final wallet = await createWallet();
    await seedTransactions(wallet.id);
    await pumpApp(tester);
    await openDashboard(tester);

    // Số dư tích lũy = 1.000.000 − 45.000 − 20.000 − 12.000 − 30.000 (BR-02).
    expect(find.byKey(const Key('dashboard-net-balance')), findsOneWidget);
    expect(find.text('893.000đ'), findsOneWidget);

    // Chi tháng này chỉ gồm giao dịch tháng 12: Ăn uống 65.000, Đi lại 12.000.
    expect(find.text('Chi theo danh mục tháng này'), findsOneWidget);
    expect(find.text('Ăn uống'), findsOneWidget);
    expect(find.text('65.000đ'), findsOneWidget);
    expect(find.text('Đi lại'), findsOneWidget);
    expect(find.text('12.000đ'), findsOneWidget);

    // Giao dịch gần đây (FR-RPT-01).
    expect(find.text('Giao dịch gần đây'), findsOneWidget);
    expect(find.text('bún chả'), findsOneWidget);
    expect(find.text('hóa đơn cũ'), findsOneWidget);

    // Drill-down: chỉ giao dịch Ăn uống trong tháng 12 + tổng tháng.
    await tester.tap(
      find.byKey(const Key('dashboard-category-$foodCategoryId')),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('category-report-total')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('category-report-total')),
        matching: find.text('65.000đ'),
      ),
      findsOneWidget,
    );
    expect(find.text('cơm trưa'), findsOneWidget);
    expect(find.text('bún chả'), findsOneWidget);
    expect(find.text('đổ xăng'), findsNothing);
    expect(find.text('hóa đơn cũ'), findsNothing);

    // Quay lại dashboard.
    await tester.tap(find.byKey(const Key('category-report-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-net-balance')), findsOneWidget);
  });

  testWidgets('FR-RPT-01: dashboard trạng thái rỗng', (tester) async {
    await pumpApp(tester);
    await openDashboard(tester);

    expect(find.byKey(const Key('dashboard-net-balance')), findsOneWidget);
    expect(find.text('0đ'), findsOneWidget);
    expect(find.byKey(const Key('dashboard-empty-spending')), findsOneWidget);
    expect(find.byKey(const Key('dashboard-empty-recent')), findsOneWidget);
  });

  testWidgets('FR-RPT-02: drill-down đọc đúng tháng từ query ?month', (
    tester,
  ) async {
    final wallet = await createWallet();
    await seedTransactions(wallet.id);
    await pumpCategoryReport(tester, month: '2026-11');

    expect(find.text('hóa đơn cũ'), findsOneWidget);
    expect(find.text('cơm trưa'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('category-report-total')),
        matching: find.text('30.000đ'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('FR-RPT-02: ?month sai định dạng rơi về tháng hiện tại', (
    tester,
  ) async {
    final wallet = await createWallet();
    await seedTransactions(wallet.id);
    await pumpCategoryReport(tester, month: '2026-13');

    expect(find.text('cơm trưa'), findsOneWidget);
    expect(find.text('hóa đơn cũ'), findsNothing);
  });
}
