import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

void main() {
  late sql.AppDatabase db;
  late FakeClock clock;
  late TransactionRepositoryImpl repo;

  setUp(() {
    db = sql.AppDatabase.memory();
    clock = FakeClock(DateTime.utc(2026, 12, 4, 10));
    repo = TransactionRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  Future<void> insertWallet(String id) async {
    final nowMs = clock.now().millisecondsSinceEpoch;
    await db
        .into(db.wallets)
        .insert(
          sql.WalletsCompanion.insert(
            id: id,
            name: 'Ví $id',
            type: 'cash',
            createdAt: nowMs,
            updatedAt: nowMs,
          ),
        );
  }

  Future<void> insertTxn({
    required String id,
    required String walletId,
    required int amount,
    required DateTime occurredAt,
    String type = 'expense',
    String? merchant,
    String? note,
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
            occurredAt: occurredAt.toUtc().millisecondsSinceEpoch,
            createdAt: nowMs,
            updatedAt: nowMs,
            merchant: Value(merchant),
            note: Value(note),
            transferWalletId: Value(transferWalletId),
            deletedAt: Value(deletedAt),
          ),
        );
  }

  group('FR-TXN-01 tạo giao dịch', () {
    test('lưu chi thủ công với UUID v7 và sync_status = 0', () async {
      await insertWallet('w1');
      final t = unwrap(
        await repo.create(
          TransactionInput(
            walletId: 'w1',
            type: TxnType.expense,
            amount: 45000,
            occurredAt: DateTime.utc(2026, 12, 4, 7, 30),
            merchant: 'Cà phê Highlands',
            note: 'Mang đi làm',
          ),
        ),
      );

      expect(
        t.id,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      expect(t.amount, 45000);
      expect(t.type, TxnType.expense);
      expect(t.source, 'manual');
      expect(t.syncStatus, 0);
      expect(t.occurredAt.isUtc, isTrue);

      final fetched = unwrap(await repo.byId(t.id));
      expect(fetched, isNotNull);
      expect(fetched!.merchant, 'Cà phê Highlands');
      expect(fetched.note, 'Mang đi làm');
    });

    test('BR-02 từ chối số tiền không dương, giữ nguyên số lớn', () async {
      await insertWallet('w1');
      for (final amount in [0, -1000]) {
        final res = await repo.create(
          TransactionInput(
            walletId: 'w1',
            type: TxnType.expense,
            amount: amount,
            occurredAt: DateTime.utc(2026, 12, 4),
          ),
        );
        expect(unwrapFailure(res).code, FailureCode.validation);
      }

      final big = unwrap(
        await repo.create(
          TransactionInput(
            walletId: 'w1',
            type: TxnType.expense,
            amount: 2000000000,
            occurredAt: DateTime.utc(2026, 12, 4),
          ),
        ),
      );
      expect(big.amount, 2000000000);
    });

    test('FR-TXN-05 chuyển tiền phải có ví đích hợp lệ', () async {
      await insertWallet('w1');
      await insertWallet('w2');

      final noTarget = await repo.create(
        TransactionInput(
          walletId: 'w1',
          type: TxnType.transfer,
          amount: 10000,
          occurredAt: DateTime.utc(2026, 12, 4),
        ),
      );
      expect(unwrapFailure(noTarget).code, FailureCode.validation);

      final sameWallet = await repo.create(
        TransactionInput(
          walletId: 'w1',
          type: TxnType.transfer,
          amount: 10000,
          transferWalletId: 'w1',
          occurredAt: DateTime.utc(2026, 12, 4),
        ),
      );
      expect(unwrapFailure(sameWallet).code, FailureCode.validation);

      final strayTarget = await repo.create(
        TransactionInput(
          walletId: 'w1',
          type: TxnType.expense,
          amount: 10000,
          transferWalletId: 'w2',
          occurredAt: DateTime.utc(2026, 12, 4),
        ),
      );
      expect(unwrapFailure(strayTarget).code, FailureCode.validation);

      final ok = unwrap(
        await repo.create(
          TransactionInput(
            walletId: 'w1',
            type: TxnType.transfer,
            amount: 10000,
            transferWalletId: 'w2',
            occurredAt: DateTime.utc(2026, 12, 4),
          ),
        ),
      );
      expect(ok.type, TxnType.transfer);
      expect(ok.transferWalletId, 'w2');
    });
  });

  group('FR-TXN-03 sửa và xoá', () {
    test('sửa cập nhật trường và updated_at theo đồng hồ', () async {
      await insertWallet('w1');
      final t = unwrap(
        await repo.create(
          TransactionInput(
            walletId: 'w1',
            type: TxnType.expense,
            amount: 45000,
            occurredAt: DateTime.utc(2026, 12, 4, 8),
            merchant: 'Cà phê Highlands',
          ),
        ),
      );

      clock.advance(const Duration(hours: 1));
      final updated = unwrap(
        await repo.update(
          t.id,
          TransactionInput(
            walletId: 'w1',
            type: TxnType.expense,
            amount: 50000,
            occurredAt: DateTime.utc(2026, 12, 4, 9),
            merchant: 'Bún bò Huế',
          ),
        ),
      );

      expect(updated.amount, 50000);
      expect(updated.merchant, 'Bún bò Huế');
      expect(updated.createdAt, t.createdAt);
      expect(
        updated.updatedAt.millisecondsSinceEpoch,
        clock.now().toUtc().millisecondsSinceEpoch,
      );
    });

    test('sửa id không tồn tại trả notFound', () async {
      final res = await repo.update(
        'khong-ton-tai',
        TransactionInput(
          walletId: 'w1',
          type: TxnType.expense,
          amount: 1000,
          occurredAt: DateTime.utc(2026, 12, 4),
        ),
      );
      expect(unwrapFailure(res).code, FailureCode.notFound);
    });

    test('BR-06 xoá mềm: dòng còn trong DB, biến mất khỏi byId/list', () async {
      await insertWallet('w1');
      final t = unwrap(
        await repo.create(
          TransactionInput(
            walletId: 'w1',
            type: TxnType.expense,
            amount: 20000,
            occurredAt: DateTime.utc(2026, 12, 4),
          ),
        ),
      );

      final del = await repo.softDelete(t.id);
      expect(del, isA<Success<void>>());
      expect(unwrap(await repo.byId(t.id)), isNull);
      expect(unwrap(await repo.list()), isEmpty);

      final row = await (db.select(
        db.transactions,
      )..where((r) => r.id.equals(t.id))).getSingle();
      expect(row.deletedAt, isNotNull);

      final again = await repo.softDelete(t.id);
      expect(unwrapFailure(again).code, FailureCode.notFound);
    });
  });

  group('FR-TXN-04 tìm kiếm và lọc', () {
    setUp(() async {
      await insertWallet('w1');
      await insertWallet('w2');
      await insertTxn(
        id: 't1',
        walletId: 'w1',
        amount: 35000,
        merchant: 'Cà phê Highlands',
        occurredAt: DateTime.utc(2026, 12, 1, 8),
      );
      await insertTxn(
        id: 't2',
        walletId: 'w1',
        amount: 55000,
        merchant: 'Bún bò Huế',
        occurredAt: DateTime.utc(2026, 12, 2, 12),
      );
      await insertTxn(
        id: 't3',
        walletId: 'w2',
        amount: 45000,
        merchant: 'Grab',
        occurredAt: DateTime.utc(2026, 12, 3, 9),
      );
      await insertTxn(
        id: 't4',
        walletId: 'w1',
        amount: 99999,
        type: 'transfer',
        merchant: 'Chuyển tiền',
        transferWalletId: 'w2',
        occurredAt: DateTime.utc(2026, 12, 3, 10),
      );
      await insertTxn(
        id: 't5',
        walletId: 'w1',
        amount: 7000000,
        type: 'income',
        merchant: 'Lương',
        occurredAt: DateTime.utc(2026, 12, 1, 9),
      );
    });

    Future<List<String>> searchIds(String q) async => unwrap(
      await repo.list(TransactionQuery(search: q)),
    ).map((t) => t.id).toList();

    test('FTS khớp có dấu và không dấu trên merchant/note', () async {
      expect(await searchIds('phê'), ['t1']);
      expect(await searchIds('phe'), ['t1']);
      expect(await searchIds('bún huế'), ['t2']);
      expect(await searchIds('lương'), ['t5']);
      expect(await searchIds('xyzabc'), isEmpty);
    });

    test('tìm theo số tiền: số thuần và đơn vị nghìn', () async {
      expect(await searchIds('45000'), ['t3']);
      expect(await searchIds('45.000'), ['t3']);
      expect(await searchIds('45k'), ['t3']);
    });

    test('lọc theo loại, ví và khoảng ngày', () async {
      final income = unwrap(
        await repo.list(const TransactionQuery(type: TxnType.income)),
      );
      expect(income.map((t) => t.id).toList(), ['t5']);

      final expense = unwrap(
        await repo.list(const TransactionQuery(type: TxnType.expense)),
      );
      expect(expense.map((t) => t.id).toList(), ['t3', 't2', 't1']);

      // Ví đích của transfer cũng vào kết quả (FR-TXN-04 lọc theo ví).
      final forW2 = unwrap(
        await repo.list(const TransactionQuery(walletId: 'w2')),
      );
      expect(forW2.map((t) => t.id).toList(), ['t4', 't3']);

      final fromDec3 = unwrap(
        await repo.list(TransactionQuery(from: DateTime.utc(2026, 12, 3))),
      );
      expect(fromDec3.map((t) => t.id).toList(), ['t4', 't3']);

      final toDec2 = unwrap(
        await repo.list(
          TransactionQuery(to: DateTime.utc(2026, 12, 2, 23, 59)),
        ),
      );
      expect(toDec2.map((t) => t.id).toList(), ['t2', 't5', 't1']);
    });

    test('kết quả sắp xếp occurred_at giảm dần', () async {
      final all = unwrap(await repo.list());
      expect(all.length, 5);
      final times = [for (final t in all) t.occurredAt.millisecondsSinceEpoch];
      for (var i = 1; i < times.length; i++) {
        expect(times[i], lessThanOrEqualTo(times[i - 1]));
      }
    });
  });

  test('FR-TXN-07: tao/sua giao dich giu attachmentId', () async {
    await insertWallet('w1');
    final created = unwrap(
      await repo.create(
        TransactionInput(
          walletId: 'w1',
          type: TxnType.expense,
          amount: 1000,
          occurredAt: DateTime.utc(2026, 12, 4),
          attachmentId: 'att-1',
        ),
      ),
    );
    expect(created.attachmentId, 'att-1');
    final updated = unwrap(
      await repo.update(
        created.id,
        TransactionInput(
          walletId: 'w1',
          type: TxnType.expense,
          amount: 1000,
          occurredAt: DateTime.utc(2026, 12, 4),
          attachmentId: null,
        ),
      ),
    );
    expect(updated.attachmentId, isNull);
  });

  group('BR-06 purge giao dich xoa mem', () {
    test('xoa cung giao dich da xoa mem qua 90 ngay, giu ban con trong han', () async {
      await insertWallet('w1');
      await insertTxn(id: 'old-del', walletId: 'w1', amount: 1000, occurredAt: DateTime.utc(2026, 1, 1), deletedAt: DateTime.utc(2026, 1, 1).millisecondsSinceEpoch);
      await insertTxn(id: 'recent-del', walletId: 'w1', amount: 2000, occurredAt: DateTime.utc(2026, 3, 1), deletedAt: DateTime.utc(2026, 12, 1).millisecondsSinceEpoch);
      await insertTxn(id: 'active', walletId: 'w1', amount: 3000, occurredAt: DateTime.utc(2026, 3, 2));

      final purged = unwrap(await repo.purgeSoftDeleted());
      expect(purged, 1);

      final rows = await db.select(db.transactions).get();
      expect(rows.map((r) => r.id).toSet(), {'recent-del', 'active'});
    });
  });
}
