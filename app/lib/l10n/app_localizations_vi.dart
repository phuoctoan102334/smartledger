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
  String get txnSelectMode => 'Chọn nhiều';

  @override
  String get txnExitSelection => 'Thoát chọn';

  @override
  String get txnBulkCategory => 'Gán danh mục';

  @override
  String bulkCategoryTitle(int count) {
    return 'Gán lại danh mục cho $count giao dịch';
  }

  @override
  String get bulkCategoryClear => 'Bỏ danh mục';

  @override
  String get txnExportCsv => 'Xuất CSV';

  @override
  String get txnImportCsv => 'Nhập CSV';

  @override
  String get csvExportTitle => 'Dữ liệu CSV';

  @override
  String get csvImportTitle => 'Nhập dữ liệu CSV';

  @override
  String get csvImportHint => 'Dán nội dung CSV (số tiền là số nguyên đồng)';

  @override
  String csvImportDone(int count) {
    return 'Đã nhập $count giao dịch';
  }

  @override
  String csvImportErrors(int count) {
    return 'Có $count dòng bị bỏ qua';
  }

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
  String get walletReserved => 'Tiền để dành';

  @override
  String get walletUsable => 'Tiền sử dụng';

  @override
  String get walletTotal => 'Tổng tiền';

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
  String get categoryRulesTitle => 'Quy tắc danh mục';

  @override
  String get addRule => 'Thêm quy tắc';

  @override
  String get rulePattern => 'Mẫu khớp';

  @override
  String get ruleMatchType => 'Cách khớp';

  @override
  String get ruleMatchExact => 'Chính xác';

  @override
  String get ruleMatchContains => 'Chứa';

  @override
  String get ruleMatchRegex => 'Biểu thức chính quy';

  @override
  String get ruleCategory => 'Danh mục áp dụng';

  @override
  String get ruleNeedCategory => 'Hãy tạo danh mục trước khi thêm quy tắc';

  @override
  String get ruleSuggestionsTitle => 'Gợi ý quy tắc';

  @override
  String get ruleSuggestionAccept => 'Dùng quy tắc này';

  @override
  String ruleSuggestionCount(int count) {
    return 'Đã sửa $count lần';
  }

  @override
  String get deleteCategoryTitle => 'Xoá danh mục này?';

  @override
  String get deletedCategory => 'Đã xoá danh mục';

  @override
  String get emptyCategories => 'Không có danh mục';

  @override
  String get transactionNotFound => 'Không tìm thấy giao dịch';

  @override
  String get captureTitle => 'Nhập thông minh';

  @override
  String get captureHint => 'Ví dụ: ăn phở 45k hôm qua';

  @override
  String get captureSend => 'Nhập';

  @override
  String get captureSuggestCoffee => 'cà phê 30k';

  @override
  String get captureSuggestFuel => 'đổ xăng 100k';

  @override
  String get captureModeA => 'Chế độ cơ bản';

  @override
  String get aiModeIndicatorB => 'AI (máy tính)';

  @override
  String get aiModeIndicatorError => 'AI (lỗi)';

  @override
  String get captureVoice => 'Nhập bằng giọng nói';

  @override
  String get captureVoiceStop => 'Dừng ghi âm';

  @override
  String get captureVoiceDenied =>
      'Cần cấp quyền micro để nhập bằng giọng nói.';

  @override
  String get captureVoiceUnavailable =>
      'Thiết bị này không hỗ trợ nhập bằng giọng nói.';

  @override
  String get captureVoiceError => 'Không nhận được giọng nói — hãy nhập tay.';

  @override
  String get captureFallback => 'Đang dùng chế độ cơ bản.';

  @override
  String get captureImage => 'Chụp ảnh hóa đơn';

  @override
  String get captureGallery => 'Chọn ảnh hóa đơn';

  @override
  String get captureImageUnreadable => 'Ảnh khó đọc';

  @override
  String get captureImageRetry => 'Chụp lại';

  @override
  String get captureImageManual => 'Nhập tay';

  @override
  String get captureParsing => 'Đang tạo bản nháp…';

  @override
  String get captureError => 'Không tạo được bản nháp. Mở form thủ công.';

  @override
  String get reviewTitle => 'Xác nhận bản nháp';

  @override
  String get reviewAmount => 'Số tiền';

  @override
  String get reviewType => 'Loại';

  @override
  String get reviewMerchant => 'Cửa hàng';

  @override
  String get reviewNote => 'Ghi chú';

  @override
  String get reviewDate => 'Ngày';

  @override
  String get reviewCategoryAuto => 'Danh mục (tự chọn)';

  @override
  String get reviewWallet => 'Ví';

  @override
  String get reviewConfidence => 'Độ tin cậy';

  @override
  String get reviewDuplicateWarning => 'Giao dịch tương tự trong 10 phút';

  @override
  String get reviewLargeWarning => 'Khoản lớn — kiểm tra lại đơn vị';

  @override
  String get reviewSave => 'Lưu';

  @override
  String get reviewSaveAndNext => 'Lưu và nhập tiếp';

  @override
  String get reviewDiscard => 'Bỏ';

  @override
  String get draftSaveError => 'Không lưu được bản nháp';

  @override
  String get draftNotFound => 'Không tìm thấy bản nháp';

  @override
  String get navDrafts => 'Bản nháp';

  @override
  String get draftsTitle => 'Hộp bản nháp';

  @override
  String get draftsEmpty => 'Không có bản nháp';

  @override
  String get draftsDiscard => 'Bỏ bản nháp';

  @override
  String get draftUnknownAmount => 'Chưa rõ số tiền';

  @override
  String get draftStatusExtracting => 'Đang trích xuất';

  @override
  String get draftStatusReady => 'Sẵn sàng';

  @override
  String get draftStatusCreated => 'Mới tạo';

  @override
  String get draftStatusFailed => 'Lỗi';

  @override
  String get draftStatusConfirmed => 'Đã lưu';

  @override
  String get draftStatusDiscarded => 'Đã bỏ';

  @override
  String get draftsSelectMode => 'Chọn bản nháp';

  @override
  String get draftsExitSelection => 'Thoát chế độ chọn';

  @override
  String get draftsSelectAll => 'Chọn tất cả bản nháp chờ xác nhận';

  @override
  String get draftsSaveAll => 'Lưu tất cả';

  @override
  String get draftsDiscardAll => 'Bỏ tất cả';

  @override
  String get draftsDiscardAllTitle => 'Bỏ các bản nháp đã chọn?';

  @override
  String draftsDiscardAllConfirm(int count) {
    return 'Bỏ $count bản nháp đã chọn? Thao tác này không thể hoàn tác.';
  }

  @override
  String get draftsCancel => 'Huỷ';

  @override
  String get draftsConfirm => 'Đồng ý';

  @override
  String get br04ConfirmTitle => 'Xác nhận khoản tiền lớn?';

  @override
  String get br04ConfirmBody =>
      'Khoản này vượt ngưỡng 50 triệu đồng. Bạn có chắc số tiền là đúng không?';

  @override
  String draftsSelectedCount(int count) {
    return 'Đã chọn $count';
  }

  @override
  String draftsBulkSummary(int saved, int skipped, int failed) {
    return 'Đã lưu $saved, bỏ qua $skipped, lỗi $failed';
  }

  @override
  String draftsBulkDiscarded(int count) {
    return 'Đã bỏ $count bản nháp';
  }

  @override
  String draftsExpiresAt(String date) {
    return 'Hết hạn vào $date';
  }

  @override
  String get draftsInputTypeText => 'Văn bản';

  @override
  String get draftsInputTypeVoice => 'Giọng nói';

  @override
  String get draftsInputTypeImage => 'Hình ảnh';

  @override
  String get reviewNeedsReviewWarning =>
      'Thông tin này chưa chắc đúng — hãy kiểm tra trước khi lưu';

  @override
  String get navDashboard => 'Tổng quan';

  @override
  String get dashboardTitle => 'Tổng quan';

  @override
  String get dashboardNetBalance => 'Số dư tích lũy';

  @override
  String get dashboardSpendingByCategory => 'Chi theo danh mục tháng này';

  @override
  String get dashboardRecentTransactions => 'Giao dịch gần đây';

  @override
  String get dashboardEmptySpending => 'Chưa có chi tiêu trong tháng này';

  @override
  String get dashboardEmptyRecent => 'Chưa có giao dịch';

  @override
  String get navBudgets => 'Ngân sách';

  @override
  String budgetPeriod(int month, int year) {
    return 'Tháng $month/$year';
  }

  @override
  String get budgetTotal => 'Ngân sách tổng';

  @override
  String get budgetLimit => 'Hạn mức';

  @override
  String get budgetSpent => 'Đã chi';

  @override
  String get budgetRemaining => 'Còn lại';

  @override
  String budgetPercent(int percent) {
    return '$percent%';
  }

  @override
  String get budgetAlertNone => 'Trong hạn mức';

  @override
  String get budgetAlertWarning => 'Sắp chạm hạn mức';

  @override
  String get budgetAlertExceeded => 'Đã vượt hạn mức';

  @override
  String get budgetEmpty => 'Chưa có ngân sách cho tháng này';

  @override
  String get budgetAdd => 'Thêm ngân sách';

  @override
  String get budgetEdit => 'Sửa ngân sách';

  @override
  String get budgetMonth => 'Tháng (YYYY-MM)';

  @override
  String get budgetMonthHint => 'YYYY-MM';

  @override
  String get budgetCategoryTotal => 'Tổng (tất cả danh mục)';

  @override
  String get budgetCategoryDeleted => 'Danh mục đã xoá';

  @override
  String get budgetDeleteTitle => 'Xoá ngân sách này?';

  @override
  String get budgetDeleteMessage =>
      'Ngân sách sẽ rời khỏi danh sách tháng này.';

  @override
  String get budgetDeleted => 'Đã xoá ngân sách';

  @override
  String get currencySuffix => 'đ';

  @override
  String get reportCategoryTitle => 'Chi theo danh mục';

  @override
  String get reportCategoryTotal => 'Tổng chi trong tháng';

  @override
  String get reportCategoryEmpty => 'Không có giao dịch trong tháng này';

  @override
  String get uncategorized => 'Không phân loại';

  @override
  String get back => 'Quay lại';

  @override
  String get aiSettingsTitle => 'Cài đặt AI';

  @override
  String get aiModeLabel => 'Chế độ AI';

  @override
  String get aiModeA => 'Cơ bản (offline)';

  @override
  String get aiModeB => 'Dịch vụ AI (máy tính)';

  @override
  String get aiModeAOfflineNote => 'Chế độ A luôn hoạt động offline.';

  @override
  String get aiBaseUrlLabel => 'Địa chỉ dịch vụ AI';

  @override
  String get aiTokenLabel => 'Token truy cập';

  @override
  String get aiTokenShow => 'Hiện token';

  @override
  String get aiTokenHide => 'Ẩn token';

  @override
  String get aiCheckConnection => 'Kiểm tra kết nối';

  @override
  String get aiChecking => 'Đang kiểm tra…';

  @override
  String get aiSaveSettings => 'Lưu cài đặt';

  @override
  String get aiSaving => 'Đang lưu…';

  @override
  String get aiSaved => 'Đã lưu cài đặt AI';

  @override
  String aiHealthOk(String pipeline, String model) {
    return 'Kết nối OK — pipeline $pipeline, model $model';
  }

  @override
  String get aiHealthUnavailable =>
      'Dịch vụ AI chưa sẵn sàng — thử lại sau. Chế độ A vẫn dùng được.';

  @override
  String get aiHealthUnauthorized => 'Token không hợp lệ — kiểm tra lại token.';

  @override
  String get aiHealthTimeout => 'Dịch vụ AI không phản hồi kịp thời.';

  @override
  String get aiHealthError => 'Không kết nối được tới dịch vụ AI.';

  @override
  String get aiUrlInvalid => 'URL không hợp lệ — cần http/https và có máy chủ.';

  @override
  String get aiLanPlaintextWarning =>
      'HTTP qua mạng LAN truyền dữ liệu dạng rõ (không mã hoá). Nên dùng HTTPS khi không phải máy local.';

  @override
  String get aiSaveFailed => 'Không lưu được cài đặt AI.';

  @override
  String get aiLoadFailed => 'Không tải được cài đặt AI.';

  @override
  String get aiModelUnknown => 'không rõ';

  @override
  String get settingsTitle => 'Cài đặt';

  @override
  String get settingsTheme => 'Giao diện';

  @override
  String get settingsThemeSystem => 'Theo hệ thống';

  @override
  String get settingsThemeLight => 'Sáng';

  @override
  String get settingsThemeDark => 'Tối';

  @override
  String get settingsAi => 'Cài đặt AI';

  @override
  String get settingsKeepReceiptImage => 'Giữ ảnh hoá đơn sau khi xác nhận';

  @override
  String get settingsKeepReceiptImageSubtitle =>
      'Mặc định xoá ảnh đính kèm sau khi xác nhận hoặc bỏ bản nháp (BR-13)';

  @override
  String get settingsAiQuality => 'Chỉ số chất lượng AI';

  @override
  String get aiQualityTitle => 'Chỉ số chất lượng AI';

  @override
  String get aiQualityEmpty => 'Chưa có dữ liệu AI';

  @override
  String get aiQualityExtracted => 'Bản nháp đã trích xuất';

  @override
  String get aiQualityConfirmed => 'Đã xác nhận';

  @override
  String get aiQualityDiscarded => 'Đã bỏ';

  @override
  String get aiQualityEditRate => 'Tỷ lệ bản nháp bị sửa';

  @override
  String get aiQualityConfirmRate => 'Tỷ lệ xác nhận';

  @override
  String get aiQualityEditedDrafts => 'Bản nháp có chỉnh sửa';

  @override
  String get aiQualityEditedFields => 'Số lần sửa trường';

  @override
  String get dashboardTrendTitle => 'Xu hướng 6 tháng';

  @override
  String get dashboardTrendEmpty => 'Chưa có dữ liệu xu hướng';

  @override
  String get dashboardTrendIncome => 'Thu';

  @override
  String get dashboardTrendExpense => 'Chi';

  @override
  String get txnAttachImage => 'Đính ảnh';

  @override
  String get txnRemoveImage => 'Gỡ ảnh';

  @override
  String get txnImageAttached => 'Đã đính ảnh';

  @override
  String get recurringTitle => 'Giao d?ch ??nh k?';

  @override
  String get recurringAdd => 'Th?m ??nh k?';

  @override
  String get recurringApplyDue => '?p d?ng ??n h?n';

  @override
  String get recurringEmpty => 'Ch?a c? giao d?ch ??nh k?';

  @override
  String recurringApplied(int count) {
    return '?? t?o $count giao d?ch ??nh k?';
  }

  @override
  String get recurringFrequencyDaily => 'H?ng ng?y';

  @override
  String get recurringFrequencyWeekly => 'H?ng tu?n';

  @override
  String get recurringFrequencyMonthly => 'H?ng th?ng';

  @override
  String get recurringNextRun => 'L?n ch?y t?i';

  @override
  String get recurringInactive => '?ang t?t';
}
