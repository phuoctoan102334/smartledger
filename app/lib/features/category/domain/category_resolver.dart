import 'package:smartledger/core/result.dart';

/// Chọn danh mục theo BR-08 (FR-CAT-02) — interface thuần Dart (§6.4 luật 1).
///
/// Thứ tự ưu tiên: quy tắc người dùng → lịch sử cùng cửa hàng → mô hình (M4)
/// → để trống cho UI hỏi. Hiện thực Drift nằm ở data layer và trả [Result].
abstract interface class CategoryResolver {
  /// Trả `id` danh mục, hoặc `null` nếu không đoán được (FR-CAT-02/BR-08).
  ///
  /// [merchant]/[note] là văn bản đã trích xuất; [walletId] dùng để lọc rule
  /// gắn với một ví cụ thể. Không bao giờ ném exception qua ranh giới.
  Future<Result<String?>> resolve({
    required String merchant,
    required String note,
    String? walletId,
  });
}
