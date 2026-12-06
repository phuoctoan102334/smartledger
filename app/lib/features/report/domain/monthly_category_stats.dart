import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

import 'dashboard_summary.dart';

/// Thống kê chi theo danh mục trong một tháng cụ thể (FR-RPT-02).
///
/// Dùng cho màn hình thống kê/drill-down của dashboard; tổng chi của tháng này
/// sẽ tiếp tục phục vụ tính toán ngân sách (FR-BUD-01/02). Use case thuần —
/// nhận danh sách giao dịch đã lọc ở ranh giới data, không qua DB.
class MonthlyCategoryStats {
  const MonthlyCategoryStats();

  /// Nhóm chi (expense) theo danh mục trong tháng [year]/[month].
  ///
  /// Chỉ xét tháng được chỉ định (cùng múi giờ UTC — BR-03); giao dịch thu
  /// (income) và chuyển tiền (FR-TXN-05) không vào thống kê chi. Bỏ qua giao
  /// dịch đã xoá mềm (BR-06). Kết quả sắp giảm theo tổng chi.
  List<CategorySpending> expensesByCategory({
    required List<Transaction> transactions,
    List<Category> categories = const <Category>[],
    required int year,
    required int month,
  }) {
    final totalsByCategory = <String, int>{};
    final namesByCategoryId = <String, String>{};
    for (final category in categories) {
      namesByCategoryId[category.id] = category.name;
    }
    for (final txn in transactions) {
      if (txn.deletedAt != null) continue;
      if (txn.type != TxnType.expense) continue;
      if (txn.categoryId == null) continue;
      if (txn.occurredAt.year != year || txn.occurredAt.month != month) {
        continue;
      }
      totalsByCategory[txn.categoryId!] =
          (totalsByCategory[txn.categoryId!] ?? 0) + txn.amount;
    }

    final spendingByCategory =
        totalsByCategory.entries
            .map(
              (e) => CategorySpending(
                categoryId: e.key,
                categoryName: namesByCategoryId[e.key] ?? 'Không phân loại',
                total: e.value,
              ),
            )
            .toList(growable: false)
          ..sort((a, b) => b.total.compareTo(a.total));

    return spendingByCategory;
  }
}
