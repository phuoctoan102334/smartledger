/// Kết quả thao tác ở ranh giới repository (§6.4 luật 2): data layer không
/// ném exception ra ngoài — mọi lỗi trả về [Failure] kèm [FailureCode].
sealed class Result<T> {
  const Result();
}

/// Thao tác thành công, kèm giá trị trả về.
final class Success<T> extends Result<T> {
  const Success(this.value);

  final T value;
}

/// Thao tác thất bại. [code] là chuỗi ổn định để UI/log phân nhánh;
/// [message] mô tả cho người đọc log; [cause] giữ nguyên lỗi gốc khi có.
final class Failure<T> extends Result<T> {
  const Failure(this.code, [this.message, this.cause]);

  final String code;
  final String? message;
  final Object? cause;
}

/// Mã lỗi dùng chung — thêm mã mới khi cần, không đổi ý nghĩa mã cũ.
abstract final class FailureCode {
  /// Dữ liệu đầu vào không hợp lệ (validate của domain từ chối).
  static const validation = 'validation';

  /// Không tìm thấy bản ghi (hoặc đã bị xoá mềm).
  static const notFound = 'notFound';

  /// Lỗi CSDL / hạ tầng — đã được bắt và gói lại, không rò rỉ ra ngoài.
  static const db = 'db';

  /// Không kết nối được tới dịch vụ AI (hoặc lỗi mạng nói chung).
  static const network = 'network';

  /// Hết thời gian chờ khi gọi dịch vụ AI (connect 2s, send/receive 9s).
  static const timeout = 'timeout';

  /// Dịch vụ AI không có model/OCR sẵn (503 `model_unavailable`, ...).
  static const aiUnavailable = 'aiUnavailable';

  /// Response AI không parse được theo hợp đồng v1.
  static const aiInvalidResponse = 'aiInvalidResponse';

  /// 401 — token sai/thiếu khi dịch vụ yêu cầu xác thực.
  static const unauthorized = 'unauthorized';

  /// 413 — ảnh vượt giới hạn dịch vụ.
  static const payloadTooLarge = 'payloadTooLarge';

  /// 415 — định dạng ảnh không được hỗ trợ.
  static const unsupportedMedia = 'unsupportedMedia';

  /// 422 — ảnh đọc được nhưng không trích xuất được nội dung hóa đơn.
  static const imageUnreadable = 'imageUnreadable';
}
