import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/core/providers.dart';

void main() {
  testWidgets('M1.3: app mở ở tab Giao dịch, trạng thái rỗng', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.memory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('empty-add-transaction')), findsOneWidget);
    expect(find.text('Chưa có giao dịch'), findsOneWidget);
    expect(find.byKey(const Key('fab-add-transaction')), findsOneWidget);
  });
}
