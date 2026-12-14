import 'package:smartledger/features/transaction/domain/transaction.dart';

DateTime _defaultToLocal(DateTime utc) => utc.toLocal();

class MonthlyTrendPoint {
  const MonthlyTrendPoint({
    required this.year,
    required this.month,
    required this.expense,
    required this.income,
  });

  final int year;
  final int month;
  final int expense;
  final int income;

  String get label => '${month.toString().padLeft(2, '0')}/$year';
}

/// FR-RPT-03: xu hướng nhiều tháng (tổng chi/thu theo tháng).
class MonthlyTrend {
  const MonthlyTrend({this.toLocal = _defaultToLocal});

  final DateTime Function(DateTime utc) toLocal;

  /// Trả về [months] tháng liên tiếp kết thúc ở [year]/[month] (bao gồm tháng đó).
  List<MonthlyTrendPoint> lastMonths({
    required List<Transaction> transactions,
    required int year,
    required int month,
    int months = 6,
  }) {
    final buckets = <String, _Totals>{};
    final order = <String>[];
    var y = year;
    var m = month;
    // build list from oldest to newest
    final keys = <({int y, int m, String key})>[];
    for (var i = 0; i < months; i++) {
      keys.add((y: y, m: m, key: '$y-${m.toString().padLeft(2, '0')}'));
      m -= 1;
      if (m == 0) {
        m = 12;
        y -= 1;
      }
    }
    for (final k in keys.reversed) {
      buckets[k.key] = _Totals();
      order.add(k.key);
    }

    for (final txn in transactions) {
      if (txn.deletedAt != null) continue;
      if (txn.type == TxnType.transfer) continue;
      final local = toLocal(txn.occurredAt);
      final key = '${local.year}-${local.month.toString().padLeft(2, '0')}';
      final bucket = buckets[key];
      if (bucket == null) continue;
      if (txn.type == TxnType.expense) {
        bucket.expense += txn.amount;
      } else if (txn.type == TxnType.income) {
        bucket.income += txn.amount;
      }
    }

    return [
      for (final key in order)
        () {
          final parts = key.split('-');
          final b = buckets[key]!;
          return MonthlyTrendPoint(
            year: int.parse(parts[0]),
            month: int.parse(parts[1]),
            expense: b.expense,
            income: b.income,
          );
        }(),
    ];
  }
}

class _Totals {
  int expense = 0;
  int income = 0;
}
