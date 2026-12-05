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

import '../../helpers/fake_clock.dart';

void main() {
  late AppDatabase db;
  late WalletRepositoryImpl walletRepo;
  late TransactionRepositoryImpl txnRepo;

  setUp(() {
    db = AppDatabase.memory();
    walletRepo = WalletRepositoryImpl(
      db,
      clock: FakeClock(DateTime.utc(2026, 12, 4, 5)),
    );
    txnRepo = TransactionRepositoryImpl(
      db,
      clock: FakeClock(DateTime.utc(2026, 12, 4, 5)),
    );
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

  Future<Wallet> createWallet({
    String name = 'Tiền mặt',
    int initial = 0,
  }) async {
    final result = await walletRepo.create(
      WalletInput(name: name, type: WalletType.cash, initialBalance: initial),
    );
    return switch (result) {
      Success(:final value) => value,
      Failure(:final message) => throw StateError(message ?? 'tạo ví lỗi'),
    };
  }

  testWidgets(
    'FR-TXN-01/02: thêm giao dịch — AmountField nhập nghìn thành đồng',
    (tester) async {
      await createWallet();
      await pumpApp(tester);

      expect(find.text('Chưa có giao dịch'), findsOneWidget);

      await tester.tap(find.byKey(const Key('empty-add-transaction')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-transaction')), findsOneWidget);

      // Nhập "25" ở chế độ nghìn → 25.000đ (FR-TXN-02, BR-02).
      await tester.enterText(find.byKey(const Key('amount-field')), '25');
      await tester.enterText(find.byKey(const Key('txn-note')), 'cơm trưa');
      await tester.tap(find.byKey(const Key('save-transaction')));
      await tester.pumpAndSettle();

      // Về lại danh sách, giao dịch hiển thị (FR-TXN-01).
      expect(find.text('cơm trưa'), findsOneWidget);
      expect(find.text('-25.000đ'), findsWidgets);

      final saved = await txnRepo.list();
      final txn = (saved as Success<List<Transaction>>).value.single;
      expect(txn.amount, 25000);
      expect(txn.source, 'manual');
      expect(txn.syncStatus, 0);
    },
  );

  testWidgets('FR-TXN-03: sửa giao dịch rồi xoá có hoàn tác 5 giây', (
    tester,
  ) async {
    final wallet = await createWallet();
    await txnRepo.create(
      TransactionInput(
        walletId: wallet.id,
        type: TxnType.expense,
        amount: 1000,
        occurredAt: DateTime.utc(2026, 12, 4, 12),
        note: 'cũ',
      ),
    );
    await pumpApp(tester);
    expect(find.text('cũ'), findsOneWidget);

    // Sửa: mở form, đổi số tiền 1.000 → 30.000.
    await tester.tap(find.text('cũ'));
    await tester.pumpAndSettle();
    expect(find.text('Sửa giao dịch'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('amount-field')), '30');
    await tester.tap(find.byKey(const Key('save-transaction')));
    await tester.pumpAndSettle();
    expect(find.text('-30.000đ'), findsWidgets);

    // Xoá qua menu → xác nhận → snackbar hoàn tác (5 giây).
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-transaction')));
    await tester.pumpAndSettle();
    expect(find.text('Đã xoá giao dịch'), findsOneWidget);
    expect(find.text('Chưa có giao dịch'), findsOneWidget);

    // Hoàn tác → giao dịch quay lại.
    await tester.tap(find.text('Hoàn tác'));
    await tester.pumpAndSettle();
    expect(find.text('cũ'), findsOneWidget);
    expect(find.text('-30.000đ'), findsWidgets);

    // Xoá lần nữa, để hết 5 giây → mất vĩnh viễn (BR-06).
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-transaction')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có giao dịch'), findsOneWidget);

    final remaining = await txnRepo.list();
    expect((remaining as Success<List<Transaction>>).value, isEmpty);
  });

  testWidgets('FR-TXN-04: tìm theo ghi chú', (tester) async {
    final wallet = await createWallet();
    await txnRepo.create(
      TransactionInput(
        walletId: wallet.id,
        type: TxnType.expense,
        amount: 45000,
        occurredAt: DateTime.utc(2026, 12, 4, 12),
        note: 'cơm trưa',
      ),
    );
    await txnRepo.create(
      TransactionInput(
        walletId: wallet.id,
        type: TxnType.expense,
        amount: 100000,
        occurredAt: DateTime.utc(2026, 12, 3, 12),
        note: 'đổ xăng',
      ),
    );
    await pumpApp(tester);
    expect(find.text('cơm trưa'), findsOneWidget);
    expect(find.text('đổ xăng'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('txn-search')), 'xăng');
    await tester.pumpAndSettle();
    expect(find.text('đổ xăng'), findsOneWidget);
    expect(find.text('cơm trưa'), findsNothing);

    await tester.enterText(find.byKey(const Key('txn-search')), '');
    await tester.pumpAndSettle();
    expect(find.text('cơm trưa'), findsOneWidget);
  });

  testWidgets('FR-WAL-01, BR-12: thêm ví thấy số dư (không có xoá)', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Ví').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('empty-wallets')), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-wallet')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('wallet-name-field')),
      'Tiền mặt',
    );
    await tester.enterText(
      find.byKey(const Key('wallet-balance-field')),
      '50000',
    );
    await tester.tap(find.byKey(const Key('wallet-save')));
    await tester.pumpAndSettle();

    // Tên ví là tiêu đề của đúng một ListTile (subtitle "Tiền mặt" là loại ví).
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is ListTile &&
            widget.title is Text &&
            (widget.title as Text).data == 'Tiền mặt',
      ),
      findsOneWidget,
    );
    expect(find.text('50.000đ'), findsOneWidget);
    // BR-09: màn ví không có hành động xoá.
    expect(find.text('Xoá'), findsNothing);
  });

  testWidgets('FR-CAT-01: 11 mặc định + thêm/xoá danh mục tuỳ chỉnh', (
    tester,
  ) async {
    await pumpApp(tester);

    await tester.tap(find.text('Danh mục').first);
    await tester.pumpAndSettle();

    // Seed FR-CAT-01: danh mục mặc định có, không có menu xoá.
    expect(find.text('Ăn uống'), findsOneWidget);
    expect(find.text('Thu nhập'), findsWidgets);
    expect(find.byType(PopupMenuButton<String>), findsNothing);

    await tester.tap(find.byKey(const Key('add-category')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('category-name-field')),
      'Thú cưng',
    );
    await tester.tap(find.byKey(const Key('category-save')));
    await tester.pumpAndSettle();
    expect(find.text('Thú cưng'), findsOneWidget);

    // Tuỳ chỉnh: menu có Sửa/Xoá — xoá mềm có xác nhận.
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-category')));
    await tester.pumpAndSettle();
    expect(find.text('Thú cưng'), findsNothing);
    expect(find.text('Ăn uống'), findsOneWidget);
  });
}
