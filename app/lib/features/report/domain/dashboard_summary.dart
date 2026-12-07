import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Nhóm ổn định cho chi tiêu không có `categoryId` (FR-RPT-01/02) — để tổng chi
/// theo danh mục luôn khớp tổng chi, kể cả giao dịch chưa phân loại.
const String uncategorizedCategoryId = '__uncategorized__';

/// Tên hiển thị mặc định của nhóm chưa phân loại; tầng presentation có thể
/// bản địa hoá sau (§6.4), domain giữ hằng số nên không import ARB/Flutter.
const String uncategorizedCategoryName = 'Không phân loại';

/// Một nhóm chi tiêu theo danh mục (FR-RPT-01): mã danh mục, tên hiển thị và
/// tổng tiền theo nhóm — tất cả ở đơn vị đồng (BR-02, `int`, không qua số thực).
class CategorySpending {
  const CategorySpending({
    required this.categoryId,
    required this.categoryName,
    required this.total,
  });

  final String categoryId;
  final String categoryName;

  final int total;
}

/// Tổng hợp Bảng điều khiển (FR-RPT-01): số dư tích lũy, chi theo danh mục,
/// giao dịch gần đây.
///
/// Use case thuần — nhận danh sách giao dịch + danh mục **đã lọc ở ranh giới
/// data** (repository trả về) thay vì gọi repository trực tiếp, để test có thể
/// nạp dữ liệu in-memory. Không import Flutter/Drift/Provider.
class DashboardSummary {
  const DashboardSummary({this.recentLimit = 10});

  /// Số giao dịch gần nhất hiển thị trên dashboard (FR-RPT-01: mặc định 10).
  final int recentLimit;

  /// Tổng hợp dashboard từ tập giao dịch (FR-RPT-01).
  ///
  /// Chỉ tính giao dịch chưa xoá mềm (BR-06); chuyển tiền (FR-TXN-05) chỉ di
  /// chuyển tiền giữa các ví nên không vào dư/chi. Tiền luôn `int` đồng (BR-02).
  DashboardSummaryResult call({
    required List<Transaction> transactions,
    List<Category> categories = const <Category>[],
    int initialBalance = 0,
  }) {
    final active = transactions
        .where((t) => t.deletedAt == null)
        .toList(growable: false);

    var netBalance = initialBalance;
    final totalsByCategory = <String, int>{};
    final namesByCategoryId = <String, String>{};
    for (final category in categories) {
      if (category.deletedAt != null) continue;
      namesByCategoryId[category.id] = category.name;
    }
    for (final txn in active) {
      if (txn.type == TxnType.income) {
        netBalance += txn.amount;
      } else if (txn.type == TxnType.expense) {
        netBalance -= txn.amount;
        final categoryId = txn.categoryId ?? uncategorizedCategoryId;
        totalsByCategory[categoryId] =
            (totalsByCategory[categoryId] ?? 0) + txn.amount;
      }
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

    final sortedTransactions = [...active]
      ..sort((a, b) {
        final byOccurredAt = b.occurredAt.compareTo(a.occurredAt);
        if (byOccurredAt != 0) return byOccurredAt;
        return b.createdAt.compareTo(a.createdAt);
      });
    final recentTransactions = sortedTransactions
        .take(recentLimit)
        .toList(growable: false);

    return DashboardSummaryResult(
      netBalance: netBalance,
      spendingByCategory: spendingByCategory,
      recentTransactions: recentTransactions,
    );
  }
}

/// Kết quả tổng hợp dashboard (FR-RPT-01).
class DashboardSummaryResult {
  const DashboardSummaryResult({
    required this.netBalance,
    required this.spendingByCategory,
    required this.recentTransactions,
  });

  /// Số dư tích lũy trong phạm vi giao dịch đã cho: thu − chi (BR-02 — `int`).
  final int netBalance;

  final List<CategorySpending> spendingByCategory;

  final List<Transaction> recentTransactions;
}
