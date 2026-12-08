import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/application/ai_capture.dart';
import 'package:smartledger/features/capture/application/parse_capture.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/category/domain/category_repository.dart';
import 'package:smartledger/features/category/data/category_resolver_impl.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';

import '../../helpers/result_matchers.dart';

class _FixedClock implements Clock {
  const _FixedClock(this._fixed);

  final DateTime _fixed;

  @override
  DateTime now() => _fixed;
}

/// Fake ở ranh giới [AiGateway] — application không biết gì về dio/mạng.
class _FakeAiGateway implements AiGateway {
  _FakeAiGateway({
    this.onExtract,
    this.delay = Duration.zero,
    this.throwOnExtract,
  });

  final Future<Result<AiExtraction>> Function(AiTextRequest)? onExtract;
  final Duration delay;
  final Object? throwOnExtract;

  int healthCalls = 0;
  int extractCalls = 0;
  AiTextRequest? lastRequest;

  @override
  Future<Result<AiHealth>> health() async {
    healthCalls++;
    return const Failure<AiHealth>(FailureCode.aiUnavailable);
  }

  @override
  Future<Result<AiExtraction>> extractText(AiTextRequest request) async {
    extractCalls++;
    lastRequest = request;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    if (throwOnExtract != null) throw throwOnExtract!;
    final handler = onExtract;
    if (handler == null) {
      return Success<AiExtraction>(_extraction(const <AiItem>[]));
    }
    return handler(request);
  }

  @override
  Future<Result<AiExtraction>> extractImage(AiImageRequest request) =>
      throw UnimplementedError('Task 8 chỉ điều phối văn bản/giọng nói');
}

/// Không có ví → parser local trả Failure; không cần mở CSDL thứ hai.
class _NoWallets extends WalletRepositoryImpl {
  _NoWallets(super.db, {super.clock});

  @override
  Future<Result<List<Wallet>>> list({bool includeArchived = false}) async =>
      const Success<List<Wallet>>(<Wallet>[]);
}

/// Đếm số lần gọi `create`/`list` để khẳng định BR-01 và context limit 20.
class _RecordingTransactions extends TransactionRepositoryImpl {
  _RecordingTransactions(super.db, {super.clock});

  final List<TransactionQuery> listQueries = <TransactionQuery>[];
  int createCalls = 0;

  @override
  Future<Result<Transaction>> create(TransactionInput input) async {
    createCalls++;
    return super.create(input);
  }

  @override
  Future<Result<List<Transaction>>> list([
    TransactionQuery query = const TransactionQuery(),
  ]) async {
    listQueries.add(query);
    return super.list(query);
  }
}

AiItem _aiItem(int amount, {String categoryId = 'ai-cat'}) => AiItem(
  type: 'expense',
  amount: amount,
  occurredAt: DateTime.parse('2026-12-03T12:00:00+07:00'),
  note: 'ăn phở',
  categoryId: categoryId,
  confidence: const <String, double>{'category': 0.9},
  evidence: const AiEvidence(amountText: '45k', source: 'llm'),
);

AiExtraction _extraction(
  List<AiItem> items, {
  String pipeline = 'parser-3.0+qwen+prompt-a1b2c3d4',
}) => AiExtraction(
  schemaVersion: 1,
  items: items,
  pipelineVersion: pipeline,
  mode: 'llm',
  latencyMs: 12,
);

void main() {
  late AppDatabase db;
  late Clock clock;
  late _RecordingTransactions transactions;
  late CategoryRepository categories;
  late DraftRepository drafts;
  late ParseCapture parse;
  late Wallet wallet;

  setUp(() async {
    db = AppDatabase.memory();
    clock = _FixedClock(DateTime.utc(2026, 12, 4, 1, 30));
    transactions = _RecordingTransactions(db, clock: clock);
    categories = CategoryRepositoryImpl(db, clock: clock);
    drafts = DraftRepositoryImpl(db, clock: clock);
    parse = ParseCapture(
      TextParser(clock: clock),
      drafts,
      CategoryResolverImpl(db),
      WalletRepositoryImpl(db, clock: clock),
      transactions,
    );
    final created = await WalletRepositoryImpl(db, clock: clock).create(
      const WalletInput(
        name: 'Tiền mặt',
        type: WalletType.cash,
        initialBalance: 0,
        sortOrder: 0,
      ),
    );
    wallet = unwrap(created);
  });

  tearDown(() => db.close());

  AiCapture build(
    _FakeAiGateway gateway, {
    AiMode mode = AiMode.a,
    Duration timeout = const Duration(seconds: 3),
  }) => AiCapture(
    parse: parse,
    settings: AiSettings(
      mode: mode,
      baseUrl: AiSettings.defaultBaseUrl,
      token: '',
    ),
    gateway: gateway,
    categories: categories,
    transactions: transactions,
    clock: clock,
    timeout: timeout,
  );

  group('AiCapture dieu phoi A/B (M4.8)', () {
    test('mode A: khong goi gateway, draft text_ai, pipeline mode-a', () async {
      final gateway = _FakeAiGateway();

      final draft = unwrap(await build(gateway).call('cà phê 45k'));

      expect(gateway.extractCalls, 0);
      expect(gateway.healthCalls, 0);
      expect(draft.status, DraftStatus.ready);
      expect(draft.pipelineVersion, 'parser-2.0+mode-a');
      expect(draft.inputType, DraftInputType.text);
      expect(draft.inputType.draftSource, 'text_ai');
      expect(draft.items.single.amount, 45000);
      expect(draft.flags, isNot(contains('ai_fallback')));
      expect(transactions.createCalls, 0);
    });

    test(
      'mode B text: pipeline co version cua service, context categories/merchants',
      () async {
        final category = unwrap(
          await categories.create(
            const CategoryInput(name: 'Ai cat', kind: CategoryKind.expense),
          ),
        );
        unwrap(
          await transactions.create(
            TransactionInput(
              walletId: wallet.id,
              type: TxnType.expense,
              amount: 20000,
              occurredAt: DateTime.utc(2026, 12, 3),
              merchant: 'Quán cũ',
            ),
          ),
        );
        final ai = _extraction(<AiItem>[
          _aiItem(45000, categoryId: category.id),
        ]);
        final gateway = _FakeAiGateway(onExtract: (_) async => Success(ai));

        final draft = unwrap(
          await build(gateway, mode: AiMode.b).call('cà phê 45k'),
        );

        expect(gateway.extractCalls, 1);
        expect(draft.status, DraftStatus.ready);
        expect(
          draft.pipelineVersion,
          'parser-2.0+mode-b@${ai.pipelineVersion}',
        );
        expect(draft.inputType.draftSource, 'text_ai');
        expect(draft.items.single.amount, 45000);
        expect(draft.items.single.categoryId, category.id);
        final request = gateway.lastRequest!;
        expect(request.inputType, 'text');
        expect(request.categories.map((c) => c.id), contains(category.id));
        expect(request.recentMerchants, contains('Quán cũ'));
        expect(
          transactions.listQueries.map((q) => q.limit),
          contains(20),
          reason: 'phải lấy recent merchants với limit 20 trước khi gọi AI',
        );
      },
    );

    test('mode B voice: input_type=voice, source voice_ai', () async {
      final gateway = _FakeAiGateway(
        onExtract: (_) async => Success(_extraction(<AiItem>[_aiItem(45000)])),
      );

      final draft = unwrap(
        await build(
          gateway,
          mode: AiMode.b,
        ).call('cà phê 45k', inputType: DraftInputType.voice),
      );

      expect(gateway.lastRequest!.inputType, 'voice');
      expect(draft.inputType, DraftInputType.voice);
      expect(draft.inputType.draftSource, 'voice_ai');
      expect(draft.pipelineVersion, startsWith('parser-2.0+mode-b@'));
    });

    test(
      'mode B fallback: timeout/aiUnavailable/aiInvalidResponse van ra draft ready',
      () async {
        for (final code in <String>[
          FailureCode.timeout,
          FailureCode.aiUnavailable,
          FailureCode.aiInvalidResponse,
        ]) {
          final gateway = _FakeAiGateway(
            onExtract: (_) async => Failure<AiExtraction>(code),
          );

          final draft = unwrap(
            await build(gateway, mode: AiMode.b).call('cà phê 45k'),
          );

          expect(draft.status, DraftStatus.ready, reason: code);
          expect(draft.flags, contains('ai_fallback'), reason: code);
          expect(draft.pipelineVersion, 'parser-2.0+mode-a', reason: code);
          expect(draft.items.single.amount, 45000, reason: code);
          expect(transactions.createCalls, 0, reason: 'BR-01: $code');
          expect(unwrap(await transactions.list()), isEmpty, reason: code);
        }
      },
    );

    test('mode B: DTO parse duoc nhung items rong -> fallback', () async {
      final gateway = _FakeAiGateway(
        onExtract: (_) async => const Success<AiExtraction>(
          AiExtraction(
            schemaVersion: 1,
            items: <AiItem>[],
            pipelineVersion: 'parser-3.0+empty',
            mode: 'llm',
            latencyMs: 1,
          ),
        ),
      );

      final draft = unwrap(
        await build(gateway, mode: AiMode.b).call('cà phê 45k'),
      );

      expect(draft.status, DraftStatus.ready);
      expect(draft.flags, contains('ai_fallback'));
      expect(draft.items.single.amount, 45000);
      expect(transactions.createCalls, 0);
    });

    test('mode B: gateway hung > 3s -> fallback trong < 3.5s', () async {
      final gateway = _FakeAiGateway(delay: const Duration(seconds: 30));
      final stopwatch = Stopwatch()..start();

      final draft = unwrap(
        await build(gateway, mode: AiMode.b).call('cà phê 45k'),
      );
      stopwatch.stop();

      expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 3500)));
      expect(draft.flags, contains('ai_fallback'));
      expect(draft.items.single.amount, 45000);
    });

    test(
      'mode B: gateway nem exception -> fallback, khong throw ra UI',
      () async {
        final gateway = _FakeAiGateway(throwOnExtract: StateError('boom'));

        final draft = unwrap(
          await build(gateway, mode: AiMode.b).call('cà phê 45k'),
        );

        expect(draft.flags, contains('ai_fallback'));
        expect(draft.status, DraftStatus.ready);
      },
    );

    test(
      'parse local fail (khong co vi) -> Failure, khong goi gateway',
      () async {
        final noWalletParse = ParseCapture(
          TextParser(clock: clock),
          DraftRepositoryImpl(db, clock: clock),
          CategoryResolverImpl(db),
          _NoWallets(db, clock: clock),
          transactions,
        );
        final gateway = _FakeAiGateway();
        final capture = AiCapture(
          parse: noWalletParse,
          settings: const AiSettings(
            mode: AiMode.b,
            baseUrl: AiSettings.defaultBaseUrl,
            token: '',
          ),
          gateway: gateway,
          categories: categories,
          transactions: transactions,
          clock: clock,
        );

        final result = await capture.call('cà phê 45k');

        expect(unwrapFailure(result).code, FailureCode.validation);
        expect(gateway.extractCalls, 0);
      },
    );

    test(
      'aiCaptureProvider duoc wired va mode A mac dinh khong co gateway',
      () async {
        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            clockProvider.overrideWithValue(clock),
          ],
        );
        addTearDown(container.dispose);

        expect(container.read(aiCaptureProvider), isA<AiCapture>());
        expect(container.read(aiGatewayProvider), isNull);
      },
    );
  });
}
