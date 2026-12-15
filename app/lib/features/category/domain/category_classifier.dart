import 'dart:math' as math;

import 'category_text.dart';

/// Một mẫu lịch sử đã gắn danh mục (local). Không rời máy.
class CategorySample {
  const CategorySample({
    required this.categoryId,
    required this.merchant,
    this.note = '',
    required this.amount,
    required this.occurredAt,
    this.walletId,
    this.weight = 1,
  });

  final String categoryId;
  final String merchant;
  final String note;
  final int amount;
  final DateTime occurredAt;
  final String? walletId;
  final int weight;
}

class CategoryPrediction {
  const CategoryPrediction({required this.categoryId, required this.confidence});

  final String categoryId;
  final double confidence;
}

/// FR-CAT-04: phân loại danh mục học cục bộ (Naive Bayes unigram).
/// Thuần Dart, không IO, không gọi AI service.
class CategoryClassifier {
  const CategoryClassifier();

  static const int minSamples = 5;
  static const double minConfidence = 0.8;
  static const double minMargin = 0.1;

  CategoryPrediction? predict(
    List<CategorySample> samples, {
    required String merchant,
    required String note,
    String? walletId,
  }) {
    final usable = samples
        .where((s) => s.categoryId.trim().isNotEmpty && s.weight > 0)
        .toList(growable: false);
    if (usable.length < minSamples) return null;

    final queryTokens = _features(
      merchant: merchant,
      note: note,
      walletId: walletId,
    );
    if (queryTokens.isEmpty) return null;

    // Chỉ xét mẫu có ít nhất 1 token giao với truy vấn.
    final relevant = usable.where((s) {
      final tokens = _featureSet(
        merchant: s.merchant,
        note: s.note,
        walletId: s.walletId,
      );
      return queryTokens.any(tokens.contains);
    }).toList(growable: false);
    if (relevant.length < minSamples) return null;

    final categories = <String>{for (final s in relevant) s.categoryId};
    if (categories.length < 2) {
      // Một lớp duy nhất nhưng vẫn cần đủ bằng chứng token.
      final only = categories.single;
      return CategoryPrediction(categoryId: only, confidence: 1.0);
    }

    final totalWeight = relevant.fold<int>(0, (sum, s) => sum + s.weight);
    final vocab = <String>{};
    final tokenCountsByCat = <String, Map<String, int>>{};
    final catWeight = <String, int>{};
    final totalTokenWeightByCat = <String, int>{};

    for (final s in relevant) {
      catWeight[s.categoryId] = (catWeight[s.categoryId] ?? 0) + s.weight;
      final counts = tokenCountsByCat.putIfAbsent(s.categoryId, () => {});
      final tokens = _features(
        merchant: s.merchant,
        note: s.note,
        walletId: s.walletId,
      );
      for (final t in tokens) {
        vocab.add(t);
        counts[t] = (counts[t] ?? 0) + s.weight;
        totalTokenWeightByCat[s.categoryId] =
            (totalTokenWeightByCat[s.categoryId] ?? 0) + s.weight;
      }
    }

    final vocabSize = vocab.length;
    if (vocabSize == 0) return null;

    final scores = <String, double>{};
    for (final cat in categories) {
      final prior = (catWeight[cat] ?? 0) / totalWeight;
      var logScore = math.log(prior);
      final counts = tokenCountsByCat[cat] ?? const {};
      final denom = (totalTokenWeightByCat[cat] ?? 0) + vocabSize; // Laplace
      for (final t in queryTokens) {
        final num = (counts[t] ?? 0) + 1;
        logScore += math.log(num / denom);
      }
      scores[cat] = logScore;
    }

    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final best = sorted[0];
    final second = sorted.length > 1 ? sorted[1].value : double.negativeInfinity;

    // Softmax over log-scores for a stable confidence.
    final maxLog = best.value;
    var sumExp = 0.0;
    for (final e in sorted) {
      sumExp += math.exp(e.value - maxLog);
    }
    final confidence = math.exp(best.value - maxLog) / sumExp;
    final margin = math.exp(best.value - maxLog) / sumExp -
        (sorted.length > 1 ? math.exp(second - maxLog) / sumExp : 0.0);

    if (confidence < minConfidence || margin < minMargin) return null;
    return CategoryPrediction(categoryId: best.key, confidence: confidence);
  }

  /// Không dùng amount/thời gian làm token: ở bước resolve() chưa có giá
  /// trị thật (BR-08 chỉ cần merchant/note/wallet), token bịa `amt:`/`tod:`
  /// sẽ lọt qua cửa relevant và làm lệch dự đoán.
  List<String> _features({
    required String merchant,
    required String note,
    String? walletId,
  }) {
    final tokens = <String>[];
    void addText(String text) {
      for (final raw in foldCategoryText(text).split(RegExp(r'[^a-z0-9]+'))) {
        if (raw.length >= 2) tokens.add('t:$raw');
      }
    }

    addText(merchant);
    addText(note);
    if (walletId != null && walletId.trim().isNotEmpty) {
      tokens.add('w:${walletId.trim()}');
    }
    return tokens;
  }

  Set<String> _featureSet({
    required String merchant,
    required String note,
    String? walletId,
  }) {
    return _features(
      merchant: merchant,
      note: note,
      walletId: walletId,
    ).toSet();
  }
}
