import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/confirm_draft.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';

/// Tổng kết một lô lưu bản nháp: [saved] giao dịch được ghi, [skipped] bản nháp
/// không đủ điều kiện, [failed] bản nháp gặp lỗi khi đọc hoặc khi lưu.
class BulkResult {
  const BulkResult(this.saved, this.skipped, this.failed);

  final int saved;
  final int skipped;
  final int failed;
}

/// FR-DRF-03/UC-04: duyệt hàng loạt các bản nháp đã chọn.
///
/// BR-01: đường ghi `transactions` duy nhất vẫn là [ConfirmDraft]. Use case này
/// chỉ đọc repository để lấy bản nháp rồi gọi ConfirmDraft **tuần tự** — không
/// song song, không tự động chạy khi mở hộp thư.
/// Lỗi của một bản nháp (đã xoá, DB lỗi,...) chỉ tính vào [BulkResult.failed],
/// không làm gián đoạn các bản nháp còn lại trong lô.
class BulkConfirm {
  const BulkConfirm(this._repository, this._confirmDraft);

  final DraftRepository _repository;
  final ConfirmDraft _confirmDraft;

  Future<BulkResult> call(List<String> ids) async {
    var saved = 0;
    var skipped = 0;
    var failed = 0;

    for (final id in ids) {
      final found = await _repository.byId(id);
      if (found case Failure<DraftView>()) {
        failed++;
        continue;
      }
      final draft = (found as Success<DraftView>).value;
      if (!draft.canConfirm) {
        skipped++;
        continue;
      }
      final result = await _confirmDraft.call(draft);
      if (result is Success) {
        saved++;
      } else {
        failed++;
      }
    }

    return BulkResult(saved, skipped, failed);
  }
}
