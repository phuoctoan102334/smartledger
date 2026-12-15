import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Chọn danh mục theo BR-08 (FR-CAT-02) — interface thuần Dart (§6.4 luật 1).
///
/// Thứ tự ưu tiên: quy tắc người dùng → lịch sử cùng cửa hàng → mô hình (M4)
/// → dịch vụ AI mode B (chỉ khi vẫn null, FR-CAT-04) → để trống cho UI hỏi.
/// Hiện thực Drift nằm ở data layer và trả [Result].
abstract interface class CategoryResolver {
  /// Trả `id` danh mục, hoặc `null` nếu không đoán được (FR-CAT-02/BR-08).
  ///
  /// [merchant]/[note] là văn bản đã trích xuất; [walletId] dùng để lọc rule
  /// gắn với một ví cụ thể. [amount] (đồng, BR-02) và [type] chỉ dùng để
  /// xây lời gọi `/v1/classify` ở chế độ B — thiếu vẫn chạy được, `transfer`
  /// thì không phân loại. Không bao giờ ném exception qua ranh giới.
  Future<Result<String?>> resolve({
    required String merchant,
    required String note,
    String? walletId,
    int? amount,
    TxnType? type,
  });
}
