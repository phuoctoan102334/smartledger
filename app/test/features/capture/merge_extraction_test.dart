import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/merge_extraction.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Hợp nhất an toàn (§5 của docs/api/ai-service.md): local là người quyết định
/// tiền/ngày/danh mục; AI chỉ điền chỗ trống có bằng chứng.
ExtractionCandidate _local({
  int? amount = 45000,
  DateTime? occurredAt,
  String? categoryId,
  Set<String> flags = const <String>{},
}) => ExtractionCandidate(
  type: TxnType.expense,
  amount: amount,
  occurredAt: occurredAt ?? DateTime.utc(2026, 12, 4, 2),
  walletId: 'w1',
  categoryId: categoryId,
  confidence: const <String, double>{'amount': 0.98, 'date': 0.9},
  flags: flags,
);

AiItem _aiItem({
  required int amount,
  DateTime? occurredAt,
  String? categoryId,
  double categoryConfidence = 0.9,
  AiEvidence evidence = const AiEvidence(),
}) => AiItem(
  type: 'expense',
  amount: amount,
  occurredAt: occurredAt,
  categoryId: categoryId,
  confidence: <String, double>{'category': categoryConfidence},
  evidence: evidence,
);

AiExtraction _extraction(List<AiItem> items) => AiExtraction(
  schemaVersion: 1,
  items: items,
  pipelineVersion: 'parser-3.0+test+prompt-a1b2c3d4',
  mode: 'llm',
  latencyMs: 12,
);

void main() {
  group('mergeExtraction (FR-CAP-05/06, BR-02/08)', () {
    test(
      'AI doi amount 45.000 -> 45.000.000: giu 45.000 + ai_amount_conflict',
      () {
        final merged = mergeExtraction(<ExtractionCandidate>[
          _local(),
        ], _extraction(<AiItem>[_aiItem(amount: 45000000)]));

        expect(merged.items.single.amount, 45000);
        expect(merged.flags, contains('ai_amount_conflict'));
        expect(merged.items.single.flags, contains('ai_amount_conflict'));
        expect(merged.items.single.confidence['amount'], 0.98);
      },
    );

    test(
      'AI co confidence cao cho amount/category: khong ghi de cua local',
      () {
        final merged = mergeExtraction(
          <ExtractionCandidate>[_local(categoryId: 'local-cat')],
          _extraction(<AiItem>[
            AiItem(
              type: 'expense',
              amount: 45000000,
              categoryId: 'ai-cat',
              confidence: const <String, double>{
                'amount': 0.99,
                'category': 0.99,
              },
            ),
          ]),
        );

        expect(merged.items.single.amount, 45000);
        expect(merged.items.single.categoryId, 'local-cat');
        expect(merged.items.single.confidence['amount'], 0.98);
        expect(merged.items.single.confidence['category'], isNull);
      },
    );

    test('AI tra ngay khac: giu ngay cua DateParser local', () {
      final localDate = DateTime.utc(2026, 12, 4, 2);
      final merged = mergeExtraction(
        <ExtractionCandidate>[_local(occurredAt: localDate)],
        _extraction(<AiItem>[
          _aiItem(
            amount: 45000,
            occurredAt: DateTime.parse('2020-01-01T00:00:00Z'),
          ),
        ]),
      );

      expect(merged.items.single.occurredAt.toUtc(), localDate);
    });

    test(
      'local khong co amount + evidence co trong cau: nhan, tin cay <= 0.6',
      () {
        final merged = mergeExtraction(
          <ExtractionCandidate>[_local(amount: null)],
          _extraction(<AiItem>[
            _aiItem(
              amount: 45000,
              evidence: const AiEvidence(amountText: '45k', source: 'llm'),
            ),
          ]),
          rawText: 'cà phê 45k hôm qua',
        );

        final item = merged.items.single;
        expect(item.amount, 45000);
        expect(item.confidence['amount']! <= 0.6, isTrue);
        expect(item.flags, contains('needs_review'));
        expect(merged.flags, contains('needs_review'));
      },
    );

    test('evidence khong co trong cau: khong nhan amount tu AI', () {
      final merged = mergeExtraction(
        <ExtractionCandidate>[_local(amount: null)],
        _extraction(<AiItem>[
          _aiItem(amount: 45000, evidence: const AiEvidence(amountText: '45k')),
        ]),
        rawText: 'trả tiền điện tháng 11',
      );

      expect(merged.items.single.amount, isNull);
      expect(merged.items.single.flags, contains('needs_review'));
    });

    test('category da co tu rule/history: AI khong ghi de', () {
      final merged = mergeExtraction(
        <ExtractionCandidate>[_local(categoryId: 'local-cat')],
        _extraction(<AiItem>[
          _aiItem(
            amount: 45000,
            categoryId: 'ai-cat',
            categoryConfidence: 0.99,
          ),
        ]),
      );

      expect(merged.items.single.categoryId, 'local-cat');
      expect(merged.flags, isNot(contains('ai_category_conflict')));
    });

    test('category null + AI tin cay 0.9: nhan; 0.5: khong nhan', () {
      final good = mergeExtraction(
        <ExtractionCandidate>[_local(categoryId: null)],
        _extraction(<AiItem>[
          _aiItem(amount: 45000, categoryId: 'ai-cat', categoryConfidence: 0.9),
        ]),
        allowedCategoryIds: const <String>{'ai-cat'},
      );
      final weak = mergeExtraction(
        <ExtractionCandidate>[_local(categoryId: null)],
        _extraction(<AiItem>[
          _aiItem(amount: 45000, categoryId: 'ai-cat', categoryConfidence: 0.5),
        ]),
        allowedCategoryIds: const <String>{'ai-cat'},
      );

      expect(good.items.single.categoryId, 'ai-cat');
      expect(weak.items.single.categoryId, isNull);
    });

    test('category AI khong nam trong context: bo', () {
      final merged = mergeExtraction(
        <ExtractionCandidate>[_local(categoryId: null)],
        _extraction(<AiItem>[
          _aiItem(
            amount: 45000,
            categoryId: 'unknown',
            categoryConfidence: 0.95,
          ),
        ]),
        allowedCategoryIds: const <String>{'c1'},
      );

      expect(merged.items.single.categoryId, isNull);
    });

    test('AI tra 2 item cho 1 item local: bo cau truc AI, giu local', () {
      final merged = mergeExtraction(<ExtractionCandidate>[
        _local(),
      ], _extraction(<AiItem>[_aiItem(amount: 45000), _aiItem(amount: 20000)]));

      expect(merged.items, hasLength(1));
      expect(merged.items.single.amount, 45000);
      expect(merged.flags, contains('ai_structure_mismatch'));
      expect(merged.items.single.flags, contains('ai_structure_mismatch'));
    });

    test('khong co items AI: giu nguyen local, khong co cờ xung đột', () {
      final merged = mergeExtraction(<ExtractionCandidate>[
        _local(),
      ], _extraction(const <AiItem>[]));

      expect(merged.items, hasLength(1));
      expect(merged.items.single.amount, 45000);
      expect(merged.flags, isEmpty);
    });
  });
}
