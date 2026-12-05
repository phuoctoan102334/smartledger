import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/router/app_router.dart';
import 'package:smartledger/core/theme/app_theme.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Widget gốc: theme Material 3 (§10.5), l10n tiếng Việt (v1 chỉ vi),
/// điều hướng GoRouter (§10.1). Router dựng một lần trong State để không mất
/// lịch sử điều hướng khi rebuild.
class SmartLedgerApp extends StatefulWidget {
  const SmartLedgerApp({super.key});

  @override
  State<SmartLedgerApp> createState() => _SmartLedgerAppState();
}

class _SmartLedgerAppState extends State<SmartLedgerApp> {
  late final GoRouter _router = buildRouter();

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SmartLedger',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      routerConfig: _router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
