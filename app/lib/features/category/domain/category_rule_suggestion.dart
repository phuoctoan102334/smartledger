import 'category_rule.dart';
import 'category_text.dart';

/// Một lần người dùng sửa danh mục cho một cửa hàng (BR-14).
///
/// [eventId] là khoá của sự kiện trong `ai_events` — tránh đếm trùng một lần
/// sửa khi đọc lại nhật ký. Dart thuần, không chạm DB.
class CategoryEditObservation {
  const CategoryEditObservation({
    required this.eventId,
    required this.merchant,
    required this.categoryId,
    this.previousCategoryId,
    this.walletId,
  });

  final String eventId;
  final String merchant;
  final String categoryId;
  final String? previousCategoryId;
  final String? walletId;

  /// Chỉ tính khi danh mục thực sự đổi.
  bool get isActualChange => previousCategoryId != categoryId;
}

/// Đề xuất quy tắc — tồn tại trong bộ nhớ, CHƯA được ghi vào `category_rules`
/// (BR-14: app chỉ đề xuất, không tự tạo âm thầm).
class CategoryRuleSuggestion {
  const CategoryRuleSuggestion({
    required this.merchant,
    required this.categoryId,
    required this.count,
    this.walletId,
  });

  final String merchant;
  final String categoryId;
  final int count;
  final String? walletId;

  @override
  bool operator ==(Object other) =>
      other is CategoryRuleSuggestion &&
      other.merchant == merchant &&
      other.categoryId == categoryId &&
      other.count == count &&
      other.walletId == walletId;

  @override
  int get hashCode => Object.hash(merchant, categoryId, count, walletId);

  /// Dùng khi người dùng bấm đồng ý: lúc đó mới tạo rule, với `origin = user`
  /// để [CategoryResolver] áp dụng. Bản thân đề xuất không ghi vào CSDL.
  CategoryRuleInput toInput() => CategoryRuleInput(
    pattern: merchant,
    matchType: RuleMatchType.exact,
    categoryId: categoryId,
    walletId: walletId,
    origin: RuleOrigin.user,
  );
}

class _Bucket {
  _Bucket({required this.merchant, required this.categoryId});

  final String merchant;
  final String categoryId;
  final eventIds = <String>{};
  final wallets = <String?>{};
}

/// Nhóm các lần sửa danh mục theo cửa hàng (BR-14).
///
/// Đề xuất chỉ khi cùng một cửa hàng được sửa tới [minCorrections] lần về
/// **cùng một** danh mục. Nếu cửa hàng đó được sửa về nhiều danh mục khác
/// nhau thì bỏ qua — không đoán. Không có trạng thái, không ghi DB.
class CategoryRuleSuggester {
  const CategoryRuleSuggester();

  static const minCorrections = 2;

  List<CategoryRuleSuggestion> suggest(
    List<CategoryEditObservation> observations,
  ) {
    final seenEvents = <String>{};
    final byMerchant = <String, Map<String, _Bucket>>{};

    for (final observation in observations) {
      if (!observation.isActualChange) continue;
      final merchant = observation.merchant.trim();
      final categoryId = observation.categoryId.trim();
      if (merchant.isEmpty || categoryId.isEmpty) continue;
      if (!seenEvents.add(observation.eventId)) continue;

      final merchantKey = foldCategoryText(merchant);
      final byCategory = byMerchant.putIfAbsent(
        merchantKey,
        () => <String, _Bucket>{},
      );
      final bucket = byCategory.putIfAbsent(
        categoryId,
        () => _Bucket(merchant: merchant, categoryId: categoryId),
      );
      bucket.eventIds.add(observation.eventId);
      bucket.wallets.add(observation.walletId);
    }

    final suggestions = <CategoryRuleSuggestion>[];
    for (final byCategory in byMerchant.values) {
      final winners = byCategory.values
          .where((bucket) => bucket.eventIds.length >= minCorrections)
          .toList();
      // Nhiều danh mục cùng đạt ngưỡng → mâu thuẫn, không đề xuất.
      if (winners.length != 1) continue;
      final winner = winners.first;
      final wallets = winner.wallets.whereType<String>().toSet();
      final walletId =
          winner.wallets.length == 1 && wallets.length == 1
              ? wallets.first
              : null;
      suggestions.add(
        CategoryRuleSuggestion(
          merchant: winner.merchant,
          categoryId: winner.categoryId,
          count: winner.eventIds.length,
          walletId: walletId,
        ),
      );
    }

    suggestions.sort(
      (a, b) => foldCategoryText(a.merchant).compareTo(
        foldCategoryText(b.merchant),
      ),
    );
    return suggestions;
  }
}
