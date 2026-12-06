import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

class _FixedClock implements Clock {
  _FixedClock(this.value);

  final DateTime value;

  @override
  DateTime now() => value;
}

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late DraftRepository draftRepository;
  late TransactionRepository transactionRepository;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        clockProvider.overrideWithValue(
          _FixedClock(DateTime(2026, 12, 4, 9, 30)),
        ),
      ],
    );
    addTearDown(container.dispose);
    draftRepository = container.read(draftRepositoryProvider);
    transactionRepository = container.read(transactionRepositoryProvider);
  });

  test('BR-01 confirm dung nhat: draft ready -> 1 giao dich text_ai', () async {
    final created = await draftRepository.createFromCapture(
      [
        DraftItem(
          type: TxnType.expense,
          amount: 45000,
          occurredAt: DateTime(2026, 12, 3, 12),
          walletId: 'w1',
          categoryId: 'c1',
          merchant: 'Pho 24',
          note: 'an pho',
          confidence: const {'amount': 0.98, 'date': 0.95},
        ),
      ],
      'an pho 45k hom qua',
      'parser-2.0+mode-a',
    );
    expect(created, isA<Success<DraftView>>());
    final draft = (created as Success<DraftView>).value;
    expect(draft.status, DraftStatus.ready);

    final result = await container.read(confirmDraftProvider)(draft);
    expect(result, isA<Success<Transaction>>());
    final txn = (result as Success<Transaction>).value;
    expect(txn.amount, 45000);
    expect(txn.source, 'text_ai');
    expect(txn.draftId, draft.id);

    final listed = await transactionRepository.list();
    expect((listed as Success<List<Transaction>>).value, hasLength(1));

    final reloaded = await draftRepository.byId(draft.id);
    expect(
      (reloaded as Success<DraftView>).value.status,
      DraftStatus.confirmed,
    );
  });

  test('BR-01 pipeline rac/timeout: khong doi transactions', () async {
    final created = await draftRepository.createFromCapture(
      const [],
      'thang 11 khong co so tien',
      'parser-2.0+mode-a',
    );
    final draft = (created as Success<DraftView>).value;
    expect(draft.status, DraftStatus.failed);

    final result = await container.read(confirmDraftProvider)(draft);
    expect(result, isA<Failure<Transaction>>());

    final listed = await transactionRepository.list();
    expect((listed as Success<List<Transaction>>).value, isEmpty);

    final reloaded = await draftRepository.byId(draft.id);
    expect((reloaded as Success<DraftView>).value.status, DraftStatus.failed);
  });
}
