import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/app.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/voice_recognizer.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/settings/domain/token_store.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

class _FixedClock implements Clock {
  _FixedClock(this._fixed);

  final DateTime _fixed;

  @override
  DateTime now() => _fixed;
}

class _FakeTokenStore implements TokenStore {
  @override
  Future<String?> readToken() async => null;

  @override
  Future<void> writeToken(String token) async {}

  @override
  Future<void> deleteToken() async {}
}

/// FR-SET-02: gateway giả — health và extractText đều điều khiển được.
class _FakeGateway implements AiGateway {
  _FakeGateway({required Result<AiHealth> health, this.extract})
    : _health = health;

  final Result<AiHealth> _health;
  final Result<AiExtraction>? extract;

  @override
  Future<Result<AiHealth>> health() async => _health;

  @override
  Future<Result<AiExtraction>> extractText(AiTextRequest request) async =>
      extract ?? const Failure<AiExtraction>(FailureCode.aiUnavailable, 'fake');

  @override
  Future<Result<AiExtraction>> extractImage(AiImageRequest request) async =>
      const Failure<AiExtraction>(FailureCode.aiUnavailable, 'fake');
}

/// FR-CAP-05: recognizer giả — phát transcript hoặc lỗi ngay khi start.
class _FakeRecognizer implements VoiceRecognizer {
  _FakeRecognizer({this.available = true, this.transcript, this.failure});

  @override
  final bool available;

  final String? transcript;
  final Result<String>? failure;
  final StreamController<Result<String>> _controller =
      StreamController<Result<String>>.broadcast();

  bool _listening = false;
  bool stopCalled = false;

  @override
  bool get isListening => _listening;

  @override
  Stream<Result<String>> start({String locale = 'vi_VN'}) {
    _listening = true;
    final first = failure ?? (transcript == null ? null : Success(transcript!));
    if (first != null) {
      Future<void>.microtask(() {
        if (!_controller.isClosed) _controller.add(first);
      });
    }
    return _controller.stream;
  }

  @override
  Future<void> stop() async {
    stopCalled = true;
    _listening = false;
  }

  @override
  void dispose() {
    _controller.close();
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('vi'));

  late AppDatabase db;
  late _FakeTokenStore tokens;

  setUp(() {
    db = AppDatabase.memory();
    tokens = _FakeTokenStore();
  });

  tearDown(() => db.close());

  Future<void> saveModeB({String baseUrl = 'http://127.0.0.1:8000'}) async {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        tokenStoreProvider.overrideWithValue(tokens),
      ],
    );
    addTearDown(container.dispose);
    final saved = await container
        .read(aiSettingsRepositoryProvider)
        .save(
          AiSettings(mode: AiMode.b, baseUrl: baseUrl, token: 'fake-token'),
        );
    expect(saved, isA<Success<void>>());
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    _FakeRecognizer? recognizer,
    AiGateway? gateway,
    bool navigateToCapture = true,
  }) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        tokenStoreProvider.overrideWithValue(tokens),
        clockProvider.overrideWithValue(
          _FixedClock(DateTime(2026, 12, 4, 9, 30)),
        ),
        voiceRecognizerProvider.overrideWithValue(
          recognizer ?? _FakeRecognizer(),
        ),
        if (gateway != null) aiGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SmartLedgerApp(),
      ),
    );
    await tester.pumpAndSettle();
    if (navigateToCapture) {
      await tester.tap(find.byKey(const Key('fab-smart-capture')));
      await tester.pumpAndSettle();
    }
    return container;
  }

  Future<void> createWallet(ProviderContainer container) async {
    final result = await container
        .read(walletRepositoryProvider)
        .create(
          const WalletInput(
            name: 'Tiền mặt',
            type: WalletType.cash,
            initialBalance: 0,
            sortOrder: 0,
          ),
        );
    expect(result, isA<Success<Wallet>>());
  }

  testWidgets('FR-CAP-05: chỉ báo A mặc định, tap mở cài đặt AI', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.byKey(const Key('ai-mode-indicator')), findsOneWidget);
    expect(find.text(l10n.captureModeA), findsOneWidget);
    await tester.tap(find.byKey(const Key('ai-mode-indicator')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.aiSettingsTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FR-CAP-05: mode B health ok → chỉ báo B, vẫn nhập được', (
    tester,
  ) async {
    await saveModeB();
    final gateway = _FakeGateway(
      health: Success(
        AiHealth(
          schemaVersion: 1,
          status: 'ok',
          pipelineVersion: 'prompt-abc',
          llmModel: 'qwen2.5:3b',
          supportsText: true,
        ),
      ),
    );
    await pumpApp(tester, gateway: gateway);

    expect(find.text(l10n.aiModeIndicatorB), findsOneWidget);
    expect(find.byKey(const Key('capture-input')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FR-CAP-05: health lỗi → chỉ báo lỗi, vẫn nhập được', (
    tester,
  ) async {
    await saveModeB();
    final gateway = _FakeGateway(
      health: const Failure<AiHealth>(FailureCode.aiUnavailable, '503'),
    );
    await pumpApp(tester, gateway: gateway);

    expect(find.text(l10n.aiModeIndicatorError), findsOneWidget);
    final input = tester.widget<TextField>(
      find.byKey(const Key('capture-input')),
    );
    expect(input.enabled, isNot(false));
    await tester.enterText(find.byKey(const Key('capture-input')), 'bún 40k');
    expect(tester.takeException(), isNull);
  });

  testWidgets('FR-CAP-05: mic fake → draft voice → source voice_ai', (
    tester,
  ) async {
    final container = await pumpApp(
      tester,
      recognizer: _FakeRecognizer(transcript: 'cà phê 30k'),
    );
    await createWallet(container);

    await tester.tap(find.byKey(const Key('capture-voice')));
    await tester.pumpAndSettle();
    final input = tester.widget<TextField>(
      find.byKey(const Key('capture-input')),
    );
    expect(input.controller!.text, 'cà phê 30k');

    await tester.tap(find.byKey(const Key('capture-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('draft-save')), findsOneWidget);
    await tester.tap(find.byKey(const Key('draft-save')));
    await tester.pumpAndSettle();

    final txns = await container.read(transactionRepositoryProvider).list();
    expect(txns, isA<Success<List<Transaction>>>());
    final values = (txns as Success<List<Transaction>>).value;
    expect(values, hasLength(1));
    expect(values.single.source, 'voice_ai');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'FR-CAP-05: quyền micro bị từ chối → snackbar, focus, không draft',
    (tester) async {
      final container = await pumpApp(
        tester,
        recognizer: _FakeRecognizer(
          failure: const Failure<String>(VoiceFailure.permissionDenied),
        ),
      );
      await createWallet(container);

      await tester.tap(find.byKey(const Key('capture-voice')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.captureVoiceDenied), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('capture-input')))
            .focusNode
            ?.hasFocus,
        isTrue,
      );
      final txns = await container.read(transactionRepositoryProvider).list();
      expect((txns as Success<List<Transaction>>).value, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('FR-CAP-05: recognizer unavailable → mic disabled + tooltip', (
    tester,
  ) async {
    final recognizer = _FakeRecognizer(available: false);
    await pumpApp(tester, recognizer: recognizer);

    final mic = tester.widget<IconButton>(
      find.byKey(const Key('capture-voice')),
    );
    expect(mic.onPressed, isNull);
    expect(mic.tooltip, l10n.captureVoiceUnavailable);
    expect(recognizer.isListening, isFalse);
  });

  testWidgets('FR-CAP-10: fallback A → snackbar nhẹ, vẫn tạo draft', (
    tester,
  ) async {
    await saveModeB();
    final gateway = _FakeGateway(
      health: Success(
        AiHealth(
          schemaVersion: 1,
          status: 'ok',
          pipelineVersion: 'prompt-abc',
          supportsText: true,
        ),
      ),
      extract: const Failure<AiExtraction>(FailureCode.aiUnavailable, '503'),
    );
    final container = await pumpApp(tester, gateway: gateway);
    await createWallet(container);

    await tester.enterText(
      find.byKey(const Key('capture-input')),
      'cà phê 30k',
    );
    await tester.tap(find.byKey(const Key('capture-send')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.captureFallback), findsOneWidget);
    expect(find.byKey(const Key('draft-save')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
