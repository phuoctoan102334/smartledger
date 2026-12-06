/// Trích xuất ngày tiếng Việt từ văn bản (FR-CAP-03, BR-03).
///
/// Dart thuần: chỉ dùng `now` được tiêm vào, không gọi `DateTime.now()`.
/// Kết quả là thời gian local; tầng repository đổi sang UTC khi lưu (BR-03).
class DateParseResult {
  const DateParseResult({
    required this.date,
    required this.start,
    required this.end,
    required this.raw,
  });

  /// Ngày tìm được, mặc định là hôm nay lúc 12:00 nếu văn bản không có ngày.
  final DateTime? date;

  /// Vị trí bắt đầu/kết thúc của chuỗi ngày trong văn bản gốc.
  final int start;
  final int end;

  /// Đoạn văn bản khớp (rỗng khi dùng giá trị mặc định).
  final String raw;

  @override
  String toString() => 'DateParseResult($raw -> $date)';
}

class DateParser {
  const DateParser();

  static final RegExp _relativeDay = RegExp(
    'hôm kia|hom kia|hôm qua|hom qua|hôm nay|hom nay',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _lastWeekday = RegExp(
    '(thứ|thu)\\s*([2-8]|cn|chủ nhật|chu nhat)\\s+(tuần|tuan)\\s+'
    '(trước|truoc)',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _numericDate = RegExp(
    r'(?<!\d)(\d{1,2})/(\d{1,2})(?!\d)',
  );

  static final RegExp _morning = RegExp(
    'sáng nay|sang nay',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _monthStart = RegExp(
    'đầu tháng|dau thang',
    caseSensitive: false,
    unicode: true,
  );

  DateParseResult parse(String text, {required DateTime now}) {
    final candidates = <DateParseResult>[];

    for (final match in _relativeDay.allMatches(text)) {
      final raw = match.group(0)!.toLowerCase();
      final daysBack = raw.contains('kia')
          ? 2
          : raw.contains('qua')
          ? 1
          : 0;
      candidates.add(_make(text, match.start, match.end, _noon(now, daysBack)));
    }

    for (final match in _lastWeekday.allMatches(text)) {
      final token = match.group(2)!.toLowerCase();
      final weekday =
          token == 'cn' || token == 'chủ nhật' || token == 'chu nhat'
          ? 8
          : int.tryParse(token);
      if (weekday == null || weekday < 2 || weekday > 8) continue;

      // Thứ Hai tuần hiện tại, lùi lại một tuần rồi cộng (N - 2) ngày:
      // thứ 2 = thứ Hai, thứ 5 = thứ Năm (dev-058), cn = Chủ nhật.
      final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
      final target = monday.add(Duration(days: weekday - 9));
      candidates.add(
        _make(
          text,
          match.start,
          match.end,
          DateTime(target.year, target.month, target.day, 12),
        ),
      );
    }

    for (final match in _numericDate.allMatches(text)) {
      final day = int.tryParse(match.group(1)!) ?? 0;
      final month = int.tryParse(match.group(2)!) ?? 0;
      if (day < 1 || day > 31 || month < 1 || month > 12) continue;
      final date = DateTime(now.year, month, day, 12);
      if (date.month != month || date.day != day) continue;
      candidates.add(_make(text, match.start, match.end, date));
    }

    for (final match in _morning.allMatches(text)) {
      candidates.add(
        _make(
          text,
          match.start,
          match.end,
          DateTime(now.year, now.month, now.day, 7),
        ),
      );
    }

    for (final match in _monthStart.allMatches(text)) {
      candidates.add(
        _make(
          text,
          match.start,
          match.end,
          DateTime(now.year, now.month, 1, 12),
        ),
      );
    }

    if (candidates.isEmpty) {
      return DateParseResult(date: _noon(now), start: 0, end: 0, raw: '');
    }

    // Ưu tiên ngày xuất hiện sớm nhất; cùng vị trí thì lấy đoạn dài nhất.
    candidates.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return (b.end - b.start).compareTo(a.end - a.start);
    });
    return candidates.first;
  }

  static DateTime _noon(DateTime now, [int daysBack = 0]) =>
      DateTime(now.year, now.month, now.day - daysBack, 12);

  static DateParseResult _make(
    String text,
    int start,
    int end,
    DateTime date,
  ) => DateParseResult(
    date: date,
    start: start,
    end: end,
    raw: text.substring(start, end),
  );
}
