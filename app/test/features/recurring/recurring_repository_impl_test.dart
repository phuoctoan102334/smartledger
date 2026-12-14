import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/features/recurring/data/recurring_repository_impl.dart';
import 'package:smartledger/features/recurring/domain/recurring_rule.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

void main() {
  late sql.AppDatabase db;
  late FakeClock clock;
  late RecurringRepositoryImpl repo;

  setUp(() async {
    db = sql.AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 1, 5, 8));
    repo = RecurringRepositoryImpl(db, clock: clock);
    final now = clock.now().millisecondsSinceEpoch;
    await db.into(db.wallets).insert(
          sql.WalletsCompanion.insert(
            id: 'w1',
            name: 'Tiền mặt',
            type: 'cash',
            createdAt: now,
            updatedAt: now,
          ),
        );
  });

  tearDown(() => db.close());

  RecurringRuleInput input({DateTime? nextRunAt, bool isActive = true}) {
    return RecurringRuleInput(
      walletId: 'w1',
      type: TxnType.expense,
      amount: 50000,
      frequency: RecurringFrequency.monthly,
      nextRunAt: nextRunAt ?? DateTime.utc(2026, 1, 5, 8),
      categoryId: 'cat-food',
      merchant: 'Netflix',
      note: 'Gói tháng',
      isActive: isActive,
    );
  }

  test('FR-TXN-06: tạo rule và applyDue sinh giao dịch rồi đẩy nextRunAt', () async {
    final rule = unwrap(await repo.create(input()));

    final created = unwrap(await repo.applyDue());
    expect(created, 1);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    final tx = txs.single;
    expect(tx.walletId, 'w1');
    expect(tx.amount, 50000);
    expect(tx.type, 'expense');
    expect(tx.categoryId, 'cat-food');
    expect(tx.merchant, 'Netflix');
    expect(tx.note, 'Gói tháng');
    expect(tx.source, 'recurring');
    expect(tx.occurredAt, DateTime.utc(2026, 1, 5, 8).millisecondsSinceEpoch);

    final rules = unwrap(await repo.list());
    final updated = rules.singleWhere((r) => r.id == rule.id);
    expect(updated.lastRunAt, DateTime.utc(2026, 1, 5, 8));
    expect(updated.nextRunAt, DateTime.utc(2026, 2, 5, 8));

    // Gọi lại cùng thời điểm: không tạo trùng.
    final createdAgain = unwrap(await repo.applyDue());
    expect(createdAgain, 0);
    expect((await db.select(db.transactions).get()).length, 1);
  });

  test('FR-TXN-06: rule chưa đến hạn thì không tạo giao dịch', () async {
    unwrap(await repo.create(input(nextRunAt: DateTime.utc(2026, 2, 1, 8))));

    final created = unwrap(await repo.applyDue());
    expect(created, 0);
    expect((await db.select(db.transactions).get()), isEmpty);
  });

  test('FR-TXN-06: rule tắt không sinh giao dịch', () async {
    unwrap(await repo.create(input(isActive: false)));

    final created = unwrap(await repo.applyDue());
    expect(created, 0);
    expect((await db.select(db.transactions).get()), isEmpty);
  });

  test('FR-TXN-06: rule bị xoá mềm không sinh giao dịch', () async {
    final rule = unwrap(await repo.create(input()));
    unwrap(await repo.delete(rule.id));

    final created = unwrap(await repo.applyDue());
    expect(created, 0);
    expect((await db.select(db.transactions).get()), isEmpty);
  });
}
