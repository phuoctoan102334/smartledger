import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Nhóm theo ngày (FR-TXN-09): danh sách đã sắp occurred_at giảm dần nên mọi
/// giao dịch cùng ngày nằm liền nhau.
class _DayGroup {
  _DayGroup(this.day);

  final DateTime day;
  final List<Transaction> txns = [];

  /// Tổng ngày = thu − chi; chuyển khoản giữa ví không tính (FR-TXN-05).
  int net = 0;

  void add(Transaction tx) {
    txns.add(tx);
    switch (tx.type) {
      case TxnType.income:
        net += tx.amount;
      case TxnType.expense:
        net -= tx.amount;
      case TxnType.transfer:
        break;
    }
  }
}

/// Danh sách giao dịch §10.2-1: tìm kiếm/lọc (FR-TXN-04), gom theo ngày +
/// tổng (FR-TXN-09), sửa mở form (FR-TXN-03), xoá có hoàn tác trong 5 giây
/// (FR-TXN-03) bằng thao tác vuốt hoặc menu.
class TransactionListScreen extends ConsumerStatefulWidget {
  const TransactionListScreen({super.key});

  @override
  ConsumerState<TransactionListScreen> createState() =>
      _TransactionListScreenState();
}

class _TransactionListScreenState extends ConsumerState<TransactionListScreen> {
  final _searchController = TextEditingController();

  TxnType? _type;
  String? _walletId;
  String? _categoryId;
  DateTimeRange? _range;

  /// FR-CAT-05: chế độ chọn nhiều để gán lại danh mục hàng loạt.
  final Set<String> _selected = {};
  bool _selectionMode = false;

  late Future<Result<List<Transaction>>> _txnFuture;
  late Future<Result<List<Wallet>>> _walletFuture;
  late Future<Result<List<Category>>> _categoryFuture;

  @override
  void initState() {
    super.initState();
    _txnFuture = _loadTxnsSync();
    _walletFuture = ref
        .read(walletRepositoryProvider)
        .list(includeArchived: true);
    _categoryFuture = ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _reloadSync() {
    _txnFuture = _loadTxnsSync();
    setState(() {});
  }

  Future<Result<List<Transaction>>> _loadTxnsSync() {
    final range = _range;
    return ref
        .read(transactionRepositoryProvider)
        .list(
          TransactionQuery(
            type: _type,
            categoryId: _categoryId,
            walletId: _walletId,
            from: range == null
                ? null
                : DateTime(
                    range.start.year,
                    range.start.month,
                    range.start.day,
                  ),
            to: range == null
                ? null
                : DateTime(
                    range.end.year,
                    range.end.month,
                    range.end.day,
                    23,
                    59,
                    59,
                    999,
                  ),
            search: _searchController.text.trim().isEmpty
                ? null
                : _searchController.text.trim(),
          ),
        );
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDateRange: _range,
    );
    if (picked == null) return;
    // Xử lý đồng bộ: gọi _reloadSync() ngay sau khi picked
    setState(() => _range = picked);
    _reloadSync();
  }

  Future<bool> _confirmDelete() async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteTransactionTitle),
        content: Text(l10n.deleteTransactionMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('confirm-delete-transaction'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _performDelete(Transaction tx) async {
    final l10n = AppLocalizations.of(context);
    final repo = ref.read(transactionRepositoryProvider);
    final result = await repo.softDelete(tx.id);
    if (!mounted) return;
    _reloadSync(); // dùng phiên bản sync
    final messenger = ScaffoldMessenger.of(context);
    if (result is Failure) {
      messenger.showSnackBar(
        SnackBar(content: Text(result.message ?? l10n.loadError)),
      );
      return;
    }
    // FR-TXN-03: hoàn tác trong 5 giây.
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.deletedTransaction),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () async {
            await repo.restore(tx.id);
            if (mounted) _reloadSync();
          },
        ),
      ),
    );
  }

  Future<void> _edit(Transaction tx) async {
    await context.push('/transactions/${tx.id}');
    if (mounted) _reloadSync();
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _exitSelection() {
    setState(() {
      _selected.clear();
      _selectionMode = false;
    });
  }

  /// FR-CAT-05: chọn danh mục đích rồi gán cho toàn bộ giao dịch đã chọn bằng
  /// một lần ghi duy nhất ở repository. Không đụng các trường tiền/ví/ngày.
  Future<void> _showBulkCategoryDialog() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final categoryResult = await ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
    if (!mounted) return;
    if (categoryResult case Failure(:final message)) {
      messenger.showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    final categories = (categoryResult as Success<List<Category>>).value;
    final ids = _selected.toList();

    String? chosen;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(l10n.bulkCategoryTitle(ids.length)),
          content: DropdownButtonFormField<String?>(
            key: const Key('bulk-category-field'),
            initialValue: null,
            isExpanded: true,
            decoration: InputDecoration(labelText: l10n.category),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.bulkCategoryClear, overflow: TextOverflow.ellipsis),
              ),
              for (final category in categories)
                DropdownMenuItem<String?>(
                  value: category.id,
                  child: Text(category.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setDialogState(() => chosen = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('bulk-category-save'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;

    final result = await ref
        .read(transactionRepositoryProvider)
        .updateCategory(ids, chosen);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      messenger.showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    _exitSelection();
    ref.read(transactionRevisionProvider.notifier).bump();
  }

  /// FR-TXN-08: xuất CSV để sao lưu/chuyển máy — tiền là số nguyên đồng.
  Future<void> _showExportCsvDialog() async {
    final l10n = AppLocalizations.of(context);
    final result = await ref.read(transactionRepositoryProvider).exportCsv();
    if (!mounted) return;
    if (result case Failure(:final message)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    final csv = (result as Success<String>).value;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.csvExportTitle),
        content: SingleChildScrollView(
          child: SelectableText(key: const Key('csv-export-field'), csv),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.cancel),
          ),
        ],
      ),
    );
  }

  /// FR-TXN-08: nhập CSV — người dùng dán nội dung, app tạo các giao dịch
  /// `csv_import`. Không có AI, không ghi bản nháp (BR-01).
  Future<void> _showImportCsvDialog() async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.csvImportTitle),
        content: TextField(
          key: const Key('csv-import-field'),
          controller: controller,
          maxLines: 8,
          decoration: InputDecoration(hintText: l10n.csvImportHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('csv-import-save'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (saved != true) return;

    final wallets = await ref.read(walletRepositoryProvider).list();
    if (!mounted) return;
    if (wallets case Failure(:final message)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    final allowed = (wallets as Success<List<Wallet>>).value
        .map((wallet) => wallet.id)
        .toSet();
    final result = await ref
        .read(transactionRepositoryProvider)
        .importCsv(controller.text, allowedWalletIds: allowed);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    final report = (result as Success).value;
    final message = StringBuffer(l10n.csvImportDone(report.imported));
    if (report.errors.isNotEmpty) {
      message.write(' — ${l10n.csvImportErrors(report.errors.length)}');
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message.toString())),
    );
    if (report.imported > 0) {
      ref.read(transactionRevisionProvider.notifier).bump();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionRevisionProvider, (previous, next) {
      if (previous != next) _reloadSync();
    });
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: _selectionMode
            ? Text(l10n.txnSelectMode)
            : TextField(
                key: const Key('txn-search'),
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: l10n.searchHint,
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (_) => _reloadSync(),
              ),
        actions: [
          if (_selectionMode)
            IconButton(
              key: const Key('txn-exit-selection'),
              tooltip: l10n.txnExitSelection,
              icon: const Icon(Icons.close),
              onPressed: _exitSelection,
            ),
          if (_selected.isNotEmpty)
            IconButton(
              key: const Key('txn-bulk-category'),
              tooltip: l10n.txnBulkCategory,
              icon: const Icon(Icons.category_outlined),
              onPressed: _showBulkCategoryDialog,
            ),
          if (!_selectionMode)
            IconButton(
              key: const Key('filter-date-range'),
              tooltip: l10n.filterDateRange,
              color: _range == null
                  ? null
                  : Theme.of(context).colorScheme.primary,
              icon: const Icon(Icons.date_range),
              onPressed: _pickRange,
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: Text(l10n.filterAll),
                  selected: _type == null,
                  onSelected: (_) {
                    _type = null;
                    _reloadSync();
                  },
                ),
                ChoiceChip(
                  label: Text(l10n.typeExpense),
                  selected: _type == TxnType.expense,
                  onSelected: (_) {
                    _type = TxnType.expense;
                    _reloadSync();
                  },
                ),
                ChoiceChip(
                  label: Text(l10n.typeIncome),
                  selected: _type == TxnType.income,
                  onSelected: (_) {
                    _type = TxnType.income;
                    _reloadSync();
                  },
                ),
                SizedBox(width: 120, child: _walletFilter(l10n)),
                if (!_selectionMode)
                  IconButton(
                    key: const Key('txn-select-mode'),
                    tooltip: l10n.txnSelectMode,
                    icon: const Icon(Icons.checklist),
                    onPressed: () => setState(() => _selectionMode = true),
                  ),
                if (!_selectionMode)
                  IconButton(
                    key: const Key('txn-export-csv'),
                    tooltip: l10n.txnExportCsv,
                    icon: const Icon(Icons.file_download_outlined),
                    onPressed: _showExportCsvDialog,
                  ),
                if (!_selectionMode)
                  IconButton(
                    key: const Key('txn-import-csv'),
                    tooltip: l10n.txnImportCsv,
                    icon: const Icon(Icons.file_upload_outlined),
                    onPressed: _showImportCsvDialog,
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<Result<List<Transaction>>>(
              future: _txnFuture,
              builder: (context, snapshot) {
                final data = snapshot.data;
                if (data == null ||
                    snapshot.connectionState != ConnectionState.done) {
                  return const Center(
                    child: CircularProgressIndicator(key: Key('list-loading')),
                  );
                }
                return switch (data) {
                  Success(:final value) => _buildList(context, l10n, value),
                  Failure(:final message) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(message ?? l10n.loadError),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _reloadSync,
                          child: Text(l10n.retry),
                        ),
                      ],
                    ),
                  ),
                };
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _walletFilter(AppLocalizations l10n) {
    return FutureBuilder<Result<List<Wallet>>>(
      future: _walletFuture,
      builder: (context, snapshot) {
        final wallets = switch (snapshot.data) {
          Success(:final value) => value,
          _ => const <Wallet>[],
        };
        if (wallets.isEmpty) return const SizedBox.shrink();
        return DropdownButton<String?>(
          value: _walletId,
          isDense: true,
          isExpanded: true,
          hint: Text(l10n.wallet),
          items: [
            DropdownMenuItem<String?>(
              value: null,
              child: Text(l10n.filterAll, style: const TextStyle(fontSize: 13)),
            ),
            for (final w in wallets)
              DropdownMenuItem<String?>(
                value: w.id,
                child: Text(w.name, style: const TextStyle(fontSize: 13)),
              ),
          ],
          onChanged: (v) {
            _walletId = v;
            _reloadSync();
          },
        );
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    AppLocalizations l10n,
    List<Transaction> txns,
  ) {
    if (txns.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.receipt_long, size: 48),
            const SizedBox(height: 8),
            Text(l10n.emptyTransactions),
            const SizedBox(height: 12),
            FilledButton.tonal(
              key: const Key('empty-add-transaction'),
              onPressed: () => context.push('/transactions/new'),
              child: Text(l10n.addTransaction),
            ),
          ],
        ),
      );
    }

    return FutureBuilder<Result<List<Category>>>(
      future: _categoryFuture,
      builder: (context, snapshot) {
        final categories = switch (snapshot.data) {
          Success(:final value) => value,
          _ => const <Category>[],
        };
        final catNames = {for (final c in categories) c.id: c.name};

        final groups = <DateTime, _DayGroup>{};
        for (final tx in txns) {
          final local = tx.occurredAt.toLocal();
          final day = DateTime(local.year, local.month, local.day);
          groups.putIfAbsent(day, () => _DayGroup(day)).add(tx);
        }

        final items = <Widget>[];
        for (final group in groups.values) {
          items.add(
            Container(
              key: ValueKey('day-${group.day}'),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  Text(
                    DateFormat('EEEE, dd/MM', 'vi').format(group.day),
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const Spacer(),
                  Text(
                    formatVndSigned(group.net),
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: group.net < 0
                          ? Theme.of(context).colorScheme.error
                          : const Color(0xFF2E7D32),
                    ),
                  ),
                ],
              ),
            ),
          );
          for (final tx in group.txns) {
            items.add(_tile(context, l10n, tx, catNames[tx.categoryId]));
          }
        }
        return ListView(children: items);
      },
    );
  }

  Widget _tile(
    BuildContext context,
    AppLocalizations l10n,
    Transaction tx,
    String? categoryName,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final title = switch ((tx.merchant, tx.note)) {
      (final m?, _) => m,
      (_, final n?) => n,
      _ => switch (tx.type) {
        TxnType.expense => l10n.typeExpense,
        TxnType.income => l10n.typeIncome,
        TxnType.transfer => l10n.typeTransfer,
      },
    };
    final time = DateFormat('HH:mm').format(tx.occurredAt.toLocal());
    final subtitle = [categoryName, time].join(' · ');
    final amountColor = switch (tx.type) {
      TxnType.expense => colorScheme.error,
      TxnType.income => const Color(0xFF2E7D32),
      TxnType.transfer => colorScheme.onSurfaceVariant,
    };

    return Dismissible(
      key: ValueKey(tx.id),
      direction: _selectionMode
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        color: colorScheme.errorContainer,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: Icon(Icons.delete, color: colorScheme.onErrorContainer),
      ),
      confirmDismiss: (_) => _confirmDelete(),
      onDismissed: (_) => _performDelete(tx),
      child: ListTile(
        selected: _selected.contains(tx.id),
        leading: _selectionMode
            ? Checkbox(
                key: ValueKey('txn-checkbox-${tx.id}'),
                value: _selected.contains(tx.id),
                onChanged: (_) => _toggleSelection(tx.id),
              )
            : CircleAvatar(
          backgroundColor: amountColor.withValues(alpha: 0.12),
          child: Text(
            (categoryName ?? title).isEmpty ? '?' : (categoryName ?? title)[0],
            style: TextStyle(color: amountColor),
          ),
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tx.type == TxnType.transfer)
              Icon(Icons.swap_horiz, size: 16, color: amountColor),
            Text(
              (tx.type == TxnType.income
                      ? '+'
                      : tx.type == TxnType.expense
                      ? '-'
                      : '') +
                  formatVnd(tx.amount),
              style: TextStyle(color: amountColor, fontWeight: FontWeight.w600),
            ),
            if (!_selectionMode)
            PopupMenuButton<String>(
              key: ValueKey('txn-menu-${tx.id}'),
              icon: const Icon(Icons.more_vert),
              itemBuilder: (context) => [
                PopupMenuItem(value: 'edit', child: Text(l10n.edit)),
                PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
              ],
              onSelected: (value) async {
                if (value == 'edit') {
                  await _edit(tx);
                } else if (await _confirmDelete() && mounted) {
                  await _performDelete(tx);
                }
              },
            ),
          ],
        ),
        onTap: () =>
            _selectionMode ? _toggleSelection(tx.id) : _edit(tx),
      ),
    );
  }
}
