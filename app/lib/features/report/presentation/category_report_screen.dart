import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/report/domain/dashboard_summary.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import 'report_formatters.dart';

/// Một tháng dương lịch dùng cho drill-down (FR-RPT-02).
class _Period {
  const _Period(this.year, this.month);

  final int year;
  final int month;
}

/// Dữ liệu màn drill-down: giao dịch chi của đúng một nhóm danh mục trong
/// tháng, tổng chi, và danh mục để lấy tên hiển thị.
class _CategoryReportData {
  const _CategoryReportData({
    required this.transactions,
    required this.total,
    required this.categories,
  });

  final List<Transaction> transactions;
  final int total;
  final List<Category> categories;
}

/// Drill-down FR-RPT-02: bấm một danh mục ở dashboard mở danh sách giao dịch
/// chi của danh mục đó trong tháng (`?month=YYYY-MM`), kèm tổng chi.
class CategoryReportScreen extends ConsumerStatefulWidget {
  const CategoryReportScreen({super.key, required this.categoryId, this.month});

  final String categoryId;

  /// Tháng từ query `YYYY-MM`; thiếu/sai thì lấy tháng hiện tại theo đồng hồ.
  final String? month;

  @override
  ConsumerState<CategoryReportScreen> createState() =>
      _CategoryReportScreenState();
}

class _CategoryReportScreenState extends ConsumerState<CategoryReportScreen> {
  late final _Period _period = _resolvePeriod();
  late Future<Result<_CategoryReportData>> _future = _load();

  _Period _resolvePeriod() {
    final raw = widget.month;
    if (raw != null) {
      final match = RegExp(r'^(\d{4})-(\d{1,2})$').firstMatch(raw);
      if (match != null) {
        final year = int.parse(match.group(1)!);
        final month = int.parse(match.group(2)!);
        if (month >= 1 && month <= 12) return _Period(year, month);
      }
    }
    final now = ref.read(clockProvider).now().toLocal();
    return _Period(now.year, now.month);
  }

  Future<Result<_CategoryReportData>> _load() async {
    // Biên tháng theo giờ địa phương; repository tự quy UTC (BR-03/BR-10).
    final start = DateTime(_period.year, _period.month, 1);
    final end = DateTime(
      _period.year,
      _period.month + 1,
      1,
    ).subtract(const Duration(milliseconds: 1));

    final txnResult = await ref
        .read(transactionRepositoryProvider)
        .list(TransactionQuery(type: TxnType.expense, from: start, to: end));
    final List<Transaction> transactions;
    switch (txnResult) {
      case Success(:final value):
        transactions = value
            .where(
              (t) =>
                  (t.categoryId ?? uncategorizedCategoryId) ==
                  widget.categoryId,
            )
            .toList(growable: false);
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

    return Success(
      _CategoryReportData(
        transactions: transactions,
        total: transactions.fold<int>(0, (sum, t) => sum + t.amount),
        categories: categories,
      ),
    );
  }

  void _reload() {
    _future = _load();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reportCategoryTitle),
        leading: IconButton(
          key: const Key('category-report-back'),
          tooltip: l10n.back,
          icon: const Icon(Icons.arrow_back),
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/dashboard'),
        ),
      ),
      body: FutureBuilder<Result<_CategoryReportData>>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(
                key: Key('category-report-loading'),
              ),
            );
          }
          return switch (data) {
            Success(:final value) => _buildReport(context, l10n, value),
            Failure(:final message) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message ?? l10n.loadError),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('category-report-retry'),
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

  Widget _buildReport(
    BuildContext context,
    AppLocalizations l10n,
    _CategoryReportData data,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final name = _categoryName(l10n, data.categories);
    final periodLabel = DateFormat(
      'MMMM yyyy',
      'vi',
    ).format(DateTime(_period.year, _period.month));

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(periodLabel, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        Card(
          key: const Key('category-report-total'),
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: ListTile(
            title: Text(l10n.reportCategoryTotal),
            trailing: Text(
              formatVnd(data.total),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        if (data.transactions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              l10n.reportCategoryEmpty,
              key: const Key('category-report-empty'),
            ),
          )
        else
          for (final tx in data.transactions)
            ListTile(
              key: ValueKey('category-report-txn-${tx.id}'),
              title: Text(transactionDisplayTitle(l10n, tx)),
              subtitle: Text(
                DateFormat('dd/MM/yyyy').format(tx.occurredAt.toLocal()),
              ),
              trailing: Text(
                '-${formatVnd(tx.amount)}',
                style: TextStyle(
                  color: colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      ],
    );
  }

  String _categoryName(AppLocalizations l10n, List<Category> categories) {
    if (widget.categoryId == uncategorizedCategoryId) {
      return l10n.uncategorized;
    }
    for (final category in categories) {
      if (category.id == widget.categoryId) return category.name;
    }
    return l10n.category;
  }
}
