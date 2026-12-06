import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/features/capture/domain/duplicate_detector.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

/// FR-CAP-08 / BR-05: cảnh báo nhập trùng — chỉ gợi ý, KHÔNG chặn lưu.
void main() {
  const wallet = 'wallet-a';
  final seededAt = DateTime.utc(2026, 12, 4, 9, 0);

  Transaction seed({
    String id = 'txn-seed',
    String walletId = wallet,
    int amount = 45000,
    String? merchant = 'Phở 24',
    DateTime? occurredAt,
  }) => Transaction(
    id: id,
    walletId: walletId,
    type: TxnType.expense,
    amount: amount,
    occurredAt: occurredAt ?? seededAt,
    createdAt: seededAt,
    updatedAt: seededAt,
    merchant: merchant,
  );

  List<Transaction> detect(
    List<Transaction> recent, {
    String walletId = wallet,
    int amount = 45000,
    String? merchant = 'pho 24',
    required DateTime occurredAt,
  }) => DuplicateDetector(recent).detect(
    walletId: walletId,
    amount: amount,
    merchant: merchant,
    occurredAt: occurredAt,
  );

  group('DuplicateDetector.detect (FR-CAP-08, BR-05)', () {
    test('cùng ví, 45.000, «Phở 24» lúc 09:00 → cảnh báo ở 09:05', () {
      final txn = seed();

      final hits = detect([txn], occurredAt: DateTime.utc(2026, 12, 4, 9, 5));

      expect(hits, hasLength(1));
      expect(hits.single, same(txn));
      expect(hits.single.merchant, 'Phở 24');
    });

    test('cách 20 phút (09:20) → không cảnh báo', () {
      final hits = detect([
        seed(),
      ], occurredAt: DateTime.utc(2026, 12, 4, 9, 20));

      expect(hits, isEmpty);
    });

    test('khác ví → không cảnh báo', () {
      final hits = detect(
        [seed()],
        walletId: 'wallet-b',
        occurredAt: DateTime.utc(2026, 12, 4, 9, 5),
      );

      expect(hits, isEmpty);
    });

    test('khác số tiền → không cảnh báo', () {
      final hits = detect(
        [seed()],
        amount: 46000,
        occurredAt: DateTime.utc(2026, 12, 4, 9, 5),
      );

      expect(hits, isEmpty);
    });

    test('khác merchant → không cảnh báo', () {
      final hits = detect(
        [seed()],
        merchant: 'pho 25',
        occurredAt: DateTime.utc(2026, 12, 4, 9, 5),
      );

      expect(hits, isEmpty);
    });

    test('merchant ở dạng HOA + dấu vẫn khớp «pho 24»', () {
      final txn = seed(merchant: 'PHỞ 24');

      final hits = detect([txn], occurredAt: DateTime.utc(2026, 12, 4, 9, 5));

      expect(hits, [txn]);
    });

    test('đúng 10 phút → vẫn cảnh báo; 10 phút 1 giây → không', () {
      final txn = seed();

      expect(detect([txn], occurredAt: DateTime.utc(2026, 12, 4, 9, 10)), [
        txn,
      ]);
      expect(
        detect([txn], occurredAt: DateTime.utc(2026, 12, 4, 9, 10, 1)),
        isEmpty,
      );
    });

    test('trả mọi giao dịch nghi ngờ, giữ nguyên thứ tự trong recent', () {
      final first = seed(id: 'txn-1', occurredAt: seededAt);
      final second = seed(
        id: 'txn-2',
        occurredAt: DateTime.utc(2026, 12, 4, 9, 2),
      );
      final otherWallet = seed(
        id: 'txn-3',
        walletId: 'wallet-b',
        occurredAt: DateTime.utc(2026, 12, 4, 9, 3),
      );
      final recent = [first, second, otherWallet];

      final hits = detect(recent, occurredAt: DateTime.utc(2026, 12, 4, 9, 3));

      expect(hits, [first, second]);
      expect(recent, [first, second, otherWallet]);
      expect(hits, isNot(same(recent)));
    });

    test('thiếu merchant ở một bên → không cảnh báo (không đoán)', () {
      expect(
        detect([
          seed(merchant: null),
        ], occurredAt: DateTime.utc(2026, 12, 4, 9, 5)),
        isEmpty,
      );
      expect(
        detect(
          [seed()],
          merchant: null,
          occurredAt: DateTime.utc(2026, 12, 4, 9, 5),
        ),
        isEmpty,
      );
    });

    test('chỉ cảnh báo: không xoá/sửa dữ liệu gốc (BR-01)', () {
      final txn = seed();
      final recent = <Transaction>[txn];

      detect(recent, occurredAt: DateTime.utc(2026, 12, 4, 9, 5));

      expect(recent, hasLength(1));
      expect(txn.deletedAt, isNull);
      expect(txn.amount, 45000);
      expect(txn.walletId, wallet);
    });
  });
}
