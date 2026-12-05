import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/format.dart';

void main() {
  group('formatVnd (§10.5, BR-02)', () {
    test('ngăn nghìn bằng dấu chấm', () {
      expect(formatVnd(45000), '45.000đ');
      expect(formatVnd(1234567), '1.234.567đ');
      expect(formatVnd(0), '0đ');
      expect(formatVnd(500), '500đ');
    });

    test('số âm giữ dấu trừ, không bao giờ qua số thực', () {
      expect(formatVnd(-45000), '-45.000đ');
      expect(formatVnd(-500), '-500đ');
    });

    test('formatVndSigned thêm dấu cộng cho thu', () {
      expect(formatVndSigned(15000000), '+15.000.000đ');
      expect(formatVndSigned(-145000), '-145.000đ');
      expect(formatVndSigned(0), '0đ');
    });

    test('digitsOnly lọc hết ngoài chữ số', () {
      expect(digitsOnly('45.000 đ'), '45000');
      expect(digitsOnly(''), '');
      expect(digitsOnly('2tr'), '2');
    });
  });
}
