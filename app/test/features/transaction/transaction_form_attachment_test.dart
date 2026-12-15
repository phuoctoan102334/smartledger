import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/attachments/attachment.dart';
import 'package:smartledger/core/attachments/attachment_repository.dart';
import 'package:smartledger/core/database/app_database.dart' show AppDatabase;
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/transaction/presentation/transaction_form_screen.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

import '../../helpers/fake_clock.dart';

class _FakeAttachmentRepository implements AttachmentRepository {
  final deleted = <String>[];

  @override
  Future<Result<Attachment>> save({
    required List<int> bytes,
    required String mime,
    String? filename,
    String? ocrText,
  }) async {
    final now = DateTime.utc(2026, 12, 4, 5);
    return Success(
      Attachment(
        id: 'att-new',
        localPath: '/tmp/att-new.jpg',
        mime: mime,
        size: bytes.length,
        sha256: '0' * 64,
        createdAt: now,
        updatedAt: now,
      ),
    );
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
  Future<Result<int>> cleanupOrphans({
    Duration maxAge = const Duration(days: 30),
  }) async =>
      const Success(0);
}

/// Màn hình chờ: bấm nút để push [TransactionFormScreen] (để nút back
/// của AppBar có route mà pop — đúng ngữ cảnh dùng thật).
class _FormLauncher extends StatelessWidget {
  const _FormLauncher({required this.transactionId});

  final String transactionId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: FilledButton(
          key: const Key('open-form'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TransactionFormScreen(transactionId: transactionId),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
  }
}

void main() {
  late AppDatabase db;
  late _FakeAttachmentRepository attachments;
  late String txnId;

  setUp(() async {
    db = AppDatabase.memory();
    attachments = _FakeAttachmentRepository();
    final clock = FakeClock(DateTime.utc(2026, 12, 4, 5));

    final walletRepo = WalletRepositoryImpl(db, clock: clock);
    final wallet = await walletRepo.create(
      const WalletInput(name: 'Tien mat', type: WalletType.cash),
    );
    final walletId = (wallet as Success<Wallet>).value.id;

    final txnRepo = TransactionRepositoryImpl(db, clock: clock);
    final created = await txnRepo.create(
      TransactionInput(
        walletId: walletId,
        type: TxnType.expense,
        amount: 45000,
        occurredAt: DateTime.utc(2026, 12, 3, 12),
        merchant: 'Pho 24',
        attachmentId: 'att-old',
      ),
    );
    txnId = (created as Success<Transaction>).value.id;
  });

  tearDown(() => db.close());

  Future<void> pumpForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          clockProvider.overrideWithValue(
            FakeClock(DateTime.utc(2026, 12, 4, 5)),
          ),
          attachmentRepositoryProvider.overrideWithValue(attachments),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: _FormLauncher(transactionId: txnId),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-form')));
    await tester.pumpAndSettle();
  }

  testWidgets('FR-TXN-07: go anh roi luu thi xoa anh cu', (tester) async {
    await pumpForm(tester);

    await tester.tap(find.byKey(const Key('txn-remove-image')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-transaction')));
    await tester.pumpAndSettle();

    expect(attachments.deleted, ['att-old']);
  });

  testWidgets('FR-TXN-07: giu anh thi khong xoa gi', (tester) async {
    await pumpForm(tester);

    await tester.tap(find.byKey(const Key('save-transaction')));
    await tester.pumpAndSettle();

    expect(attachments.deleted, isEmpty);
  });

  testWidgets('FR-TXN-07: huy form sau khi go anh thi van giu anh cu',
      (tester) async {
    await pumpForm(tester);

    await tester.tap(find.byKey(const Key('txn-remove-image')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(attachments.deleted, isEmpty);
  });
}
