import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

import 'dashboard_summary.dart';

DateTime _defaultToLocal(DateTime utc) => utc.toLocal();

/// Thống kê chi theo danh mục trong một tháng cụ thể (FR-RPT-02).
///
/// Dùng cho màn hình thống kê/drill-down của dashboard; tổng chi của tháng này
/// sẽ tiếp tục phục vụ tính toán ngân sách (FR-BUD-01/02). Use case thuần —
/// nhận danh sách giao dịch đã lọc ở ranh giới data, không qua DB.
class MonthlyCategoryStats {
  const MonthlyCategoryStats({this.toLocal = _defaultToLocal});

  /// Chuyển thời gian UTC trong DB sang lịch địa phương (BR-03/BR-10).
  /// Mặc định là múi giờ máy; test có thể tiêm offset cố định để không phụ
  /// thuộc vào máy chạy test.
  final DateTime Function(DateTime utc) toLocal;

  /// Nhóm chi (expense) theo danh mục trong tháng dương lịch [year]/[month].
  ///
  /// `occurredAt` lưu UTC (BR-03) nên phải đổi sang giờ địa phương trước khi
  /// lấy tháng (BR-10); giao dịch thu (income) và chuyển tiền (FR-TXN-05)
  /// không vào thống kê chi. Bỏ qua giao dịch đã xoá mềm (BR-06). Kết quả sắp
  /// giảm theo tổng chi.
  List<CategorySpending> expensesByCategory({
    required List<Transaction> transactions,
    List<Category> categories = const <Category>[],
    required int year,
    required int month,
  }) {
    final totalsByCategory = <String, int>{};
    final namesByCategoryId = <String, String>{};
    for (final category in categories) {
      if (category.deletedAt != null) continue;
      namesByCategoryId[category.id] = category.name;
    }
    for (final txn in transactions) {
      if (txn.deletedAt != null) continue;
      if (txn.type != TxnType.expense) continue;
      final localOccurredAt = toLocal(txn.occurredAt);
      if (localOccurredAt.year != year || localOccurredAt.month != month) {
        continue;
      }
      final categoryId = txn.categoryId ?? uncategorizedCategoryId;
      totalsByCategory[categoryId] =
          (totalsByCategory[categoryId] ?? 0) + txn.amount;
    }

    final spendingByCategory =
        totalsByCategory.entries
            .map(
              (e) => CategorySpending(
                categoryId: e.key,
                categoryName:
                    namesByCategoryId[e.key] ?? uncategorizedCategoryName,
                total: e.value,
              ),
            )
            .toList(growable: false)
          ..sort((a, b) => b.total.compareTo(a.total));

    return spendingByCategory;
  }
}
