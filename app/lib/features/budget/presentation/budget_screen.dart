import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/budget/domain/budget.dart';
import 'package:smartledger/features/budget/domain/budget_alert.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/report/domain/monthly_category_stats.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Một dòng ngân sách đã tính mức sử dụng (FR-BUD-01/02).
class _BudgetRow {
  const _BudgetRow({
    required this.budget,
    required this.categoryName,
    required this.alert,
  });

  final BudgetView budget;

  /// null cho ngân sách tổng; tên danh mục khi có — có thể null nếu danh mục
  /// đã bị xoá mềm.
  final String? categoryName;

  /// Mức sử dụng đã tính từ chi tháng của ngân sách tổng/danh mục (BR-02).
  final BudgetAlert alert;

  bool get isTotal => budget.categoryId == null;
}

/// Dữ liệu màn ngân sách: các dòng của tháng hiện tại + danh mục cho hộp thoại.
class _BudgetData {
  const _BudgetData({
    required this.rows,
    required this.categories,
    required this.month,
  });

  final List<_BudgetRow> rows;

  /// Danh mục chi (không gồm thu nhập) để chọn trong hộp thoại.
  final List<Category> categories;

  /// Ngày đầu tháng địa phương đang hiển thị.
  final DateTime month;
}

/// Ngân sách tháng (FR-BUD-01) và cảnh báo 80%/100% (FR-BUD-02).
///
/// Danh sách luôn đưa ngân sách tổng lên đầu, sau đó tới ngân sách danh mục.
/// "Đã chi" lấy từ giao dịch chi trong tháng qua [TransactionRepository.list]
/// với biên ngày `TransactionQuery(from/to)`; tiền là `int` đồng (BR-02).
class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  late Future<Result<_BudgetData>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  String _monthKey(DateTime local) =>
      '${local.year}-${local.month.toString().padLeft(2, '0')}';

  Future<Result<_BudgetData>> _load() async {
    try {
      return await _loadInner();
    } catch (e) {
      return Failure(FailureCode.db, 'Không tải được ngân sách.', e);
    }
  }

  Future<Result<_BudgetData>> _loadInner() async {
    final now = ref.read(clockProvider).now().toLocal();
    final monthKey = _monthKey(now);

    final budgetResult = await ref.read(budgetRepositoryProvider).list();
    final List<BudgetView> budgets;
    switch (budgetResult) {
      case Success(:final value):
        budgets = value.where((b) => b.month == monthKey).toList();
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

    // Biên tháng theo giờ địa phương; repository tự quy UTC (BR-03/BR-10).
    final start = DateTime(now.year, now.month, 1);
    final end = DateTime(
      now.year,
      now.month + 1,
      1,
    ).subtract(const Duration(milliseconds: 1));
    final txnResult = await ref
        .read(transactionRepositoryProvider)
        .list(TransactionQuery(type: TxnType.expense, from: start, to: end));
    final List<Transaction> transactions;
    switch (txnResult) {
      case Success(:final value):
        transactions = value;
      case Failure(:final code, :final message, :final cause):
        return Failure(code, message, cause);
    }

    final monthlyStats = const MonthlyCategoryStats().expensesByCategory(
      transactions: transactions,
      categories: categories,
      year: start.year,
      month: start.month,
    );
    var totalSpent = 0;
    final spentByCategory = <String, int>{};
    for (final item in monthlyStats) {
      totalSpent += item.total;
      spentByCategory[item.categoryId] = item.total;
    }

    final categoriesById = {for (final c in categories) c.id: c};
    final rows = <_BudgetRow>[];
    for (final budget in budgets) {
      if (budget.limitAmount <= 0) continue;
      final spent = budget.categoryId == null
          ? totalSpent
          : spentByCategory[budget.categoryId] ?? 0;
      rows.add(
        _BudgetRow(
          budget: budget,
          categoryName: budget.categoryId == null
              ? null
              : categoriesById[budget.categoryId!]?.name,
          alert: BudgetAlert.forSpent(spent: spent, limit: budget.limitAmount),
        ),
      );
    }
    rows.sort((a, b) {
      if (a.isTotal != b.isTotal) return a.isTotal ? -1 : 1;
      return (a.categoryName ?? '').compareTo(b.categoryName ?? '');
    });

    return Success(
      _BudgetData(
        rows: rows,
        categories: categories
            .where((c) => c.kind != CategoryKind.income)
            .toList(growable: false),
        month: start,
      ),
    );
  }

  void _reload() {
    _future = _load();
    setState(() {});
  }

  Future<void> _showForm({BudgetView? existing}) async {
    final l10n = AppLocalizations.of(context);
    final currentMonth = _monthKey(ref.read(clockProvider).now().toLocal());
    final monthController = TextEditingController(
      text: existing?.month ?? currentMonth,
    );
    final limitController = TextEditingController(
      text: existing == null ? '' : existing.limitAmount.toString(),
    );
    var selectedCategoryId = existing?.categoryId ?? '';
    final categoriesResult = await _loadCategoriesForForm();
    if (!mounted) return;
    final List<Category> categories;
    switch (categoriesResult) {
      case Success(:final value):
        categories = value;
      case Failure(:final message):
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message ?? l10n.loadError)));
        return;
    }
    String? errorText;

    final saved = await showDialog<BudgetInput>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? l10n.budgetAdd : l10n.budgetEdit),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('budget-month-field'),
                  controller: monthController,
                  decoration: InputDecoration(
                    labelText: l10n.budgetMonth,
                    hintText: l10n.budgetMonthHint,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('budget-limit-field'),
                  controller: limitController,
                  autofocus: existing != null,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l10n.budgetLimit,
                    suffixText: l10n.currencySuffix,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('budget-category-field'),
                  isExpanded: true,
                  initialValue: selectedCategoryId,
                  decoration: InputDecoration(labelText: l10n.category),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        l10n.budgetCategoryTotal,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final category in categories)
                      DropdownMenuItem(
                        value: category.id,
                        child: Text(
                          category.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (selectedCategoryId.isNotEmpty &&
                        !categories.any((c) => c.id == selectedCategoryId))
                      DropdownMenuItem(
                        value: selectedCategoryId,
                        child: Text(
                          l10n.budgetCategoryDeleted,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => selectedCategoryId = value ?? ''),
                ),
                if (errorText != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        errorText!,
                        key: const Key('budget-form-error'),
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('budget-save'),
              onPressed: () {
                final input = BudgetInput(
                  month: monthController.text.trim(),
                  limitAmount:
                      int.tryParse(digitsOnly(limitController.text)) ?? 0,
                  categoryId: selectedCategoryId.isEmpty
                      ? null
                      : selectedCategoryId,
                );
                final error = input.validate();
                if (error != null) {
                  setDialogState(() => errorText = error);
                  return;
                }
                Navigator.of(dialogContext).pop(input);
              },
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved == null || !mounted) return;

    final repo = ref.read(budgetRepositoryProvider);
    final result = existing == null
        ? await repo.create(saved)
        : await repo.update(existing.id, saved);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message ?? l10n.loadError)));
      return;
    }
    _reload();
  }

  Future<Result<List<Category>>> _loadCategoriesForForm() async {
    final result = await ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
    switch (result) {
      case Success(:final value):
        return Success(
          value
              .where((c) => c.kind != CategoryKind.income)
              .toList(growable: false),
        );
      case Failure(:final code, :final message, :final cause):
        return Failure(code, message, cause);
    }
  }

  Future<void> _confirmDelete(BudgetView budget) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.budgetDeleteTitle),
        content: Text(l10n.budgetDeleteMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('confirm-delete-budget'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final result = await ref
        .read(budgetRepositoryProvider)
        .softDelete(budget.id);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message ?? l10n.loadError)));
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.budgetDeleted)));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navBudgets),
        actions: [
          IconButton(
            key: const Key('add-budget'),
            tooltip: l10n.budgetAdd,
            icon: const Icon(Icons.add),
            onPressed: () => _showForm(),
          ),
        ],
      ),
      body: FutureBuilder<Result<_BudgetData>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(l10n.loadError, key: const Key('budget-error')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('budget-retry'),
                    onPressed: _reload,
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            );
          }
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: CircularProgressIndicator(key: Key('budget-loading')),
            );
          }
          return switch (data) {
            Success(:final value) => _buildList(context, l10n, value),
            Failure(:final message) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    message ?? l10n.loadError,
                    key: const Key('budget-error'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    key: const Key('budget-retry'),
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

  Widget _buildList(
    BuildContext context,
    AppLocalizations l10n,
    _BudgetData data,
  ) {
    if (data.rows.isEmpty) {
      return Center(
        child: Text(l10n.budgetEmpty, key: const Key('budget-empty')),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            l10n.budgetPeriod(data.month.month, data.month.year),
            key: const Key('budget-period'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final row in data.rows) _budgetCard(context, l10n, row),
      ],
    );
  }

  Widget _budgetCard(
    BuildContext context,
    AppLocalizations l10n,
    _BudgetRow row,
  ) {
    final theme = Theme.of(context);
    final color = switch (row.alert.level) {
      BudgetAlertLevel.none => theme.colorScheme.primary,
      BudgetAlertLevel.warning => const Color(0xFFEF6C00),
      BudgetAlertLevel.exceeded => theme.colorScheme.error,
    };
    final alertLabel = switch (row.alert.level) {
      BudgetAlertLevel.none => l10n.budgetAlertNone,
      BudgetAlertLevel.warning => l10n.budgetAlertWarning,
      BudgetAlertLevel.exceeded => l10n.budgetAlertExceeded,
    };
    final alertIcon = switch (row.alert.level) {
      BudgetAlertLevel.none => Icons.check_circle_outline,
      BudgetAlertLevel.warning => Icons.warning_amber_outlined,
      BudgetAlertLevel.exceeded => Icons.error_outline,
    };
    final progress = row.alert.percent >= 100 ? 1.0 : row.alert.percent / 100;
    final title = row.isTotal
        ? l10n.budgetTotal
        : row.categoryName ?? l10n.budgetCategoryDeleted;

    return Card(
      key: ValueKey('budget-${row.budget.id}'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  row.isTotal
                      ? Icons.savings_outlined
                      : Icons.category_outlined,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  l10n.budgetPercent(row.alert.percent),
                  key: ValueKey('budget-percent-${row.budget.id}'),
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
                PopupMenuButton<String>(
                  key: ValueKey('budget-menu-${row.budget.id}'),
                  icon: const Icon(Icons.more_vert),
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 'edit', child: Text(l10n.edit)),
                    PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                  ],
                  onSelected: (value) async {
                    if (value == 'edit') {
                      await _showForm(existing: row.budget);
                    } else {
                      await _confirmDelete(row.budget);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                key: ValueKey('budget-progress-${row.budget.id}'),
                value: progress,
                minHeight: 8,
                color: color,
                backgroundColor: color.withValues(alpha: 0.12),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _amountLabel(
                    context,
                    l10n.budgetLimit,
                    formatVnd(row.budget.limitAmount),
                    ValueKey('budget-limit-${row.budget.id}'),
                  ),
                ),
                Expanded(
                  child: _amountLabel(
                    context,
                    l10n.budgetSpent,
                    formatVnd(row.alert.spent),
                    ValueKey('budget-spent-${row.budget.id}'),
                  ),
                ),
                Expanded(
                  child: _amountLabel(
                    context,
                    l10n.budgetRemaining,
                    formatVnd(row.alert.remaining),
                    ValueKey('budget-remaining-${row.budget.id}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(alertIcon, size: 16, color: color),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    alertLabel,
                    key: ValueKey('budget-alert-${row.budget.id}'),
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _amountLabel(
    BuildContext context,
    String label,
    String value,
    Key key,
  ) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }
}
