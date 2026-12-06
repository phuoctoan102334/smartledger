/// Trích xuất số tiền tiếng Việt từ văn bản (FR-CAP-02, BR-02, BR-04).
///
/// Dart thuần: không import Flutter/Drift/dio; mọi số tiền là [int] đồng,
/// không có [double] trên đường tính tiền.
enum AmountFlag {
  /// Số trần không đơn vị — giả định nghìn đồng, cần người dùng xác nhận.
  ambiguousUnit,

  /// Có lượng từ trước số (vd. `2 ly ... 30k`) — đơn giá hay tổng?
  ambiguousTotal,

  /// Vượt 50.000.000đ (BR-04) — cần xác nhận thứ hai.
  largeAmount,

  /// Không tìm thấy số tiền; giữ trong enum để các tầng trên dùng chung.
  noAmount,
}

class AmountMatch {
  const AmountMatch({
    required this.amount,
    required this.start,
    required this.end,
    required this.raw,
    required this.flags,
  });

  /// Số tiền nguyên bằng đồng (BR-02).
  final int amount;
  final int start;
  final int end;
  final String raw;
  final Set<AmountFlag> flags;

  @override
  String toString() => 'AmountMatch($raw -> $amount, $flags)';
}

class AmountParseResult {
  const AmountParseResult({required this.matches});

  final List<AmountMatch> matches;
}

class AmountParser {
  const AmountParser();

  static const int _largeAmountThreshold = 50000000;

  static const String _unitAlternatives =
      'nghìn|nghin|ngàn|ngan|triệu|trieu|đồng|dong|củ|cu|ty|tỷ|k|tr|đ';

  static const String _words =
      'một|mot|hai|ba|bốn|bon|năm|nam|sáu|sau|bảy|bay|tám|tam|chín|chin|mười|muoi|lăm|lam';

  static const String _classifierAlternatives =
      'ly|cái|cai|cuốn|cuon|quyển|quyen|chiếc|chiec|bát|bat|tô|to|cốc|coc|chén|chen|hộp|hop|gói|goi|túi|tui|đôi|doi|lần|lan|người|nguoi|suất|suat|phần|phan|kg|lít|lit|ml|gram';

  static final RegExp _numberPattern = RegExp(
    '(\\d{1,3}(?:[.,]\\d{3})+|\\d+(?:[.,]\\d+)?)'
    '(?:\\s*($_unitAlternatives)(?!\\p{L})'
    '(?:\\s*(rưỡi|ruoi)(?!\\p{L})|(\\d+))?)?',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _wordPattern = RegExp(
    '(?<!\\p{L})($_words)(?:\\s+($_words|mươi|trăm|tram|nghìn|nghin|'
    'ngàn|ngan|triệu|trieu|củ|cu|ty|tỷ|rưỡi|ruoi))*(?!\\p{L})',
    caseSensitive: false,
    unicode: true,
  );

  /// Đuôi ngữ cảnh thời gian: `năm 2026`, `tháng 11`, `sau khi`… không phải tiền.
  static final RegExp _temporalTail = RegExp(
    '^\\s*(?:(?:19|20)\\d{2}|tháng|thang|tuần|tuan|ngày|ngay|năm|nam|'
    'giờ|gio|phút|phut|giây|giay|khi|nay|qua|kia|trước|truoc)',
    caseSensitive: false,
    unicode: true,
  );

  /// Từ đơn lẻ không có cấp số nhân (`năm`, `ba`, `sau`) được coi là số chữ
  /// chỉ khi đi cùng `mươi/trăm/nghìn/triệu/…`; nếu không thì là từ thường.
  static final RegExp _wordScale = RegExp(
    'mươi|trăm|tram|nghìn|nghin|ngàn|ngan|triệu|trieu|củ|cu|ty|tỷ|rưỡi|ruoi',
    caseSensitive: false,
  );

  static final RegExp _classifierAfter = RegExp(
    '^\\s*($_classifierAlternatives)(?!\\p{L})',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _quantityBefore = RegExp(
    '(\\d+|$_words)\\s+($_classifierAlternatives)(?!\\p{L})',
    caseSensitive: false,
    unicode: true,
  );

  static final RegExp _timePrefix = RegExp(
    '(thứ|thu|tháng|thang|ngày|ngay|năm|nam|giờ|gio|phút|phut|giây|giay|'
    'lúc|luc|tuần|tuan|số|so)\\s*\$',
    caseSensitive: false,
    unicode: true,
  );

  static const Map<String, int> _wordDigits = {
    'một': 1,
    'mot': 1,
    'hai': 2,
    'ba': 3,
    'bốn': 4,
    'bon': 4,
    'năm': 5,
    'nam': 5,
    'sáu': 6,
    'sau': 6,
    'bảy': 7,
    'bay': 7,
    'tám': 8,
    'tam': 8,
    'chín': 9,
    'chin': 9,
    'mười': 10,
    'muoi': 10,
    'lăm': 5,
    'lam': 5,
  };

  AmountParseResult parse(String text) {
    final matches = <AmountMatch>[];

    for (final match in _numberPattern.allMatches(text)) {
      final core = match.group(1)!;
      final unit = match.group(2);
      final hasUnit = unit != null;
      final amount = _parseDigits(
        core,
        unit: unit,
        halfUnit: match.group(3) != null,
        compactDigits: match.group(4),
      );
      if (amount == null) continue;
      if (!hasUnit && _isNotAmount(text, match.start, match.end)) continue;

      final flags = <AmountFlag>{};
      if (!hasUnit && _isBareThousands(core)) {
        flags.add(AmountFlag.ambiguousUnit);
      }
      if (hasUnit && _hasQuantityBefore(text, match.start)) {
        flags.add(AmountFlag.ambiguousTotal);
      }
      if (amount > _largeAmountThreshold) {
        flags.add(AmountFlag.largeAmount);
      }
      matches.add(
        AmountMatch(
          amount: amount,
          start: match.start,
          end: match.end,
          raw: text.substring(match.start, match.end),
          flags: flags,
        ),
      );
    }

    final digitEnds = matches.map((m) => m.end).toList();

    final wordPattern = _wordPattern;
    for (final match in wordPattern.allMatches(text)) {
      if (digitEnds.any((end) => end <= match.end && end > match.start)) {
        continue;
      }
      final raw = match.group(0)!;
      if (_temporalTail.hasMatch(text.substring(match.end))) continue;
      if (!raw.contains(RegExp(r'\s')) && !_wordScale.hasMatch(raw)) continue;
      final amount = _parseWords(raw);
      if (amount <= 0) continue;
      final flags = <AmountFlag>{};
      if (amount > _largeAmountThreshold) {
        flags.add(AmountFlag.largeAmount);
      }
      matches.add(
        AmountMatch(
          amount: amount,
          start: match.start,
          end: match.end,
          raw: text.substring(match.start, match.end),
          flags: flags,
        ),
      );
    }

    matches.sort((a, b) => a.start.compareTo(b.start));
    return AmountParseResult(matches: matches);
  }

  /// Trả về số đồng, hoặc `null` khi chuỗi không phải số hợp lệ.
  int? _parseDigits(
    String core, {
    String? unit,
    required bool halfUnit,
    String? compactDigits,
  }) {
    final parts = core.split(RegExp(r'[.,]'));
    final grouped =
        parts.length > 2 || (parts.length == 2 && parts[1].length >= 3);
    final int mainValue;
    var fraction = 0;
    var fractionDigits = 0;
    if (grouped) {
      mainValue = int.tryParse(core.replaceAll(RegExp(r'[.,]'), '')) ?? 0;
    } else if (parts.length == 2) {
      mainValue = int.tryParse(parts[0]) ?? 0;
      fraction = int.tryParse(parts[1]) ?? 0;
      fractionDigits = parts[1].length;
    } else {
      mainValue = int.tryParse(core) ?? 0;
    }
    if (mainValue == 0 && fraction == 0) return null;

    final factor = unit == null ? 1 : _factorFor(unit.toLowerCase());
    var amount = mainValue * factor;
    if (fractionDigits > 0) {
      amount += (fraction * factor) ~/ _pow10(fractionDigits);
    }
    if (compactDigits != null) {
      final compact = int.tryParse(compactDigits);
      if (compact != null) {
        amount += (compact * factor) ~/ _pow10(compactDigits.length);
      }
    }
    if (halfUnit) amount += factor ~/ 2;

    // Số trần nhỏ (vd. `45`) hiểu là nghìn đồng — FR-CAP-02.
    if (unit == null && _isBareThousands(core)) amount *= 1000;
    return amount;
  }

  static bool _isBareThousands(String core) =>
      !core.contains('.') && !core.contains(',');

  static int _factorFor(String unit) {
    switch (unit) {
      case 'nghìn':
      case 'nghin':
      case 'ngàn':
      case 'ngan':
      case 'k':
        return 1000;
      case 'triệu':
      case 'trieu':
      case 'củ':
      case 'cu':
      case 'tr':
        return 1000000;
      case 'ty':
      case 'tỷ':
        return 1000000000;
      default:
        return 1;
    }
  }

  static int _pow10(int exponent) {
    var result = 1;
    for (var i = 0; i < exponent; i++) {
      result *= 10;
    }
    return result;
  }

  /// `tháng 11`, `thứ 2`, `2 ly`… là số lượng/ngữ cảnh, không phải tiền.
  static bool _isNotAmount(String text, int start, int end) {
    if (_timePrefix.hasMatch(text.substring(0, start))) return true;
    return _classifierAfter.hasMatch(text.substring(end));
  }

  static bool _hasQuantityBefore(String text, int start) {
    // Chỉ xét câu hiện tại — cờ mơ hồ không lan sang khoản sau dấu phẩy.
    final clauses = text
        .substring(0, start)
        .split(RegExp(r'[,;+]|\s+(?:va|and)\s+', caseSensitive: false));
    return _quantityBefore.hasMatch(clauses.last);
  }

  static int _parseWords(String phrase) {
    final tokens = phrase.toLowerCase().split(RegExp(r'\s+'));
    var total = 0;
    var section = 0;
    var current = 0;
    var lastFactor = 1;

    for (final token in tokens) {
      final digit = _wordDigits[token];
      if (digit != null) {
        current = (lastFactor == 1 && current >= 10) ? current + digit : digit;
        continue;
      }
      switch (token) {
        case 'mươi':
          current = current == 0 ? 10 : current * 10;
        case 'trăm':
        case 'tram':
          section += (current == 0 ? 1 : current) * 100;
          current = 0;
          lastFactor = 100;
        case 'nghìn':
        case 'nghin':
        case 'ngàn':
        case 'ngan':
          section += current;
          total += section * 1000;
          section = 0;
          current = 0;
          lastFactor = 1000;
        case 'triệu':
        case 'trieu':
        case 'củ':
        case 'cu':
          section += current;
          total += section * 1000000;
          section = 0;
          current = 0;
          lastFactor = 1000000;
        case 'ty':
        case 'tỷ':
          section += current;
          total += section * 1000000000;
          section = 0;
          current = 0;
          lastFactor = 1000000000;
        case 'rưỡi':
        case 'ruoi':
          total += lastFactor ~/ 2;
      }
    }
    return total + section + current;
  }
}
