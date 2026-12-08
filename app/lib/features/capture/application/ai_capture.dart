import 'dart:async';

import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/application/parse_capture.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/merge_extraction.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/category/domain/category_repository.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';

/// Điều phối chế độ A/B cho văn bản và giọng nói (M4.8).
///
/// Mọi lỗi của dịch vụ AI — kể cả treo quá [timeout] — đều rơi về parser local
/// và vẫn tạo draft `ready` kèm cờ `ai_fallback`. Không nhánh nào gọi
/// `TransactionRepository.create` (BR-01).
class AiCapture {
  const AiCapture({
    required this.parse,
    required this.settings,
    required this.gateway,
    required this.categories,
    required this.transactions,
    required this.clock,
    this.timeout = const Duration(seconds: 3),
  });

  /// Parser local (cùng instance với UC-01) — nguồn sự thật về tiền/ngày.
  final ParseCapture parse;
  final AiSettings settings;

  /// `null` ở chế độ A (provider không tạo `AiClient` — NFR-08).
  final AiGateway? gateway;
  final CategoryRepository categories;
  final TransactionRepository transactions;
  final Clock clock;

  /// Giới hạn chờ dịch vụ AI: fallback không được chậm hơn 3 giây.
  final Duration timeout;

  static const _timezone = 'Asia/Ho_Chi_Minh';
  static const _modeB = 'parser-2.0+mode-b';

  Future<Result<DraftView>> call(
    String text, {
    DraftInputType inputType = DraftInputType.text,
  }) async {
    final local = await parse.buildItems(text);
    return switch (local) {
      // FR-CAP-10: lỗi parser → UI mở form thủ công, không gọi AI.
      Failure(:final code, :final message) => Failure<DraftView>(code, message),
      Success(:final value) => _extract(text, value, inputType),
    };
  }

  Future<Result<DraftView>> _extract(
    String text,
    List<DraftItem> local,
    DraftInputType inputType,
  ) async {
    final gateway = this.gateway;
    if (settings.mode == AiMode.a || gateway == null) {
      return _save(local, text, ParseCapture.pipelineVersion, inputType);
    }

    // Context cho service: danh mục hiện có + merchant gần đây (limit 20).
    final categoryIds = <String>{};
    final availableCategories = <Category>[];
    final categoryResult = await categories.list();
    if (categoryResult case Success(:final value)) {
      for (final category in value) {
        categoryIds.add(category.id);
        availableCategories.add(category);
      }
    }
    final recentMerchants = <String>[];
    final recentResult = await transactions.list(
      const TransactionQuery(limit: 20),
    );
    if (recentResult case Success(:final value)) {
      for (final transaction in value) {
        final merchant = transaction.merchant;
        if (merchant != null && merchant.isNotEmpty) {
          recentMerchants.add(merchant);
        }
      }
    }

    final request = AiTextRequest(
      text: text,
      now: clock.now(),
      timezone: _timezone,
      inputType: inputType == DraftInputType.voice ? 'voice' : 'text',
      categories: [
        for (final category in switch (categoryResult) {
          Success(:final value) => value,
          _ => const <Category>[],
        })
          AiCategoryContext(id: category.id, name: category.name),
      ],
      recentMerchants: recentMerchants,
    );

    final Result<AiExtraction> extraction;
    try {
      extraction = await gateway.extractText(request).timeout(timeout);
    } catch (_) {
      // Timeout/exception bất ngờ không được lọt lên UI.
      return _fallback(local, text, inputType);
    }

    return switch (extraction) {
      Failure() => _fallback(local, text, inputType),
      Success(:final value) when value.items.isEmpty => _fallback(
        local,
        text,
        inputType,
      ),
      Success(:final value) => _merge(
        text,
        local,
        value,
        categoryIds,
        inputType,
      ),
    };
  }

  Future<Result<DraftView>> _fallback(
    List<DraftItem> local,
    String text,
    DraftInputType inputType,
  ) => _save(
    [
      for (final item in local) _withFlags(item, const <String>{'ai_fallback'}),
    ],
    text,
    ParseCapture.pipelineVersion,
    inputType,
  );

  Future<Result<DraftView>> _merge(
    String text,
    List<DraftItem> local,
    AiExtraction ai,
    Set<String> categoryIds,
    DraftInputType inputType,
  ) async {
    final merged = mergeExtraction(
      [for (final item in local) _candidate(item)],
      ai,
      rawText: text,
      allowedCategoryIds: categoryIds,
    );
    final items = <DraftItem>[
      for (final item in merged.items) _draftItem(item),
    ];
    if (items.isNotEmpty && merged.flags.isNotEmpty) {
      items[0] = _withFlags(items[0], merged.flags);
    }
    return _save(items, text, '$_modeB@${ai.pipelineVersion}', inputType);
  }

  Future<Result<DraftView>> _save(
    List<DraftItem> items,
    String text,
    String pipelineVersion,
    DraftInputType inputType,
  ) => parse.createDraft(items, text, pipelineVersion, inputType: inputType);

  ExtractionCandidate _candidate(DraftItem item) => ExtractionCandidate(
    type: item.type,
    // `0` + cờ `no_amount` là cách DraftItem mã hoá "chưa có số".
    amount: item.flags.contains('no_amount') ? null : item.amount,
    occurredAt: item.occurredAt,
    walletId: item.walletId,
    categoryId: item.categoryId,
    merchant: item.merchant,
    note: item.note,
    confidence: item.confidence,
    flags: item.flags,
  );

  DraftItem _draftItem(ExtractionCandidate item) {
    final flags = <String>{...item.flags};
    if (item.amount == null) flags.add('no_amount');
    return DraftItem(
      type: item.type,
      amount: item.amount ?? 0,
      occurredAt: item.occurredAt.toUtc(),
      walletId: item.walletId,
      categoryId: item.categoryId,
      merchant: item.merchant,
      note: item.note,
      confidence: item.confidence,
      flags: flags,
    );
  }

  DraftItem _withFlags(DraftItem item, Set<String> extra) => DraftItem(
    type: item.type,
    amount: item.amount,
    occurredAt: item.occurredAt,
    walletId: item.walletId,
    categoryId: item.categoryId,
    merchant: item.merchant,
    note: item.note,
    confidence: item.confidence,
    flags: {...item.flags, ...extra},
  );
}
