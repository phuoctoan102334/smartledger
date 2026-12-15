import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/router/app_router.dart';
import 'package:smartledger/core/theme/app_theme.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Widget gốc: theme Material 3 (§10.5), l10n tiếng Việt (v1 chỉ vi),
/// điều hướng GoRouter (§10.1). Router dựng một lần trong State để không mất
/// lịch sử điều hướng khi rebuild. FR-SET-01: themeMode lấy từ cài đặt đã lưu.
class SmartLedgerApp extends ConsumerStatefulWidget {
  const SmartLedgerApp({super.key});

  @override
  ConsumerState<SmartLedgerApp> createState() => _SmartLedgerAppState();
}

class _SmartLedgerAppState extends ConsumerState<SmartLedgerApp> {
  late final GoRouter _router = buildRouter();

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider).value ?? ThemeMode.system;
    return MaterialApp.router(
      title: 'SmartLedger',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: _router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
