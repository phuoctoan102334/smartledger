import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/l10n/app_localizations.dart';

class _Destination {
  const _Destination(this.path, this.icon, this.labelOf);

  final String path;
  final IconData icon;
  final String Function(AppLocalizations l10n) labelOf;
}

/// Khung điều hướng §10.1: mobile (<600dp) thanh dưới, desktop (≥600dp) rail
/// bên trái; M2 thêm tab Hộp bản nháp và FAB nhập thông minh cạnh FAB thêm
/// thủ công. Ctrl+N mở nhập thông minh ở mọi tab.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  static final List<_Destination> _destinations = [
    _Destination('/transactions', Icons.receipt_long, (l) => l.navTransactions),
    _Destination('/drafts', Icons.inbox, (l) => l.navDrafts),
    _Destination('/wallets', Icons.account_balance_wallet, (l) => l.navWallets),
    _Destination('/categories', Icons.sell, (l) => l.navCategories),
    _Destination('/dashboard', Icons.dashboard, (l) => l.navDashboard),
    _Destination('/settings', Icons.settings, (l) => l.settingsTitle),
  ];

  int get _index => switch (location) {
    '/dashboard' => 4,
    '/budgets' => 4,
    '/drafts' => 1,
    '/wallets' => 2,
    '/categories' => 3,
    '/settings' => 5,
    _ when location.startsWith('/settings/') => 5,
    _ when location.startsWith('/reports/') => 4,
    _ => 0,
  };

  void _go(BuildContext context, int index) =>
      context.go(_destinations[index].path);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = [for (final d in _destinations) d.labelOf(l10n)];
    final navigationBarDestinations = [
      for (var i = 0; i < _destinations.length; i++)
        NavigationDestination(
          icon: Icon(_destinations[i].icon),
          selectedIcon: Icon(_destinations[i].icon),
          label: labels[i],
        ),
    ];
    final railDestinations = [
      for (var i = 0; i < _destinations.length; i++)
        NavigationRailDestination(
          icon: Icon(_destinations[i].icon),
          label: Text(labels[i]),
        ),
    ];
    final fab = _index == 0
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.extended(
                key: const Key('fab-smart-capture'),
                heroTag: 'fab-smart-capture',
                onPressed: () => context.push('/capture'),
                icon: const Icon(Icons.auto_awesome),
                label: Text(l10n.captureSend),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.extended(
                key: const Key('fab-add-transaction'),
                heroTag: 'fab-add-transaction',
                onPressed: () => context.push('/transactions/new'),
                icon: const Icon(Icons.add),
                label: Text(l10n.addTransaction),
              ),
            ],
          )
        : null;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            context.push('/capture'),
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 600) {
            return Scaffold(
              bottomNavigationBar: NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (i) => _go(context, i),
                destinations: navigationBarDestinations,
              ),
              floatingActionButton: fab,
              body: child,
            );
          }
          return Scaffold(
            floatingActionButton: fab,
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _index,
                  onDestinationSelected: (i) => _go(context, i),
                  labelType: constraints.maxWidth >= 840
                      ? NavigationRailLabelType.all
                      : NavigationRailLabelType.none,
                  destinations: railDestinations,
                ),
                const VerticalDivider(width: 1),
                Expanded(child: child),
              ],
            ),
          );
        },
      ),
    );
  }
}
