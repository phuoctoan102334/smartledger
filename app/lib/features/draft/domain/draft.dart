import 'dart:convert';

import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Trạng thái bản nháp, khớp cột `status` của bảng `transaction_drafts`.
enum DraftStatus { created, extracting, ready, failed, confirmed, discarded }

extension DraftStatusDb on DraftStatus {
  String get dbValue => name;
}

DraftStatus draftStatusFromDb(String value) => DraftStatus.values.firstWhere(
  (s) => s.dbValue == value,
  orElse: () => DraftStatus.created,
);

/// Nguồn nhập của bản nháp — khớp cột `input_type` của `transaction_drafts`.
/// Quyết định `source` của giao dịch khi người dùng xác nhận (BR-13).
enum DraftInputType {
  text,
  voice,
  image;

  /// Giá trị lưu trong DB.
  String get dbValue => name;

  /// Đọc từ DB — giá trị lạ/hỏng rơi về [text] để inbox vẫn mở được.
  static DraftInputType fromDb(String? value) => DraftInputType.values
      .firstWhere((t) => t.dbValue == value, orElse: () => DraftInputType.text);

  /// Cột `transactions.source` tương ứng khi bản nháp được xác nhận.
  String get draftSource => switch (this) {
    DraftInputType.text => 'text_ai',
    DraftInputType.voice => 'voice_ai',
    DraftInputType.image => 'receipt_ocr',
  };
}

/// Một khoản trong bản nháp. Đây là kiểu trung lập ở `features/draft` để
/// `capture` không phải import ngược và `draft` không import `capture`.
class DraftItem {
  const DraftItem({
    required this.type,
    required this.amount,
    required this.occurredAt,
    this.walletId,
    this.categoryId,
    this.merchant,
    this.note,
    this.confidence = const <String, double>{},
    this.flags = const <String>{},
  });

  final TxnType type;
  final int amount;
  final DateTime occurredAt;
  final String? walletId;
  final String? categoryId;
  final String? merchant;
  final String? note;
  final Map<String, double> confidence;
  final Set<String> flags;

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'amount': amount,
    'occurredAt': occurredAt.toUtc().millisecondsSinceEpoch,
    'walletId': walletId,
    'categoryId': categoryId,
    'merchant': merchant,
    'note': note,
    'confidence': confidence,
    'flags': flags.toList()..sort(),
  };

  factory DraftItem.fromJson(Map<String, dynamic> json) {
    final confidence = <String, double>{};
    final rawConfidence = json['confidence'];
    if (rawConfidence is Map) {
      for (final entry in rawConfidence.entries) {
        confidence['${entry.key}'] = (entry.value as num).toDouble();
      }
    }
    final flags = <String>{};
    final rawFlags = json['flags'];
    if (rawFlags is List) {
      for (final flag in rawFlags) {
        flags.add('$flag');
      }
    }
    return DraftItem(
      type: TxnType.values.firstWhere(
        (t) => t.name == json['type'],
        orElse: () => TxnType.expense,
      ),
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      occurredAt: DateTime.fromMillisecondsSinceEpoch(
        (json['occurredAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      walletId: json['walletId'] as String?,
      categoryId: json['categoryId'] as String?,
      merchant: json['merchant'] as String?,
      note: json['note'] as String?,
      confidence: confidence,
      flags: flags,
    );
  }

  static List<DraftItem> decodeList(String? json) {
    if (json == null || json.isEmpty) return const <DraftItem>[];
    final decoded = jsonDecode(json);
    if (decoded is! List) return const <DraftItem>[];
    return [
      for (final item in decoded)
        if (item is Map<String, dynamic>) DraftItem.fromJson(item),
    ];
  }

  static String encodeList(List<DraftItem> items) =>
      jsonEncode(items.map((item) => item.toJson()).toList());
}

/// Bản nháp đã tải từ DB, sẵn sàng cho màn xác nhận sửa từng trường.
class DraftView {
  const DraftView({
    required this.id,
    required this.rawText,
    required this.status,
    required this.items,
    this.pipelineVersion,
    this.errorCode,
    this.flags = const <String>{},
    this.inputType = DraftInputType.text,
    this.attachmentId,
    this.expiresAt,
  });

  final String id;
  final String rawText;
  final DraftStatus status;
  final List<DraftItem> items;
  final String? pipelineVersion;
  final String? errorCode;
  final Set<String> flags;

  /// Nguồn nhập (text/voice/image) — mặc định `text` để không vỡ constructor
  /// cũ. Quyết định `source` của giao dịch khi xác nhận.
  final DraftInputType inputType;

  /// Ảnh nguồn (bảng `attachments`) — chỉ có với bản nháp từ ảnh.
  final String? attachmentId;

  /// Hạn dùng của bản nháp (UTC); hết hạn thì `purgeExpired` bỏ nó.
  final DateTime? expiresAt;

  /// BR-01: chỉ bản nháp hợp lệ mới được phép xác nhận; và chỉ xác nhận
  /// do người dùng gọi mới được ghi vào `transactions`.
  bool get canConfirm =>
      status == DraftStatus.ready || status == DraftStatus.created;
}
