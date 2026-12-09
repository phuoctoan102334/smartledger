// BR-13: ảnh nguồn là dữ liệu tạm — mặc định xoá sau confirm/discard.
// Dọn file là best-effort: lỗi không được làm fail giao dịch đã xác nhận.

import 'package:smartledger/core/attachments/attachment_repository.dart';

class AttachmentCleaner {
  const AttachmentCleaner(this._repository);

  final AttachmentRepository _repository;

  Future<void> clean(String? attachmentId) async {
    if (attachmentId == null || attachmentId.isEmpty) return;
    await _repository.delete(attachmentId);
  }
}
