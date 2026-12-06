import 'package:smartledger/core/clock.dart';
import 'package:smartledger/features/capture/domain/amount_parser.dart';
import 'package:smartledger/features/capture/domain/date_parser.dart';
import 'package:smartledger/features/capture/domain/text_normalizer.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Cờ hiển thị/kiểm duyệt (FR-CAP-09, BR-04/05, FR-CAP-10).
enum CaptureFlag {
  needsReview,
  ambiguousUnit,
  ambiguousTotal,
  largeAmount,
  noAmount,
  duplicateSuspect,
}

/// Một khoản trích được — bản nháp, chưa ghi `transactions` (BR-01).
class ParsedItem {
  const ParsedItem({
    required this.amount,
    required this.type,
    required this.merchant,
    required this.note,
    required this.date,
    required this.confidence,
    required this.flags,
  });

  /// Số nguyên đồng; `null` khi không tìm thấy số (FR-CAP-10 fallback).
  final int? amount;
  final TxnType type;
  final String? merchant;
  final String? note;
  final DateTime date;

  /// Độ tin cậy từng trường — metadata, không nằm trên đường tính tiền.
  final Map<String, double> confidence;
  final Set<CaptureFlag> flags;
}

class TextParseResult {
  const TextParseResult({required this.items, required this.rawText});

  final List<ParsedItem> items;

  /// Văn bản gốc, giữ lại để mở form thủ công khi thất bại (FR-CAP-10).
  final String rawText;
}

/// Parser văn bản tổng hợp (FR-CAP-01/04/09/10, BR-02/03/04).
///
/// Dart thuần: không import Flutter/Drift/dio; số tiền luôn [int] đồng,
/// [double] chỉ dùng cho độ tin cậy. Mọi thời gian lấy từ [Clock] tiêm vào.
class TextParser {
  const TextParser({required this.clock});

  final Clock clock;

  static const AmountParser _amountParser = AmountParser();
  static const DateParser _dateParser = DateParser();

  static final RegExp _incomePattern = RegExp(
    r'\b(luong|duoc cho|nhan|hoan tien|thuong|thu)\b',
  );
  static final RegExp _merchantPattern = RegExp(r'\b(cho|tai|o)\b');

  /// Dấu câu và liên từ tách khoản (FR-CAP-04); giữ dấu câu khi chuẩn hoá.
  static final RegExp _segmentPattern = RegExp(r'[,;]|\s+(?:va|and)\s+|\+');

  TextParseResult parse(String text) {
    final normalized = normalizeVietnamese(text);
    final now = clock.now();
    final items = <ParsedItem>[];

    for (final rawSegment in normalized.split(_segmentPattern)) {
      final segment = rawSegment.trim();
      if (segment.isEmpty) continue;
      items.add(_parseSegment(segment, now));
    }

    // Câu rỗng hoặc toàn dấu câu vẫn trả một bản nháp để mở form thủ công.
    if (items.isEmpty) {
      items.add(
        _buildItem(
          amount: null,
          type: TxnType.expense,
          merchant: null,
          note: null,
          date: now,
          amountFlags: const <AmountFlag>{},
          hasAmount: false,
        ),
      );
    }

    return TextParseResult(items: items, rawText: text);
  }

  ParsedItem _parseSegment(String segment, DateTime now) {
    final matches = _amountParser.parse(segment).matches;
    final isIncome = _incomePattern.hasMatch(segment);
    final type = isIncome ? TxnType.income : TxnType.expense;
    final date = _dateParser.parse(segment, now: now).date ?? now;

    if (matches.isEmpty) {
      final note = segment.isEmpty ? null : segment;
      return _buildItem(
        amount: null,
        type: type,
        merchant: null,
        note: note,
        date: date,
        amountFlags: const <AmountFlag>{},
        hasAmount: false,
      );
    }

    final match = matches.first;
    final remainder =
        '${segment.substring(0, match.start)} ${segment.substring(match.end)}'
            .trim();

    String? merchant;
    var noteText = remainder;
    final merchantMatch = _merchantPattern.firstMatch(remainder);
    if (merchantMatch != null) {
      noteText = remainder.substring(0, merchantMatch.start).trim();
      merchant = remainder.substring(merchantMatch.end).trim();
      if (merchant.isEmpty) merchant = null;
    }

    return _buildItem(
      amount: match.amount,
      type: type,
      merchant: merchant,
      note: noteText.isEmpty ? null : noteText,
      date: date,
      amountFlags: match.flags,
      hasAmount: true,
    );
  }

  ParsedItem _buildItem({
    required int? amount,
    required TxnType type,
    required String? merchant,
    required String? note,
    required DateTime date,
    required Set<AmountFlag> amountFlags,
    required bool hasAmount,
  }) {
    final flags = <CaptureFlag>{};
    var amountConfidence = 0.0;

    if (!hasAmount) {
      flags
        ..add(CaptureFlag.noAmount)
        ..add(CaptureFlag.needsReview);
    } else {
      amountConfidence = 0.98;
      for (final flag in amountFlags) {
        switch (flag) {
          case AmountFlag.ambiguousUnit:
            flags.add(CaptureFlag.ambiguousUnit);
            amountConfidence = 0.6;
          case AmountFlag.ambiguousTotal:
            flags.add(CaptureFlag.ambiguousTotal);
            amountConfidence = 0.7;
          case AmountFlag.largeAmount:
            flags.add(CaptureFlag.largeAmount);
            amountConfidence = 0.75;
          case AmountFlag.noAmount:
            flags.add(CaptureFlag.noAmount);
            amountConfidence = 0.0;
        }
      }
      if (flags.isNotEmpty) flags.add(CaptureFlag.needsReview);
    }

    return ParsedItem(
      amount: amount,
      type: type,
      merchant: merchant,
      note: note,
      date: date,
      confidence: <String, double>{
        'amount': amountConfidence,
        'date': 0.9,
        'type': type == TxnType.income ? 0.95 : 0.9,
      },
      flags: flags,
    );
  }
}
