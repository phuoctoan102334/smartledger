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
  });

  final String id;
  final String rawText;
  final DraftStatus status;
  final List<DraftItem> items;
  final String? pipelineVersion;
  final String? errorCode;
  final Set<String> flags;

  /// BR-01: chỉ bản nháp hợp lệ mới được phép xác nhận; và chỉ xác nhận
  /// do người dùng gọi mới được ghi vào `transactions`.
  bool get canConfirm =>
      status == DraftStatus.ready || status == DraftStatus.created;
}
