import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/features/settings/presentation/settings_screen.dart';
import 'package:smartledger/l10n/app_localizations.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);
  });

  test('FR-SET-01: mặc định theo hệ thống, lưu và đọc lại light/dark', () async {
    expect(await container.read(themeModeProvider.future), ThemeMode.system);

    await container.read(themeModeSetterProvider)(ThemeMode.dark);
    expect(await container.read(themeModeProvider.future), ThemeMode.dark);

    await container.read(themeModeSetterProvider)(ThemeMode.light);
    expect(await container.read(themeModeProvider.future), ThemeMode.light);

    await container.read(themeModeSetterProvider)(ThemeMode.system);
    expect(await container.read(themeModeProvider.future), ThemeMode.system);
  });

  testWidgets('FR-SET-01: màn hình cài đặt đổi theme qua nút', (tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(await container.read(themeModeProvider.future), ThemeMode.system);
    await tester.tap(find.byKey(const Key('settings-theme-dark')));
    await tester.pumpAndSettle();
    expect(await container.read(themeModeProvider.future), ThemeMode.dark);
  });
}
