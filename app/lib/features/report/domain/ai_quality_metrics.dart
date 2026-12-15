/// FR-RPT-05: chỉ số chất lượng AI cục bộ tính từ bảng ai_events.
/// Pure Dart, không IO.
class AiQualityMetrics {
  const AiQualityMetrics({
    required this.extractedCount,
    required this.confirmedCount,
    required this.discardedCount,
    required this.editedDraftCount,
    required this.totalEditedFields,
  });

  final int extractedCount;
  final int confirmedCount;
  final int discardedCount;
  final int editedDraftCount;
  final int totalEditedFields;

  int get decidedCount => confirmedCount + discardedCount;

  /// Tỷ lệ bản nháp bị sửa trước khi quyết định (0..1).
  double get editRate =>
      decidedCount == 0 ? 0 : editedDraftCount / decidedCount;

  /// Tỷ lệ xác nhận trên các bản nháp đã quyết định (0..1).
  double get confirmRate =>
      decidedCount == 0 ? 0 : confirmedCount / decidedCount;

  static const empty = AiQualityMetrics(
    extractedCount: 0,
    confirmedCount: 0,
    discardedCount: 0,
    editedDraftCount: 0,
    totalEditedFields: 0,
  );
}

/// Đầu vào tối giản từ một dòng ai_events.
class AiEventRow {
  const AiEventRow({required this.draftId, required this.eventType});

  final String draftId;
  final String eventType;
}

class AiQualityCalculator {
  const AiQualityCalculator();

  AiQualityMetrics calculate(Iterable<AiEventRow> events) {
    var extracted = 0;
    var confirmed = 0;
    var discarded = 0;
    var editedFields = 0;
    final editedDrafts = <String>{};
    // I7: chỉ tính bản nháp đã quyết định (confirmed/discarded) trong mẫu số
    // editRate, để tỷ lệ luôn nằm trong 0..1 dù có bản nháp bị sửa nhưng
    // chưa quyết định.
    final decidedDrafts = <String>{};

    for (final e in events) {
      switch (e.eventType) {
        case 'extracted':
          extracted++;
        case 'confirmed':
          confirmed++;
          decidedDrafts.add(e.draftId);
        case 'discarded':
          discarded++;
          decidedDrafts.add(e.draftId);
        case 'edited_field':
          editedFields++;
          editedDrafts.add(e.draftId);
      }
    }

    return AiQualityMetrics(
      extractedCount: extracted,
      confirmedCount: confirmed,
      discardedCount: discarded,
      editedDraftCount: editedDrafts.intersection(decidedDrafts).length,
      totalEditedFields: editedFields,
    );
  }
}
