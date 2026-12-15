import 'package:smartledger/core/result.dart';

import 'category.dart';
import 'category_rule.dart';
import 'category_rule_suggestion.dart';

/// Kho dữ liệu danh mục — data layer hiện thực, trả `Result` (§6.4 luật 2).
///
/// 11 danh mục mặc định do CSDL seed khi tạo mới (FR-CAT-01): repository chỉ
/// nhận tạo/sửa/ẩn/xoá danh mục tuỳ chỉnh; danh mục mặc định chỉ ẩn/hiện được.
abstract interface class CategoryRepository {
  /// Tạo danh mục tuỳ chỉnh, sinh UUID v7.
  Future<Result<Category>> create(CategoryInput input);

  /// Sửa danh mục tuỳ chỉnh — mặc định từ chối (FR-CAT-01).
  Future<Result<Category>> update(String id, CategoryInput input);

  /// Ẩn/hiện danh mục (FR-CAT-01) — áp dụng cho cả mặc định và tuỳ chỉnh.
  Future<Result<void>> setHidden(String id, bool hidden);

  /// Xoá mềm danh mục tuỳ chỉnh (BR-06) — mặc định từ chối.
  Future<Result<void>> softDelete(String id);

  /// Danh sách chưa xoá, tăng dần theo thứ tự hiển thị.
  Future<Result<List<Category>>> list({bool includeHidden = false});

  /// Quy tắc gán danh mục (FR-CAT-02/BR-08) — ưu tiên cao nhất đi trước.
  Future<Result<List<CategoryRule>>> listRules();

  Future<Result<CategoryRule>> createRule(CategoryRuleInput input);

  Future<Result<void>> deleteRule(String id);

  /// BR-14: đề xuất quy tắc từ các lần người dùng sửa danh mục lặp lại.
  /// CHỈ ĐỌC nhật ký/sản phẩm — không ghi vào `category_rules`; quy tắc chỉ
  /// được tạo khi người dùng chấp nhận đề xuất.
  Future<Result<List<CategoryRuleSuggestion>>> ruleSuggestions();
}
