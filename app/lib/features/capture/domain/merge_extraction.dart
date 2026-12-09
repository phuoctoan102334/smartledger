// Hợp nhất đề xuất AI vào kết quả parser/CRUD local (§5 docs/api/ai-service.md).
// Dart thuần: không import Flutter/Drift/dio; tiền luôn `int` đồng (BR-02),
// `double` chỉ dùng cho độ tin cậy. Mọi kết quả là bản nháp (BR-01).

import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/amount_parser.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Một khoản trước khi lưu draft — `amount == null` nghĩa là chưa có số.
///
/// Kiểu trung lập để hàm hợp nhất không phụ thuộc vào `DraftItem` hay DTO AI;
/// [AiCapture] chuyển qua lại ở ranh giới application.
class ExtractionCandidate {
  const ExtractionCandidate({
    required this.type,
    this.amount,
    required this.occurredAt,
    this.walletId,
    this.categoryId,
    this.merchant,
    this.note,
    this.confidence = const <String, double>{},
    this.flags = const <String>{},
  });

  final TxnType type;

  /// Số nguyên đồng, `null` khi parser local không tìm thấy số.
  final int? amount;
  final DateTime occurredAt;
  final String? walletId;
  final String? categoryId;
  final String? merchant;
  final String? note;
  final Map<String, double> confidence;
  final Set<String> flags;
}

class MergedExtraction {
  const MergedExtraction({required this.items, this.flags = const <String>{}});

  final List<ExtractionCandidate> items;

  /// Hợp của cờ từng khoản — để application ghi vào `flags` của draft.
  final Set<String> flags;
}

/// Đề xuất AI → ứng viên hợp nhất ([nowUtc] dùng khi AI không trả ngày).
ExtractionCandidate candidateFromAi(
  AiItem item, {
  required DateTime nowUtc,
}) => ExtractionCandidate(
  type: item.type == 'income' ? TxnType.income : TxnType.expense,
  amount: item.amount,
  occurredAt: item.occurredAt ?? nowUtc,
  categoryId: item.categoryId,
  merchant: item.merchant,
  note: item.note,
  confidence: item.confidence,
  flags: item.flags.toSet(),
);

/// Ứng viên → `DraftItem` (mọi kết quả AI vẫn là bản nháp, BR-01/BR-02).
DraftItem draftItemFromCandidate(ExtractionCandidate item) {
  final flags = <String>{...item.flags};
  if (item.amount == null) flags.add('no_amount');
  return DraftItem(
    type: item.type,
    amount: item.amount ?? 0,
    occurredAt: item.occurredAt.toUtc(),
    walletId: item.walletId,
    categoryId: item.categoryId,
    merchant: item.merchant,
    note: item.note,
    confidence: item.confidence,
    flags: flags,
  );
}

String _normalizeEvidence(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'[\s.,]'), '');

/// Bằng chứng phải xuất hiện trong câu gốc (chuẩn hoá dấu chấm nhóm nghìn).
bool _hasEvidence(String rawText, String evidence) {
  final needle = evidence.trim();
  if (needle.isEmpty) return false;
  return rawText.contains(needle) ||
      _normalizeEvidence(rawText).contains(_normalizeEvidence(needle));
}

/// Chống lệch đơn vị: số AI phải khớp số suy ra từ chính `amount_text`.
bool _evidenceAgrees(String evidence, int amount) => const AmountParser()
    .parse(evidence)
    .matches
    .any((match) => match.amount == amount);

/// [local] là nguồn sự thật: parser quyết tiền/ngày, rule+lịch sử quyết danh
/// mục. AI chỉ lấp chỗ trống có bằng chứng và phải đi kèm cờ kiểm duyệt.
MergedExtraction mergeExtraction(
  List<ExtractionCandidate> local,
  AiExtraction ai, {
  String rawText = '',
  Set<String>? allowedCategoryIds,
}) {
  // Không ghép cấu trúc khác số khoản — một bản nháp không bị "tự sinh" khoản.
  if (ai.items.isEmpty || ai.items.length != local.length) {
    final flags = <String>{
      for (final item in local) ...item.flags,
      if (ai.items.isNotEmpty) 'ai_structure_mismatch',
    };
    return MergedExtraction(
      items: [
        for (final item in local)
          ExtractionCandidate(
            type: item.type,
            amount: item.amount,
            occurredAt: item.occurredAt,
            walletId: item.walletId,
            categoryId: item.categoryId,
            merchant: item.merchant,
            note: item.note,
            confidence: item.confidence,
            flags: {...item.flags, ...flags},
          ),
      ],
      flags: flags,
    );
  }

  final items = <ExtractionCandidate>[];
  for (var i = 0; i < local.length; i++) {
    final l = local[i];
    final a = ai.items[i];
    final flags = <String>{...l.flags, ...a.flags};
    // Local quyết tiền/ngày/danh mục thì confidence của local cũng thắng —
    // không để confidence AI "đội lốt" cho giá trị local (BR-02/BR-08).
    final confidence = <String, double>{...a.confidence};
    if (l.amount != null) confidence.remove('amount');
    if (l.categoryId != null) confidence.remove('category');
    confidence
      ..remove('date')
      ..addAll(l.confidence);

    // BR-02: local có số thì số đó thắng, kể cả AI tự tin hơn hay có bằng chứng.
    var amount = l.amount;
    if (amount == null) {
      final evidence = a.evidence.amountText;
      if (evidence != null && _hasEvidence(rawText, evidence)) {
        if (_evidenceAgrees(evidence, a.amount)) {
          amount = a.amount;
          confidence['amount'] = 0.6;
          flags.add('needs_review');
        } else {
          flags
            ..add('ai_amount_conflict')
            ..add('needs_review');
        }
      } else {
        flags.add('needs_review');
      }
    } else if (a.amount != amount) {
      flags.add('ai_amount_conflict');
    }

    // DateParser local thắng; bỏ hoàn toàn ngày AI.
    final occurredAt = l.occurredAt.toUtc();

    // BR-08: rule/history/local trước; AI chỉ nhập khi vẫn null, đủ tin cậy
    // và id nằm trong context đã gửi cho service.
    var categoryId = l.categoryId;
    if (categoryId == null &&
        a.categoryId != null &&
        a.categoryId!.isNotEmpty) {
      final categoryConfidence = a.confidence['category'] ?? 0.0;
      final inContext =
          allowedCategoryIds == null ||
          allowedCategoryIds.contains(a.categoryId);
      if (categoryConfidence >= 0.8 && inContext) {
        categoryId = a.categoryId;
        confidence['category'] = categoryConfidence;
      }
    }

    final merchant = a.merchant != null && a.merchant!.trim().isNotEmpty
        ? a.merchant
        : l.merchant;
    final note = a.note != null && a.note!.trim().isNotEmpty ? a.note : l.note;

    items.add(
      ExtractionCandidate(
        type: l.type,
        amount: amount,
        occurredAt: occurredAt,
        walletId: l.walletId,
        categoryId: categoryId,
        merchant: merchant,
        note: note,
        confidence: confidence,
        flags: flags,
      ),
    );
  }

  return MergedExtraction(
    items: items,
    flags: <String>{for (final item in items) ...item.flags},
  );
}
