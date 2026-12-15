import 'package:smartledger/core/result.dart';

import 'wallet.dart';

/// Kho dữ liệu ví — data layer hiện thực, trả `Result` (§6.4 luật 2).
///
/// Không có `delete`: ví chỉ lưu trữ (`setArchived`) — BR-09/FR-WAL-02.
abstract interface class WalletRepository {
  /// Tạo ví với số dư ban đầu (FR-WAL-01), sinh UUID v7.
  Future<Result<Wallet>> create(WalletInput input);

  /// Sửa thông tin ví, gồm cả số dư ban đầu.
  Future<Result<Wallet>> update(String id, WalletInput input);

  /// Lưu trữ / bỏ lưu trữ (FR-WAL-02).
  Future<Result<void>> setArchived(String id, bool archived);

  /// Danh sách ví chưa xoá; mặc định bỏ qua ví đã lưu trữ.
  Future<Result<List<Wallet>>> list({bool includeArchived = false});

  /// Tổng tiền hiện tại = số dư ban đầu ± giao dịch chưa xoá (BR-12).
  Future<Result<int>> balance(String walletId);

  /// FR-WAL-03: tiền sử dụng = tổng tiền − tiền để dành.
  Future<Result<int>> usableBalance(String walletId);
}
