import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

/// Điểm DUY NHẤT được phép ghi `transactions` từ kết quả AI (BR-01).
/// Không có auto-confirm: use case này chỉ chạy khi người dùng bấm Lưu.
class ConfirmDraft {
  const ConfirmDraft(this._drafts, this._transactions);

  final DraftRepository _drafts;
  final TransactionRepository _transactions;

  Future<Result<Transaction>> call(
    DraftView draft, {
    DraftItem? editedItem,
  }) async {
    if (!draft.canConfirm) {
      return const Failure(
        FailureCode.validation,
        'Bản nháp không thể xác nhận.',
      );
    }
    final item = editedItem ?? (draft.items.isEmpty ? null : draft.items.first);
    if (item == null) {
      return const Failure(
        FailureCode.validation,
        'Bản nháp không có khoản nào.',
      );
    }

    final input = TransactionInput(
      walletId: item.walletId ?? '',
      categoryId: item.categoryId,
      type: item.type,
      amount: item.amount,
      occurredAt: item.occurredAt,
      merchant: item.merchant,
      note: item.note,
      source: 'text_ai',
      draftId: draft.id,
      aiConfidence: item.confidence['amount'],
      editedAfterAi: editedItem != null,
    );
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);

    final created = await _transactions.create(input);
    if (created case Failure(:final code, :final message)) {
      return Failure(code, message);
    }
    final txn = (created as Success<Transaction>).value;

    final marked = await _drafts.markConfirmed(draft.id, txn.id);
    if (marked case Failure(:final code, :final message)) {
      return Failure(code, message);
    }
    return Success(txn);
  }
}
