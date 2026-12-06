import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/capture/domain/date_parser.dart';

void main() {
  group('DateParser (FR-CAP-03, BR-03)', () {
    // Đồng hồ giả lập được tiêm vào parser — không dùng DateTime.now().
    final now = DateTime(2026, 12, 4, 9, 30);
    const parser = DateParser();

    DateParseResult parse(String text) => parser.parse(text, now: now);

    test('hôm qua → 2026-12-03 (dev-010)', () {
      const phrase = 'hôm qua';
      final result = parse('$phrase ăn phở 40k');

      expect(result.date, DateTime(2026, 12, 3, 12));
      expect(result.raw, phrase);
      expect(result.start, 0);
      expect(result.end, phrase.length);
    });

    test('hôm kia → 2026-12-02', () {
      final result = parse('hôm kia mua sách 100k');

      expect(result.date, DateTime(2026, 12, 2, 12));
      expect(result.raw, 'hôm kia');
    });

    test('thứ 2 tuần trước → 2026-11-23 (dev-011)', () {
      const phrase = 'thứ 2 tuần trước';
      final result = parse('$phrase đổ xăng 100k');

      expect(result.date, DateTime(2026, 11, 23, 12));
      expect(result.raw, phrase);
      expect(result.start, 0);
      expect(result.end, phrase.length);
    });

    test('thứ 5 tuần trước → 2026-11-26 (dev-058)', () {
      expect(
        parse('thứ 5 tuần trước đi xem phim 240k').date,
        DateTime(2026, 11, 26, 12),
      );
    });

    test('15/11 → 2026-11-15 cùng năm', () {
      const phrase = '15/11';
      final result = parse('$phrase mua quà 500k');

      expect(result.date, DateTime(2026, 11, 15, 12));
      expect(result.raw, phrase);
      expect(result.start, 0);
      expect(result.end, phrase.length);
    });

    test('sáng nay → 2026-12-04 07:00 giờ local', () {
      const phrase = 'sáng nay';
      final result = parse('$phrase đi khám 300k');

      expect(result.date, DateTime(2026, 12, 4, 7));
      expect(result.raw, phrase);
      expect(result.start, 0);
      expect(result.end, phrase.length);
    });

    test('đầu tháng → 2026-12-01', () {
      expect(
        parse('đầu tháng nộp tiền nhà 3tr5').date,
        DateTime(2026, 12, 1, 12),
      );
    });

    test('hôm nay → ngày tham chiếu 2026-12-04 (dev-027)', () {
      expect(
        parse('hôm nay đi khám bệnh 300k').date,
        DateTime(2026, 12, 4, 12),
      );
    });

    test('dd/MM: 15/8 và 03/12 (dev-028, dev-029)', () {
      expect(parse('15/8 mua quà 500k').date, DateTime(2026, 8, 15, 12));
      expect(parse('03/12 gửi xe 50k').date, DateTime(2026, 12, 3, 12));
    });

    test('không có ngày → mặc định hôm nay 12:00 local', () {
      final result = parse('ăn phở 45k');

      expect(result.date, DateTime(2026, 12, 4, 12));
      expect(result.raw, isEmpty);
      expect(result.start, 0);
      expect(result.end, 0);
    });

    test('BR-03: chỉ dùng now được tiêm, trả thời gian local', () {
      final result = parser.parse('hôm qua', now: DateTime(2020, 1, 1, 9));

      expect(result.date, DateTime(2019, 12, 31, 12));
      expect(result.date!.isUtc, isFalse);
    });
  });
}
