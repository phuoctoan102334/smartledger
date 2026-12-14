import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/category/domain/category_classifier.dart';

/// FR-CAT-04: phân loại học cục bộ từ lịch sử. Pure Dart, không IO.
void main() {
  const classifier = CategoryClassifier();

  CategorySample sample({
    required String merchant,
    required String categoryId,
    String note = '',
    int amount = 50000,
    DateTime? at,
    String? walletId,
    int weight = 1,
  }) {
    return CategorySample(
      categoryId: categoryId,
      merchant: merchant,
      note: note,
      amount: amount,
      occurredAt: at ?? DateTime.utc(2026, 1, 1, 8),
      walletId: walletId,
      weight: weight,
    );
  }

  List<CategorySample> history() {
    return [
      for (var i = 0; i < 10; i++)
        sample(merchant: 'cà phê $i', categoryId: 'cat-food'),
      for (var i = 0; i < 10; i++)
        sample(merchant: 'grab $i', categoryId: 'cat-transport'),
    ];
  }

  test('FR-CAT-04: dự đoán danh mục khi có đủ lịch sử rõ ràng', () {
    final prediction = classifier.predict(
      history(),
      merchant: 'cà phê sữa',
      note: '',
      amount: 35000,
      occurredAt: DateTime.utc(2026, 6, 1, 8),
    );

    expect(prediction, isNotNull);
    expect(prediction!.categoryId, 'cat-food');
    expect(prediction.confidence, greaterThanOrEqualTo(0.8));
  });

  test('FR-CAT-04: mẫu lạ không khớp token thì trả null', () {
    final prediction = classifier.predict(
      history(),
      merchant: 'xyz lạ',
      note: '',
      amount: 10000,
      occurredAt: DateTime.utc(2026, 6, 1, 8),
    );
    expect(prediction, isNull);
  });

  test('FR-CAT-04: quá ít mẫu thì không đoán', () {
    final prediction = classifier.predict(
      [
        sample(merchant: 'cà phê', categoryId: 'cat-food'),
        sample(merchant: 'cà phê sữa', categoryId: 'cat-food'),
      ],
      merchant: 'cà phê muối',
      note: '',
      amount: 30000,
      occurredAt: DateTime.utc(2026, 6, 1, 8),
    );
    expect(prediction, isNull);
  });

  test('FR-CAT-04: lịch sử hoà nhau thì không đoán', () {
    final samples = [
      for (var i = 0; i < 5; i++)
        sample(merchant: 'chợ abc', categoryId: 'cat-food'),
      for (var i = 0; i < 5; i++)
        sample(merchant: 'chợ abc', categoryId: 'cat-house'),
    ];
    final prediction = classifier.predict(
      samples,
      merchant: 'chợ abc',
      note: '',
      amount: 30000,
      occurredAt: DateTime.utc(2026, 6, 1, 8),
    );
    expect(prediction, isNull);
  });

  test('FR-CAT-04: gợi ý không bao giờ trả id rỗng', () {
    final prediction = classifier.predict(
      [
        for (var i = 0; i < 10; i++) sample(merchant: 'grab', categoryId: ''),
      ],
      merchant: 'grab bike',
      note: '',
      amount: 30000,
      occurredAt: DateTime.utc(2026, 6, 1, 8),
    );
    expect(prediction, isNull);
  });
}
