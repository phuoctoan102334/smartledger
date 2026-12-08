import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/core/widgets/ai_mode_indicator.dart';
import 'package:smartledger/l10n/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('vi'));

  Future<void> pumpIndicator(
    WidgetTester tester, {
    required AiMode mode,
    Result<AiHealth>? health,
    required VoidCallback onTap,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AiModeIndicator(mode: mode, health: health, onTap: onTap),
        ),
      ),
    );
  }

  testWidgets('FR-CAP-05: chỉ báo A có nhãn + icon riêng, tap được', (
    tester,
  ) async {
    var taps = 0;
    await pumpIndicator(tester, mode: AiMode.a, onTap: () => taps++);

    final indicator = find.byKey(const Key('ai-mode-indicator'));
    expect(indicator, findsOneWidget);
    expect(find.text(l10n.captureModeA), findsOneWidget);
    expect(find.byIcon(Icons.bolt), findsOneWidget);
    await tester.tap(indicator);
    expect(taps, 1);
  });

  testWidgets('FR-CAP-05: B + health ok hiện nhãn B', (tester) async {
    await pumpIndicator(
      tester,
      mode: AiMode.b,
      health: Success(
        AiHealth(
          schemaVersion: 1,
          status: 'ok',
          pipelineVersion: 'prompt-abc',
          supportsText: true,
        ),
      ),
      onTap: () {},
    );

    expect(find.text(l10n.aiModeIndicatorB), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done), findsOneWidget);
  });

  testWidgets('FR-CAP-05: B + health lỗi hiện nhãn lỗi, không chỉ màu', (
    tester,
  ) async {
    await pumpIndicator(
      tester,
      mode: AiMode.b,
      health: const Failure<AiHealth>(FailureCode.aiUnavailable, '503'),
      onTap: () {},
    );

    expect(find.text(l10n.aiModeIndicatorError), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
