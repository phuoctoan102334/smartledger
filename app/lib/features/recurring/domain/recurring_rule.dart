import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Tần suất lặp cho giao dịch định kỳ (FR-TXN-06).
enum RecurringFrequency {
  daily,
  weekly,
  monthly;

  String get dbValue => name;

  static RecurringFrequency fromDb(String value) =>
      RecurringFrequency.values.firstWhere(
        (f) => f.name == value,
        orElse: () => throw FormatException('Tần suất không hợp lệ: $value'),
      );
}

/// Quy tắc giao dịch định kỳ (FR-TXN-06) — entity bất biến, thuần Dart.
class RecurringRule {
  const RecurringRule({
    required this.id,
    required this.walletId,
    required this.type,
    required this.amount,
    required this.frequency,
    required this.nextRunAt,
    this.categoryId,
    this.transferWalletId,
    this.merchant,
    this.note,
    this.lastRunAt,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String walletId;
  final String? categoryId;
  final TxnType type;
  final int amount;
  final String? transferWalletId;
  final String? merchant;
  final String? note;
  final RecurringFrequency frequency;
  final DateTime nextRunAt;
  final DateTime? lastRunAt;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
}

class RecurringRuleInput {
  const RecurringRuleInput({
    required this.walletId,
    required this.type,
    required this.amount,
    required this.frequency,
    required this.nextRunAt,
    this.categoryId,
    this.transferWalletId,
    this.merchant,
    this.note,
    this.isActive = true,
  });

  final String walletId;
  final String? categoryId;
  final TxnType type;
  final int amount;
  final String? transferWalletId;
  final String? merchant;
  final String? note;
  final RecurringFrequency frequency;
  final DateTime nextRunAt;
  final bool isActive;

  String? validate() {
    if (amount <= 0) return 'Số tiền phải lớn hơn 0.';
    if (type == TxnType.transfer) {
      if (transferWalletId == null || transferWalletId!.isEmpty) {
        return 'Cần chọn ví đích cho chuyển khoản.';
      }
      if (transferWalletId == walletId) {
        return 'Ví đích phải khác ví nguồn.';
      }
    }
    return null;
  }
}

/// Tính lịch chạy cho giao dịch định kỳ (FR-TXN-06). Thuần Dart, UTC-safe.
class RecurringSchedule {
  const RecurringSchedule._();

  static DateTime nextRun({
    required DateTime from,
    required RecurringFrequency frequency,
  }) {
    final base = from.toUtc();
    switch (frequency) {
      case RecurringFrequency.daily:
        return base.add(const Duration(days: 1));
      case RecurringFrequency.weekly:
        return base.add(const Duration(days: 7));
      case RecurringFrequency.monthly:
        final year = base.month == 12 ? base.year + 1 : base.year;
        final month = base.month == 12 ? 1 : base.month + 1;
        final lastDay = DateTime.utc(year, month + 1, 0).day;
        final day = base.day <= lastDay ? base.day : lastDay;
        return DateTime.utc(
          year,
          month,
          day,
          base.hour,
          base.minute,
          base.second,
          base.millisecond,
          base.microsecond,
        );
    }
  }

  /// Các mốc đến hạn (bao gồm [nextRunAt]) từ [nextRunAt] đến [now].
  static List<DateTime> dueOccurrences({
    required DateTime nextRunAt,
    required DateTime now,
    required RecurringFrequency frequency,
  }) {
    final limit = now.toUtc();
    var cursor = nextRunAt.toUtc();
    final out = <DateTime>[];
    // Giới hạn an toàn để tránh vòng lặp vô hạn khi dữ liệu lỗi.
    for (var i = 0; i < 500 && !cursor.isAfter(limit); i++) {
      out.add(cursor);
      cursor = nextRun(from: cursor, frequency: frequency);
    }
    return out;
  }
}
