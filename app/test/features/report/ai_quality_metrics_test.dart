import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/report/domain/ai_quality_metrics.dart';

void main() {
  const calc = AiQualityCalculator();

  test('empty', () {
    final m = calc.calculate(const []);
    expect(m.extractedCount, 0);
    expect(m.editRate, 0);
    expect(m.confirmRate, 0);
  });

  test('computes rates from ai events', () {
    final m = calc.calculate(const [
      AiEventRow(draftId: 'd1', eventType: 'extracted'),
      AiEventRow(draftId: 'd1', eventType: 'edited_field'),
      AiEventRow(draftId: 'd1', eventType: 'edited_field'),
      AiEventRow(draftId: 'd1', eventType: 'confirmed'),
      AiEventRow(draftId: 'd2', eventType: 'extracted'),
      AiEventRow(draftId: 'd2', eventType: 'discarded'),
      AiEventRow(draftId: 'd3', eventType: 'extracted'),
      AiEventRow(draftId: 'd3', eventType: 'confirmed'),
    ]);
    expect(m.extractedCount, 3);
    expect(m.confirmedCount, 2);
    expect(m.discardedCount, 1);
    expect(m.totalEditedFields, 2);
    expect(m.editedDraftCount, 1); // d1 only
    expect(m.decidedCount, 3);
    expect(m.editRate, closeTo(1 / 3, 0.0001));
    expect(m.confirmRate, closeTo(2 / 3, 0.0001));
  });

  test('FR-RPT-05: editRate chỉ tính bản nháp đã quyết định (<= 1)', () {
    final m = calc.calculate(const [
      // d1: sửa nhưng chưa quyết định — không được tính vào mẫu số.
      AiEventRow(draftId: 'd1', eventType: 'edited_field'),
      AiEventRow(draftId: 'd2', eventType: 'edited_field'),
      AiEventRow(draftId: 'd2', eventType: 'discarded'),
      AiEventRow(draftId: 'd3', eventType: 'confirmed'),
    ]);
    expect(m.decidedCount, 2);
    expect(m.editedDraftCount, 1); // chỉ d2 (đã quyết định + đã sửa)
    expect(m.editRate, closeTo(0.5, 0.0001));
    expect(m.editRate, lessThanOrEqualTo(1));
  });
}
