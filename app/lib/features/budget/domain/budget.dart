/// Ngân sách (bảng `budgets`) — entity bất biến, thuần Dart (§6.4 luật 1).
///
/// `categoryId == null` là ngân sách tổng; `month` dạng YYYY-MM (§8.3).
/// `limitAmount` luôn là số nguyên đồng > 0 (BR-02) — không dùng `double`.
class BudgetView {
  const BudgetView({
    required this.id,
    required this.month,
    required this.limitAmount,
    required this.createdAt,
    required this.updatedAt,
    this.categoryId,
    this.alertThresholds,
    this.deletedAt,
  });

  /// UUID v7 (§8.1).
  final String id;

  /// Tháng áp dụng, định dạng YYYY-MM.
  final String month;

  /// Hạn mức — số nguyên đồng, luôn dương (BR-02).
  final int limitAmount;

  /// null = ngân sách tổng, ngược lại là ngân sách của danh mục này.
  final String? categoryId;

  /// Mảng JSON các ngưỡng cảnh báo (FR-BUD-02).
  final String? alertThresholds;

  final DateTime createdAt;
  final DateTime updatedAt;

  /// Xoá mềm theo BR-06.
  final DateTime? deletedAt;
}

/// Đầu vào tạo/sửa ngân sách (FR-BUD-01) — validate tập trung ở [validate]
/// để mọi đường vào tuân cùng một luật.
class BudgetInput {
  const BudgetInput({
    required this.month,
    required this.limitAmount,
    this.categoryId,
    this.alertThresholds,
  });

  /// Tháng dạng YYYY-MM.
  final String month;

  /// Số nguyên đồng, luôn dương (BR-02).
  final int limitAmount;

  /// null = ngân sách tổng.
  final String? categoryId;
  final String? alertThresholds;

  static final RegExp _monthPattern = RegExp(r'^\d{4}-(0[1-9]|1[0-2])$');

  /// Trả về thông báo lỗi đầu tiên, hoặc null nếu hợp lệ.
  String? validate() {
    if (!_monthPattern.hasMatch(month)) {
      return 'Tháng phải có dạng YYYY-MM (FR-BUD-01).';
    }
    if (limitAmount <= 0) {
      return 'Hạn mức phải lớn hơn 0 (số nguyên đồng, BR-02).';
    }
    return null;
  }
}
