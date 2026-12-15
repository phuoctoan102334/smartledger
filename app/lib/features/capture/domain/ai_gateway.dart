import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';

/// Ranh giới gọi dịch vụ AI (chế độ B) — Dart thuần, không dio/Flutter.
///
/// Mọi lỗi/trạng thái đều trả về [Result]; lớp gọi (application) quyết định
/// rơi về chế độ A mà không cần biết chi tiết vận chuyển.
abstract interface class AiGateway {
  const AiGateway();

  Future<Result<AiHealth>> health();

  Future<Result<AiExtraction>> extractText(AiTextRequest request);

  Future<Result<AiExtraction>> extractImage(AiImageRequest request);
}

/// Gợi ý danh mục từ `/v1/classify` (FR-CAT-04, chế độ B).
///
/// Tách khỏi [AiGateway] để `CategoryResolver` chỉ phụ thuộc đúng một phương
/// thức — fake trong test chỉ cần viết một hàm, và mode A không có instance.
abstract interface class AiClassifyGateway {
  Future<Result<AiClassifyResult>> classify(AiClassifyRequest request);
}
