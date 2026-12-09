// Nhập ảnh hóa đơn: nén/ẩn danh → lưu attachment → AI trích xuất → bản nháp.
// BR-01: mọi kết quả là bản nháp; BR-13: ảnh do attachment_cleaner dọn sau xác nhận.

import 'package:smartledger/core/attachments/attachment_repository.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/data/image_preparer.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/amount_parser.dart';
import 'package:smartledger/features/capture/domain/image_picker_service.dart';
import 'package:smartledger/features/capture/domain/merge_extraction.dart';
import 'package:smartledger/features/capture/application/parse_capture.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/settings/domain/ai_settings_repository.dart';
import 'package:smartledger/features/category/domain/category_repository.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

class ImageCapture {
  ImageCapture({
    required this.preparer,
    required this.attachments,
    required this.settings,
    required this.gateway,
    required this.categories,
    required this.transactions,
    required this.parse,
    required this.clock,
  }) : timeout = const Duration(seconds: 3);

  final ImagePreparer preparer;
  final AttachmentRepository attachments;
  final AiSettingsRepository settings;
  final AiGateway? gateway;
  final CategoryRepository categories;
  final TransactionRepository transactions;
  final ParseCapture parse;
  final Clock clock;
  final Duration timeout;

  Future<Result<DraftView>> call(
    PickedImage image, {
    required String timezone,
  }) async {
    final prepared = preparer.prepare(image.bytes);
    if (prepared case Failure(:final code, :final message)) {
      return Failure<DraftView>(code, message);
    }
    final bytes = (prepared as Success<PreparedImage>).value.bytes;

    final saved = await attachments.save(
      bytes: bytes,
      mime: 'image/jpeg',
      filename: image.filename,
    );
    if (saved case Failure(:final code, :final message)) {
      return Failure<DraftView>(code, message);
    }
    final attachment = (saved as Success).value;

    try {
      final configured = await settings.read();
      if (configured case Failure(:final code, :final message)) {
        await attachments.delete(attachment.id);
        return Failure<DraftView>(code, message);
      }
      final mode = (configured as Success<AiSettings>).value.mode;
      final client = gateway;
      if (mode == AiMode.a || client == null) {
        await attachments.delete(attachment.id);
        return const Failure<DraftView>(
          FailureCode.aiUnavailable,
          'Bật chế độ B để trích xuất ảnh.',
        );
      }

      final nowUtc = clock.now().toUtc();
      final categoryRows = await categories.list();
      final categoryContexts = switch (categoryRows) {
        Success(:final value) => [
          for (final category in value)
            AiCategoryContext(id: category.id, name: category.name),
        ],
        _ => const <AiCategoryContext>[],
      };
      final recentRows = await transactions.list(
        const TransactionQuery(limit: 20),
      );
      final recentMerchants = switch (recentRows) {
        Success(:final value) => [
          for (final tx in value)
            if (tx.merchant != null) tx.merchant!,
        ],
        _ => const <String>[],
      };
      final request = AiImageRequest(
        bytes: bytes,
        filename: image.filename,
        now: nowUtc,
        timezone: timezone,
        categories: categoryContexts,
        recentMerchants: recentMerchants,
      );

      final extracted = await client.extractImage(request).timeout(timeout);
      if (extracted case Failure(:final code, :final message)) {
        await attachments.delete(attachment.id);
        return Failure<DraftView>(code, message);
      }
      final ai = (extracted as Success<AiExtraction>).value;
      if (ai.items.isEmpty) {
        await attachments.delete(attachment.id);
        return const Failure<DraftView>(
          FailureCode.aiInvalidResponse,
          'Không trích xuất được khoản nào từ ảnh.',
        );
      }

      final ocrText = ai.ocrText ?? '';
      final allowedIds = {
        for (final category in categoryContexts) category.id,
      };
      final items = <DraftItem>[
        for (final item in ai.items)
          draftItemFromCandidate(_validated(item, ocrText, allowedIds, nowUtc)),
      ];
      await attachments.updateOcrText(attachment.id, ocrText);
      return parse.createDraft(
        items,
        ocrText,
        'parser-2.0+mode-b@${ai.pipelineVersion}',
        inputType: DraftInputType.image,
        attachmentId: attachment.id,
      );
    } catch (_) {
      // Timeout/lỗi bất ngờ: dọn file tạm, không để UI thấy exception.
      await attachments.delete(attachment.id);
      return const Failure<DraftView>(
        FailureCode.timeout,
        'Ảnh mất quá nhiều thời gian để xử lý.',
      );
    }
  }

  /// Đối chiếu số AI với bằng chứng OCR: lệch/không có → hạ confidence +
  /// cờ cần duyệt, không đưa số sai vào đường tính tiền.
  ExtractionCandidate _validated(
    AiItem item,
    String ocrText,
    Set<String> allowedIds,
    DateTime nowUtc,
  ) {
    final candidate = candidateFromAi(item, nowUtc: nowUtc);
    final flags = <String>{...candidate.flags};
    final confidence = <String, double>{...candidate.confidence};
    final evidence = item.evidence.amountText?.trim() ?? '';
    final normalized = ocrText.toLowerCase().replaceAll(RegExp(r'[\s.,]'), '');
    final needle = evidence.toLowerCase().replaceAll(RegExp(r'[\s.,]'), '');
    final matches = evidence.isEmpty
        ? const <AmountMatch>[]
        : const AmountParser().parse(evidence).matches;
    final agrees = evidence.isNotEmpty &&
        normalized.contains(needle) &&
        matches.any((match) => match.amount == candidate.amount);
    if (!agrees && candidate.amount != null && candidate.amount! > 0) {
      flags..add('needs_review')..add('ai_amount_conflict');
      confidence['amount'] = 0.6;
    }
    final categoryId = candidate.categoryId;
    if (categoryId != null && !allowedIds.contains(categoryId)) {
      return ExtractionCandidate(
        type: candidate.type,
        amount: candidate.amount,
        occurredAt: candidate.occurredAt,
        walletId: candidate.walletId,
        merchant: candidate.merchant,
        note: candidate.note,
        confidence: confidence,
        flags: flags,
      );
    }
    return ExtractionCandidate(
      type: candidate.type,
      amount: candidate.amount,
      occurredAt: candidate.occurredAt,
      walletId: candidate.walletId,
      categoryId: candidate.categoryId,
      merchant: candidate.merchant,
      note: candidate.note,
      confidence: confidence,
      flags: flags,
    );
  }
}
