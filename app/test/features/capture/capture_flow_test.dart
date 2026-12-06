import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';

class _FixedClock implements Clock {
  _FixedClock(this._fixed);

  final DateTime _fixed;

  @override
  DateTime now() => _fixed;
}

void main() {
  testWidgets('UC-01: nhap van ban -> review -> luu < 5s va source=text_ai', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          _FixedClock(DateTime(2026, 12, 4, 9, 30)),
        ),
      ],
    );
    addTearDown(container.dispose);

    final walletResult = await container
        .read(walletRepositoryProvider)
        .create(
          const WalletInput(
            name: 'Tiền mặt',
            type: WalletType.cash,
            initialBalance: 0,
            sortOrder: 0,
          ),
        );
    expect(walletResult, isA<Success<Wallet>>());

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    final stopwatch = Stopwatch()..start();
    await tester.tap(find.byKey(const Key('fab-smart-capture')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('capture-input')),
      'cà phê 30k hôm qua',
    );
    await tester.tap(find.byKey(const Key('capture-send')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('draft-save')), findsOneWidget);

    await tester.tap(find.byKey(const Key('draft-save')));
    await tester.pumpAndSettle();
    stopwatch.stop();

    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));

    final listResult = await container
        .read(transactionRepositoryProvider)
        .list();
    expect(listResult, isA<Success<List<Transaction>>>());
    final txns = (listResult as Success<List<Transaction>>).value;
    expect(txns, hasLength(1));
    expect(txns.single.amount, 30000);
    expect(txns.single.source, 'text_ai');
    expect(txns.single.draftId, isNotNull);
  });

  testWidgets('UC-01: bo ban nhap khong ghi transactions', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          _FixedClock(DateTime(2026, 12, 4, 9, 30)),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(walletRepositoryProvider)
        .create(
          const WalletInput(
            name: 'Tiền mặt',
            type: WalletType.cash,
            initialBalance: 0,
            sortOrder: 0,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('fab-smart-capture')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('capture-input')), 'bún 40k');
    await tester.tap(find.byKey(const Key('capture-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('draft-discard')), findsOneWidget);

    await tester.tap(find.byKey(const Key('draft-discard')));
    await tester.pumpAndSettle();

    final listResult = await container
        .read(transactionRepositoryProvider)
        .list();
    final txns = (listResult as Success<List<Transaction>>).value;
    expect(txns, isEmpty);
  });
}
