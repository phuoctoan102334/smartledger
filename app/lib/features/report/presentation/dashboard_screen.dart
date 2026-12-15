import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/report/domain/dashboard_summary.dart';
import 'package:smartledger/features/report/domain/monthly_category_stats.dart';
import 'package:smartledger/features/report/domain/monthly_trend.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import 'report_formatters.dart';

/// Dữ liệu dashboard đã tải đủ — tải một lần để lỗi danh mục/ví không bị nuốt
/// và không hiển thị nhầm "Không phân loại" (review M3.4).
class _DashboardData {
  const _DashboardData({
    required this.transactions,
    required this.categories,
    required this.wallets,
  });

  final List<Transaction> transactions;
  final List<Category> categories;
  final List<Wallet> wallets;

  /// Số dư ban đầu của các ví đang hoạt động (BR-12) — cộng vào số dư tích lũy.
  int get initialBalance =>
      wallets.fold<int>(0, (sum, wallet) => sum + wallet.initialBalance);
}

/// Bảng điều khiển FR-RPT-01: số dư tích lũy, chi theo danh mục tháng này và
/// giao dịch gần đây. Bấm một danh mục mở drill-down FR-RPT-02.
///
/// Tầng trình bày chỉ đọc qua provider, mọi phép cộng nằm ở use case domain
/// ([DashboardSummary], [MonthlyCategoryStats]); tiền là `int` đồng (BR-02).
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late Future<Result<_DashboardData>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Result<_DashboardData>> _load() async {
    final txnResult = await ref.read(transactionRepositoryProvider).list();
    final List<Transaction> transactions;
    switch (txnResult) {
      case Success(:final value):
        transactions = value;
      case Failure(:final code, :final message, :final cause):
        return Failure(code, message, cause);
    }

    final categoryResult = await ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
    final List<Category> categories;
    switch (categoryResult) {
      case Success(:final value):
        categories = value;
      case Failure(:final code, :final message, :final cause):
        return Failure(code, message, cause);
    }

    final walletResult = await ref.read(walletRepositoryProvider).list();
    final List<Wallet> wallets;
    switch (walletResult) {
      case Success(:final value):
        wallets = value;
      case Failure(:final code, :final message, :final cause):
        return Failure(code, message, cause);
    }

    return Success(
      _DashboardData(
        transactions: transactions,
        categories: categories,
        wallets: wallets,
      ),
    );
  }

  void _reload() {
    _future = _load();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionRevisionProvider, (previous, next) {
      if (previous != next) _reload();
    });
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.dashboardTitle),
        actions: [
          IconButton(
            key: const Key('dashboard-budgets'),
            tooltip: l10n.navBudgets,
            icon: const Icon(Icons.savings_outlined),
            onPressed: () => context.push('/budgets'),
          ),
        ],
      ),
      body: FutureBuilder<Result<_DashboardData>>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(key: Key('dashboard-loading')),
            );
          }
          return switch (data) {
            Success(:final value) => _buildDashboard(context, l10n, value),
            Failure(:final message) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message ?? l10n.loadError),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('dashboard-retry'),
                    onPressed: _reload,
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            ),
          };
        },
      ),
    );
  }

  Widget _buildDashboard(
    BuildContext context,
    AppLocalizations l10n,
    _DashboardData data,
  ) {
    final now = ref.read(clockProvider).now().toLocal();
    final summary = const DashboardSummary().call(
      transactions: data.transactions,
      categories: data.categories,
      initialBalance: data.initialBalance,
    );
    final monthly = const MonthlyCategoryStats().expensesByCategory(
      transactions: data.transactions,
      categories: data.categories,
      year: now.year,
      month: now.month,
    );
    final categoryNames = {for (final c in data.categories) c.id: c.name};
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _netBalanceCard(context, l10n, summary.netBalance),
        _sectionHeader(context, l10n.dashboardSpendingByCategory),
        if (monthly.isEmpty)
          _emptyNote(
            l10n.dashboardEmptySpending,
            const Key('dashboard-empty-spending'),
          )
        else
          for (final item in monthly) _categoryTile(context, item, month),
        _sectionHeader(context, l10n.dashboardRecentTransactions),
        if (summary.recentTransactions.isEmpty)
          _emptyNote(
            l10n.dashboardEmptyRecent,
            const Key('dashboard-empty-recent'),
          )
        else
          for (final tx in summary.recentTransactions)
            _transactionTile(context, l10n, tx, categoryNames[tx.categoryId]),
        _sectionHeader(context, l10n.dashboardTrendTitle),
        _trendSection(context, l10n, data, now),
      ],
    );
  }

  Widget _trendSection(
    BuildContext context,
    AppLocalizations l10n,
    _DashboardData data,
    DateTime now,
  ) {
    final points = const MonthlyTrend().lastMonths(
      transactions: data.transactions,
      year: now.year,
      month: now.month,
      months: 6,
    );
    final hasData = points.any((p) => p.expense > 0 || p.income > 0);
    if (!hasData) {
      return _emptyNote(l10n.dashboardTrendEmpty, const Key('dashboard-empty-trend'));
    }
    return Column(
      children: [
        for (final p in points)
          ListTile(
            key: ValueKey('dashboard-trend-${p.label}'),
            dense: true,
            title: Text(p.label),
            subtitle: Text('${l10n.dashboardTrendIncome}: ${formatVnd(p.income)}'),
            trailing: Text(
              '${l10n.dashboardTrendExpense}: ${formatVnd(p.expense)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }

  Widget _netBalanceCard(
    BuildContext context,
    AppLocalizations l10n,
    int netBalance,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.dashboardNetBalance),
            const SizedBox(height: 4),
            Text(
              formatVnd(netBalance),
              key: const Key('dashboard-net-balance'),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: netBalance < 0 ? colorScheme.error : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }

  Widget _emptyNote(String message, Key key) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Text(message, key: key),
    );
  }

  Widget _categoryTile(
    BuildContext context,
    CategorySpending item,
    String month,
  ) {
    final name = item.categoryName;
    return ListTile(
      key: ValueKey('dashboard-category-${item.categoryId}'),
      leading: CircleAvatar(child: Text(name.isEmpty ? '?' : name[0])),
      title: Text(name),
      trailing: Text(
        formatVnd(item.total),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      onTap: () => context.push(
        '/reports/category/${Uri.encodeComponent(item.categoryId)}'
        '?month=$month',
      ),
    );
  }

  Widget _transactionTile(
    BuildContext context,
    AppLocalizations l10n,
    Transaction tx,
    String? categoryName,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final title = transactionDisplayTitle(l10n, tx);
    final date = DateFormat('dd/MM/yyyy').format(tx.occurredAt.toLocal());
    final subtitle = categoryName == null ? date : '$categoryName · $date';
    final amountColor = switch (tx.type) {
      TxnType.expense => colorScheme.error,
      TxnType.income => const Color(0xFF2E7D32),
      TxnType.transfer => colorScheme.onSurfaceVariant,
    };
    final sign = switch (tx.type) {
      TxnType.income => '+',
      TxnType.expense => '-',
      TxnType.transfer => '',
    };

    return ListTile(
      key: ValueKey('dashboard-txn-${tx.id}'),
      leading: CircleAvatar(
        backgroundColor: amountColor.withValues(alpha: 0.12),
        child: Icon(
          switch (tx.type) {
            TxnType.expense => Icons.arrow_upward,
            TxnType.income => Icons.arrow_downward,
            TxnType.transfer => Icons.swap_horiz,
          },
          size: 18,
          color: amountColor,
        ),
      ),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: Text(
        '$sign${formatVnd(tx.amount)}',
        style: TextStyle(color: amountColor, fontWeight: FontWeight.w600),
      ),
    );
  }
}
