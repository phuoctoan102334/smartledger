import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/features/settings/presentation/ai_quality_screen.dart';
import 'package:smartledger/l10n/app_localizations.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
  });

  GoRouter buildRouter() => GoRouter(
        initialLocation: '/settings/ai-quality',
        routes: [
          GoRoute(
            path: '/settings',
            builder: (context, state) => const Scaffold(
              key: Key('settings-home'),
              body: SizedBox.shrink(),
            ),
          ),
          GoRoute(
            path: '/settings/ai-quality',
            builder: (context, state) => const AiQualityScreen(),
          ),
        ],
      );

  testWidgets('I11: nut back tren man chat luong AI quay ve Settings',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp.router(
          routerConfig: buildRouter(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Mở bằng context.go → không có route để pop; nút back phải tự quay về.
    expect(find.byKey(const Key('ai-quality-back')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ai-quality-back')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings-home')), findsOneWidget);
    expect(find.byType(AiQualityScreen), findsNothing);
  });
}
