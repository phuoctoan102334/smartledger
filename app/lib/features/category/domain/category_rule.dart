/// Quy tắc gán danh mục theo cửa hàng/ghi chú (FR-CAT-02, BR-08).
/// Domain thuần Dart — không import Flutter hay Drift (§6.4 luật 1).
enum RuleMatchType { exact, contains, regex }

enum RuleOrigin { user, suggested }

extension RuleMatchTypeX on RuleMatchType {
  String get dbValue => name;

  static RuleMatchType fromDb(String value) =>
      RuleMatchType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => RuleMatchType.contains,
      );
}

extension RuleOriginX on RuleOrigin {
  String get dbValue => name;

  static RuleOrigin fromDb(String value) => RuleOrigin.values.firstWhere(
    (e) => e.dbValue == value,
    orElse: () => RuleOrigin.user,
  );
}

class CategoryRuleInput {
  const CategoryRuleInput({
    required this.pattern,
    required this.matchType,
    required this.categoryId,
    this.walletId,
    this.priority = 0,
    this.origin = RuleOrigin.user,
  });

  final String pattern;
  final RuleMatchType matchType;
  final String categoryId;
  final String? walletId;
  final int priority;
  final RuleOrigin origin;

  String? validate() {
    if (pattern.trim().isEmpty) return 'Mẫu quy tắc không được trống.';
    if (categoryId.trim().isEmpty) return 'Chưa chọn danh mục.';
    if (matchType == RuleMatchType.regex) {
      try {
        RegExp(pattern);
      } catch (_) {
        return 'Biểu thức chính quy không hợp lệ.';
      }
    }
    return null;
  }
}

class CategoryRule {
  const CategoryRule({
    required this.id,
    required this.pattern,
    required this.matchType,
    required this.categoryId,
    required this.walletId,
    required this.priority,
    required this.origin,
    required this.hitCount,
  });

  final String id;
  final String pattern;
  final RuleMatchType matchType;
  final String categoryId;
  final String? walletId;
  final int priority;
  final RuleOrigin origin;
  final int hitCount;
}
