/// Chuẩn hoá văn bản tiếng Việt cho parser chế độ A (FR-CAP-01).
///
/// Dart thuần: hạ thường, bỏ dấu bằng bảng ánh xạ thủ công (không thêm
/// dependency), giữ nguyên dấu câu để [[TextParser]] còn tách nhiều khoản.
const Map<String, String> _diacritics = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ả': 'a',
  'ạ': 'a',
  'ă': 'a',
  'ắ': 'a',
  'ằ': 'a',
  'ẳ': 'a',
  'ẵ': 'a',
  'ặ': 'a',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ẽ': 'e',
  'ẹ': 'e',
  'ẻ': 'e',
  'ề': 'e',
  'ế': 'e',
  'ể': 'e',
  'ễ': 'e',
  'ệ': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ĩ': 'i',
  'ị': 'i',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ọ': 'o',
  'ơ': 'o',
  'ớ': 'o',
  'ờ': 'o',
  'ở': 'o',
  'ỡ': 'o',
  'ợ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ũ': 'u',
  'ụ': 'u',
  'ư': 'u',
  'ứ': 'u',
  'ừ': 'u',
  'ử': 'u',
  'ữ': 'u',
  'ự': 'u',
  'ỳ': 'y',
  'ý': 'y',
  'ỷ': 'y',
  'ỹ': 'y',
  'ỵ': 'y',
  'ÿ': 'y',
  'đ': 'd',
};

/// Hạ thường rồi bỏ dấu tiếng Việt; dấu câu và chữ số giữ nguyên.
String normalizeVietnamese(String text) {
  final buffer = StringBuffer();
  for (final rune in text.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_diacritics[char] ?? char);
  }
  return buffer.toString();
}

/// Wrapper tiện dùng cho caller ưu tiên kiểu class.
class TextNormalizer {
  const TextNormalizer();

  String normalize(String text) => normalizeVietnamese(text);
}
