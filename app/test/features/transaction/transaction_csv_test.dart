import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_csv.dart';

/// FR-TXN-08: CSV dùng số nguyên đồng (BR-02), không có số thực trên đường tiền.
void main() {
  Transaction tx({
    String id = 'tx-1',
    int amount = 45000,
    String type = 'expense',
    String? merchant = 'Pho 24',
    String? note,
  }) => Transaction(
    id: id,
    walletId: 'w1',
    type: type == 'expense' ? TxnType.expense : TxnType.income,
    amount: amount,
    occurredAt: DateTime.utc(2026, 12, 12, 3, 4),
    createdAt: DateTime.utc(2026, 12, 12, 3, 5),
    updatedAt: DateTime.utc(2026, 12, 12, 3, 5),
    categoryId: 'cat-food',
    merchant: merchant,
    note: note,
    source: 'manual',
  );

  test('FR-TXN-08: xuất CSV có header, amount là chuỗi số nguyên đồng', () {
    final csv = exportTransactionsCsv([tx()]);
    final lines = csv.split('\n');
    expect(lines.first, transactionCsvHeader);
    expect(
      lines[1],
      'tx-1,2026-12-12T03:04:00.000Z,expense,45000,w1,cat-food,,Pho 24,',
    );
    expect(csv, contains('45000'));
    expect(csv, isNot(contains('45000.0')));
  });

  test('FR-TXN-08: escape dấu phẩy, nháy kép và xuống dòng', () {
    final csv = exportTransactionsCsv([
      tx(merchant: 'Quán "A", B', note: 'hai\ndòng'),
    ]);
    expect(csv, contains('"Quán ""A"", B"'));
    expect(csv, contains('"hai\ndòng"'));
    final parsed = parseTransactionsCsv(csv);
    expect(parsed.errors, isEmpty);
    expect(parsed.rows.single.merchant, 'Quán "A", B');
    expect(parsed.rows.single.note, 'hai\ndòng');
  });

  test('FR-TXN-08: xuất rồi nhập lại giữ nguyên các trường', () {
    final original = tx(amount: 125000, note: 'coffee');
    final parsed = parseTransactionsCsv(exportTransactionsCsv([original]));
    expect(parsed.errors, isEmpty);
    final row = parsed.rows.single;
    expect(row.walletId, original.walletId);
    expect(row.categoryId, original.categoryId);
    expect(row.type, TxnType.expense);
    expect(row.amount, 125000);
    expect(row.occurredAt.toUtc(), original.occurredAt);
    expect(row.merchant, original.merchant);
    expect(row.note, original.note);
  });

  test('FR-TXN-08/BR-02: số tiền thập phân bị từ chối, không làm tròn', () {
    final csv = '$transactionCsvHeader\n'
        'tx-1,2026-12-12T03:04:00.000Z,expense,45000.5,w1,cat-food,,,';
    final parsed = parseTransactionsCsv(csv);
    expect(parsed.rows, isEmpty);
    expect(parsed.errors, hasLength(1));
    expect(parsed.errors.single, contains('45000.5'));
    expect(parsed.errors.single, contains('BR-02'));
  });

  test('FR-TXN-08: sai header hoặc thiếu cột thì báo lỗi, không nhập', () {
    expect(parseTransactionsCsv('a,b,c\n1,2,3').errors, isNotEmpty);
    final parsed = parseTransactionsCsv(
      '$transactionCsvHeader\ntx-1,2026-12-12T03:04:00.000Z,expense',
    );
    expect(parsed.rows, isEmpty);
    expect(parsed.errors, hasLength(1));
  });

  test('FR-TXN-08: loại/ngày không hợp lệ bị từ chối', () {
    final badType = parseTransactionsCsv(
      '$transactionCsvHeader\ntx-1,2026-12-12T03:04:00.000Z,gift,45000,w1,cat-food,,,',
    );
    expect(badType.rows, isEmpty);
    expect(badType.errors.single, contains('gift'));

    final badDate = parseTransactionsCsv(
      '$transactionCsvHeader\ntx-1,không-phải-ngày,expense,45000,w1,cat-food,,,',
    );
    expect(badDate.rows, isEmpty);
    expect(badDate.errors.single, contains('ngày'));
  });

  test('FR-TXN-08: hỗ trợ CRLF và bỏ qua dòng trống', () {
    final parsed = parseTransactionsCsv(
      '$transactionCsvHeader\r\n\r\n'
      'tx-1,2026-12-12T03:04:00.000Z,expense,45000,w1,cat-food,,Pho 24,\r\n',
    );
    expect(parsed.errors, isEmpty);
    expect(parsed.rows, hasLength(1));
    expect(parsed.rows.single.merchant, 'Pho 24');
  });
}
