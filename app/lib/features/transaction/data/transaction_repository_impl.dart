import 'package:drift/drift.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_csv.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:uuid/uuid.dart';

/// Hiện thực Drift của [TransactionRepository] (FR-TXN-01…05, BR-02/06).
///
/// Mọi thao tác gói trong `try/catch` và trả `Result` — exception không ra
/// ngoài ranh giới repository (§6.4 luật 2). Đồng hồ tiêm vào được (lưu 6).
class TransactionRepositoryImpl implements TransactionRepository {
  TransactionRepositoryImpl(this._db, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final sql.AppDatabase _db;
  final Clock _clock;

  @override
  Future<Result<Transaction>> create(TransactionInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final id = const Uuid().v7();
      await _db
          .into(_db.transactions)
          .insert(
            sql.TransactionsCompanion.insert(
              id: id,
              walletId: input.walletId,
              type: input.type.dbValue,
              amount: input.amount,
              occurredAt: input.occurredAt.toUtc().millisecondsSinceEpoch,
              createdAt: nowMs,
              updatedAt: nowMs,
              categoryId: Value(input.categoryId),
              transferWalletId: Value(input.transferWalletId),
              merchant: Value(input.merchant),
              note: Value(input.note),
              source: Value(input.source),
              draftId: Value(input.draftId),
              aiConfidence: Value(input.aiConfidence),
              editedAfterAi: Value(input.editedAfterAi),
              attachmentId: Value(input.attachmentId),
            ),
          );
      final row = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(id))).getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tạo được giao dịch.', e);
    }
  }

  @override
  Future<Result<Transaction>> update(String id, TransactionInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final affected =
          await (_db.update(
            _db.transactions,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).write(
            sql.TransactionsCompanion(
              walletId: Value(input.walletId),
              categoryId: Value(input.categoryId),
              type: Value(input.type.dbValue),
              transferWalletId: Value(input.transferWalletId),
              amount: Value(input.amount),
              occurredAt: Value(
                input.occurredAt.toUtc().millisecondsSinceEpoch,
              ),
              merchant: Value(input.merchant),
              note: Value(input.note),
              aiConfidence: Value(input.aiConfidence),
              editedAfterAi: Value(input.editedAfterAi),
              attachmentId: Value(input.attachmentId),
              updatedAt: Value(nowMs),
            ),
          );
      if (affected == 0) {
        return Failure(FailureCode.notFound, 'Không tìm thấy giao dịch $id.');
      }
      final row = await (_db.select(
        _db.transactions,
      )..where((t) => t.id.equals(id))).getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không sửa được giao dịch.', e);
    }
  }

  @override
  Future<Result<int>> updateCategory(
    List<String> ids,
    String? categoryId,
  ) async {
    if (ids.isEmpty) return const Success(0);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      // Một câu UPDATE cho toàn bộ selection: không đụng amount/wallet/date
      // (FR-CAT-05), không đụng dòng đã xoá mềm (BR-06).
      return Success(
        await (_db.update(
          _db.transactions,
        )..where((t) => t.id.isIn(ids) & t.deletedAt.isNull())).write(
          sql.TransactionsCompanion(
            categoryId: Value(categoryId),
            updatedAt: Value(nowMs),
          ),
        ),
      );
    } catch (e) {
      return Failure(
        FailureCode.db,
        'Không gán lại được danh mục cho các giao dịch.',
        e,
      );
    }
  }

  @override
  Future<Result<void>> softDelete(String id) async {
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      // Đặt cả `updated_at` để BR-11 (xoá thắng sửa theo last-write-wins)
      // phân định đúng khi đồng bộ.
      final affected =
          await (_db.update(
            _db.transactions,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).write(
            sql.TransactionsCompanion(
              deletedAt: Value(nowMs),
              updatedAt: Value(nowMs),
              syncStatus: const Value(0),
            ),
          );
      if (affected == 0) {
        return Failure(
          FailureCode.notFound,
          'Không tìm thấy giao dịch $id để xoá.',
        );
      }
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không xoá được giao dịch.', e);
    }
  }

  @override
  Future<Result<void>> restore(String id) async {
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      // Chỉ đánh thức dòng đang bị xoá; `updated_at` mới để BR-11 phân định
      // đúng thứ tự với thao tác đồng bộ đã phát sinh.
      final affected =
          await (_db.update(
            _db.transactions,
          )..where((t) => t.id.equals(id) & t.deletedAt.isNotNull())).write(
            sql.TransactionsCompanion(
              deletedAt: const Value(null),
              updatedAt: Value(nowMs),
              syncStatus: const Value(0),
            ),
          );
      if (affected == 0) {
        return Failure(
          FailureCode.notFound,
          'Không tìm thấy giao dịch $id để hoàn tác.',
        );
      }
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không hoàn tác được giao dịch.', e);
    }
  }

  @override
  Future<Result<int>> purgeSoftDeleted({
    Duration olderThan = const Duration(days: 90),
  }) async {
    try {
      final cutoff = _clock
          .now()
          .toUtc()
          .subtract(olderThan)
          .millisecondsSinceEpoch;
      final deleted = await (_db.delete(
        _db.transactions,
      )..where((t) => t.deletedAt.isNotNull() & t.deletedAt.isSmallerThanValue(cutoff)))
          .go();
      return Success(deleted);
    } catch (e) {
      return Failure(FailureCode.db, 'Không dọn được giao dịch đã xoá mềm.', e);
    }
  }

  @override
  Future<Result<Transaction?>> byId(String id) async {
    try {
      final row =
          await (_db.select(_db.transactions)
                ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
              .getSingleOrNull();
      return Success(row == null ? null : _toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không đọc được giao dịch.', e);
    }
  }

  @override
  Future<Result<List<Transaction>>> list([
    TransactionQuery query = const TransactionQuery(),
  ]) async {
    try {
      final t = _db.transactions;
      var where = t.deletedAt.isNull();

      final type = query.type;
      if (type != null) where = where & t.type.equals(type.dbValue);

      final categoryId = query.categoryId;
      if (categoryId != null) where = where & t.categoryId.equals(categoryId);

      final walletId = query.walletId;
      if (walletId != null) {
        where =
            where &
            (t.walletId.equals(walletId) | t.transferWalletId.equals(walletId));
      }

      final from = query.from;
      if (from != null) {
        where =
            where &
            t.occurredAt.isBiggerOrEqualValue(
              from.toUtc().millisecondsSinceEpoch,
            );
      }
      final to = query.to;
      if (to != null) {
        where =
            where &
            t.occurredAt.isSmallerOrEqualValue(
              to.toUtc().millisecondsSinceEpoch,
            );
      }

      final search = query.search?.trim();
      if (search != null && search.isNotEmpty) {
        final ids = await _ftsMatchIds(search);
        final amount = _parseAmount(search);
        if (ids.isEmpty && amount == null) {
          return const Success(<Transaction>[]);
        }
        Expression<bool> searchCond = const Constant(false);
        if (amount != null) searchCond = t.amount.equals(amount);
        if (ids.isNotEmpty) {
          final textCond = t.id.isIn(ids);
          searchCond = amount == null ? textCond : (searchCond | textCond);
        }
        where = where & searchCond;
      }

      final stmt = _db.select(t)
        ..where((_) => where)
        ..orderBy([
          (t) =>
              OrderingTerm(expression: t.occurredAt, mode: OrderingMode.desc),
          (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc),
        ]);
      final limit = query.limit;
      if (limit != null) stmt.limit(limit, offset: query.offset ?? 0);

      final rows = await stmt.get();
      return Success(rows.map(_toEntity).toList(growable: false));
    } catch (e) {
      return Failure(FailureCode.db, 'Không liệt kê được giao dịch.', e);
    }
  }

  /// Truy vấn FTS5 (§8.4): mỗi từ bọc ngoặc kép để vô hiệu ký tự đặc biệt
  /// của cú pháp MATCH; ngoặc kép trong từ được nhân đôi.
  Future<List<String>> _ftsMatchIds(String raw) async {
    final tokens = raw
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '"${w.replaceAll('"', '""')}"')
        .join(' ');
    if (tokens.isEmpty) return const [];
    final rows = await _db
        .customSelect(
          'SELECT transaction_id FROM transactions_fts '
          'WHERE transactions_fts MATCH ?',
          variables: [Variable.withString(tokens)],
        )
        .get();
    return [for (final row in rows) row.read<String>('transaction_id')];
  }

  /// FR-TXN-04 tìm theo số tiền: "45.000"/"45000" là số thuần;
  /// "45k"/"2tr" là số + đơn vị nghìn/triệu. Không khớp thì chỉ tìm text.
  int? _parseAmount(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[.\s]'), '')
        .replaceAll('đ', '');
    if (RegExp(r'^\d+$').hasMatch(cleaned)) return int.tryParse(cleaned);
    final m = RegExp(
      r'^(\d+)(k|nghìn|nghin|trieu|tr|triệu)$',
    ).firstMatch(cleaned);
    if (m == null) return null;
    final value = int.tryParse(m.group(1)!);
    if (value == null) return null;
    final unit = m.group(2)!;
    final isThousand = unit == 'k' || unit == 'nghìn' || unit == 'nghin';
    return isThousand ? value * 1000 : value * 1000000;
  }

  @override
  Future<Result<String>> exportCsv() async {
    final listed = await list();
    if (listed case Failure(:final code, :final message)) {
      return Failure(code, message);
    }
    final txns = (listed as Success<List<Transaction>>).value;
    return Success(exportTransactionsCsv(txns));
  }

  @override
  Future<Result<CsvImportReport>> importCsv(
    String csv, {
    required Set<String> allowedWalletIds,
  }) async {
    final parsed = parseTransactionsCsv(csv);
    final errors = List<String>.from(parsed.errors);
    var imported = 0;
    for (final row in parsed.rows) {
      if (!allowedWalletIds.contains(row.walletId)) {
        errors.add('Ví "${row.walletId}" không tồn tại — bỏ qua dòng.');
        continue;
      }
      final created = await create(
        TransactionInput(
          walletId: row.walletId,
          type: row.type,
          amount: row.amount,
          occurredAt: row.occurredAt,
          categoryId: row.categoryId,
          transferWalletId: row.transferWalletId,
          merchant: row.merchant,
          note: row.note,
          source: 'csv_import',
        ),
      );
      if (created case Failure(:final message)) {
        errors.add(message ?? 'Không nhập được dòng.');
      } else {
        imported++;
      }
    }
    return Success(CsvImportReport(imported, errors));
  }

  Transaction _toEntity(sql.Transaction row) => Transaction(
    id: row.id,
    walletId: row.walletId,
    categoryId: row.categoryId,
    type: TxnType.fromDb(row.type),
    transferWalletId: row.transferWalletId,
    amount: row.amount,
    occurredAt: DateTime.fromMillisecondsSinceEpoch(
      row.occurredAt,
      isUtc: true,
    ),
    merchant: row.merchant,
    note: row.note,
    source: row.source,
    draftId: row.draftId,
    aiConfidence: row.aiConfidence,
    editedAfterAi: row.editedAfterAi,
    attachmentId: row.attachmentId,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row.deletedAt!, isUtc: true),
    syncStatus: row.syncStatus,
    deviceId: row.deviceId,
  );
}
