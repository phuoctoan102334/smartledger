import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/budget/data/budget_repository_impl.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/budget/domain/budget.dart';
import 'package:smartledger/features/budget/presentation/budget_screen.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

/// FR-BUD-01/02: màn ngân sách liệt kê hạn mức tháng, tính "đã chi" từ giao
/// dịch chi (tiền `int` đồng), cảnh báo 80%/100%, và cho thêm/sửa/xoá.
///
/// Seed qua repository thật (Drift in-memory); đồng hồ cố định 2026-12-04 để
/// "tháng này" xác định (BR-03/BR-10, không `DateTime.now()`).
void main() {
  const foodCategoryId = '018f0000-0000-7000-8000-000000000001';
  const transportCategoryId = '018f0000-0000-7000-8000-000000000002';

  late AppDatabase db;
  late FakeClock clock;
  late WalletRepositoryImpl walletRepo;
  late TransactionRepositoryImpl txnRepo;
  late BudgetRepositoryImpl budgetRepo;
  late CategoryRepositoryImpl categoryRepo;

  setUp(() {
    db = AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 4, 5));
    walletRepo = WalletRepositoryImpl(db, clock: clock);
    txnRepo = TransactionRepositoryImpl(db, clock: clock);
    budgetRepo = BudgetRepositoryImpl(db, clock: clock);
    categoryRepo = CategoryRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<Wallet> createWallet() async {
    final result = await walletRepo.create(
      const WalletInput(name: 'Tiền mặt', type: WalletType.cash),
    );
    return switch (result) {
      Success(:final value) => value,
      Failure(:final message) => throw StateError(message ?? 'tạo ví lỗi'),
    };
  }

  Future<void> seedExpenses(String walletId) async {
    Future<void> add({required int amount, required String categoryId}) async {
      final result = await txnRepo.create(
        TransactionInput(
          walletId: walletId,
          type: TxnType.expense,
          amount: amount,
          occurredAt: DateTime.utc(2026, 12, 3, 12),
          categoryId: categoryId,
        ),
      );
      if (result case Failure(:final message)) {
        throw StateError(message ?? 'tạo giao dịch lỗi');
      }
    }

    await add(amount: 45000, categoryId: foodCategoryId);
    await add(amount: 20000, categoryId: foodCategoryId);
    await add(amount: 12000, categoryId: transportCategoryId);
  }

  Future<void> pumpBudget(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
        ],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const BudgetScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(clock),
        ],
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('FR-BUD-01/02: ngân sách tổng trước, hạn mức/đã chi/còn lại '
      'và cảnh báo vượt', (tester) async {
    final wallet = await createWallet();
    await seedExpenses(wallet.id);
    final total = unwrap(
      await budgetRepo.create(
        const BudgetInput(month: '2026-12', limitAmount: 1000000),
      ),
    );
    final food = unwrap(
      await budgetRepo.create(
        const BudgetInput(
          month: '2026-12',
          limitAmount: 60000,
          categoryId: foodCategoryId,
        ),
      ),
    );
    final transport = unwrap(
      await budgetRepo.create(
        const BudgetInput(
          month: '2026-12',
          limitAmount: 15000,
          categoryId: transportCategoryId,
        ),
      ),
    );

    await pumpBudget(tester);

    expect(find.byKey(const Key('budget-period')), findsOneWidget);
    expect(find.text('Tháng 12/2026'), findsOneWidget);

    // Ngân sách tổng: chi 45.000 + 20.000 + 12.000 = 77.000 (BR-02).
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-limit-${total.id}')),
        matching: find.text('1.000.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-spent-${total.id}')),
        matching: find.text('77.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-remaining-${total.id}')),
        matching: find.text('923.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('budget-alert-${total.id}')))
          .data,
      'Trong hạn mức',
    );

    // Ngân sách Ăn uống: 65.000/60.000 = 108% → vượt hạn mức.
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-limit-${food.id}')),
        matching: find.text('60.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-spent-${food.id}')),
        matching: find.text('65.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-remaining-${food.id}')),
        matching: find.text('0đ'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('budget-percent-${food.id}')))
          .data,
      '108%',
    );
    expect(
      tester.widget<Text>(find.byKey(ValueKey('budget-alert-${food.id}'))).data,
      'Đã vượt hạn mức',
    );

    // Ngân sách Đi lại: 12.000/15.000 = 80% → cảnh báo sắp chạm hạn mức.
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-spent-${transport.id}')),
        matching: find.text('12.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('budget-percent-${transport.id}')))
          .data,
      '80%',
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('budget-alert-${transport.id}')))
          .data,
      'Sắp chạm hạn mức',
    );

    // Ngân sách tổng đứng trước ngân sách danh mục.
    expect(
      tester.getTopLeft(find.byKey(ValueKey('budget-${total.id}'))).dy,
      lessThan(tester.getTopLeft(find.byKey(ValueKey('budget-${food.id}'))).dy),
    );
  });

  testWidgets('FR-BUD-01: thêm, sửa, xoá ngân sách (validate hạn mức)', (
    tester,
  ) async {
    final wallet = await createWallet();
    await seedExpenses(wallet.id);
    await pumpBudget(tester);

    expect(find.byKey(const Key('budget-empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-budget')));
    await tester.pumpAndSettle();
    expect(find.text('Thêm ngân sách'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('budget-month-field')))
          .controller
          ?.text,
      '2026-12',
    );

    // Bỏ trống hạn mức → BudgetInput.validate chặn và hiện lỗi.
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pump();
    expect(find.byKey(const Key('budget-form-error')), findsOneWidget);
    expect(find.textContaining('Hạn mức phải lớn hơn 0'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('budget-limit-field')),
      '1000000',
    );
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();

    final created = unwrap(await budgetRepo.list()).single;
    expect(created.month, '2026-12');
    expect(created.limitAmount, 1000000);
    expect(created.categoryId, isNull);
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-limit-${created.id}')),
        matching: find.text('1.000.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-spent-${created.id}')),
        matching: find.text('77.000đ'),
      ),
      findsOneWidget,
    );

    // Sửa hạn mức xuống 70.000 → 110% và cảnh báo vượt.
    await tester.tap(find.byKey(ValueKey('budget-menu-${created.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sửa'));
    await tester.pumpAndSettle();
    expect(find.text('Sửa ngân sách'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('budget-limit-field')),
      '70000',
    );
    await tester.tap(find.byKey(const Key('budget-save')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(ValueKey('budget-limit-${created.id}')),
        matching: find.text('70.000đ'),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('budget-percent-${created.id}')))
          .data,
      '110%',
    );
    expect(
      tester
          .widget<Text>(find.byKey(ValueKey('budget-alert-${created.id}')))
          .data,
      'Đã vượt hạn mức',
    );

    // Xoá mềm có xác nhận.
    await tester.tap(find.byKey(ValueKey('budget-menu-${created.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    expect(find.text('Xoá ngân sách này?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-delete-budget')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('budget-empty')), findsOneWidget);
    expect(find.text('Đã xoá ngân sách'), findsOneWidget);
    expect(unwrap(await budgetRepo.list()), isEmpty);
  });

  testWidgets('FR-BUD-01: trạng thái rỗng khi tháng này chưa có ngân sách', (
    tester,
  ) async {
    await pumpBudget(tester);

    expect(find.byKey(const Key('budget-empty')), findsOneWidget);
    expect(find.byKey(const Key('add-budget')), findsOneWidget);
  });

  testWidgets('FR-BUD-01: lỗi tải ngân sách có thông báo và nút thử lại', (
    tester,
  ) async {
    await db.customStatement('DROP TABLE budgets');
    await pumpBudget(tester);

    expect(find.byKey(const Key('budget-error')), findsOneWidget);
    expect(find.text('Không liệt kê được ngân sách.'), findsOneWidget);
    expect(find.byKey(const Key('budget-retry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('budget-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('budget-error')), findsOneWidget);
  });

  testWidgets('FR-BUD-01: mở màn ngân sách từ thẻ trên dashboard', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(find.text('Tổng quan'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-budgets')), findsOneWidget);
    await tester.tap(find.byKey(const Key('dashboard-budgets')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('add-budget')), findsOneWidget);
    expect(find.byKey(const Key('budget-empty')), findsOneWidget);
  });

  testWidgets(
    'FR-BUD-01/02: cửa sổ tháng chỉ gồm tháng hiện tại (BR-03/BR-10)',
    (tester) async {
      final wallet = await createWallet();
      Future<void> addExpense(DateTime at, int amount) async {
        final result = await txnRepo.create(
          TransactionInput(
            walletId: wallet.id,
            type: TxnType.expense,
            amount: amount,
            occurredAt: at,
          ),
        );
        if (result case Failure(:final message)) {
          throw StateError(message ?? 'tạo giao dịch lỗi');
        }
      }

      // Biên tháng theo giờ địa phương: tháng 11 và tháng 1 bị loại.
      await addExpense(DateTime(2026, 11, 30, 23, 59), 30000);
      await addExpense(DateTime(2026, 12, 1, 0, 0), 10000);
      await addExpense(DateTime(2026, 12, 31, 23, 59), 20000);
      await addExpense(DateTime(2027, 1, 1, 0, 0), 40000);

      final budget = unwrap(
        await budgetRepo.create(
          const BudgetInput(month: '2026-12', limitAmount: 100000),
        ),
      );
      await pumpBudget(tester);

      expect(
        find.descendant(
          of: find.byKey(ValueKey('budget-spent-${budget.id}')),
          matching: find.text('30.000đ'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('budget-percent-${budget.id}')))
            .data,
        '30%',
      );
    },
  );

  testWidgets(
    'FR-BUD-01: thêm ngân sách theo danh mục từ form và tính đúng chi',
    (tester) async {
      final wallet = await createWallet();
      final categories = unwrap(await categoryRepo.list());
      final food = categories.firstWhere((c) => c.name == 'Ăn uống');
      final txn = await txnRepo.create(
        TransactionInput(
          walletId: wallet.id,
          type: TxnType.expense,
          amount: 45000,
          occurredAt: DateTime(2026, 12, 3, 12),
          categoryId: food.id,
        ),
      );
      expect(txn, isA<Success<Transaction>>());

      await pumpBudget(tester);
      await tester.tap(find.byKey(const Key('add-budget')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('budget-limit-field')),
        '100000',
      );
      await tester.tap(find.byKey(const Key('budget-category-field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ăn uống').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('budget-save')));
      await tester.pumpAndSettle();

      final created = unwrap(await budgetRepo.list()).single;
      expect(created.categoryId, food.id);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('budget-spent-${created.id}')),
          matching: find.text('45.000đ'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('budget-percent-${created.id}')))
            .data,
        '45%',
      );
    },
  );
}
