// DTO của hợp đồng app ↔ ai-service v1 (`docs/api/ai-service.md`).
// Dart thuần: không import Flutter/Drift/dio. Parse tay (không freezed /
// json_serializable) để giữ ranh giới domain sạch; AiItem.amount luôn `int`
// theo đồng (BR-02), `double` chỉ dùng cho độ tin cậy.

String? _stringOrNull(Object? value) => value is String ? value : null;

int _intOr(Object? value, int fallback) =>
    value is num && value.isFinite ? value.toInt() : fallback;

DateTime? _dateOrNull(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

Map<String, dynamic> _mapOrEmpty(Object? value) => switch (value) {
  Map<String, dynamic> m => m,
  Map m => Map<String, dynamic>.from(m),
  _ => const <String, dynamic>{},
};

List<String> _stringsOrEmpty(Object? value) => switch (value) {
  List l => [for (final item in l) '$item'],
  _ => const <String>[],
};

Map<String, double> _confidenceOrEmpty(Object? value) {
  final result = <String, double>{};
  if (value is Map) {
    for (final entry in value.entries) {
      final raw = entry.value;
      final parsed = switch (raw) {
        num n => n.toDouble(),
        String s => double.tryParse(s),
        _ => null,
      };
      if (parsed != null) result['${entry.key}'] = parsed;
    }
  }
  return result;
}

/// Số tiền từ response phải là số nguyên — không cắt `45000.5` thành `45000`
/// (BR-02). Lỗi ném ra đây được `AiClient` gói thành `aiInvalidResponse`.
int _readAmount(Object? value) {
  // int Dart chính xác mọi giá trị, kể cả > 2^53 — không đưa qua double.
  if (value is int) {
    return value;
  }
  if (value is! num || value.isNaN || value.isInfinite) {
    throw const FormatException('amount phải là số nguyên (đồng)');
  }
  if (value != value.roundToDouble()) {
    throw const FormatException('amount phải là số nguyên (đồng)');
  }
  return value.toInt();
}

Map<String, dynamic> _contextJson(
  List<AiCategoryContext> categories,
  List<String> recentMerchants,
) => <String, dynamic>{
  'categories': [for (final category in categories) category.toJson()],
  'recent_merchants': recentMerchants,
};

/// Một danh mục gửi trong `context.categories` (hợp đồng §3.2).
class AiCategoryContext {
  const AiCategoryContext({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, dynamic> toJson() => <String, dynamic>{'id': id, 'name': name};
}

/// Bằng chứng để app đối chiếu số/ngày; không nằm trên đường tính tiền.
class AiEvidence {
  const AiEvidence({this.amountText, this.dateText, this.source});

  final String? amountText;
  final String? dateText;
  final String? source;

  factory AiEvidence.fromJson(Map<String, dynamic> json) => AiEvidence(
    amountText: _stringOrNull(json['amount_text']),
    dateText: _stringOrNull(json['date_text']),
    source: _stringOrNull(json['source']),
  );
}

/// Một khoản AI đề xuất — luôn là bản nháp (BR-01).
class AiItem {
  const AiItem({
    required this.type,
    required this.amount,
    this.occurredAt,
    this.merchant,
    this.note,
    this.categoryId,
    this.confidence = const <String, double>{},
    this.flags = const <String>[],
    this.evidence = const AiEvidence(),
  });

  /// `expense` / `income`; giá trị lạ rơi về `expense`.
  final String type;

  /// Số nguyên đồng VNĐ.
  final int amount;
  final DateTime? occurredAt;
  final String? merchant;
  final String? note;
  final String? categoryId;
  final Map<String, double> confidence;
  final List<String> flags;
  final AiEvidence evidence;

  factory AiItem.fromJson(Map<String, dynamic> json) => AiItem(
    type: _stringOrNull(json['type']) ?? 'expense',
    amount: _readAmount(json['amount']),
    occurredAt: _dateOrNull(json['occurred_at']),
    merchant: _stringOrNull(json['merchant']),
    note: _stringOrNull(json['note']),
    categoryId: _stringOrNull(json['category_id']),
    confidence: _confidenceOrEmpty(json['confidence']),
    flags: _stringsOrEmpty(json['flags']),
    evidence: AiEvidence.fromJson(_mapOrEmpty(json['evidence'])),
  );
}

/// Response chung của `/v1/extract/text` và `/v1/extract/image`.
class AiExtraction {
  const AiExtraction({
    required this.schemaVersion,
    required this.items,
    required this.pipelineVersion,
    required this.mode,
    required this.latencyMs,
    this.warnings = const <String>[],
    this.diagnostics = const <String, dynamic>{},
    this.ocrText,
  });

  final int schemaVersion;
  final List<AiItem> items;
  final String pipelineVersion;
  final String mode;
  final int latencyMs;
  final List<String> warnings;
  final Map<String, dynamic> diagnostics;

  /// `null` với text; chuỗi OCR đã gom với ảnh.
  final String? ocrText;

  factory AiExtraction.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    if (rawItems is! List) {
      throw const FormatException('items phải là danh sách');
    }
    final items = <AiItem>[];
    for (final item in rawItems) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('item phải là object JSON');
      }
      items.add(AiItem.fromJson(item));
    }
    return AiExtraction(
      schemaVersion: _intOr(json['schema_version'], 1),
      items: items,
      pipelineVersion: _stringOrNull(json['pipeline_version']) ?? '',
      mode: _stringOrNull(json['mode']) ?? 'llm',
      latencyMs: _intOr(json['latency_ms'], 0),
      warnings: _stringsOrEmpty(json['warnings']),
      diagnostics: _mapOrEmpty(json['diagnostics']),
      ocrText: _stringOrNull(json['ocr_text']),
    );
  }
}

/// Response của `GET /v1/health`.
class AiHealth {
  const AiHealth({
    required this.schemaVersion,
    required this.status,
    required this.pipelineVersion,
    this.llmModel,
    this.ocrModel,
    this.supportsText = false,
    this.supportsImage = false,
    this.supportsVoice = false,
  });

  final int schemaVersion;
  final String status;
  final String pipelineVersion;
  final String? llmModel;
  final String? ocrModel;
  final bool supportsText;
  final bool supportsImage;
  final bool supportsVoice;

  factory AiHealth.fromJson(Map<String, dynamic> json) {
    final models = _mapOrEmpty(json['models']);
    final capabilities = _mapOrEmpty(json['capabilities']);
    return AiHealth(
      schemaVersion: _intOr(json['schema_version'], 1),
      status: _stringOrNull(json['status']) ?? 'degraded',
      pipelineVersion: _stringOrNull(json['pipeline_version']) ?? '',
      llmModel: _stringOrNull(models['llm']),
      ocrModel: _stringOrNull(models['ocr']),
      supportsText: capabilities['text'] == true,
      supportsImage: capabilities['image'] == true,
      supportsVoice: capabilities['voice'] == true,
    );
  }
}

/// Request JSON cho `/v1/extract/text`.
class AiTextRequest {
  const AiTextRequest({
    required this.text,
    required this.now,
    required this.timezone,
    this.inputType = 'text',
    this.categories = const <AiCategoryContext>[],
    this.recentMerchants = const <String>[],
    this.appVersion = '0.4.0',
    this.platform = 'android',
    this.locale = 'vi',
  });

  final String text;
  final DateTime now;
  final String timezone;
  final String inputType;
  final List<AiCategoryContext> categories;
  final List<String> recentMerchants;
  final String appVersion;
  final String platform;
  final String locale;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'text': text,
    'now': now.toIso8601String(),
    'timezone': timezone,
    'input_type': inputType,
    'context': _contextJson(categories, recentMerchants),
    'client': <String, dynamic>{
      'app_version': appVersion,
      'platform': platform,
      'locale': locale,
    },
  };
}

/// Request multipart cho `/v1/extract/image`.
class AiImageRequest {
  const AiImageRequest({
    required this.bytes,
    required this.filename,
    required this.now,
    required this.timezone,
    this.categories = const <AiCategoryContext>[],
    this.recentMerchants = const <String>[],
  });

  /// Ảnh đã nén/xoá EXIF ở app (Task 10); chỉ đi qua RAM.
  final List<int> bytes;
  final String filename;
  final DateTime now;
  final String timezone;
  final List<AiCategoryContext> categories;
  final List<String> recentMerchants;

  Map<String, dynamic> contextToJson() =>
      _contextJson(categories, recentMerchants);
}

/// Request JSON cho `/v1/classify` (FR-CAT-04, hợp đồng §3.4).
class AiClassifyRequest {
  const AiClassifyRequest({
    required this.merchant,
    required this.note,
    required this.amount,
    required this.type,
    this.categories = const <AiCategoryContext>[],
    this.recentMerchants = const <String>[],
    this.appVersion = '0.4.0',
    this.platform = 'android',
    this.locale = 'vi',
  });

  final String merchant;
  final String note;

  /// Số nguyên đồng (BR-02); 0 nghĩa là chưa rõ số tiền.
  final int amount;

  /// `expense` / `income` — transfer không gửi phân loại.
  final String type;

  final List<AiCategoryContext> categories;
  final List<String> recentMerchants;
  final String appVersion;
  final String platform;
  final String locale;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'merchant': merchant,
    'note': note,
    'amount': amount,
    'type': type,
    'context': _contextJson(categories, recentMerchants),
    'client': <String, dynamic>{
      'app_version': appVersion,
      'platform': platform,
      'locale': locale,
    },
  };
}

/// Một gợi ý danh mục từ `/v1/classify`.
class AiClassifySuggestion {
  const AiClassifySuggestion({
    required this.categoryId,
    required this.confidence,
    required this.margin,
    this.reason = '',
  });

  final String categoryId;
  final double confidence;
  final double margin;
  final String reason;

  factory AiClassifySuggestion.fromJson(Map<String, dynamic> json) {
    final confidence = json['confidence'];
    final margin = json['margin'];
    if (confidence is! num || margin is! num) {
      throw const FormatException('confidence/margin phải là số');
    }
    return AiClassifySuggestion(
      categoryId: _stringOrNull(json['category_id']) ?? '',
      confidence: confidence.toDouble(),
      margin: margin.toDouble(),
      reason: _stringOrNull(json['reason']) ?? '',
    );
  }
}

/// Response của `/v1/classify` (hợp đồng §3.4).
class AiClassifyResult {
  const AiClassifyResult({
    required this.schemaVersion,
    required this.suggestions,
    required this.pipelineVersion,
    required this.mode,
    required this.latencyMs,
    this.warnings = const <String>[],
    this.diagnostics = const <String, dynamic>{},
  });

  final int schemaVersion;
  final List<AiClassifySuggestion> suggestions;
  final String pipelineVersion;

  /// `llm` | `degraded` — degraded có `suggestions` rỗng.
  final String mode;
  final int latencyMs;
  final List<String> warnings;
  final Map<String, dynamic> diagnostics;

  factory AiClassifyResult.fromJson(Map<String, dynamic> json) {
    final raw = json['suggestions'];
    if (raw is! List) {
      throw const FormatException('suggestions phải là danh sách');
    }
    final suggestions = <AiClassifySuggestion>[];
    for (final row in raw) {
      if (row is! Map<String, dynamic>) {
        throw const FormatException('suggestion phải là object JSON');
      }
      suggestions.add(AiClassifySuggestion.fromJson(row));
    }
    return AiClassifyResult(
      schemaVersion: _intOr(json['schema_version'], 1),
      suggestions: suggestions,
      pipelineVersion: _stringOrNull(json['pipeline_version']) ?? '',
      mode: _stringOrNull(json['mode']) ?? 'llm',
      latencyMs: _intOr(json['latency_ms'], 0),
      warnings: _stringsOrEmpty(json['warnings']),
      diagnostics: _mapOrEmpty(json['diagnostics']),
    );
  }
}
