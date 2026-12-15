import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';

import '../../helpers/fake_clock.dart';

/// FR-CAT-05: chọn nhiều giao dịch rồi gán lại danh mục cho tất cả cùng lúc.
void main() {
  late AppDatabase db;
  late TransactionRepositoryImpl txns;
  late CategoryRepositoryImpl categories;
  final clock = FakeClock(DateTime.utc(2026, 12, 14, 9));

  setUp(() {
    db = AppDatabase.memory();
    txns = TransactionRepositoryImpl(db, clock: clock);
    categories = CategoryRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<Transaction> seedTxn(String id, String merchant) async {
    final result = await txns.create(
      TransactionInput(
        walletId: 'w1',
        type: TxnType.expense,
        amount: 45000,
        occurredAt: DateTime.utc(2026, 12, 13, 10),
        categoryId: 'cat-old',
        merchant: merchant,
      ),
    );
    return (result as Success<Transaction>).value;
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

  testWidgets('FR-CAT-05: gán một danh mục cho nhiều giao dịch đã chọn', (
    tester,
  ) async {
    await WalletRepositoryImpl(
      db,
      clock: clock,
    ).create(
      WalletInput(name: 'Tiền mặt', type: WalletType.cash, initialBalance: 0),
    );
    final t1 = await seedTxn('t1', 'Pho 24');
    final t2 = await seedTxn('t2', 'Tra da');
    final t3 = await seedTxn('t3', 'Khong chon');
    final target =
        (await categories.list() as Success<List<Category>>).value.first.id;

    await pumpApp(tester);

    await tester.tap(find.byKey(const Key('txn-select-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('txn-checkbox-${t1.id}')));
    await tester.tap(find.byKey(ValueKey('txn-checkbox-${t2.id}')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('txn-bulk-category')));
    await tester.pumpAndSettle();
    final dropdown = tester.widget<DropdownButtonFormField<String?>>(
      find.byKey(const Key('bulk-category-field')),
    );
    dropdown.onChanged!(target);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bulk-category-save')));
    await tester.pumpAndSettle();

    expect((await txns.byId(t1.id) as Success<Transaction?>).value!.categoryId, target);
    expect((await txns.byId(t2.id) as Success<Transaction?>).value!.categoryId, target);
    // Giao dịch không được chọn không đổi.
    expect((await txns.byId(t3.id) as Success<Transaction?>).value!.categoryId, 'cat-old');
  });
}
