import 'package:drift/drift.dart';
import 'package:drift/native.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// CSDL cục bộ schema v1 (§8) — SQLite qua Drift.
///
/// Test dùng [AppDatabase.memory]; mở file thật (path_provider + mã hoá
/// SQLCipher) sẽ nối vào ở bước dựng repository.
@DriftDatabase(
  tables: [
    Wallets,
    Categories,
    Transactions,
    TransactionDrafts,
    CategoryRules,
    Budgets,
    Attachments,
    AiEvents,
    AppSettings,
    SyncStates,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      for (final statement in _schemaStatements) {
        await customStatement(statement);
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}

/// Chỉ mục §8.4 + FTS5 (§7 tìm kiếm `merchant`/`note`) + trigger đồng bộ FTS.
///
/// FTS5 là bảng standalone (không `content=`) vì khoá chính của
/// `transactions` là UUID dạng chuỗi, không phải rowid số; dữ liệu được sao
/// chép bằng trigger INSERT/UPDATE/DELETE. `remove_diacritics 2` để truy vấn
/// không dấu khớp tiếng Việt ("phe" tìm thấy "phê").
const List<String> _schemaStatements = [
  'CREATE INDEX idx_transactions_occurred_at '
      'ON transactions(occurred_at DESC);',
  'CREATE INDEX idx_transactions_wallet_occurred '
      'ON transactions(wallet_id, occurred_at);',
  'CREATE INDEX idx_transactions_category_occurred '
      'ON transactions(category_id, occurred_at);',
  'CREATE INDEX idx_transactions_sync_status ON transactions(sync_status);',
  'CREATE INDEX idx_transactions_deleted_at ON transactions(deleted_at);',
  'CREATE INDEX idx_category_rules_pattern ON category_rules(pattern);',
  'CREATE VIRTUAL TABLE transactions_fts USING fts5('
      'merchant, note, transaction_id UNINDEXED, '
      'tokenize = "unicode61 remove_diacritics 2");',
  'CREATE TRIGGER transactions_fts_insert AFTER INSERT ON transactions '
      'BEGIN INSERT INTO transactions_fts(merchant, note, transaction_id) '
      'VALUES (new.merchant, new.note, new.id); END;',
  'CREATE TRIGGER transactions_fts_update AFTER UPDATE ON transactions '
      'BEGIN DELETE FROM transactions_fts WHERE transaction_id = old.id; '
      'INSERT INTO transactions_fts(merchant, note, transaction_id) '
      'VALUES (new.merchant, new.note, new.id); END;',
  'CREATE TRIGGER transactions_fts_delete AFTER DELETE ON transactions '
      'BEGIN DELETE FROM transactions_fts WHERE transaction_id = old.id; '
      'END;',
];
