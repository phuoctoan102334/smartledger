import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:uuid/uuid.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.memory();
  });

  tearDown(() async {
    await db.close();
  });

  Future<String> insertWallet(String name) async {
    final now = DateTime.utc(2026, 12, 4).millisecondsSinceEpoch;
    final id = const Uuid().v7();
    await db
        .into(db.wallets)
        .insert(
          WalletsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            name: name,
            type: 'cash',
          ),
        );
    return id;
  }

  Future<String> insertTransaction({
    required String walletId,
    required int amount,
    String? merchant,
    String? note,
  }) async {
    final now = DateTime.utc(2026, 12, 4).millisecondsSinceEpoch;
    final id = const Uuid().v7();
    await db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            walletId: walletId,
            type: 'expense',
            amount: amount,
            occurredAt: now,
            merchant: Value(merchant),
            note: Value(note),
          ),
        );
    return id;
  }

  group('schema v1 (§8)', () {
    test('tạo đủ bảng nghiệp vụ', () async {
      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'transactions_fts%' "
            'ORDER BY name',
          )
          .get();
      final tables = rows.map((r) => r.read<String>('name')).toSet();
      expect(tables, {
        'ai_events',
        'app_settings',
        'attachments',
        'budgets',
        'categories',
        'category_rules',
        'recurring_rules',
        'sync_states',
        'transaction_drafts',
        'transactions',
        'wallets',
      });
    });

    test('tạo chỉ mục §8.4 và bảng FTS5', () async {
      final indexes = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name LIKE 'idx_%' ORDER BY name",
          )
          .get();
      expect(indexes.map((r) => r.read<String>('name')).toList(), [
        'idx_category_rules_pattern',
        'idx_transactions_category_occurred',
        'idx_transactions_deleted_at',
        'idx_transactions_occurred_at',
        'idx_transactions_sync_status',
        'idx_transactions_wallet_occurred',
      ]);
      final fts = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE name = 'transactions_fts'",
          )
          .getSingle();
      expect(fts.read<String>('name'), 'transactions_fts');
    });
  });

  group('BR-02 — tiền là số nguyên đồng', () {
    test('45k ghi nhận nguyên vẹn, không lệch đơn vị', () async {
      final walletId = await insertWallet('Tiền mặt');
      final txId = await insertTransaction(
        walletId: walletId,
        amount: 45000,
        merchant: 'Phở Tân Sơn',
      );
      final row = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(txId))).getSingle();
      expect(row.amount, 45000);
      expect(row.amount, isA<int>());
    });

    test('số lớn (2 tỷ) không tràn', () async {
      final walletId = await insertWallet('Ngân hàng');
      final txId = await insertTransaction(
        walletId: walletId,
        amount: 2000000000,
      );
      final row = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(txId))).getSingle();
      expect(row.amount, 2000000000);
    });
  });

  group('UUID v7 (§8.1)', () {
    test('id sinh theo UUID v7', () {
      final id = const Uuid().v7();
      expect(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-'
          r'[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(id),
        isTrue,
      );
    });

    test('id tăng theo thời gian', () {
      final first = const Uuid().v7();
      final second = const Uuid().v7();
      //12 hex đầu của UUID v7 là mili giây Unix (§8.1) — bỏ dấu gạch nối.
      //Hai id sinh trong cùng mili giây nên thứ tự tổng thể không được giảm.
      int timestampMs(String id) =>
          int.parse('${id.substring(0, 8)}${id.substring(9, 13)}', radix: 16);
      final firstMs = timestampMs(first);
      final secondMs = timestampMs(second);
      final now = DateTime.now().millisecondsSinceEpoch;
      expect(firstMs, greaterThan(0));
      expect(firstMs, lessThanOrEqualTo(now + 1000));
      expect(secondMs, greaterThanOrEqualTo(firstMs));
    });
  });

  group('FTS5 (§8.4)', () {
    test('tìm theo merchant, khớp không dấu', () async {
      final walletId = await insertWallet('Tiền mặt');
      final txId = await insertTransaction(
        walletId: walletId,
        amount: 30000,
        merchant: 'Cà phê Hòa Tan',
        note: 'họp nhóm',
      );

      Future<List<String>> search(String query) async {
        final rows = await db
            .customSelect(
              'SELECT transaction_id FROM transactions_fts '
              'WHERE transactions_fts MATCH ?',
              variables: [Variable.withString(query)],
            )
            .get();
        return rows.map((r) => r.read<String>('transaction_id')).toList();
      }

      expect(await search('phê'), contains(txId));
      expect(await search('phe'), contains(txId), reason: 'bỏ dấu');
      expect(await search('không_có'), isEmpty);
    });

    test('trigger cập nhật khi sửa merchant', () async {
      final walletId = await insertWallet('Tiền mặt');
      final txId = await insertTransaction(
        walletId: walletId,
        amount: 45000,
        merchant: 'Bún Đức',
      );

      await (db.update(db.transactions)..where((t) => t.id.equals(txId))).write(
        const TransactionsCompanion(merchant: Value('Quán Ngon')),
      );

      final rows = await db
          .customSelect(
            'SELECT transaction_id FROM transactions_fts '
            'WHERE transactions_fts MATCH ?',
            variables: [Variable.withString('Ngon')],
          )
          .get();
      expect(rows.map((r) => r.read<String>('transaction_id')), [txId]);

      final old = await db
          .customSelect(
            'SELECT transaction_id FROM transactions_fts '
            'WHERE transactions_fts MATCH ?',
            variables: [Variable.withString('Bún')],
          )
          .get();
      expect(old, isEmpty, reason: 'dòng cũ đã bị x khỏi FTS');
    });
  });

  group('xoá mềm (BR-06)', () {
    test('đặt deleted_at vẫn giữ dòng', () async {
      final walletId = await insertWallet('Tiền mặt');
      final txId = await insertTransaction(walletId: walletId, amount: 45000);
      final deletedAt = DateTime.utc(2026, 12, 4).millisecondsSinceEpoch;

      await (db.update(db.transactions)..where((t) => t.id.equals(txId))).write(
        TransactionsCompanion(deletedAt: Value(deletedAt)),
      );

      final row = await (db.select(
        db.transactions,
      )..where((t) => t.id.equals(txId))).getSingle();
      expect(row.deletedAt, deletedAt);
      expect(row.syncStatus, 0);
    });
  });
}
