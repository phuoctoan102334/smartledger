import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/report/domain/dashboard_summary.dart';
import 'package:smartledger/features/report/domain/monthly_category_stats.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// FR-RPT-01/02: tổng hợp dashboard + thống kê chi theo danh mục trong tháng.
///
/// Use case nhận **danh sách giao dịch thuần** (đã lọc ở ranh giới data) nên test
/// nạp thẳng dữ liệu in-memory — không qua Drift/DB. Tiền là `int` đồng (BR-02),
/// thời gian là `DateTime` cố định (BR-03) — không gọi `DateTime.now()`.
void main() {
  final createdAt = DateTime.utc(2026, 12, 1, 0, 0);

  final categories = <Category>[
    Category(
      id: 'cat-food',
      name: 'Ăn uống',
      kind: CategoryKind.expense,
      sortOrder: 1,
      createdAt: createdAt,
      updatedAt: createdAt,
    ),
    Category(
      id: 'cat-transport',
      name: 'Đi lại',
      kind: CategoryKind.expense,
      sortOrder: 2,
      createdAt: createdAt,
      updatedAt: createdAt,
    ),
    Category(
      id: 'cat-income',
      name: 'Thu nhập',
      kind: CategoryKind.income,
      sortOrder: 3,
      createdAt: createdAt,
      updatedAt: createdAt,
    ),
  ];

  Transaction txn({
    required String id,
    required TxnType type,
    required int amount,
    required DateTime occurredAt,
    String? categoryId,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    String? transferWalletId,
  }) {
    return Transaction(
      id: id,
      walletId: 'wallet-1',
      type: type,
      amount: amount,
      occurredAt: occurredAt,
      createdAt: createdAt ?? occurredAt,
      updatedAt: updatedAt ?? occurredAt,
      categoryId: categoryId,
      transferWalletId: transferWalletId,
      source: 'manual',
      deletedAt: deletedAt,
    );
  }

  group('FR-RPT-01: DashboardSummary', () {
    final summary = const DashboardSummary();

    test(
      'FR-RPT-01: số dư tăng lên = thu - chi, số tiền là int đồng (BR-02)',
      () {
        final result = summary.call(
          transactions: [
            txn(
              id: 'txn-income',
              type: TxnType.income,
              amount: 100000,
              occurredAt: DateTime.utc(2026, 12, 2, 9),
            ),
            txn(
              id: 'txn-food',
              type: TxnType.expense,
              amount: 30000,
              occurredAt: DateTime.utc(2026, 12, 5, 21),
              categoryId: 'cat-food',
            ),
          ],
          categories: categories,
        );

        expect(result.netBalance, 70000);
      },
    );

    test('FR-RPT-01: cộng số dư ban đầu của ví vào số dư tích lũy (BR-12)', () {
      final result = summary.call(
        transactions: [
          txn(
            id: 'txn-income',
            type: TxnType.income,
            amount: 100000,
            occurredAt: DateTime.utc(2026, 12, 2, 9),
          ),
          txn(
            id: 'txn-food',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 12, 5, 21),
            categoryId: 'cat-food',
          ),
        ],
        categories: categories,
        initialBalance: 500000,
      );

      expect(result.netBalance, 570000);
    });

    test(
      'FR-RPT-01: chi qua danh mục được gom (id + ten + tong) sap xep giam dan',
      () {
        final result = summary.call(
          transactions: [
            txn(
              id: 'txn-food-1',
              type: TxnType.expense,
              amount: 45000,
              occurredAt: DateTime.utc(2026, 12, 3, 8),
              categoryId: 'cat-food',
            ),
            txn(
              id: 'txn-food-2',
              type: TxnType.expense,
              amount: 20000,
              occurredAt: DateTime.utc(2026, 12, 4, 8),
              categoryId: 'cat-food',
            ),
            txn(
              id: 'txn-transport',
              type: TxnType.expense,
              amount: 12000,
              occurredAt: DateTime.utc(2026, 12, 5, 8),
              categoryId: 'cat-transport',
            ),
          ],
          categories: categories,
        );

        expect(result.spendingByCategory, hasLength(2));
        expect(result.spendingByCategory.first.categoryId, 'cat-food');
        expect(result.spendingByCategory.first.categoryName, 'Ăn uống');
        expect(result.spendingByCategory.first.total, 65000);
        expect(result.spendingByCategory.last.categoryId, 'cat-transport');
        expect(result.spendingByCategory.last.total, 12000);
      },
    );

    test('FR-RPT-01: chi nhieu chi nhu nuoi thi du am', () {
      final result = summary.call(
        transactions: [
          txn(
            id: 'txn-food',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 12, 5, 21),
            categoryId: 'cat-food',
          ),
        ],
        categories: categories,
      );

      expect(result.netBalance, -30000);
    });

    test(
      'FR-RPT-01: giao dich gan nhat duoc sap xep giam dan, gioi han so luong',
      () {
        final result = const DashboardSummary(recentLimit: 2).call(
          transactions: [
            txn(
              id: 'txn-old',
              type: TxnType.expense,
              amount: 1000,
              occurredAt: DateTime.utc(2026, 12, 1, 8),
              categoryId: 'cat-food',
            ),
            txn(
              id: 'txn-new',
              type: TxnType.expense,
              amount: 2000,
              occurredAt: DateTime.utc(2026, 12, 3, 8),
              categoryId: 'cat-food',
            ),
            txn(
              id: 'txn-mid',
              type: TxnType.expense,
              amount: 3000,
              occurredAt: DateTime.utc(2026, 12, 2, 8),
              categoryId: 'cat-food',
            ),
          ],
          categories: const <Category>[],
        );

        expect(result.recentTransactions.map((t) => t.id), [
          'txn-new',
          'txn-mid',
        ]);
        expect(result.recentTransactions, hasLength(2));
      },
    );

    test('FR-RPT-01: bo giao dich da xoa mo (BR-06) khi tong hop', () {
      final result = summary.call(
        transactions: [
          txn(
            id: 'txn-food',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 12, 5, 21),
            categoryId: 'cat-food',
          ),
          txn(
            id: 'txn-deleted',
            type: TxnType.expense,
            amount: 90000,
            occurredAt: DateTime.utc(2026, 12, 6, 8),
            categoryId: 'cat-food',
            deletedAt: DateTime.utc(2026, 12, 6, 9),
          ),
        ],
        categories: categories,
      );

      expect(result.netBalance, -30000);
      expect(result.recentTransactions.map((t) => t.id), ['txn-food']);
    });

    test('FR-RPT-01: chuyen tien khong pha vao so du / chi danh muc', () {
      final result = summary.call(
        transactions: [
          txn(
            id: 'txn-transfer',
            type: TxnType.transfer,
            amount: 5000,
            occurredAt: DateTime.utc(2026, 12, 5, 8),
            categoryId: 'cat-food',
            transferWalletId: 'wallet-2',
          ),
        ],
        categories: categories,
      );

      expect(result.netBalance, 0);
      expect(result.spendingByCategory, isEmpty);
      expect(result.recentTransactions.map((t) => t.id), ['txn-transfer']);
    });

    test(
      'FR-RPT-01: chi không có danh mục vào nhóm __uncategorized__, tổng khớp tổng chi',
      () {
        final result = summary.call(
          transactions: [
            txn(
              id: 'txn-food',
              type: TxnType.expense,
              amount: 30000,
              occurredAt: DateTime.utc(2026, 12, 3, 8),
              categoryId: 'cat-food',
            ),
            txn(
              id: 'txn-no-category',
              type: TxnType.expense,
              amount: 25000,
              occurredAt: DateTime.utc(2026, 12, 4, 8),
            ),
            txn(
              id: 'txn-income',
              type: TxnType.income,
              amount: 100000,
              occurredAt: DateTime.utc(2026, 12, 2, 8),
            ),
          ],
          categories: categories,
        );

        final uncategorized = result.spendingByCategory.firstWhere(
          (e) => e.categoryId == uncategorizedCategoryId,
        );
        expect(uncategorized.categoryName, uncategorizedCategoryName);
        expect(uncategorized.total, 25000);
        expect(result.netBalance, 45000);
        expect(
          result.spendingByCategory.fold<int>(0, (sum, e) => sum + e.total),
          55000,
        );
      },
    );

    test('FR-RPT-01: bỏ danh mục xoá mềm khi lấy tên (BR-06)', () {
      final categoriesWithDeleted = <Category>[
        ...categories.where((c) => c.id != 'cat-food'),
        Category(
          id: 'cat-food',
          name: 'Danh mục đã xoá',
          kind: CategoryKind.expense,
          sortOrder: 9,
          createdAt: createdAt,
          updatedAt: createdAt,
          deletedAt: DateTime.utc(2026, 12, 6, 9),
        ),
      ];
      final result = summary.call(
        transactions: [
          txn(
            id: 'txn-food',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 12, 5, 21),
            categoryId: 'cat-food',
          ),
        ],
        categories: categoriesWithDeleted,
      );

      expect(result.spendingByCategory.single.categoryId, 'cat-food');
      expect(
        result.spendingByCategory.single.categoryName,
        uncategorizedCategoryName,
      );
    });
  });

  group('FR-RPT-02: MonthlyCategoryStats', () {
    final stats = const MonthlyCategoryStats();

    test('FR-RPT-02: thong ke chi theo danh muc trong thang 2026-12', () {
      final spending = stats.expensesByCategory(
        transactions: [
          txn(
            id: 'txn-nov',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 11, 10, 8),
            categoryId: 'cat-food',
          ),
          txn(
            id: 'txn-dec-food',
            type: TxnType.expense,
            amount: 15000,
            occurredAt: DateTime.utc(2026, 12, 1, 8),
            categoryId: 'cat-food',
          ),
          txn(
            id: 'txn-dec-food-2',
            type: TxnType.expense,
            amount: 45000,
            occurredAt: DateTime.utc(2026, 12, 20, 8),
            categoryId: 'cat-food',
          ),
          txn(
            id: 'txn-dec-transport',
            type: TxnType.expense,
            amount: 20000,
            occurredAt: DateTime.utc(2026, 12, 21, 8),
            categoryId: 'cat-transport',
          ),
          txn(
            id: 'txn-dec-transport-2',
            type: TxnType.expense,
            amount: 25000,
            occurredAt: DateTime.utc(2026, 12, 25, 8),
            categoryId: 'cat-transport',
          ),
        ],
        categories: categories,
        year: 2026,
        month: 12,
      );

      expect(spending, hasLength(2));
      expect(spending.first.categoryId, 'cat-food');
      expect(spending.first.categoryName, 'Ăn uống');
      expect(spending.first.total, 60000);
      expect(spending.last.categoryId, 'cat-transport');
      expect(spending.last.total, 45000);
    });

    test('FR-RPT-02: thang khong co giao dich chi -> danh sach rong', () {
      final spending = stats.expensesByCategory(
        transactions: [
          txn(
            id: 'txn-nov',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 11, 10, 8),
            categoryId: 'cat-food',
          ),
          txn(
            id: 'txn-income',
            type: TxnType.income,
            amount: 500000,
            occurredAt: DateTime.utc(2026, 12, 2, 8),
          ),
        ],
        categories: categories,
        year: 2026,
        month: 12,
      );

      // Chỉ tính chi (expense); tháng 12 chỉ có thu nhập -> không có nhóm chi.
      expect(spending, isEmpty);
    });

    test(
      'FR-RPT-02: gom chi theo tháng lịch địa phương, không phải tháng UTC (BR-03/BR-10)',
      () {
        // Tiêm offset UTC+7 cố định để test không phụ thuộc múi giờ máy.
        // 2026-11-30 17:30 UTC = 2026-12-01 00:30 giờ địa phương.
        final statsUtc7 = MonthlyCategoryStats(
          toLocal: (utc) => utc.toUtc().add(const Duration(hours: 7)),
        );
        final transactions = [
          txn(
            id: 'txn-local-dec',
            type: TxnType.expense,
            amount: 45000,
            occurredAt: DateTime.utc(2026, 11, 30, 17, 30),
            categoryId: 'cat-food',
          ),
          txn(
            id: 'txn-nov',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 11, 10, 8),
            categoryId: 'cat-transport',
          ),
        ];

        final december = statsUtc7.expensesByCategory(
          transactions: transactions,
          categories: categories,
          year: 2026,
          month: 12,
        );
        expect(december.map((e) => e.categoryId), ['cat-food']);
        expect(december.single.total, 45000);

        final november = statsUtc7.expensesByCategory(
          transactions: transactions,
          categories: categories,
          year: 2026,
          month: 11,
        );
        expect(november.map((e) => e.categoryId), ['cat-transport']);
        expect(november.single.total, 30000);
      },
    );

    test(
      'FR-RPT-02: chi không có danh mục vào nhóm __uncategorized__, tổng khớp tổng chi',
      () {
        final spending = stats.expensesByCategory(
          transactions: [
            txn(
              id: 'txn-food',
              type: TxnType.expense,
              amount: 15000,
              occurredAt: DateTime.utc(2026, 12, 3, 8),
              categoryId: 'cat-food',
            ),
            txn(
              id: 'txn-no-category',
              type: TxnType.expense,
              amount: 25000,
              occurredAt: DateTime.utc(2026, 12, 4, 8),
            ),
          ],
          categories: categories,
          year: 2026,
          month: 12,
        );

        final uncategorized = spending.firstWhere(
          (e) => e.categoryId == uncategorizedCategoryId,
        );
        expect(uncategorized.categoryName, uncategorizedCategoryName);
        expect(uncategorized.total, 25000);
        expect(spending.fold<int>(0, (sum, e) => sum + e.total), 40000);
      },
    );

    test('FR-RPT-02: bỏ danh mục xoá mềm khi lấy tên (BR-06)', () {
      final categoriesWithDeleted = <Category>[
        ...categories.where((c) => c.id != 'cat-food'),
        Category(
          id: 'cat-food',
          name: 'Danh mục đã xoá',
          kind: CategoryKind.expense,
          sortOrder: 9,
          createdAt: createdAt,
          updatedAt: createdAt,
          deletedAt: DateTime.utc(2026, 12, 6, 9),
        ),
      ];
      final spending = stats.expensesByCategory(
        transactions: [
          txn(
            id: 'txn-food',
            type: TxnType.expense,
            amount: 30000,
            occurredAt: DateTime.utc(2026, 12, 5, 8),
            categoryId: 'cat-food',
          ),
        ],
        categories: categoriesWithDeleted,
        year: 2026,
        month: 12,
      );

      expect(spending.single.categoryId, 'cat-food');
      expect(spending.single.categoryName, uncategorizedCategoryName);
    });
  });
}
