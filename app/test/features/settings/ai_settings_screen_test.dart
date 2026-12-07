import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/settings/data/ai_settings_repository_impl.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/settings/domain/ai_settings_repository.dart';
import 'package:smartledger/features/settings/domain/token_store.dart';
import 'package:smartledger/features/settings/presentation/ai_settings_screen.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import '../../helpers/result_matchers.dart';

/// FR-SET-02: gateway giả — không mở mạng, đếm số lần health được gọi.
class FakeAiGateway implements AiGateway {
  FakeAiGateway(this.healthResult);

  final Result<AiHealth> healthResult;
  int healthCalls = 0;

  @override
  Future<Result<AiHealth>> health() async {
    healthCalls++;
    return healthResult;
  }

  @override
  Future<Result<AiExtraction>> extractText(AiTextRequest request) =>
      throw UnimplementedError();

  @override
  Future<Result<AiExtraction>> extractImage(AiImageRequest request) =>
      throw UnimplementedError();
}

class FakeTokenStore implements TokenStore {
  @override
  Future<String?> readToken() async => null;

  @override
  Future<void> writeToken(String token) async {}

  @override
  Future<void> deleteToken() async {}
}

/// Repository điều khiển được để kiểm tra nút Lưu bị khoá trong lúc lưu.
class SlowSettingsRepository implements AiSettingsRepository {
  SlowSettingsRepository(this.result);

  final Completer<Result<void>> result;
  int saveCalls = 0;

  @override
  Future<Result<AiSettings>> read() async => const Success(AiSettings.defaults);

  @override
  Future<Result<void>> save(AiSettings settings) async {
    saveCalls++;
    return result.future;
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('vi'));

  late AppDatabase db;
  late AiSettingsRepository repo;
  late FakeTokenStore tokens;

  setUp(() {
    db = AppDatabase.memory();
    tokens = FakeTokenStore();
    repo = AiSettingsRepositoryImpl(db, tokens);
  });

  tearDown(() => db.close());

  Future<void> pumpScreen(
    WidgetTester tester, {
    AiSettingsRepository? repository,
    AiGateway? gateway,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          tokenStoreProvider.overrideWithValue(tokens),
          if (repository != null)
            aiSettingsRepositoryProvider.overrideWithValue(repository),
          if (gateway != null) aiGatewayProvider.overrideWithValue(gateway),
        ],
        child: MaterialApp(
          locale: const Locale('vi'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const AiSettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test(
    'FR-SET-02 chế độ A: không tạo AiClient, health trả aiUnavailable',
    () async {
      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          tokenStoreProvider.overrideWithValue(tokens),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(aiGatewayProvider), isNull);
      final health = await container.read(aiHealthProvider.future);
      expect(unwrapFailure(health).code, FailureCode.aiUnavailable);
    },
  );

  testWidgets('FR-SET-02 màn hình hiện mặc định A + ghi chú offline', (
    tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text(l10n.aiSettingsTitle), findsOneWidget);
    expect(find.text(l10n.aiModeAOfflineNote), findsOneWidget);
    expect(find.byKey(const Key('ai-mode-switch')), findsOneWidget);
    final urlField = tester.widget<TextField>(
      find.byKey(const Key('ai-url-field')),
    );
    expect(urlField.controller!.text, 'http://127.0.0.1:8000');
    expect(find.byKey(const Key('ai-lan-warning')), findsNothing);
  });

  testWidgets('FR-SET-02 token bị che, nút hiện/ẩn đổi obscureText', (
    tester,
  ) async {
    await pumpScreen(tester);

    TextField tokenField() =>
        tester.widget<TextField>(find.byKey(const Key('ai-token-field')));
    expect(tokenField().obscureText, isTrue);
    await tester.tap(find.byKey(const Key('ai-token-visibility')));
    await tester.pump();
    expect(tokenField().obscureText, isFalse);
    await tester.tap(find.byKey(const Key('ai-token-visibility')));
    await tester.pump();
    expect(tokenField().obscureText, isTrue);
  });

  testWidgets('FR-SET-02 health ok: hiện pipeline_version + model', (
    tester,
  ) async {
    const pipeline = 'prompt-abc123';
    const model = 'qwen2.5:3b';
    final gateway = FakeAiGateway(
      Success(
        AiHealth(
          schemaVersion: 1,
          status: 'ok',
          pipelineVersion: pipeline,
          llmModel: model,
          supportsText: true,
        ),
      ),
    );
    await repo.save(
      const AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://127.0.0.1:8000',
        token: 'secret-should-not-show',
      ),
    );
    await pumpScreen(tester, gateway: gateway);

    await tester.tap(find.byKey(const Key('ai-health-check')));
    await tester.pumpAndSettle();

    expect(gateway.healthCalls, 1);
    expect(find.text(l10n.aiHealthOk(pipeline, model)), findsOneWidget);
    expect(find.textContaining('secret-should-not-show'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FR-SET-02 503 → retryable/unavailable, không crash, không tự bật B',
    (tester) async {
      final gateway = FakeAiGateway(
        Failure(
          FailureCode.aiUnavailable,
          'model_unavailable',
          StateError('503'),
        ),
      );
      await pumpScreen(tester, gateway: gateway);

      await tester.tap(find.byKey(const Key('ai-health-check')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.aiHealthUnavailable), findsOneWidget);
      expect(
        tester.widget<Switch>(find.byKey(const Key('ai-mode-switch'))).value,
        isFalse,
      );
      // Override gateway ở đây cố tình bỏ qua logic "mode A không tạo client";
      // logic đó được kiểm tra trong test ProviderContainer ở trên.
      expect(gateway.healthCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('FR-SET-02 401 → unauthorized, không crash', (tester) async {
    final gateway = FakeAiGateway(
      Failure(FailureCode.unauthorized, 'unauthorized', StateError('401')),
    );
    await repo.save(
      const AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://127.0.0.1:8000',
        token: 'wrong-token',
      ),
    );
    await pumpScreen(tester, gateway: gateway);

    await tester.tap(find.byKey(const Key('ai-health-check')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.aiHealthUnauthorized), findsOneWidget);
    expect(find.textContaining('wrong-token'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FR-SET-02 cảnh báo HTTP khi host không phải loopback', (
    tester,
  ) async {
    await repo.save(
      const AiSettings(
        mode: AiMode.b,
        baseUrl: 'http://192.168.1.10:8000',
        token: '',
      ),
    );
    await pumpScreen(tester);

    expect(find.byKey(const Key('ai-lan-warning')), findsOneWidget);
    expect(find.text(l10n.aiLanPlaintextWarning), findsOneWidget);
  });

  testWidgets('FR-SET-02 bật B với URL LAN → cảnh báo ngay, trước khi lưu', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tester.enterText(
      find.byKey(const Key('ai-url-field')),
      'http://192.168.1.10:8000',
    );
    await tester.tap(find.byKey(const Key('ai-mode-switch')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai-lan-warning')), findsOneWidget);
    expect(
      tester.widget<Switch>(find.byKey(const Key('ai-mode-switch'))).value,
      isTrue,
    );
  });

  testWidgets('FR-SET-02 URL gõ dở không làm crash màn hình', (tester) async {
    await pumpScreen(tester);
    await tester.enterText(find.byKey(const Key('ai-url-field')), 'http://%zz');
    await tester.tap(find.byKey(const Key('ai-mode-switch')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('ai-mode-switch')), findsOneWidget);
  });

  testWidgets('FR-SET-02 nút Lưu bị khoá trong lúc lưu', (tester) async {
    final completer = Completer<Result<void>>();
    final slowRepo = SlowSettingsRepository(completer);
    await pumpScreen(tester, repository: slowRepo);

    ButtonStyleButton saveButton() =>
        tester.widget<ButtonStyleButton>(find.byKey(const Key('ai-save')));
    expect(saveButton().onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('ai-save')));
    await tester.pump();
    expect(saveButton().onPressed, isNull);
    expect(slowRepo.saveCalls, 1);

    completer.complete(const Success<void>(null));
    await tester.pumpAndSettle();
    expect(saveButton().onPressed, isNotNull);
  });
}
