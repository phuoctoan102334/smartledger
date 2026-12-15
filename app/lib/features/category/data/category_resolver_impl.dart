import 'package:drift/drift.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/category/domain/category_classifier.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';
import 'package:smartledger/features/category/domain/category_text.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// Hiện thực BR-08 trên Drift: rule `origin = user` → lịch sử cùng merchant →
/// mô hình cục bộ → (FR-CAT-04 mode B) dịch vụ AI → để trống. Mọi lỗi được
/// gói thành [Failure], không rò rỉ ra ngoài data layer (§6.4 luật 2).
class CategoryResolverImpl implements CategoryResolver {
  CategoryResolverImpl(
    this._db, {
    CategoryClassifier? classifier,
    AiClassifyGateway? remote,
  }) : _classifier = classifier ?? const CategoryClassifier(),
       _remote = remote;

  /// Ngưỡng nhận gợi ý từ `/v1/classify` — plan M4: "chỉ khi vẫn null mới
  /// nhận AI với confidence ≥ 0.8".
  static const double minRemoteConfidence = 0.8;

  /// Số tên cửa hàng khác nhau gửi trong `context.recent_merchants`.
  static const int _maxRecentMerchants = 20;

  final sql.AppDatabase _db;
  final CategoryClassifier _classifier;
  final AiClassifyGateway? _remote;

  @override
  Future<Result<String?>> resolve({
    required String merchant,
    required String note,
    String? walletId,
    int? amount,
    TxnType? type,
  }) async {
    try {
      // (1) Quy tắc người dùng — priority cao nhất thắng.
      final rules =
          await (_db.select(_db.categoryRules)
                ..where((r) => r.deletedAt.isNull() & r.origin.equals('user'))
                ..orderBy([
                  (r) => OrderingTerm.desc(r.priority),
                  (r) => OrderingTerm.desc(r.hitCount),
                  (r) => OrderingTerm.asc(r.id),
                ]))
              .get();

      for (final rule in rules) {
        // Rule gắn ví chỉ áp dụng đúng ví; rule không gắn ví áp dụng mọi ví.
        if (rule.walletId != null && rule.walletId != walletId) continue;
        if (_ruleMatches(rule.pattern, rule.matchType, merchant, note)) {
          return Success(rule.categoryId);
        }
      }

      // (2) Lịch sử: giao dịch cùng merchant, chưa xoá mềm, gần nhất trước hết.
      final history =
          await (_db.select(_db.transactions)
                ..where(
                  (t) =>
                      t.deletedAt.isNull() &
                      t.merchant.isNotNull() &
                      t.categoryId.isNotNull(),
                )
                ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
              .get();

      final merchantKey = foldCategoryText(merchant);
      final haystack = foldCategoryText('$merchant $note');
      for (final tx in history) {
        final pastMerchant = foldCategoryText(tx.merchant!);
        if (pastMerchant.isEmpty) continue;
        if (pastMerchant == merchantKey ||
            (pastMerchant.length >= 2 && haystack.contains(pastMerchant))) {
          return Success(tx.categoryId!);
        }
      }

      // (3) FR-CAT-04: phân loại học cục bộ từ lịch sử (không gọi AI service).
      // Chỉ chạy khi rule + lịch sử merchant đều không cho kết quả.
      final samples = <CategorySample>[];
      for (final tx in history) {
        final catId = tx.categoryId;
        final pastMerchant = tx.merchant;
        if (catId == null || pastMerchant == null) continue;
        samples.add(
          CategorySample(
            categoryId: catId,
            merchant: pastMerchant,
            note: tx.note ?? '',
            amount: tx.amount,
            occurredAt: DateTime.fromMillisecondsSinceEpoch(
              tx.occurredAt,
              isUtc: true,
            ),
            walletId: tx.walletId,
          ),
        );
        if (samples.length >= 500) break;
      }
      final prediction = _classifier.predict(
        samples,
        merchant: merchant,
        note: note,
        walletId: walletId,
      );
      if (prediction != null) return Success(prediction.categoryId);

      // (4) FR-CAT-04 mode B: dịch vụ AI chỉ được hỏi khi (1)–(3) vẫn chưa
      // cho kết quả (plan M4: confidence ≥ 0.8 mới nhận). Lỗi mạng hay
      // degraded → rơi về null, giữ nguyên thứ tự BR-08.
      if (_remote != null && type != TxnType.transfer) {
        final categoryRows =
            await (_db.select(_db.categories)
                  ..where((c) => c.deletedAt.isNull()))
                .get();
        if (categoryRows.isNotEmpty) {
          final recentMerchants = <String>[];
          final seen = <String>{};
          for (final tx in history) {
            final pastMerchant = tx.merchant;
            if (pastMerchant == null || pastMerchant.isEmpty) continue;
            if (!seen.add(pastMerchant)) continue;
            recentMerchants.add(pastMerchant);
            if (recentMerchants.length >= _maxRecentMerchants) break;
          }
          final request = AiClassifyRequest(
            merchant: merchant,
            note: note,
            amount: amount ?? 0,
            type: type?.dbValue ?? 'expense',
            categories: [
              for (final row in categoryRows)
                AiCategoryContext(id: row.id, name: row.name),
            ],
            recentMerchants: recentMerchants,
          );
          switch (await _remote.classify(request)) {
            case Success(:final value):
              final allowed = request.categories.map((c) => c.id).toSet();
              for (final suggestion in value.suggestions) {
                if (suggestion.confidence >= minRemoteConfidence &&
                    allowed.contains(suggestion.categoryId)) {
                  return Success(suggestion.categoryId);
                }
              }
            case Failure():
              // Dịch vụ lỗi/degraded → giữ kết quả null, không đổi thứ tự.
              break;
          }
        }
      }

      // (5) Không đoán được → null để UI hỏi người dùng.
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không resolve được danh mục.', e);
    }
  }

  bool _ruleMatches(
    String pattern,
    String matchType,
    String merchant,
    String note,
  ) {
    if (pattern.trim().isEmpty) return false;
    final normalizedPattern = foldCategoryText(pattern);
    final texts = [merchant, note, foldCategoryText(merchant), foldCategoryText(note)];

    switch (matchType) {
      case 'exact':
        return texts.any((text) => foldCategoryText(text) == normalizedPattern);

      case 'regex':
        for (final p in {pattern, normalizedPattern}) {
          try {
            final re = RegExp(p, caseSensitive: false, unicode: true);
            if (texts.any(re.hasMatch)) return true;
          } on FormatException {
            // Pattern hỏng: bỏ qua rule này, không ném lỗi qua ranh giới.
          }
        }
        return false;

      case 'contains':
      default:
        return texts.any((text) => foldCategoryText(text).contains(normalizedPattern));
    }
  }
}
