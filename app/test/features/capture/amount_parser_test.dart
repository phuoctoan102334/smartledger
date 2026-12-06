import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/capture/domain/amount_parser.dart';

void main() {
  group('AmountParser (FR-CAP-02, BR-02, BR-04)', () {
    const parser = AmountParser();

    AmountMatch only(AmountParseResult result) {
      expect(result.matches, hasLength(1));
      return result.matches.single;
    }

    test('45k: tổng hợp Appendix B / dev-001', () {
      const text = 'ăn phở 45k';
      final match = only(parser.parse(text));

      expect(match.amount, 45000);
      expect(match.amount, isA<int>());
      expect(match.raw, '45k');
      expect(match.start, 7);
      expect(match.end, 10);
      expect(match.flags, isEmpty);
    });

    test('1tr2: dạng ghép (dev-002)', () {
      final match = only(parser.parse('mua giày 1tr2'));

      expect(match.amount, 1200000);
      expect(match.raw, '1tr2');
      expect(match.flags, isEmpty);
    });

    test('2 triệu rưỡi: rưỡi = nửa đơn vị lớn (dev-003)', () {
      final match = only(parser.parse('2 triệu rưỡi tiền nhà'));

      expect(match.amount, 2500000);
      expect(match.raw, '2 triệu rưỡi');
      expect(match.flags, isEmpty);
    });

    test('85.000đ: dấu nhóm + đuôi đồng (dev-004)', () {
      final match = only(parser.parse('grab 85.000đ'));

      expect(match.amount, 85000);
      expect(match.flags, isEmpty);
    });

    test('15 triệu: đơn vị triệu, không vượt ngưỡng BR-04 (dev-005)', () {
      final match = only(parser.parse('lương 15 triệu'));

      expect(match.amount, 15000000);
      expect(match.flags, isEmpty);
    });

    test('hai trăm nghìn: số viết bằng chữ (dev-006)', () {
      final match = only(parser.parse('hai trăm nghìn tiền điện'));

      expect(match.amount, 200000);
      expect(match.flags, isEmpty);
    });

    test('50 ngàn: đuôi ngàn (dev-007)', () {
      final match = only(parser.parse('50 ngàn gửi xe'));

      expect(match.amount, 50000);
      expect(match.flags, isEmpty);
    });

    test('45 trần: 45.000 + ambiguousUnit (dev-008)', () {
      final match = only(parser.parse('ăn trưa 45'));

      expect(match.amount, 45000);
      expect(match.flags, {AmountFlag.ambiguousUnit});
    });

    test('2 ly cà phê 30k: ambiguousTotal, không ambiguousUnit (dev-009)', () {
      final match = only(parser.parse('2 ly cà phê 30k'));

      expect(match.amount, 30000);
      expect(match.start, 12);
      expect(match.end, 15);
      expect(match.flags, {AmountFlag.ambiguousTotal});
    });

    test('1.500.000: dấu nhóm, không mơ hồ đơn vị (dev-012)', () {
      final match = only(parser.parse('1.500.000 đóng học phí'));

      expect(match.amount, 1500000);
      expect(match.flags, isEmpty);
    });

    test('3tr5: ghép không dấu (dev-014)', () {
      final match = only(parser.parse('nop tien nha 3tr5'));

      expect(match.amount, 3500000);
      expect(match.flags, isEmpty);
    });

    test('18.5 triệu: thập phân, không dấu (dev-019)', () {
      final match = only(parser.parse('nhan luong 18.5 trieu'));

      expect(match.amount, 18500000);
      expect(match.flags, isEmpty);
    });

    test('2 ty: 2 tỷ + largeAmount theo BR-04 (dev-020)', () {
      final match = only(parser.parse('mua nha 2 ty'));

      expect(match.amount, 2000000000);
      expect(match.flags, {AmountFlag.largeAmount});
    });

    test('hàm AmountFlag có đủ 4 cờ theo API', () {
      expect(
        AmountFlag.values,
        containsAll([
          AmountFlag.ambiguousUnit,
          AmountFlag.ambiguousTotal,
          AmountFlag.largeAmount,
          AmountFlag.noAmount,
        ]),
      );
    });

    test('trả tiền điện tháng 11: tháng không bị đọc thành tiền (dev-017)', () {
      expect(parser.parse('trả tiền điện tháng 11').matches, isEmpty);
    });

    test('hai khoản: mỗi khoản một match (dev-013)', () {
      final matches = parser.parse('cà phê 30k, trưa cơm 50k').matches;

      expect(matches.map((m) => m.amount), [30000, 50000]);
      expect(matches.every((m) => m.flags.isEmpty), isTrue);
    });

    // Review M2.1 — không đọc số chữ nằm trong từ khác / ngữ cảnh thời gian.
    test('năm 2026:không đọc "năm" thành 5 đồng', () {
      expect(parser.parse('năm 2026').matches, isEmpty);
    });

    test('bao bì 45k: không đọc "bì" thành 3 đồng', () {
      final matches = parser.parse('mua bao bì 45k').matches;
      expect(matches, hasLength(1));
      expect(matches.single.amount, 45000);
    });

    test('sau khi ăn 30k: không đọc "khi" thành 6 đồng', () {
      final matches = parser.parse('sau khi ăn 30k').matches;
      expect(matches, hasLength(1));
      expect(matches.single.amount, 30000);
    });

    test('hai mươi lăm nghìn: 25.000, không phải 5.000', () {
      final match = only(parser.parse('hai mươi lăm nghìn'));
      expect(match.amount, 25000);
    });

    test('cờ mơ hồ không lan sang khoản khác', () {
      final matches = parser.parse('2 ly cà phê 30k, cơm 50k').matches;
      expect(matches.map((m) => m.amount), [30000, 50000]);
      expect(matches[0].flags, {AmountFlag.ambiguousTotal});
      expect(matches[1].flags, isEmpty);
    });

    test('mua 2 cuốn sách 180k: cờ mơ hồ tổng (dev-025)', () {
      final match = only(parser.parse('mua 2 cuốn sách 180k'));
      expect(match.amount, 180000);
      expect(match.flags, {AmountFlag.ambiguousTotal});
    });
  });
}
