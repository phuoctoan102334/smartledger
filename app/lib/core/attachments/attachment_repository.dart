import 'package:smartledger/core/attachments/attachment.dart';
import 'package:smartledger/core/result.dart';

abstract interface class AttachmentRepository {
  /// Ghi bytes vào `${documents}/captures/<uuid-v7>.jpg` và tạo bản ghi DB.
  Future<Result<Attachment>> save({
    required List<int> bytes,
    required String mime,
    String? filename,
    String? ocrText,
  });

  Future<Result<Attachment?>> byId(String id);

  /// Lưu văn bản OCR để review/đối chiếu bằng chứng.
  Future<Result<void>> updateOcrText(String id, String text);

  /// Xoá cả file lẫn bản ghi. Trả `Success(null)` nếu đã không còn.
  Future<Result<void>> delete(String id);

  /// Dọn ảnh mồ côi cũ hơn [maxAge] (không còn bản nháp/giao dịch nào tham chiếu).
  Future<Result<int>> cleanupOrphans({Duration maxAge = const Duration(days: 30)});
}
