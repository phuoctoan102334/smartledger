import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';

abstract interface class DraftRepository {
  /// Lưu kết quả trích xuất dưới dạng bản nháp. Khi [items] rỗng (pipeline
  /// trả rác / lỗi / timeout) bản nháp được đánh dấu `failed` — BR-01:
  /// không có giao dịch nào được tạo.
  Future<Result<DraftView>> createFromCapture(
    List<DraftItem> items,
    String rawText,
    String pipelineVersion, {
    String? errorCode,
    DraftInputType inputType = DraftInputType.text,
    String? attachmentId,
    DateTime? expiresAt,
  });

  Future<Result<List<DraftView>>> list();

  Future<Result<DraftView>> byId(String id);

  /// FR-DRF-04: bỏ các bản nháp `created|ready` đã hết hạn (`expiresAt` đã
  /// qua, hoặc không có `expiresAt` nhưng cũ hơn [maxAge]) và ghi
  /// `ai_event` `discarded`. Trả số bản nháp đã bỏ.
  Future<Result<int>> purgeExpired({
    Duration maxAge = const Duration(days: 30),
  });

  Future<Result<void>> discard(String id);

  Future<Result<void>> markConfirmed(String id, String transactionId);

  /// BR-13: xoá ảnh nguồn và bỏ liên kết khỏi bản nháp (best-effort).
  Future<Result<void>> clearAttachment(String id);

  /// Ghi lại việc người dùng sửa một trường để phục vụ thống kê chất lượng.
  Future<Result<void>> recordEdit(
    String draftId,
    String field,
    String? before,
    String? after,
  );
}
