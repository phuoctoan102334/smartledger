/// Định dạng tiền theo §10.5: luôn `45.000đ` — dấu chấm ngăn nghìn, không
/// dùng dấu phẩy; số âm hiển thị `-45.000đ`. Mọi giá trị là số nguyên đồng
/// (BR-02), không bao giờ qua số thực.
String formatVnd(int amount) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  buffer.write('đ');
  final body = buffer.toString();
  return negative ? '-$body' : body;
}

/// Có ký tự dấu cho tổng theo ngày (FR-TXN-09): `+15.000.000đ`, `-45.000đ`,
/// `0đ`.
String formatVndSigned(int amount) {
  if (amount > 0) return '+${formatVnd(amount)}';
  return formatVnd(amount);
}

/// Chữ số còn lại trong chuỗi nhập: `"45.000 đ"` → `"45000"`.
String digitsOnly(String raw) => raw.replaceAll(RegExp(r'[^\d]'), '');
