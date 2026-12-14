import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction_csv.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';

import '../../helpers/fake_clock.dart';

/// FR-TXN-08: luồng xuất/nhập CSV từ UI — người dùng chủ động, không AI.
void main() {
  late AppDatabase db;
  late WalletRepositoryImpl walletRepo;
  late TransactionRepositoryImpl txnRepo;

  setUp(() {
    db = AppDatabase.memory();
    walletRepo = WalletRepositoryImpl(db);
    txnRepo = TransactionRepositoryImpl(db);
  });

  tearDown(() => db.close());

  Future<String> seedWallet() async {
    final created = await walletRepo.create(
      const WalletInput(name: 'Ví chính', type: WalletType.cash),
    );
    return (created as Success<Wallet>).value.id;
  }

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(FakeClock(DateTime.utc(2026, 12, 13))),
        ],
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('FR-TXN-08: nhập CSV tạo giao dịch csv_import', (tester) async {
    final walletId = await seedWallet();
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('txn-import-csv')));
    await tester.pumpAndSettle();
    final csv =
        '$transactionCsvHeader\n'
        'old,2026-12-11T03:04:00.000Z,expense,125000,$walletId,cat-food,,Pho 24,';
    await tester.enterText(find.byKey(const Key('csv-import-field')), csv);
    await tester.tap(find.byKey(const Key('csv-import-save')));
    await tester.pumpAndSettle();

    final txns = (await txnRepo.list()) as Success;
    expect((txns.value as List).length, 1);
  });

  testWidgets('FR-TXN-08: xuất CSV hiển thị nội dung có header', (tester) async {
    await seedWallet();
    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('txn-export-csv')));
    await tester.pumpAndSettle();
    final field = tester.widget<SelectableText>(
      find.byKey(const Key('csv-export-field')),
    );
    expect(field.data, contains(transactionCsvHeader));
  });
}
