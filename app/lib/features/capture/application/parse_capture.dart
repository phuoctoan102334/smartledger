import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/duplicate_detector.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/domain/wallet_repository.dart';

/// Chuẩn hoá tên cờ từ enum (camelCase) sang snake_case như tài liệu bảng
/// `transaction_drafts.flags` (`needs_review`, `duplicate_suspect`, ...).
String _flagName(CaptureFlag flag) => flag.name
    .replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => '_')
    .toLowerCase();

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

  /// Chỉ trích xuất danh sách khoản; không ghi draft. Được [AiCapture] gọi
  /// lại để hợp nhất với đề xuất AI trước khi quyết định lưu bản nháp.
  Future<Result<List<DraftItem>>> buildItems(String text) async {
    final parsed = _parser.parse(text);

    final walletResult = await _wallets.list();
    final String walletId;
    switch (walletResult) {
      case Success(:final value):
        if (value.isEmpty) {
          return const Failure(
            FailureCode.validation,
            'Chưa có ví để nhập. Hãy tạo ví trước.',
          );
        }
        walletId = value.first.id;
      case Failure(:final code, :final message):
        return Failure(code, message);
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
        amount: item.amount,
        type: item.type,
      );
      final categoryId = switch (categoryResult) {
        Success(:final value) => value,
        _ => null,
      };

      final flags = item.flags.map(_flagName).toSet();
      if (item.amount == null) {
        // BR-02: không được lưu 0 đồng; cờ để màn xác nhận bắt nhập lại.
        flags.add('no_amount');
      } else if (item.merchant != null &&
          detector
              .detect(
                walletId: walletId,
                amount: item.amount!,
                merchant: item.merchant,
                occurredAt: item.date.toUtc(),
              )
              .isNotEmpty) {
        flags.add('duplicate_suspect');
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
    return Success<List<DraftItem>>(items);
  }

  /// Ghi danh sách khoản đã quyết định thành bản nháp — BR-01: đây là nơi
  /// duy nhất trong luồng capture chạm `DraftRepository`, không gọi
  /// `TransactionRepository.create`.
  Future<Result<DraftView>> createDraft(
    List<DraftItem> items,
    String rawText,
    String pipelineVersion, {
    DraftInputType inputType = DraftInputType.text,
    String? errorCode,
    String? attachmentId,
    DateTime? expiresAt,
  }) => _drafts.createFromCapture(
    items,
    rawText,
    pipelineVersion,
    errorCode: errorCode,
    inputType: inputType,
    attachmentId: attachmentId,
    expiresAt: expiresAt,
  );

  /// UC-01 chế độ A: parse → draft. Giữ nguyên chữ ký cũ cho UI/Test M0–M3.
  Future<Result<DraftView>> call(String text) async {
    final items = await buildItems(text);
    return switch (items) {
      Success(:final value) => createDraft(
        value,
        text,
        pipelineVersion,
        inputType: DraftInputType.text,
      ),
      Failure(:final code, :final message) => Failure<DraftView>(code, message),
    };
  }
}
