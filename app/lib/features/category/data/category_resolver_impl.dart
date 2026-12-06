import 'package:drift/drift.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';

/// Hiện thực BR-08 trên Drift: rule `origin = user` → lịch sử cùng merchant →
/// (M4) mô hình → để trống. Mọi lỗi được gói thành [Failure], không rò rỉ ra
/// ngoài data layer (§6.4 luật 2).
class CategoryResolverImpl implements CategoryResolver {
  CategoryResolverImpl(this._db);

  final sql.AppDatabase _db;

  @override
  Future<Result<String?>> resolve({
    required String merchant,
    required String note,
    String? walletId,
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

      final merchantKey = _fold(merchant);
      final haystack = _fold('$merchant $note');
      for (final tx in history) {
        final pastMerchant = _fold(tx.merchant!);
        if (pastMerchant.isEmpty) continue;
        if (pastMerchant == merchantKey ||
            (pastMerchant.length >= 2 && haystack.contains(pastMerchant))) {
          return Success(tx.categoryId!);
        }
      }

      // (3) Mô hình phân loại chỉ có ở M4 — M2 luôn trả null ở bước này.
      // (4) Không đoán được → null để UI hỏi người dùng.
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
    final normalizedPattern = _fold(pattern);
    final texts = [merchant, note, _fold(merchant), _fold(note)];

    switch (matchType) {
      case 'exact':
        return texts.any((text) => _fold(text) == normalizedPattern);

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
        return texts.any((text) => _fold(text).contains(normalizedPattern));
    }
  }

  /// Hạ thường + bỏ dấu tiếng Việt (map tay, không thêm dependency).
  static const Map<String, String> _foldMap = {
    'à': 'a',
    'á': 'a',
    'ả': 'a',
    'ã': 'a',
    'ạ': 'a',
    'ă': 'a',
    'ằ': 'a',
    'ắ': 'a',
    'ẳ': 'a',
    'ẵ': 'a',
    'ặ': 'a',
    'â': 'a',
    'ầ': 'a',
    'ấ': 'a',
    'ẩ': 'a',
    'ẫ': 'a',
    'ậ': 'a',
    'đ': 'd',
    'è': 'e',
    'é': 'e',
    'ẻ': 'e',
    'ẽ': 'e',
    'ẹ': 'e',
    'ê': 'e',
    'ề': 'e',
    'ế': 'e',
    'ể': 'e',
    'ễ': 'e',
    'ệ': 'e',
    'ì': 'i',
    'í': 'i',
    'ỉ': 'i',
    'ĩ': 'i',
    'ị': 'i',
    'ò': 'o',
    'ó': 'o',
    'ỏ': 'o',
    'õ': 'o',
    'ọ': 'o',
    'ơ': 'o',
    'ờ': 'o',
    'ớ': 'o',
    'ở': 'o',
    'ỡ': 'o',
    'ợ': 'o',
    'ô': 'o',
    'ồ': 'o',
    'ố': 'o',
    'ổ': 'o',
    'ỗ': 'o',
    'ộ': 'o',
    'ù': 'u',
    'ú': 'u',
    'ủ': 'u',
    'ũ': 'u',
    'ụ': 'u',
    'ư': 'u',
    'ừ': 'u',
    'ứ': 'u',
    'ử': 'u',
    'ữ': 'u',
    'ự': 'u',
    'ỳ': 'y',
    'ý': 'y',
    'ỷ': 'y',
    'ỹ': 'y',
    'ỵ': 'y',
  };

  static String _fold(String input) {
    final buffer = StringBuffer();
    for (final unit in input.toLowerCase().split('')) {
      buffer.write(_foldMap[unit] ?? unit);
    }
    return buffer.toString().trim();
  }
}
