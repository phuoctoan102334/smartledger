import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/attachments/attachment.dart';
import 'package:smartledger/core/attachments/attachment_cleaner.dart';
import 'package:smartledger/core/attachments/attachment_repository.dart';
import 'package:smartledger/core/database/app_database.dart'
    show AppDatabase, AppSettingsCompanion;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/core/settings_keys.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Ghi nhận các id bị dọn; không đụng file/IO thật.
class _FakeAttachmentRepository implements AttachmentRepository {
  final deleted = <String>[];

  @override
  Future<Result<Attachment>> save({
    required List<int> bytes,
    required String mime,
    String? filename,
    String? ocrText,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<Result<Attachment?>> byId(String id) async => const Success(null);

  @override
  Future<Result<void>> updateOcrText(String id, String text) async =>
      const Success(null);

  @override
  Future<Result<void>> delete(String id) async {
    deleted.add(id);
    return const Success(null);
  }

  @override
  Future<Result<int>> cleanupOrphans({Duration maxAge = const Duration(days: 30)}) async =>
      const Success(0);
}

void main() {
  late AppDatabase db;
  late DraftRepositoryImpl drafts;
  late _FakeAttachmentRepository attachments;
  late AttachmentCleaner cleaner;

  setUp(() {
    db = AppDatabase.memory();
    addTearDown(db.close);
    attachments = _FakeAttachmentRepository();
    cleaner = AttachmentCleaner(attachments);
    drafts = DraftRepositoryImpl(db, cleaner: cleaner);
  });

  Future<String> createDraftWithImage() async {
    final created = await drafts.createFromCapture(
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
      'an pho 45k',
      'parser-1.0+mode-a',
      attachmentId: 'att-1',
    );
    final id = switch (created) {
      Success(:final value) => value.id,
      Failure(:final message) => fail('khong tao duoc draft: $message'),
    };
    return id;
  }

  test('BR-13 mac dinh: xac nhan xoa anh, khong giu attachmentId', () async {
    final id = await createDraftWithImage();

    final confirmed = await drafts.markConfirmed(id, 'txn-1');
    expect(confirmed, isA<Success<void>>());

    final view = await drafts.byId(id);
    expect(view, isA<Success<DraftView>>());
    final draft = (view as Success<DraftView>).value;
    expect(draft.attachmentId, isNull);
    expect(attachments.deleted, contains('att-1'));
  });

  test('BR-13 bat giu anh: confirm van giu attachmentId', () async {
    await db.into(db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: kKeepReceiptImageAfterConfirmKey,
            value: '1',
          ),
        );
    final id = await createDraftWithImage();

    final confirmed = await drafts.markConfirmed(id, 'txn-1');
    expect(confirmed, isA<Success<void>>());

    final view = await drafts.byId(id);
    final draft = (view as Success<DraftView>).value;
    expect(draft.attachmentId, 'att-1');
    expect(attachments.deleted, isEmpty);
  });

  test('BR-13 khoi: value khac "1" van xoa anh', () async {
    await db.into(db.appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: kKeepReceiptImageAfterConfirmKey,
            value: '0',
          ),
        );
    final id = await createDraftWithImage();

    await drafts.markConfirmed(id, 'txn-1');

    final view = await drafts.byId(id);
    final draft = (view as Success<DraftView>).value;
    expect(draft.attachmentId, isNull);
    expect(attachments.deleted, contains('att-1'));
  });
}
