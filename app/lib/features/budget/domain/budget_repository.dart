import 'package:smartledger/core/result.dart';

import 'budget.dart';

/// Kho ngân sách — data layer hiện thực, trả `Result` (§6.4 luật 2).
abstract interface class BudgetRepository {
  /// Tạo ngân sách tháng/tổng/danh mục, sinh UUID v7 (FR-BUD-01).
  Future<Result<BudgetView>> create(BudgetInput input);

  /// Danh sách ngân sách; mặc định bỏ dòng xoá mềm (BR-06).
  /// [includeArchived] = true thì gồm cả dòng đã xoá mềm.
  Future<Result<List<BudgetView>>> list({bool includeArchived = false});

  /// Tra theo id — `Success(null)` khi không có hoặc đã xoá mềm.
  Future<Result<BudgetView?>> byId(String id);

  /// Sửa hạn mức/tháng/danh mục của ngân sách (FR-BUD-01).
  Future<Result<BudgetView>> update(String id, BudgetInput input);

  /// Xoá mềm: đặt `deleted_at`, dòng vẫn còn để đồng bộ (BR-06).
  Future<Result<void>> softDelete(String id);
}
