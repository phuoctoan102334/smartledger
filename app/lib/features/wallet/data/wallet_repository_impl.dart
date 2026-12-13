import 'package:drift/drift.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/features/wallet/domain/wallet_repository.dart';
import 'package:uuid/uuid.dart';

/// Hiện thực Drift của [WalletRepository] (FR-WAL-01/02, BR-09/12).
class WalletRepositoryImpl implements WalletRepository {
  WalletRepositoryImpl(this._db, {Clock? clock})
    : _clock = clock ?? const SystemClock();

  final sql.AppDatabase _db;
  final Clock _clock;

  @override
  Future<Result<Wallet>> create(WalletInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final id = const Uuid().v7();
      await _db
          .into(_db.wallets)
          .insert(
            sql.WalletsCompanion.insert(
              id: id,
              name: input.name.trim(),
              type: input.type.dbValue,
              createdAt: nowMs,
              updatedAt: nowMs,
              initialBalance: Value(input.initialBalance),
              reservedAmount: Value(input.reservedAmount),
              color: Value(input.color),
              icon: Value(input.icon),
              sortOrder: Value(input.sortOrder),
            ),
          );
      final row = await (_db.select(
        _db.wallets,
      )..where((w) => w.id.equals(id))).getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tạo được ví.', e);
    }
  }

  @override
  Future<Result<Wallet>> update(String id, WalletInput input) async {
    final error = input.validate();
    if (error != null) return Failure(FailureCode.validation, error);
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final affected =
          await (_db.update(
            _db.wallets,
          )..where((w) => w.id.equals(id) & w.deletedAt.isNull())).write(
            sql.WalletsCompanion(
              name: Value(input.name.trim()),
              type: Value(input.type.dbValue),
              initialBalance: Value(input.initialBalance),
              reservedAmount: Value(input.reservedAmount),
              color: Value(input.color),
              icon: Value(input.icon),
              sortOrder: Value(input.sortOrder),
              updatedAt: Value(nowMs),
            ),
          );
      if (affected == 0) {
        return Failure(FailureCode.notFound, 'Không tìm thấy ví $id.');
      }
      final row = await (_db.select(
        _db.wallets,
      )..where((w) => w.id.equals(id))).getSingle();
      return Success(_toEntity(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không sửa được ví.', e);
    }
  }

  @override
  Future<Result<void>> setArchived(String id, bool archived) async {
    try {
      final nowMs = _clock.now().toUtc().millisecondsSinceEpoch;
      final affected =
          await (_db.update(
            _db.wallets,
          )..where((w) => w.id.equals(id) & w.deletedAt.isNull())).write(
            sql.WalletsCompanion(
              isArchived: Value(archived),
              updatedAt: Value(nowMs),
            ),
          );
      if (affected == 0) {
        return Failure(FailureCode.notFound, 'Không tìm thấy ví $id.');
      }
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không lưu trữ được ví.', e);
    }
  }

  @override
  Future<Result<List<Wallet>>> list({bool includeArchived = false}) async {
    try {
      final w = _db.wallets;
      var where = w.deletedAt.isNull();
      if (!includeArchived) where = where & w.isArchived.equals(false);
      final rows =
          await (_db.select(w)
                ..where((_) => where)
                ..orderBy([
                  (w) => OrderingTerm(expression: w.sortOrder),
                  (w) => OrderingTerm(expression: w.id),
                ]))
              .get();
      return Success(rows.map(_toEntity).toList(growable: false));
    } catch (e) {
      return Failure(FailureCode.db, 'Không liệt kê được ví.', e);
    }
  }

  @override
  Future<Result<int>> balance(String walletId) async {
    try {
      final walletRow =
          await (_db.select(_db.wallets)
                ..where((w) => w.id.equals(walletId) & w.deletedAt.isNull()))
              .getSingleOrNull();
      if (walletRow == null) {
        return Failure(FailureCode.notFound, 'Không tìm thấy ví $walletId.');
      }
      // BR-12: chỉ giao dịch chưa xoá. Nhánh `income`/`expense` luôn đi qua
      // `wallet_id` (validate TransactionInput cấm transfer ghi lẫn loại),
      // nhánh `transfer` xử lý cả hai đầu.
      final row = await _db
          .customSelect(
            'SELECT COALESCE(SUM(CASE '
            "WHEN type = 'income' THEN amount "
            "WHEN type = 'expense' THEN -amount "
            "WHEN type = 'transfer' AND wallet_id = ? THEN -amount "
            "WHEN type = 'transfer' AND transfer_wallet_id = ? THEN amount "
            'ELSE 0 END), 0) AS balance '
            'FROM transactions '
            'WHERE deleted_at IS NULL '
            'AND (wallet_id = ? OR transfer_wallet_id = ?)',
            variables: [
              Variable.withString(walletId),
              Variable.withString(walletId),
              Variable.withString(walletId),
              Variable.withString(walletId),
            ],
          )
          .getSingle();
      return Success(walletRow.initialBalance + row.read<int>('balance'));
    } catch (e) {
      return Failure(FailureCode.db, 'Không tính được số dư ví.', e);
    }
  }

  @override
  Future<Result<int>> usableBalance(String walletId) async {
    try {
      final walletRow =
          await (_db.select(_db.wallets)
                ..where((w) => w.id.equals(walletId) & w.deletedAt.isNull()))
              .getSingleOrNull();
      if (walletRow == null) {
        return Failure(FailureCode.notFound, 'Không tìm thấy ví $walletId.');
      }
      final total = await balance(walletId);
      if (total case Failure(:final code, :final message, :final cause)) {
        return Failure<int>(code, message, cause);
      }
      return Success((total as Success<int>).value - walletRow.reservedAmount);
    } catch (e) {
      return Failure(FailureCode.db, 'Không tính được tiền sử dụng.', e);
    }
  }

  Wallet _toEntity(sql.Wallet row) => Wallet(
    id: row.id,
    name: row.name,
    type: WalletType.fromDb(row.type),
    currency: row.currency,
    initialBalance: row.initialBalance,
    reservedAmount: row.reservedAmount,
    color: row.color,
    icon: row.icon,
    sortOrder: row.sortOrder,
    isArchived: row.isArchived,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(row.deletedAt!, isUtc: true),
    syncStatus: row.syncStatus,
    deviceId: row.deviceId,
  );
}
