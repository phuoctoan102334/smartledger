/// Mức cảnh báo ngân sách (FR-BUD-02). Số tiền luôn là `int` đồng (BR-02).
enum BudgetAlertLevel { none, warning, exceeded }

/// Kết quả tính mức sử dụng ngân sách: `percent` là phần trăm nguyên,
/// `remaining` không âm, `spent` đã chuẩn hoá (âm → 0).
class BudgetAlert {
  const BudgetAlert({
    required this.level,
    required this.percent,
    required this.remaining,
    required this.spent,
  });

  final BudgetAlertLevel level;
  final int percent;
  final int remaining;
  final int spent;

  factory BudgetAlert.forSpent({required int spent, required int limit}) {
    if (limit <= 0) {
      throw ArgumentError.value(limit, 'limit', 'Ngân sách phải lớn hơn 0.');
    }
    final safeSpent = spent < 0 ? 0 : spent;
    final percent = (safeSpent * 100) ~/ limit;
    final level = switch (percent) {
      >= 100 => BudgetAlertLevel.exceeded,
      >= 80 => BudgetAlertLevel.warning,
      _ => BudgetAlertLevel.none,
    };
    final remaining = safeSpent >= limit ? 0 : limit - safeSpent;
    return BudgetAlert(
      level: level,
      percent: percent,
      remaining: remaining,
      spent: safeSpent,
    );
  }
}
