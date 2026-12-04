/// Loại danh mục — đúng giá trị cột `kind` (§8.3).
enum CategoryKind {
  income,
  expense,
  both;

  String get dbValue => name;

  static CategoryKind fromDb(String value) => CategoryKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => throw FormatException('Loại danh mục không hợp lệ: $value'),
  );
}

/// Danh mục (bảng `categories`) — entity bất biến, thuần Dart (§6.4 luật 1).
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.kind,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.icon,
    this.color,
    this.parentId,
    this.isDefault = false,
    this.isHidden = false,
    this.deletedAt,
    this.syncStatus = 0,
    this.deviceId,
  });

  final String id;
  final String name;
  final CategoryKind kind;
  final String? icon;
  final String? color;
  final String? parentId;

  /// true = một trong 11 danh mục mặc định (FR-CAT-01) — không sửa/xoá được.
  final bool isDefault;
  final bool isHidden;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final int syncStatus;
  final String? deviceId;
}

/// Đầu vào tạo/sửa danh mục tuỳ chỉnh (FR-CAT-01).
class CategoryInput {
  const CategoryInput({
    required this.name,
    required this.kind,
    this.icon,
    this.color,
    this.parentId,
    this.sortOrder = 0,
  });

  final String name;
  final CategoryKind kind;
  final String? icon;
  final String? color;
  final String? parentId;
  final int sortOrder;

  /// Trả về thông báo lỗi đầu tiên, hoặc null nếu hợp lệ.
  String? validate() {
    if (name.trim().isEmpty) return 'Tên danh mục không được để trống.';
    return null;
  }
}
