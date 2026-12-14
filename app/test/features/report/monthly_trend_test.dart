import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/report/domain/monthly_trend.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

Transaction _tx({
  required String id,
  required TxnType type,
  required int amount,
  required DateTime at,
  DateTime? deletedAt,
}) {
  return Transaction(
    id: id,
    walletId: 'w1',
    type: type,
    amount: amount,
    occurredAt: at,
    createdAt: at,
    updatedAt: at,
    deletedAt: deletedAt,
  );
}

void main() {
  const trend = MonthlyTrend(toLocal: _identity);
  test('groups last N months oldest->newest, skips transfer/deleted', () {
    final points = trend.lastMonths(
      year: 2026,
      month: 3,
      months: 3,
      transactions: [
        _tx(id: '1', type: TxnType.expense, amount: 100, at: DateTime.utc(2026, 1, 5)),
        _tx(id: '2', type: TxnType.income, amount: 500, at: DateTime.utc(2026, 1, 6)),
        _tx(id: '3', type: TxnType.expense, amount: 200, at: DateTime.utc(2026, 3, 1)),
        _tx(id: '4', type: TxnType.transfer, amount: 999, at: DateTime.utc(2026, 3, 2)),
        _tx(id: '5', type: TxnType.expense, amount: 50, at: DateTime.utc(2026, 2, 1), deletedAt: DateTime.utc(2026, 2, 2)),
      ],
    );
    expect(points.map((p) => p.label).toList(), ['01/2026', '02/2026', '03/2026']);
    expect(points[0].expense, 100);
    expect(points[0].income, 500);
    expect(points[1].expense, 0);
    expect(points[2].expense, 200);
    expect(points[2].income, 0);
  });
}

DateTime _identity(DateTime utc) => utc;
