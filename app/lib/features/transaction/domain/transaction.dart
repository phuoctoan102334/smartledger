/// Loại giao dịch — đúng giá trị cột `type` (§8.3).
enum TxnType {
  expense,
  income,
  transfer;

  /// Giá trị lưu trong DB.
  String get dbValue => name;

  /// Đọc từ DB — sai lệch là dữ liệu hỏng, repository gói thành `Failure(db)`.
  static TxnType fromDb(String value) => TxnType.values.firstWhere(
    (t) => t.name == value,
    orElse: () => throw FormatException('Loại giao dịch không hợp lệ: $value'),
  );
}

/// Giao dịch (bảng `transactions`) — entity bất biến, thuần Dart (§6.4 luật 1).
///
/// [amount] luôn > 0 theo đơn vị đồng (BR-02); mọi thời gian là UTC
/// dưới dạng [DateTime] có cờ `isUtc` (BR-03).
class Transaction {
  const Transaction({
    required this.id,
    required this.walletId,
    required this.type,
    required this.amount,
    required this.occurredAt,
    required this.createdAt,
    required this.updatedAt,
    this.categoryId,
    this.transferWalletId,
    this.merchant,
    this.note,
    this.source = 'manual',
    this.draftId,
    this.aiConfidence,
    this.editedAfterAi = false,
    this.attachmentId,
    this.deletedAt,
    this.syncStatus = 0,
    this.deviceId,
  });

  /// UUID v7 (§8.1).
  final String id;
  final String walletId;
  final String? categoryId;

  /// expense | income | transfer.
  final TxnType type;

  /// Ví đích — chỉ có khi [type] là `transfer` (FR-TXN-05).
  final String? transferWalletId;

  /// Số nguyên đồng, luôn dương (BR-02).
  final int amount;

  /// Mili giây UTC.
  final DateTime occurredAt;
  final String? merchant;
  final String? note;

  /// manual | text_ai | voice_ai | receipt_ocr | bank_image | csv_import |
  /// chat_ai — mọi nguồn AI đều phải qua xác nhận (BR-01).
  final String source;
  final String? draftId;
  final double? aiConfidence;
  final bool editedAfterAi;
  final String? attachmentId;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Xoá mềm theo BR-06 — còn dữ liệu để đồng bộ, dọn sau 90 ngày.
  final DateTime? deletedAt;

  /// Trạng thái đồng bộ 0–4 (§9).
  final int syncStatus;
  final String? deviceId;
}
