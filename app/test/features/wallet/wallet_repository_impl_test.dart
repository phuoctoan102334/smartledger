import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

void main() {
  late sql.AppDatabase db;
  late FakeClock clock;
  late WalletRepositoryImpl repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 4, 10));
    repo = WalletRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<void> insertTxn({
    required String id,
    required String walletId,
    required int amount,
    String type = 'expense',
    String? transferWalletId,
    int? deletedAt,
  }) async {
    final nowMs = clock.now().millisecondsSinceEpoch;
    await db
        .into(db.transactions)
        .insert(
          sql.TransactionsCompanion.insert(
            id: id,
            walletId: walletId,
            type: type,
            amount: amount,
            occurredAt: nowMs,
            createdAt: nowMs,
            updatedAt: nowMs,
            transferWalletId: Value(transferWalletId),
            deletedAt: Value(deletedAt),
          ),
        );
  }

  test('FR-WAL-01 tạo ví; FR-WAL-02 list mặc định bỏ ví đã lưu trữ', () async {
    final w1 = unwrap(
      await repo.create(
        const WalletInput(
          name: 'Tiền mặt',
          type: WalletType.cash,
          initialBalance: 100000,
        ),
      ),
    );
    final w2 = unwrap(
      await repo.create(
        const WalletInput(
          name: 'Ngân hàng',
          type: WalletType.bank,
          initialBalance: 500000,
        ),
      ),
    );
    expect(w1.currency, 'VND');
    expect(w1.initialBalance, 100000);

    expect(await repo.setArchived(w2.id, true), isA<Success<void>>());
    expect(unwrap(await repo.list()).map((w) => w.id).toList(), [w1.id]);
    expect(unwrap(await repo.list(includeArchived: true)).length, 2);

    expect(await repo.setArchived(w2.id, false), isA<Success<void>>());
    expect(unwrap(await repo.list()).length, 2);
  });

  test('BR-12 số dư = số dư ban đầu ± giao dịch chưa xoá', () async {
    final w1 = unwrap(
      await repo.create(
        const WalletInput(
          name: 'Tiền mặt',
          type: WalletType.cash,
          initialBalance: 100000,
        ),
      ),
    );
    final w2 = unwrap(
      await repo.create(
        const WalletInput(name: 'Ngân hàng', type: WalletType.bank),
      ),
    );

    await insertTxn(id: 'in1', walletId: w1.id, amount: 50000, type: 'income');
    await insertTxn(id: 'out1', walletId: w1.id, amount: 30000);
    await insertTxn(
      id: 'out2',
      walletId: w1.id,
      amount: 10000,
      type: 'transfer',
      transferWalletId: w2.id,
    );
    await insertTxn(
      id: 'in2',
      walletId: w2.id,
      amount: 20000,
      type: 'transfer',
      transferWalletId: w1.id,
    );
    // Dòng đã xoá mềm phải bị loại khỏi số dư.
    await insertTxn(
      id: 'gone',
      walletId: w1.id,
      amount: 999999,
      deletedAt: clock.now().millisecondsSinceEpoch,
    );
    // Giao dịch của ví khác không tính vào w1.
    await insertTxn(id: 'other', walletId: w2.id, amount: 777777);

    expect(
      unwrap(await repo.balance(w1.id)),
      100000 + 50000 - 30000 - 10000 + 20000,
    );
    expect(unwrap(await repo.balance(w2.id)), 10000 - 20000 - 777777);
  });

  test('số dư ví không tồn tại trả notFound', () async {
    final res = await repo.balance('khong-co');
    expect(unwrapFailure(res).code, FailureCode.notFound);
  });

  test('FR-WAL-03: tiền để dành mặc định 0; tiền sử dụng = tổng - để dành', () async {
    final w = unwrap(
      await repo.create(
        const WalletInput(
          name: 'Tiền mặt',
          type: WalletType.cash,
          initialBalance: 100000,
        ),
      ),
    );
    expect(w.reservedAmount, 0);
    expect(unwrap(await repo.balance(w.id)), 100000);
    expect(unwrap(await repo.usableBalance(w.id)), 100000);

    final updated = unwrap(
      await repo.update(
        w.id,
        const WalletInput(
          name: 'Tiền mặt',
          type: WalletType.cash,
          initialBalance: 100000,
          reservedAmount: 30000,
        ),
      ),
    );
    expect(updated.reservedAmount, 30000);
    // Tổng tiền không đổi (BR-12), chỉ tiền sử dụng giảm.
    expect(unwrap(await repo.balance(w.id)), 100000);
    expect(unwrap(await repo.usableBalance(w.id)), 70000);

    await insertTxn(id: 'in1', walletId: w.id, amount: 50000, type: 'income');
    expect(unwrap(await repo.balance(w.id)), 150000);
    expect(unwrap(await repo.usableBalance(w.id)), 120000);
  });

  test('FR-WAL-03: tiền để dành âm bị từ chối', () async {
    final res = await repo.create(
      const WalletInput(
        name: 'Tiền mặt',
        type: WalletType.cash,
        reservedAmount: -1,
      ),
    );
    expect(unwrapFailure(res).code, FailureCode.validation);
  });

  test('sửa số dư ban đầu làm số dư thay đổi (BR-12)', () async {
    final w = unwrap(
      await repo.create(
        const WalletInput(
          name: 'Tiền mặt',
          type: WalletType.cash,
          initialBalance: 10000,
        ),
      ),
    );
    final updated = unwrap(
      await repo.update(
        w.id,
        const WalletInput(
          name: 'Tiền mặt',
          type: WalletType.cash,
          initialBalance: 25000,
        ),
      ),
    );
    expect(updated.initialBalance, 25000);
    expect(unwrap(await repo.balance(w.id)), 25000);
  });
}
