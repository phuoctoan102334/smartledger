import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_csv.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

import '../../helpers/fake_clock.dart';
import '../../helpers/result_matchers.dart';

/// FR-TXN-08: xuất/nhập đi qua repository; mọi dòng nhập là người dùng chủ
/// động import (không phải AI), amount vẫn là số nguyên (BR-02).
void main() {
  late sql.AppDatabase db;
  late TransactionRepositoryImpl repo;
  final clock = FakeClock(DateTime.utc(2026, 12, 13, 10));

  setUp(() {
    db = sql.AppDatabase.memory();
    repo = TransactionRepositoryImpl(db, clock: clock);
  });

  tearDown(() => db.close());

  TransactionInput input({
    required int amount,
    String walletId = 'w1',
    String? note,
  }) => TransactionInput(
    walletId: walletId,
    type: TxnType.expense,
    amount: amount,
    occurredAt: DateTime.utc(2026, 12, 12),
    categoryId: 'cat-food',
    note: note,
    source: 'manual',
  );

  test('FR-TXN-08: xuất CSV chỉ gồm giao dịch chưa xoá mềm', () async {
    final first = unwrap(await repo.create(input(amount: 45000)));
    final second = unwrap(await repo.create(input(amount: 25000)));
    unwrap(await repo.softDelete(second.id));

    final csv = unwrap(await repo.exportCsv());
    expect(csv.split('\n').first, transactionCsvHeader);
    expect(csv, contains(first.id));
    expect(csv, isNot(contains(second.id)));
  });

  test('FR-TXN-08: nhập CSV tạo giao dịch với source csv_import, amount int', () async {
    final csv =
        '$transactionCsvHeader\n'
        'old-id,2026-12-11T03:04:00.000Z,expense,125000,w1,cat-food,,Pho 24,note';
    final report = unwrap(
      await repo.importCsv(csv, allowedWalletIds: const {'w1'}),
    );
    expect(report.imported, 1);
    expect(report.errors, isEmpty);

    final txns = unwrap(await repo.list());
    expect(txns, hasLength(1));
    expect(txns.single.source, 'csv_import');
    expect(txns.single.amount, 125000);
    expect(txns.single.merchant, 'Pho 24');
    // id cũ không được dùng lại — tránh va chạm UUID.
    expect(txns.single.id, isNot('old-id'));
  });

  test('FR-TXN-08: ví không tồn tại hoặc dòng lỗi thì bỏ qua, vẫn nhập dòng tốt', () async {
    final csv =
        '$transactionCsvHeader\n'
        'a,2026-12-11T03:04:00.000Z,expense,10000,unknown,,,, \n'
        'b,2026-12-11T03:04:00.000Z,expense,10.5,w1,,,, \n'
        'c,2026-12-11T03:04:00.000Z,expense,20000,w1,,,"Cà phê, sữa",';
    final report = unwrap(
      await repo.importCsv(csv, allowedWalletIds: const {'w1'}),
    );
    expect(report.imported, 1);
    expect(report.errors, hasLength(2));
    final txns = unwrap(await repo.list());
    expect(txns, hasLength(1));
    expect(txns.single.amount, 20000);
  });

  test('FR-TXN-08: CSV rỗng/sai header không ghi gì', () async {
    unwrap(await repo.importCsv('a,b,c', allowedWalletIds: const {'w1'}));
    expect(unwrap(await repo.list()), isEmpty);
  });
}
