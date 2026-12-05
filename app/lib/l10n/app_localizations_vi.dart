// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Vietnamese (`vi`).
class AppLocalizationsVi extends AppLocalizations {
  AppLocalizationsVi([String locale = 'vi']) : super(locale);

  @override
  String get appTitle => 'SmartLedger';

  @override
  String get navTransactions => 'Giao dịch';

  @override
  String get navWallets => 'Ví';

  @override
  String get navCategories => 'Danh mục';

  @override
  String get addTransaction => 'Thêm giao dịch';

  @override
  String get editTransaction => 'Sửa giao dịch';

  @override
  String get amount => 'Số tiền';

  @override
  String get amountSuffixThousand => '.000đ';

  @override
  String get amountThousandModeTooltip =>
      'Đang nhập theo nghìn — bấm để nhập đầy đủ đồng';

  @override
  String get amountFullModeTooltip =>
      'Đang nhập đầy đủ — bấm để nhập theo nghìn';

  @override
  String get amountPositive => 'Số tiền phải lớn hơn 0';

  @override
  String get typeExpense => 'Chi';

  @override
  String get typeIncome => 'Thu';

  @override
  String get typeTransfer => 'Chuyển khoản';

  @override
  String get category => 'Danh mục';

  @override
  String get wallet => 'Ví';

  @override
  String get walletTo => 'Ví nhận';

  @override
  String get date => 'Ngày';

  @override
  String get note => 'Ghi chú';

  @override
  String get save => 'Lưu';

  @override
  String get cancel => 'Hủy';

  @override
  String get delete => 'Xoá';

  @override
  String get edit => 'Sửa';

  @override
  String get undo => 'Hoàn tác';

  @override
  String get deleteTransactionTitle => 'Xoá giao dịch này?';

  @override
  String get deleteTransactionMessage =>
      'Giao dịch sẽ rời khỏi danh sách. Bạn có 5 giây để hoàn tác.';

  @override
  String get deletedTransaction => 'Đã xoá giao dịch';

  @override
  String get emptyTransactions => 'Chưa có giao dịch';

  @override
  String get searchHint => 'Tìm theo ghi chú, cửa hàng, số tiền';

  @override
  String get filterAll => 'Tất cả';

  @override
  String get filterDateRange => 'Khoảng ngày';

  @override
  String get noWallet => 'Chưa có ví — hãy thêm ví ở tab Ví rồi nhập giao dịch';

  @override
  String get loadError => 'Không tải được dữ liệu';

  @override
  String get retry => 'Thử lại';

  @override
  String get addWallet => 'Thêm ví';

  @override
  String get editWallet => 'Sửa ví';

  @override
  String get walletName => 'Tên ví';

  @override
  String get walletType => 'Kiểu ví';

  @override
  String get walletTypeCash => 'Tiền mặt';

  @override
  String get walletTypeBank => 'Ngân hàng';

  @override
  String get walletTypeEwallet => 'Ví điện tử';

  @override
  String get walletTypeOther => 'Khác';

  @override
  String get initialBalance => 'Số dư ban đầu';

  @override
  String get archive => 'Lưu trữ';

  @override
  String get unarchive => 'Bỏ lưu trữ';

  @override
  String get archivedSection => 'Đã lưu trữ';

  @override
  String get emptyWallets => 'Chưa có ví';

  @override
  String get addCategory => 'Thêm danh mục';

  @override
  String get editCategory => 'Sửa danh mục';

  @override
  String get categoryName => 'Tên danh mục';

  @override
  String get kindExpense => 'Chi tiêu';

  @override
  String get kindIncome => 'Thu nhập';

  @override
  String get defaultBadge => 'Mặc định';

  @override
  String get deleteCategoryTitle => 'Xoá danh mục này?';

  @override
  String get deletedCategory => 'Đã xoá danh mục';

  @override
  String get emptyCategories => 'Không có danh mục';

  @override
  String get transactionNotFound => 'Không tìm thấy giao dịch';
}
