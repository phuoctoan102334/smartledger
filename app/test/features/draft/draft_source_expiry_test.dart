import 'package:drift/drift.dart' show TableOrViewStatements, Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart'
    show AppDatabase, TransactionDraftsCompanion;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

class _MutableClock implements Clock {
  _MutableClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration d) => _now = _now.add(d);
}

DraftItem _item({int amount = 45000}) => DraftItem(
  type: TxnType.expense,
  amount: amount,
  occurredAt: DateTime.utc(2026, 12, 3, 12),
  walletId: 'w1',
  categoryId: 'c1',
  merchant: 'Pho 24',
  note: 'an pho',
  confidence: const {'amount': 0.98, 'date': 0.95},
);

void main() {
  final start = DateTime.utc(2026, 12, 7, 9, 30);

  late AppDatabase db;
  late ProviderContainer container;
  late _MutableClock clock;
  late DraftRepository drafts;
  late TransactionRepository transactions;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    clock = _MutableClock(start);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(clock),
      ],
    );
    addTearDown(container.dispose);
    drafts = container.read(draftRepositoryProvider);
    transactions = container.read(transactionRepositoryProvider);
  });

  Future<DraftView> create({
    DraftInputType inputType = DraftInputType.text,
    String? attachmentId,
    DateTime? expiresAt,
    List<DraftItem>? items,
  }) async {
    final result = await drafts.createFromCapture(
      items ?? [_item()],
      'an pho 45k',
      'parser-2.0+mode-a',
      inputType: inputType,
      attachmentId: attachmentId,
      expiresAt: expiresAt,
    );
    expect(result, isA<Success<DraftView>>());
    return (result as Success<DraftView>).value;
  }

  Future<String> insertRaw({
    required String id,
    required DraftStatus status,
    required int createdAt,
    int? expiresAt,
  }) async {
    await db
        .into(db.transactionDrafts)
        .insert(
          TransactionDraftsCompanion.insert(
            id: id,
            inputType: 'text',
            rawText: 'raw',
            status: Value(status.dbValue),
            expiresAt: Value(expiresAt),
            createdAt: createdAt,
            updatedAt: createdAt,
          ),
        );
    return id;
  }

  Future<int> discardedEvents() async {
    final rows = await db.aiEvents.select().get();
    return rows.where((e) => e.eventType == 'discarded').length;
  }

  group('FR-CAP-05/06: source theo input type', () {
    test('text -> text_ai', () async {
      final draft = await create(inputType: DraftInputType.text);
      expect(draft.inputType, DraftInputType.text);
      final txn =
          (await container.read(confirmDraftProvider)(draft)
                  as Success<Transaction>)
              .value;
      expect(txn.source, 'text_ai');
    });

    test('voice -> voice_ai', () async {
      final draft = await create(inputType: DraftInputType.voice);
      expect(draft.inputType, DraftInputType.voice);
      final txn =
          (await container.read(confirmDraftProvider)(draft)
                  as Success<Transaction>)
              .value;
      expect(txn.source, 'voice_ai');
    });

    test('image -> receipt_ocr', () async {
      final draft = await create(inputType: DraftInputType.image);
      expect(draft.inputType, DraftInputType.image);
      final txn =
          (await container.read(confirmDraftProvider)(draft)
                  as Success<Transaction>)
              .value;
      expect(txn.source, 'receipt_ocr');
    });

    test('dbValue round-trip và mặc định text', () {
      for (final type in DraftInputType.values) {
        expect(DraftInputType.fromDb(type.dbValue), type);
      }
      expect(DraftInputType.fromDb('khong-hop-le'), DraftInputType.text);
      expect(DraftInputType.fromDb(null), DraftInputType.text);
    });
  });

  group('FR-DRF-04: hết hạn', () {
    test('mặc định expiresAt = createdAt + 30 ngày (UTC)', () async {
      final draft = await create();
      expect(draft.expiresAt, isNotNull);
      expect(draft.expiresAt!.isUtc, isTrue);
      expect(draft.expiresAt, start.add(const Duration(days: 30)));
    });

    test('expiresAt tường minh được giữ nguyên (quy về UTC)', () async {
      final explicit = DateTime.utc(2027, 1, 15, 8);
      final draft = await create(expiresAt: explicit);
      expect(draft.expiresAt, explicit);
    });

    test('attachmentId được lưu và đọc lại', () async {
      final draft = await create(
        inputType: DraftInputType.image,
        attachmentId: 'att-1',
      );
      expect(draft.attachmentId, 'att-1');
      final reloaded = await drafts.byId(draft.id);
      final row = (reloaded as Success<DraftView>).value;
      expect(row.attachmentId, 'att-1');
      expect(row.inputType, DraftInputType.image);
    });

    test('purge chỉ đụng created|ready đã hết hạn', () async {
      final nowMs = start.millisecondsSinceEpoch;
      final expiredReady = await insertRaw(
        id: 'expired-ready',
        status: DraftStatus.ready,
        createdAt: nowMs - const Duration(days: 40).inMilliseconds,
        expiresAt: nowMs - const Duration(days: 1).inMilliseconds,
      );
      final expiredCreated = await insertRaw(
        id: 'expired-created',
        status: DraftStatus.created,
        createdAt: nowMs - const Duration(days: 31).inMilliseconds,
        // expiresAt null: dùng createdAt + maxAge.
      );
      final freshReady = await create();
      final freshNoExpiry = await insertRaw(
        id: 'fresh-no-expiry',
        status: DraftStatus.created,
        createdAt: nowMs - const Duration(days: 10).inMilliseconds,
      );
      final confirmed = await insertRaw(
        id: 'confirmed',
        status: DraftStatus.confirmed,
        createdAt: nowMs - const Duration(days: 40).inMilliseconds,
        expiresAt: nowMs - const Duration(days: 1).inMilliseconds,
      );
      final discarded = await insertRaw(
        id: 'discarded',
        status: DraftStatus.discarded,
        createdAt: nowMs - const Duration(days: 40).inMilliseconds,
        expiresAt: nowMs - const Duration(days: 1).inMilliseconds,
      );
      final failed = await insertRaw(
        id: 'failed',
        status: DraftStatus.failed,
        createdAt: nowMs - const Duration(days: 40).inMilliseconds,
        expiresAt: nowMs - const Duration(days: 1).inMilliseconds,
      );
      // Draft tạo qua repo với hạn đã qua lúc tạo.
      final repoExpired = await create(
        expiresAt: start.subtract(const Duration(days: 1)),
      );

      final purged = await drafts.purgeExpired();
      expect(purged, isA<Success<int>>());
      expect((purged as Success<int>).value, 3);

      Future<DraftStatus> statusOf(String id) async {
        final row = (await drafts.byId(id) as Success<DraftView>).value;
        return row.status;
      }

      expect(await statusOf(expiredReady), DraftStatus.discarded);
      expect(await statusOf(expiredCreated), DraftStatus.discarded);
      expect(await statusOf(repoExpired.id), DraftStatus.discarded);
      expect(await statusOf(freshReady.id), DraftStatus.ready);
      expect(await statusOf(freshNoExpiry), DraftStatus.created);
      expect(await statusOf(confirmed), DraftStatus.confirmed);
      expect(await statusOf(discarded), DraftStatus.discarded);
      expect(await statusOf(failed), DraftStatus.failed);

      // Mỗi draft bị purge ghi đúng một ai_event `discarded`.
      expect(await discardedEvents(), 3);

      // BR-01: purge không tạo giao dịch nào.
      final txns = await transactions.list();
      expect((txns as Success<List<Transaction>>).value, isEmpty);
    });

    test('draft chưa hết hạn thì purge trả 0', () async {
      await create();
      final purged = await drafts.purgeExpired();
      expect((purged as Success<int>).value, 0);
      expect(await discardedEvents(), 0);
    });

    test('purge cập nhật updatedAt của draft bị bỏ', () async {
      final draft = await create();
      final before = draft.expiresAt!;
      clock.advance(const Duration(days: 31));
      final purgedAt = clock.now().toUtc().millisecondsSinceEpoch;
      await drafts.purgeExpired();
      final row = (await drafts.byId(draft.id) as Success<DraftView>);
      expect(row.value.status, DraftStatus.discarded);
      // `expiresAt` không đổi khi purge; chỉ trạng thái đổi.
      expect(row.value.expiresAt, before);
      final raw =
          await (db.transactionDrafts.select()
                ..where((t) => t.id.equals(draft.id)))
              .getSingle();
      expect(raw.updatedAt, purgedAt);
    });
  });

  group('bỏ bản nháp: chặn trạng thái cuối', () {
    test('bỏ được draft failed', () async {
      final result = await drafts.createFromCapture(
        const [],
        'khong co so tien',
        'parser-2.0+mode-a',
      );
      final draft = (result as Success<DraftView>).value;
      expect(draft.status, DraftStatus.failed);

      final discarded = await drafts.discard(draft.id);
      expect(discarded, isA<Success<void>>());
      final reloaded = await drafts.byId(draft.id);
      expect(
        (reloaded as Success<DraftView>).value.status,
        DraftStatus.discarded,
      );
    });

    test('không bỏ được draft đã xác nhận', () async {
      final draft = await create();
      await container.read(confirmDraftProvider)(draft);

      final discarded = await drafts.discard(draft.id);
      expect(discarded, isA<Failure<void>>());
      expect(
        (discarded as Failure<void>).message,
        'Bản nháp đã được xác nhận hoặc đã bỏ.',
      );
      final reloaded = await drafts.byId(draft.id);
      expect(
        (reloaded as Success<DraftView>).value.status,
        DraftStatus.confirmed,
      );
    });

    test('không bỏ được draft đã bỏ (idempotent bị chặn)', () async {
      final draft = await create();
      expect(await drafts.discard(draft.id), isA<Success<void>>());
      final second = await drafts.discard(draft.id);
      expect(second, isA<Failure<void>>());
      expect((second as Failure<void>).code, FailureCode.validation);
    });
  });
}
