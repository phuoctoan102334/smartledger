import 'package:smartledger/core/result.dart';

import 'transaction.dart';
import 'transaction_csv.dart';

/// Đầu vào tạo/sửa giao dịch (FR-TXN-01, FR-TXN-03) — validate tập trung ở
/// [validate] để mọi đường vào (form, CSV, xác nhận bản nháp) tuân một luật.
class TransactionInput {
  const TransactionInput({
    required this.walletId,
    required this.type,
    required this.amount,
    required this.occurredAt,
    this.categoryId,
    this.transferWalletId,
    this.merchant,
    this.note,
    this.source = 'manual',
    this.draftId,
    this.aiConfidence,
    this.editedAfterAi = false,
    this.attachmentId,
  });

  final String walletId;
  final String? categoryId;
  final TxnType type;
  final String? transferWalletId;

  /// Số nguyên đồng, luôn dương (BR-02).
  final int amount;

  /// Thời gian giao dịch — nơi gọi quy về UTC (BR-03).
  final DateTime occurredAt;
  final String? merchant;
  final String? note;
  final String source;
  final String? draftId;
  final double? aiConfidence;
  final bool editedAfterAi;

  /// FR-TXN-07: ảnh đính kèm (id trong bảng attachments).
  final String? attachmentId;

  /// Trả về thông báo lỗi đầu tiên, hoặc null nếu hợp lệ.
  String? validate() {
    if (amount <= 0) {
      return 'Số tiền phải lớn hơn 0 (số nguyên đồng, BR-02).';
    }
    if (type == TxnType.transfer) {
      if (transferWalletId == null || transferWalletId!.isEmpty) {
        return 'Chuyển tiền cần ví đích (FR-TXN-05).';
      }
      if (transferWalletId == walletId) {
        return 'Ví đích phải khác ví nguồn.';
      }
    } else if (transferWalletId != null) {
      return 'Chỉ giao dịch chuyển tiền mới có ví đích.';
    }
    return null;
  }
}

/// Bộ lọc tìm kiếm/khai báo (FR-TXN-04) — mọi tham số tuỳ chọn, kết hợp AND.
class TransactionQuery {
  const TransactionQuery({
    this.type,
    this.categoryId,
    this.walletId,
    this.from,
    this.to,
    this.search,
    this.limit,
    this.offset,
  });

  final TxnType? type;
  final String? categoryId;

  /// Khớp cả giao dịch chuyển tiền mà [walletId] là ví nguồn hoặc ví đích.
  final String? walletId;

  /// Biên ngày giờ — inclusive, UTC.
  final DateTime? from;
  final DateTime? to;

  /// Từ khoá FTS trên `merchant`/`note`, hoặc số tiền nếu là chuỗi thuần số
  /// ("45.000", "45k").
  final String? search;
  final int? limit;
  final int? offset;
}

/// Kho dữ liệu giao dịch — data layer hiện thực, trả `Result` (§6.4 luật 2).
abstract interface class TransactionRepository {
  /// Tạo giao dịch thủ công, sinh UUID v7 (FR-TXN-01).
  Future<Result<Transaction>> create(TransactionInput input);

  /// Sửa toàn bộ trường nhập liệu của giao dịch (FR-TXN-03).
  Future<Result<Transaction>> update(String id, TransactionInput input);

  /// FR-CAT-05: gán lại danh mục cho nhiều giao dịch trong MỘT lần ghi.
  /// Chỉ đổi `category_id` + `updated_at`; trả số dòng thực sự cập nhật
  /// (bỏ qua id không tồn tại hoặc đã xoá mềm). Truyền `null` để bỏ danh mục.
  Future<Result<int>> updateCategory(List<String> ids, String? categoryId);

  /// Xoá mềm: đặt `deleted_at`, dòng vẫn còn để đồng bộ (BR-06).
  Future<Result<void>> softDelete(String id);

  /// BR-06: dọn cứng các giao dịch đã xoá mềm quá [olderThan] (mặc định 90 ngày).
  /// Chỉ xoá dòng có `deleted_at` != null và quá hạn; trả về số dòng đã dọn.
  Future<Result<int>> purgeSoftDeleted({
    Duration olderThan = const Duration(days: 90),
  });

  /// Hoàn tác xoá mềm trong 5 giây (FR-TXN-03): bỏ `deleted_at`, đánh dấu
  /// chờ đồng bộ lại (BR-11).
  Future<Result<void>> restore(String id);

  /// Tra theo id — `Success(null)` khi không có hoặc đã xoá mềm.
  Future<Result<Transaction?>> byId(String id);

  /// Danh sách không xoá mềm, sắp xếp `occurred_at` giảm dần (FR-TXN-04).
  Future<Result<List<Transaction>>> list([
    TransactionQuery query = const TransactionQuery(),
  ]);

  /// FR-TXN-08: xuất giao dịch chưa xoá mềm ra CSV (tiền là số nguyên đồng).
  Future<Result<String>> exportCsv();

  /// FR-TXN-08: nhập CSV do người dùng chủ động cung cấp. Mỗi dòng hợp lệ
  /// được tạo như một giao dịch `csv_import` (BR-01: không phải AI); dòng lỗi
  /// hoặc ví không tồn tại bị bỏ qua kèm lý do; các dòng tốt vẫn được ghi.
  Future<Result<CsvImportReport>> importCsv(
    String csv, {
    required Set<String> allowedWalletIds,
  });
}
