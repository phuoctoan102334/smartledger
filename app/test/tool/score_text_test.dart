import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
// ignore: avoid_relative_lib_imports
import '../../tool/score_text.dart';

void main() {
  final sample = ScoreSample(
    id: 'dev-001',
    input: 'ăn phở 45k',
    type: 'chi',
    amount: 45000,
    date: null,
    items: null,
    flags: const [],
  );

  group('ScoreText', () {
    test('amountOkFor đếm đúng 1 khoan khớp khi list amount khớp', () {
      expect(amountOkFor(sample, [45000]), isTrue);
      expect(amountOkFor(sample, <int>[]), isFalse);
      expect(amountOkFor(sample, [45000, 50000]), isFalse);
    });

    test('dateOkFor nhận ngày của item đã parse', () {
      final item = ParsedItem(
        amount: 45000,
        type: TxnType.expense,
        merchant: 'phở',
        note: null,
        date: DateTime(2026, 12, 4, 12),
        confidence: const <String, double>{},
        flags: const <CaptureFlag>{},
      );
      expect(dateOkFor(sample, [item]), isTrue);
    });
  });
}
