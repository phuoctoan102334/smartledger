import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/duplicate_detector.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/domain/wallet_repository.dart';

/// Chạy parser chế độ A rồi lưu kết quả dưới dạng bản nháp (FR-DRF-01).
/// Không ghi vào `transactions` — chỉ [ConfirmDraft] được phép làm điều đó.
class ParseCapture {
  const ParseCapture(
    this._parser,
    this._drafts,
    this._categories,
    this._wallets,
    this._transactions,
  );

  static const pipelineVersion = 'parser-2.0+mode-a';

  final TextParser _parser;
  final DraftRepository _drafts;
  final CategoryResolver _categories;
  final WalletRepository _wallets;
  final TransactionRepository _transactions;

  Future<Result<DraftView>> call(String text) async {
    final parsed = _parser.parse(text);

    final walletResult = await _wallets.list();
    String? walletId;
    if (walletResult case Success(:final value)) {
      walletId = value.isEmpty ? null : value.first.id;
    }

    final recentResult = await _transactions.list(
      const TransactionQuery(limit: 50),
    );
    final recent = switch (recentResult) {
      Success(:final value) => value,
      _ => const <Transaction>[],
    };
    final detector = DuplicateDetector(recent);

    final items = <DraftItem>[];
    for (final item in parsed.items) {
      final categoryResult = await _categories.resolve(
        merchant: item.merchant ?? '',
        note: item.note ?? '',
        walletId: walletId,
      );
      final categoryId = switch (categoryResult) {
        Success(:final value) => value,
        _ => null,
      };

      final flags = item.flags.map((flag) => flag.name).toSet();
      if (item.amount != null &&
          item.merchant != null &&
          walletId != null &&
          detector
              .detect(
                walletId: walletId,
                amount: item.amount!,
                merchant: item.merchant,
                occurredAt: item.date.toUtc(),
              )
              .isNotEmpty) {
        flags.add('duplicateSuspect');
      }

      items.add(
        DraftItem(
          type: item.type,
          amount: item.amount ?? 0,
          occurredAt: item.date.toUtc(),
          walletId: walletId,
          categoryId: categoryId,
          merchant: item.merchant,
          note: item.note,
          confidence: item.confidence,
          flags: flags,
        ),
      );
    }

    return _drafts.createFromCapture(items, text, pipelineVersion);
  }
}
