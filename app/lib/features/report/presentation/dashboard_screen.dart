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
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import 'report_formatters.dart';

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
  late Future<Result<List<Transaction>>> _txnFuture;
  late Future<Result<List<Category>>> _categoryFuture;

  @override
  void initState() {
    super.initState();
    _txnFuture = ref.read(transactionRepositoryProvider).list();
    _categoryFuture = ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
  }

  void _reload() {
    _txnFuture = ref.read(transactionRepositoryProvider).list();
    _categoryFuture = ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionRevisionProvider, (previous, next) {
      if (previous != next) _reload();
    });
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.dashboardTitle)),
      body: FutureBuilder<Result<List<Transaction>>>(
        future: _txnFuture,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(key: Key('dashboard-loading')),
            );
          }
          return switch (data) {
            Success(:final value) => FutureBuilder<Result<List<Category>>>(
              future: _categoryFuture,
              builder: (context, categorySnapshot) {
                final categories = switch (categorySnapshot.data) {
                  Success(:final value) => value,
                  _ => const <Category>[],
                };
                return _buildDashboard(context, l10n, value, categories);
              },
            ),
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
    List<Transaction> transactions,
    List<Category> categories,
  ) {
    final now = ref.read(clockProvider).now().toLocal();
    final summary = const DashboardSummary().call(
      transactions: transactions,
      categories: categories,
    );
    final monthly = const MonthlyCategoryStats().expensesByCategory(
      transactions: transactions,
      categories: categories,
      year: now.year,
      month: now.month,
    );
    final categoryNames = {for (final c in categories) c.id: c.name};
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
          for (final item in monthly)
            _categoryTile(context, item, month, categoryNames),
        _sectionHeader(context, l10n.dashboardRecentTransactions),
        if (summary.recentTransactions.isEmpty)
          _emptyNote(
            l10n.dashboardEmptyRecent,
            const Key('dashboard-empty-recent'),
          )
        else
          for (final tx in summary.recentTransactions)
            _transactionTile(context, l10n, tx, categoryNames[tx.categoryId]),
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
    Map<String, String> categoryNames,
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
