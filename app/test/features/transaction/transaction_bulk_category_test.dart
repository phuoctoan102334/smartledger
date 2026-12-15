import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

/// FR-CAT-05: gán lại danh mục hàng loạt — một lần ghi, không đụng trường khác.
void main() {
  late sql.AppDatabase db;
  late FakeClock clock;
  late TransactionRepositoryImpl repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 14, 9));
    repo = TransactionRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<void> insertTxn(
    String id, {
    required int amount,
    required String? categoryId,
    int? deletedAt,
  }) async {
    final nowMs = clock.now().millisecondsSinceEpoch;
    await db
        .into(db.transactions)
        .insert(
          sql.TransactionsCompanion.insert(
            id: id,
            walletId: 'w1',
            type: 'expense',
            amount: amount,
            occurredAt: DateTime.utc(2026, 12, 13).millisecondsSinceEpoch,
            categoryId: Value(categoryId),
            createdAt: nowMs,
            updatedAt: nowMs,
            deletedAt: Value(deletedAt),
          ),
        );
  }

  test('FR-CAT-05: gán lại nhiều giao dịch trong một lần ghi', () async {
    await insertTxn('t1', amount: 45000, categoryId: 'cat-old');
    await insertTxn('t2', amount: 20000, categoryId: 'cat-old');

    final updated = unwrap(await repo.updateCategory(['t1', 't2'], 'cat-new'));
    expect(updated, 2);

    final rows = await db.select(db.transactions).get();
    for (final row in rows) {
      expect(row.categoryId, 'cat-new');
      expect(row.amount, row.id == 't1' ? 45000 : 20000);
      expect(row.createdAt, clock.now().millisecondsSinceEpoch);
      expect(row.updatedAt, clock.now().millisecondsSinceEpoch);
    }
  });

  test('FR-CAT-05: bỏ qua giao dịch đã xoá mềm và id không tồn tại', () async {
    await insertTxn('t1', amount: 10000, categoryId: 'cat-old');
    await insertTxn('deleted', amount: 30000, categoryId: 'cat-old', deletedAt: 1);

    final updated = unwrap(
      await repo.updateCategory(['t1', 'deleted', 'missing'], 'cat-new'),
    );
    expect(updated, 1);

    final rows = {for (final row in await db.select(db.transactions).get()) row.id: row};
    expect(rows['t1']!.categoryId, 'cat-new');
    expect(rows['deleted']!.categoryId, 'cat-old');
  });

  test('FR-CAT-05: danh sách rỗng thì không ghi gì', () async {
    expect(unwrap(await repo.updateCategory([], 'cat-new')), 0);
  });

  test('FR-CAT-05: có thể xoá danh mục (gán null)', () async {
    await insertTxn('t1', amount: 5000, categoryId: 'cat-old');
    expect(unwrap(await repo.updateCategory(['t1'], null)), 1);
    final row = await db.select(db.transactions).getSingle();
    expect(row.categoryId, isNull);
  });
}
