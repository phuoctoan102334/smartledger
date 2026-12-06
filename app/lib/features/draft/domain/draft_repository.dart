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
  });

  Future<Result<List<DraftView>>> list();

  Future<Result<DraftView>> byId(String id);

  Future<Result<void>> discard(String id);

  Future<Result<void>> markConfirmed(String id, String transactionId);

  /// Ghi lại việc người dùng sửa một trường để phục vụ thống kê chất lượng.
  Future<Result<void>> recordEdit(
    String draftId,
    String field,
    String? before,
    String? after,
  );
}
