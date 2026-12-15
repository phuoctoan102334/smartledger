import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/category/domain/category_rule.dart';
import 'package:smartledger/features/category/domain/category_rule_suggestion.dart';

/// BR-14: logic thuần Dart — không DB, không Flutter, không ghi quy tắc âm thầm.
void main() {
  const suggester = CategoryRuleSuggester();

  CategoryEditObservation edit(
    String eventId,
    String merchant,
    String before,
    String after, {
    String? walletId,
  }) => CategoryEditObservation(
    eventId: eventId,
    merchant: merchant,
    previousCategoryId: before,
    categoryId: after,
    walletId: walletId,
  );

  test('BR-14: một lần sửa duy nhất thì không đề xuất', () {
    expect(
      suggester.suggest([edit('e1', 'Quán phở Hà Nội', 'cat-old', 'cat-food')]),
      isEmpty,
    );
  });

  test('BR-14: hai lần sửa giống nhau → đề xuất, nhưng không tự tạo quy tắc', () {
    final suggestions = suggester.suggest([
      edit('e1', 'Quán phở Hà Nội', 'cat-old', 'cat-food'),
      edit('e2', 'Quán phở Hà Nội', 'cat-old', 'cat-food'),
    ]);

    expect(suggestions, hasLength(1));
    final suggestion = suggestions.single;
    expect(suggestion.merchant, 'Quán phở Hà Nội');
    expect(suggestion.categoryId, 'cat-food');
    expect(suggestion.count, 2);

    final input = suggestion.toInput();
    expect(input.pattern, 'Quán phở Hà Nội');
    expect(input.matchType, RuleMatchType.exact);
    expect(input.categoryId, 'cat-food');
    // Chỉ khi người dùng đồng ý thì input này mới được ghi, với origin = user.
    expect(input.origin, RuleOrigin.user);

    // Gọi lại không đổi kết quả — suggester vô trạng thái, không ghi DB.
    expect(suggester.suggest([
      edit('e1', 'Quán phở Hà Nội', 'cat-old', 'cat-food'),
      edit('e2', 'Quán phở Hà Nội', 'cat-old', 'cat-food'),
    ]), suggestions);
  });

  test('BR-14: cùng cửa hàng sửa sang hai danh mục khác nhau → không đề xuất', () {
    expect(
      suggester.suggest([
        edit('e1', 'Pho 24', 'cat-old', 'cat-food'),
        edit('e2', 'Pho 24', 'cat-old', 'cat-drink'),
        edit('e3', 'Pho 24', 'cat-old', 'cat-food'),
        edit('e4', 'Pho 24', 'cat-old', 'cat-drink'),
      ]),
      isEmpty,
    );
  });

  test('BR-14: khác dấu và hoa thường vẫn là cùng một cửa hàng', () {
    final suggestions = suggester.suggest([
      edit('e1', 'Phở 24', 'cat-old', 'cat-food'),
      edit('e2', 'PHO 24', 'cat-other', 'cat-food'),
    ]);
    expect(suggestions, hasLength(1));
    expect(suggestions.single.count, 2);
    expect(suggestions.single.merchant, 'Phở 24');
  });

  test('BR-14: đổi danh mục nhưng giá trị không đổi thì bỏ qua', () {
    expect(
      suggester.suggest([
        edit('e1', 'Pho 24', 'cat-food', 'cat-food'),
        edit('e2', 'Pho 24', 'cat-food', 'cat-food'),
      ]),
      isEmpty,
    );
  });

  test('BR-14: cùng một sự kiện sửa chỉ tính một lần', () {
    expect(
      suggester.suggest([
        edit('e1', 'Pho 24', 'cat-old', 'cat-food'),
        edit('e1', 'Pho 24', 'cat-old', 'cat-food'),
      ]),
      isEmpty,
    );
  });

  test('BR-14: cùng ví thì gợi ý gắn ví, khác ví thì gợi ý chung', () {
    final scoped = suggester.suggest([
      edit('e1', 'Pho 24', 'cat-old', 'cat-food', walletId: 'w1'),
      edit('e2', 'Pho 24', 'cat-old', 'cat-food', walletId: 'w1'),
    ]);
    expect(scoped.single.walletId, 'w1');

    final global = suggester.suggest([
      edit('e1', 'Pho 24', 'cat-old', 'cat-food', walletId: 'w1'),
      edit('e2', 'Pho 24', 'cat-old', 'cat-food', walletId: 'w2'),
    ]);
    expect(global.single.walletId, isNull);
  });
}
