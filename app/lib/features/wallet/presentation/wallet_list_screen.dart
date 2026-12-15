import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

class _WalletBalance {
  const _WalletBalance(this.wallet, this.balance, this.usable);

  final Wallet wallet;
  final int balance;
  final int usable;
}

class WalletListScreen extends ConsumerStatefulWidget {
  const WalletListScreen({super.key});

  @override
  ConsumerState<WalletListScreen> createState() => _WalletListScreenState();
}

class _WalletListScreenState extends ConsumerState<WalletListScreen> {
  late Future<Result<List<_WalletBalance>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  // FIX: _load đồng bộ, _reload gọi setState sync.
  Future<Result<List<_WalletBalance>>> _load() async {
    final repo = ref.read(walletRepositoryProvider);
    final listResult = await repo.list(includeArchived: true);
    if (listResult case Failure(:final code, :final message, :final cause)) {
      return Failure<List<_WalletBalance>>(code, message, cause);
    }
    final wallets = switch (listResult) {
      Success(:final value) => value,
      Failure() => const <Wallet>[],
    };
    final out = <_WalletBalance>[];
    for (final wallet in wallets) {
      final balance = await repo.balance(wallet.id);
      if (balance case Failure(:final code, :final message, :final cause)) {
        return Failure<List<_WalletBalance>>(code, message, cause);
      }
      final total = switch (balance) {
        Success(:final value) => value,
        Failure() => 0,
      };
      final usableResult = await repo.usableBalance(wallet.id);
      if (usableResult case Failure(:final code, :final message, :final cause)) {
        return Failure<List<_WalletBalance>>(code, message, cause);
      }
      out.add(
        _WalletBalance(
          wallet,
          total,
          switch (usableResult) {
            Success(:final value) => value,
            Failure() => total,
          },
        ),
      );
    }
    return Success(out);
  }

  void _reloadSync() {
    _future = _load();
    setState(() {});
  }

  Future<void> _showForm({Wallet? existing}) async {
    final l10n = AppLocalizations.of(context);
    final nameController = TextEditingController(text: existing?.name ?? '');
    final balanceController = TextEditingController(
      text: existing == null ? '' : existing.initialBalance.toString(),
    );
    final reservedController = TextEditingController(
      text: existing == null ? '' : existing.reservedAmount.toString(),
    );
    var type = existing?.type ?? WalletType.cash;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? l10n.addWallet : l10n.editWallet),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('wallet-name-field'),
                controller: nameController,
                autofocus: true,
                decoration: InputDecoration(labelText: l10n.walletName),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<WalletType>(
                initialValue: type,
                decoration: InputDecoration(labelText: l10n.walletType),
                items: [
                  DropdownMenuItem(
                    value: WalletType.cash,
                    child: Text(l10n.walletTypeCash),
                  ),
                  DropdownMenuItem(
                    value: WalletType.bank,
                    child: Text(l10n.walletTypeBank),
                  ),
                  DropdownMenuItem(
                    value: WalletType.ewallet,
                    child: Text(l10n.walletTypeEwallet),
                  ),
                  DropdownMenuItem(
                    value: WalletType.other,
                    child: Text(l10n.walletTypeOther),
                  ),
                ],
                onChanged: (v) =>
                    setDialogState(() => type = v ?? WalletType.cash),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('wallet-balance-field'),
                controller: balanceController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.initialBalance),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('wallet-reserved-field'),
                controller: reservedController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l10n.walletReserved),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('wallet-save'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;

    final input = WalletInput(
      name: nameController.text.trim(),
      type: type,
      initialBalance: int.tryParse(digitsOnly(balanceController.text)) ?? 0,
      reservedAmount: int.tryParse(digitsOnly(reservedController.text)) ?? 0,
      sortOrder: existing?.sortOrder ?? 0,
    );
    final error = input.validate();
    final repo = ref.read(walletRepositoryProvider);
    final result = error != null
        ? Failure<dynamic>(FailureCode.validation, error)
        : existing == null
        ? await repo.create(input)
        : await repo.update(existing.id, input);
    if (!mounted) return;
    if (result is Failure) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message ?? l10n.loadError)));
      return;
    }
    _reloadSync();
  }

  Future<void> _setArchived(Wallet wallet, bool archived) async {
    final result = await ref
        .read(walletRepositoryProvider)
        .setArchived(wallet.id, archived);
    if (!mounted) return;
    if (result is Failure) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message ?? 'Lỗi')));
      return;
    }
    _reloadSync();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navWallets),
        actions: [
          IconButton(
            key: const Key('add-wallet'),
            tooltip: l10n.addWallet,
            icon: const Icon(Icons.add),
            onPressed: () => _showForm(),
          ),
        ],
      ),
      body: FutureBuilder<Result<List<_WalletBalance>>>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (data case Failure(:final message)) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message ?? l10n.loadError),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _reloadSync,
                    child: Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          final items = (data as Success<List<_WalletBalance>>).value;
          if (items.isEmpty) {
            return Center(
              child: Text(l10n.emptyWallets, key: const Key('empty-wallets')),
            );
          }
          final active = items.where((e) => !e.wallet.isArchived).toList();
          final archived = items.where((e) => e.wallet.isArchived).toList();
          return ListView(
            children: [
              for (final e in active) _tile(context, l10n, e),
              if (archived.isNotEmpty)
                ExpansionTile(
                  title: Text(l10n.archivedSection),
                  children: [for (final e in archived) _tile(context, l10n, e)],
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    AppLocalizations l10n,
    _WalletBalance entry,
  ) {
    final wallet = entry.wallet;
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.account_balance_wallet)),
      title: Text(wallet.name),
      subtitle: Text(
        '${switch (wallet.type) {
          WalletType.cash => l10n.walletTypeCash,
          WalletType.bank => l10n.walletTypeBank,
          WalletType.ewallet => l10n.walletTypeEwallet,
          WalletType.other => l10n.walletTypeOther,
        }} · ${l10n.walletUsable}: ${formatVnd(entry.usable)}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatVnd(entry.balance),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: entry.balance < 0
                  ? Theme.of(context).colorScheme.error
                  : null,
            ),
          ),
          PopupMenuButton<String>(
            key: ValueKey('wallet-menu-${wallet.id}'),
            icon: const Icon(Icons.more_vert),
            itemBuilder: (context) => [
              PopupMenuItem(value: 'edit', child: Text(l10n.edit)),
              PopupMenuItem(
                value: 'archive',
                child: Text(wallet.isArchived ? l10n.unarchive : l10n.archive),
              ),
            ],
            onSelected: (value) {
              if (value == 'edit') {
                _showForm(existing: wallet);
              } else {
                _setArchived(wallet, !wallet.isArchived);
              }
            },
          ),
        ],
      ),
      onTap: () => _showForm(existing: wallet),
    );
  }
}
