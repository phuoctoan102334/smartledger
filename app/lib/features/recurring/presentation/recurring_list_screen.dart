import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/recurring/domain/recurring_rule.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

class RecurringListScreen extends ConsumerStatefulWidget {
  const RecurringListScreen({super.key});

  @override
  ConsumerState<RecurringListScreen> createState() => _RecurringListScreenState();
}

class _RecurringListScreenState extends ConsumerState<RecurringListScreen> {
  late Future<Result<List<RecurringRule>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Result<List<RecurringRule>>> _load() {
    return ref.read(recurringRepositoryProvider).list();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _applyDue() async {
    final l10n = AppLocalizations.of(context);
    final result = await ref.read(recurringRepositoryProvider).applyDue();
    if (!mounted) return;
    switch (result) {
      case Success(:final value):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.recurringApplied(value))),
        );
        _reload();
      case Failure(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message ?? l10n.loadError)),
        );
    }
  }

  Future<void> _toggle(RecurringRule rule, bool active) async {
    await ref.read(recurringRepositoryProvider).setActive(rule.id, active);
    _reload();
  }

  Future<void> _delete(RecurringRule rule) async {
    await ref.read(recurringRepositoryProvider).delete(rule.id);
    _reload();
  }

  Future<void> _showAddDialog() async {
    final l10n = AppLocalizations.of(context);
    final walletsResult = await ref.read(walletRepositoryProvider).list();
    if (!mounted) return;
    final wallets = switch (walletsResult) {
      Success(:final value) => value,
      Failure() => const <Wallet>[],
    };
    if (wallets.isEmpty) return;

    var walletId = wallets.first.id;
    var type = TxnType.expense;
    var frequency = RecurringFrequency.monthly;
    final amountController = TextEditingController(text: '0');
    final noteController = TextEditingController();
    var nextRunAt = DateTime.now().toUtc();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(l10n.recurringAdd),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('recurring-wallet'),
                  initialValue: walletId,
                  decoration: InputDecoration(labelText: l10n.walletName),
                  items: [
                    for (final w in wallets)
                      DropdownMenuItem(value: w.id, child: Text(w.name)),
                  ],
                  onChanged: (v) => setDialogState(() => walletId = v ?? walletId),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<TxnType>(
                  key: const Key('recurring-type'),
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Loại'),
                  items: [
                    DropdownMenuItem(value: TxnType.expense, child: Text(l10n.typeExpense)),
                    DropdownMenuItem(value: TxnType.income, child: Text(l10n.typeIncome)),
                  ],
                  onChanged: (v) => setDialogState(() => type = v ?? type),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('recurring-amount'),
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: l10n.amount),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('recurring-note'),
                  controller: noteController,
                  decoration: InputDecoration(labelText: l10n.note),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<RecurringFrequency>(
                  key: const Key('recurring-frequency'),
                  initialValue: frequency,
                  decoration: InputDecoration(labelText: l10n.recurringTitle),
                  items: [
                    DropdownMenuItem(
                      value: RecurringFrequency.daily,
                      child: Text(l10n.recurringFrequencyDaily),
                    ),
                    DropdownMenuItem(
                      value: RecurringFrequency.weekly,
                      child: Text(l10n.recurringFrequencyWeekly),
                    ),
                    DropdownMenuItem(
                      value: RecurringFrequency.monthly,
                      child: Text(l10n.recurringFrequencyMonthly),
                    ),
                  ],
                  onChanged: (v) => setDialogState(() => frequency = v ?? frequency),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.recurringNextRun),
                  subtitle: Text(_formatDate(nextRunAt)),
                  trailing: const Icon(Icons.calendar_today),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: dialogContext,
                      initialDate: nextRunAt.toLocal(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked == null) return;
                    setDialogState(() {
                      nextRunAt = DateTime.utc(picked.year, picked.month, picked.day, 8);
                    });
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('recurring-save'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;
    final amount = int.tryParse(amountController.text.trim()) ?? 0;
    final result = await ref.read(recurringRepositoryProvider).create(
          RecurringRuleInput(
            walletId: walletId,
            type: type,
            amount: amount,
            frequency: frequency,
            nextRunAt: nextRunAt,
            note: noteController.text.trim().isEmpty ? null : noteController.text.trim(),
          ),
        );
    if (!mounted) return;
    if (result case Failure(:final message)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    _reload();
  }

  String _frequencyLabel(AppLocalizations l10n, RecurringFrequency f) {
    return switch (f) {
      RecurringFrequency.daily => l10n.recurringFrequencyDaily,
      RecurringFrequency.weekly => l10n.recurringFrequencyWeekly,
      RecurringFrequency.monthly => l10n.recurringFrequencyMonthly,
    };
  }

  String _formatDate(DateTime dt) => DateFormat('dd/MM/yyyy').format(dt.toLocal());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('recurring-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.back,
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/settings'),
        ),
        title: Text(l10n.recurringTitle),
        actions: [
          IconButton(
            key: const Key('recurring-apply-due'),
            tooltip: l10n.recurringApplyDue,
            onPressed: _applyDue,
            icon: const Icon(Icons.playlist_add_check),
          ),
          IconButton(
            key: const Key('recurring-add'),
            tooltip: l10n.recurringAdd,
            onPressed: _showAddDialog,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: FutureBuilder<Result<List<RecurringRule>>>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (snapshot.connectionState != ConnectionState.done || data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (data case Failure(:final message)) {
            return Center(child: Text(message ?? l10n.loadError));
          }
          final items = (data as Success<List<RecurringRule>>).value;
          if (items.isEmpty) {
            return Center(child: Text(l10n.recurringEmpty));
          }
          return ListView.builder(
            itemCount: items.length,
            itemBuilder: (context, index) {
              final rule = items[index];
              final subtitle =
                  '${_frequencyLabel(l10n, rule.frequency)} • ${l10n.recurringNextRun}: ${_formatDate(rule.nextRunAt)}';
              return ListTile(
                key: ValueKey('recurring-rule-${rule.id}'),
                title: Text('${formatVnd(rule.amount)}${rule.note == null ? '' : ' • ${rule.note}'}'),
                subtitle: Text(rule.isActive ? subtitle : '$subtitle • ${l10n.recurringInactive}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      key: ValueKey('recurring-active-${rule.id}'),
                      value: rule.isActive,
                      onChanged: (v) => _toggle(rule, v),
                    ),
                    IconButton(
                      key: ValueKey('recurring-delete-${rule.id}'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(rule),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
