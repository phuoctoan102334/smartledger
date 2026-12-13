/// Kiểu ví — đúng giá trị cột `type` (§8.3).
enum WalletType {
  cash,
  bank,
  ewallet,
  other;

  String get dbValue => name;

  static WalletType fromDb(String value) => WalletType.values.firstWhere(
    (w) => w.name == value,
    orElse: () => throw FormatException('Kiểu ví không hợp lệ: $value'),
  );
}

/// Ví tiền (bảng `wallets`) — entity bất biến, thuần Dart (§6.4 luật 1).
///
/// Số dư không nằm trong bảng (BR-12): [initialBalance] chỉ là số dư đầu kỳ,
/// số dư hiện tại luôn tính từ giao dịch chưa xoá.
class Wallet {
  const Wallet({
    required this.id,
    required this.name,
    required this.type,
    required this.initialBalance,
    required this.sortOrder,
    this.reservedAmount = 0,
    required this.createdAt,
    required this.updatedAt,
    this.currency = 'VND',
    this.color,
    this.icon,
    this.isArchived = false,
    this.deletedAt,
    this.syncStatus = 0,
    this.deviceId,
  });

  final String id;
  final String name;
  final WalletType type;

  /// v1 cố định VND (không đa tiền tệ).
  final String currency;
  final int initialBalance;

  /// FR-WAL-03: tiền để dành — chỉ giảm tiền sử dụng, không đổi tổng tiền ví.
  final int reservedAmount;
  final String? color;
  final String? icon;
  final int sortOrder;

  /// FR-WAL-02: lưu trữ thay vì xoá; BR-09: ví đã có giao dịch chỉ archive.
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final int syncStatus;
  final String? deviceId;
}

/// Đầu vào tạo/sửa ví (FR-WAL-01).
class WalletInput {
  const WalletInput({
    required this.name,
    required this.type,
    this.initialBalance = 0,
    this.reservedAmount = 0,
    this.color,
    this.icon,
    this.sortOrder = 0,
  });

  final String name;
  final WalletType type;
  final int initialBalance;
  final int reservedAmount;
  final String? color;
  final String? icon;
  final int sortOrder;

  /// Trả về thông báo lỗi đầu tiên, hoặc null nếu hợp lệ.
  String? validate() {
    if (name.trim().isEmpty) return 'Tên ví không được để trống.';
    if (reservedAmount < 0) return 'Tiền để dành không được âm.';
    return null;
  }
}
