import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/attachments/attachment.dart';
import 'package:smartledger/core/attachments/attachment_repository_impl.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';

import '../../helpers/fake_clock.dart';

void main() {
  late AppDatabase db;
  late Directory tempDir;
  final createdAt = FakeClock(DateTime.utc(2026, 1, 1));

  setUp(() async {
    db = AppDatabase.memory();
    tempDir = await Directory.systemTemp.createTemp('smartledger_attach');
  });

  tearDown(() async {
    await db.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Best-effort dọn thư mục tạm.
    }
  });

  AttachmentRepositoryImpl repoAt(FakeClock clock) => AttachmentRepositoryImpl(
        db,
        clock,
        documents: () async => tempDir,
      );

  Future<Attachment> saveImage(AttachmentRepositoryImpl repo) async {
    final result = await repo.save(bytes: [137, 80, 78, 71], mime: 'image/png');
    expect(result, isA<Success<Attachment>>());
    return (result as Success<Attachment>).value;
  }

  test('I10: cleanupOrphans giu anh dang tham chieu boi giao dich', () async {
    final repo = repoAt(createdAt);
    final attached = await saveImage(repo);

    final walletRepo = WalletRepositoryImpl(db, clock: createdAt);
    final wallet = await walletRepo.create(
      const WalletInput(name: 'Tien mat', type: WalletType.cash),
    );
    final walletId = (wallet as Success<Wallet>).value.id;

    final txnRepo = TransactionRepositoryImpl(db, clock: createdAt);
    final created = await txnRepo.create(
      TransactionInput(
        walletId: walletId,
        type: TxnType.expense,
        amount: 20000,
        occurredAt: DateTime.utc(2026, 1, 2, 12),
        attachmentId: attached.id,
      ),
    );
    expect(created, isA<Success>());

    // Ảnh mồ côi: không draft, không giao dịch tham chiếu.
    final orphan = await saveImage(repo);

    final cleanup = repoAt(FakeClock(DateTime.utc(2026, 6, 1)));
    final removed = await cleanup.cleanupOrphans();
    expect(removed, isA<Success<int>>());
    expect((removed as Success<int>).value, 1);

    expect(((await repo.byId(attached.id)) as Success<Attachment?>).value,
        isNotNull);
    expect(((await repo.byId(orphan.id)) as Success<Attachment?>).value, isNull);
    expect(File(attached.localPath).existsSync(), isTrue);
    expect(File(orphan.localPath).existsSync(), isFalse);
  });

  test('I10: cleanupOrphans giu anh dang tham chieu boi ban nhap', () async {
    final repo = repoAt(createdAt);
    final attached = await saveImage(repo);

    final drafts = DraftRepositoryImpl(db, clock: createdAt);
    final created = await drafts.createFromCapture(
      [
        DraftItem(
          type: TxnType.expense,
          amount: 45000,
          occurredAt: DateTime(2026, 1, 3, 12),
          walletId: 'w1',
          categoryId: 'c1',
          merchant: 'Pho 24',
          note: 'an pho',
          confidence: const {'amount': 0.9, 'date': 0.9},
        ),
      ],
      'an pho 45k',
      'parser-1.0',
      attachmentId: attached.id,
    );
    expect(created, isA<Success>());

    final cleanup = repoAt(FakeClock(DateTime.utc(2026, 6, 1)));
    final removed = await cleanup.cleanupOrphans();
    expect((removed as Success<int>).value, 0);
    expect(((await repo.byId(attached.id)) as Success<Attachment?>).value,
        isNotNull);
    expect(File(attached.localPath).existsSync(), isTrue);
  });
}
