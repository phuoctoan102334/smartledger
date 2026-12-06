import 'package:smartledger/features/capture/domain/text_normalizer.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// FR-CAP-08 / BR-05: nghi trùng khi cùng ví, cùng số tiền, cùng cửa hàng
/// và cách nhau không quá 10 phút. Chỉ trả về danh sách giao dịch nghi ngờ
/// để UI cảnh báo — KHÔNG xoá, sửa hay chặn lưu (BR-01).
class DuplicateDetector {
  const DuplicateDetector(this._recent);

  final List<Transaction> _recent;
  static const _window = Duration(minutes: 10);

  List<Transaction> detect({
    required String walletId,
    required int amount,
    String? merchant,
    required DateTime occurredAt,
  }) {
    if (merchant == null || merchant.trim().isEmpty) return const [];
    final folded = normalizeVietnamese(merchant.trim());
    if (folded.isEmpty) return const [];

    final hits = <Transaction>[];
    for (final tx in _recent) {
      if (tx.deletedAt != null) continue;
      if (tx.walletId != walletId || tx.amount != amount) continue;
      final other = tx.merchant;
      if (other == null || other.trim().isEmpty) continue;
      if (normalizeVietnamese(other.trim()) != folded) continue;
      final delta = occurredAt.difference(tx.occurredAt).abs();
      if (delta <= _window) hits.add(tx);
    }
    return hits;
  }
}
