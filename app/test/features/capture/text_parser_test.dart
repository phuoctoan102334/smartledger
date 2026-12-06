import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/capture/domain/text_normalizer.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

import '../../helpers/fake_clock.dart';

void main() {
  late FakeClock clock;
  late TextParser parser;

  setUp(() {
    clock = FakeClock(DateTime(2026, 12, 4, 9, 30));
    parser = TextParser(clock: clock);
  });

  group('normalizeVietnamese (FR-CAP-01)', () {
    test('hạ thường, bỏ dấu nhưng giữ dấu câu để tách khoản', () {
      expect(
        normalizeVietnamese('Cà phê 30k, Trưa cơm 50k'),
        'ca phe 30k, trua com 50k',
      );
    });

    test('chuỗi không dấu giữ nguyên', () {
      expect(normalizeVietnamese('nop tien nha 3tr5'), 'nop tien nha 3tr5');
    });
  });

  group('TextParser (FR-CAP-01/04/09/10, BR-02/03/04)', () {
    test('thuong tet 5 trieu: thu, 5.000.000, amount confidence > 0.9', () {
      final result = parser.parse('thuong tet 5 trieu');

      expect(result.items, hasLength(1));
      final item = result.items.single;
      expect(item.type, TxnType.income);
      expect(item.amount, 5000000);
      expect(item.amount, isA<int>());
      expect(item.confidence['amount'], greaterThan(0.9));
      expect(item.flags, isEmpty);
    });

    test('lương 15 triệu: từ khoá thu có dấu', () {
      final item = parser.parse('lương 15 triệu').items.single;

      expect(item.type, TxnType.income);
      expect(item.amount, 15000000);
      expect(item.flags, isEmpty);
    });

    test('nhận hoàn tiền 200k: thu', () {
      final item = parser.parse('nhận hoàn tiền 200k').items.single;

      expect(item.type, TxnType.income);
      expect(item.amount, 200000);
    });

    test('nop tien nha 3tr5: không dấu vẫn ra 3.500.000', () {
      final item = parser.parse('nop tien nha 3tr5').items.single;

      expect(item.type, TxnType.expense);
      expect(item.amount, 3500000);
    });

    test('cà phê 30k, trưa cơm 50k: hai khoản (FR-CAP-04)', () {
      final result = parser.parse('cà phê 30k, trưa cơm 50k');

      expect(result.items, hasLength(2));
      expect(result.items.map((i) => i.amount), [30000, 50000]);
      expect(result.items.every((i) => i.type == TxnType.expense), isTrue);
      expect(result.items.every((i) => i.flags.isEmpty), isTrue);
    });

    test('ăn trưa 45: 45.000 + cờ needsReview (ambiguousUnit)', () {
      final item = parser.parse('ăn trưa 45').items.single;

      expect(item.amount, 45000);
      expect(item.flags, contains(CaptureFlag.ambiguousUnit));
      expect(item.flags, contains(CaptureFlag.needsReview));
    });

    test('trả tiền điện tháng 11: amount null + needsReview (FR-CAP-10)', () {
      final result = parser.parse('trả tiền điện tháng 11');

      expect(result.items, hasLength(1));
      final item = result.items.single;
      expect(item.amount, isNull);
      expect(item.flags, contains(CaptureFlag.noAmount));
      expect(item.flags, contains(CaptureFlag.needsReview));
      expect(result.rawText, 'trả tiền điện tháng 11');
    });

    test('ngày mặc định là trưa ngày tham chiếu từ clock tiêm', () {
      final item = parser.parse('cà phê 30k').items.single;

      expect(item.date, DateTime(2026, 12, 4, 12));
      expect(item.date.isUtc, isFalse);
    });

    test('hom qua: ngày lấy từ DateParser (FR-CAP-03)', () {
      final item = parser.parse('an pho 45k hom qua').items.single;

      expect(item.date, DateTime(2026, 12, 3, 12));
      expect(item.date.isUtc, isFalse);
    });

    test('merchant lấy sau từ khoá cho|tại|ở, phần còn lại là note', () {
      final item = parser.parse('chuyển khoản 2 triệu cho mẹ').items.single;

      expect(item.merchant, 'me');
      expect(item.note, contains('chuyen khoan'));
    });

    test('CaptureFlag có đủ 6 giá trị theo API', () {
      expect(
        CaptureFlag.values,
        containsAll([
          CaptureFlag.needsReview,
          CaptureFlag.ambiguousUnit,
          CaptureFlag.ambiguousTotal,
          CaptureFlag.largeAmount,
          CaptureFlag.noAmount,
          CaptureFlag.duplicateSuspect,
        ]),
      );
    });
  });
}
