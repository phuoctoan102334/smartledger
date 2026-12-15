import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_vi.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('vi')];

  /// No description provided for @appTitle.
  ///
  /// In vi, this message translates to:
  /// **'SmartLedger'**
  String get appTitle;

  /// No description provided for @navTransactions.
  ///
  /// In vi, this message translates to:
  /// **'Giao dịch'**
  String get navTransactions;

  /// No description provided for @navWallets.
  ///
  /// In vi, this message translates to:
  /// **'Ví'**
  String get navWallets;

  /// No description provided for @navCategories.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục'**
  String get navCategories;

  /// No description provided for @addTransaction.
  ///
  /// In vi, this message translates to:
  /// **'Thêm giao dịch'**
  String get addTransaction;

  /// No description provided for @editTransaction.
  ///
  /// In vi, this message translates to:
  /// **'Sửa giao dịch'**
  String get editTransaction;

  /// No description provided for @txnSelectMode.
  ///
  /// In vi, this message translates to:
  /// **'Chọn nhiều'**
  String get txnSelectMode;

  /// No description provided for @txnExitSelection.
  ///
  /// In vi, this message translates to:
  /// **'Thoát chọn'**
  String get txnExitSelection;

  /// No description provided for @txnBulkCategory.
  ///
  /// In vi, this message translates to:
  /// **'Gán danh mục'**
  String get txnBulkCategory;

  /// Số giao dịch được chọn để gán lại danh mục (FR-CAT-05)
  ///
  /// In vi, this message translates to:
  /// **'Gán lại danh mục cho {count} giao dịch'**
  String bulkCategoryTitle(int count);

  /// No description provided for @bulkCategoryClear.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ danh mục'**
  String get bulkCategoryClear;

  /// No description provided for @txnExportCsv.
  ///
  /// In vi, this message translates to:
  /// **'Xuất CSV'**
  String get txnExportCsv;

  /// No description provided for @txnImportCsv.
  ///
  /// In vi, this message translates to:
  /// **'Nhập CSV'**
  String get txnImportCsv;

  /// No description provided for @csvExportTitle.
  ///
  /// In vi, this message translates to:
  /// **'Dữ liệu CSV'**
  String get csvExportTitle;

  /// No description provided for @csvImportTitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhập dữ liệu CSV'**
  String get csvImportTitle;

  /// No description provided for @csvImportHint.
  ///
  /// In vi, this message translates to:
  /// **'Dán nội dung CSV (số tiền là số nguyên đồng)'**
  String get csvImportHint;

  /// Số giao dịch nhập thành công từ CSV (FR-TXN-08)
  ///
  /// In vi, this message translates to:
  /// **'Đã nhập {count} giao dịch'**
  String csvImportDone(int count);

  /// Số dòng CSV bị bỏ qua (FR-TXN-08)
  ///
  /// In vi, this message translates to:
  /// **'Có {count} dòng bị bỏ qua'**
  String csvImportErrors(int count);

  /// No description provided for @amount.
  ///
  /// In vi, this message translates to:
  /// **'Số tiền'**
  String get amount;

  /// No description provided for @amountSuffixThousand.
  ///
  /// In vi, this message translates to:
  /// **'.000đ'**
  String get amountSuffixThousand;

  /// No description provided for @amountThousandModeTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Đang nhập theo nghìn — bấm để nhập đầy đủ đồng'**
  String get amountThousandModeTooltip;

  /// No description provided for @amountFullModeTooltip.
  ///
  /// In vi, this message translates to:
  /// **'Đang nhập đầy đủ — bấm để nhập theo nghìn'**
  String get amountFullModeTooltip;

  /// No description provided for @amountPositive.
  ///
  /// In vi, this message translates to:
  /// **'Số tiền phải lớn hơn 0'**
  String get amountPositive;

  /// No description provided for @typeExpense.
  ///
  /// In vi, this message translates to:
  /// **'Chi'**
  String get typeExpense;

  /// No description provided for @typeIncome.
  ///
  /// In vi, this message translates to:
  /// **'Thu'**
  String get typeIncome;

  /// No description provided for @typeTransfer.
  ///
  /// In vi, this message translates to:
  /// **'Chuyển khoản'**
  String get typeTransfer;

  /// No description provided for @category.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục'**
  String get category;

  /// No description provided for @wallet.
  ///
  /// In vi, this message translates to:
  /// **'Ví'**
  String get wallet;

  /// No description provided for @walletTo.
  ///
  /// In vi, this message translates to:
  /// **'Ví nhận'**
  String get walletTo;

  /// No description provided for @date.
  ///
  /// In vi, this message translates to:
  /// **'Ngày'**
  String get date;

  /// No description provided for @note.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get note;

  /// No description provided for @save.
  ///
  /// In vi, this message translates to:
  /// **'Lưu'**
  String get save;

  /// No description provided for @cancel.
  ///
  /// In vi, this message translates to:
  /// **'Hủy'**
  String get cancel;

  /// No description provided for @delete.
  ///
  /// In vi, this message translates to:
  /// **'Xoá'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In vi, this message translates to:
  /// **'Sửa'**
  String get edit;

  /// No description provided for @undo.
  ///
  /// In vi, this message translates to:
  /// **'Hoàn tác'**
  String get undo;

  /// No description provided for @deleteTransactionTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá giao dịch này?'**
  String get deleteTransactionTitle;

  /// No description provided for @deleteTransactionMessage.
  ///
  /// In vi, this message translates to:
  /// **'Giao dịch sẽ rời khỏi danh sách. Bạn có 5 giây để hoàn tác.'**
  String get deleteTransactionMessage;

  /// No description provided for @deletedTransaction.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá giao dịch'**
  String get deletedTransaction;

  /// No description provided for @emptyTransactions.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có giao dịch'**
  String get emptyTransactions;

  /// No description provided for @searchHint.
  ///
  /// In vi, this message translates to:
  /// **'Tìm theo ghi chú, cửa hàng, số tiền'**
  String get searchHint;

  /// No description provided for @filterAll.
  ///
  /// In vi, this message translates to:
  /// **'Tất cả'**
  String get filterAll;

  /// No description provided for @filterDateRange.
  ///
  /// In vi, this message translates to:
  /// **'Khoảng ngày'**
  String get filterDateRange;

  /// No description provided for @noWallet.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ví — hãy thêm ví ở tab Ví rồi nhập giao dịch'**
  String get noWallet;

  /// No description provided for @loadError.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được dữ liệu'**
  String get loadError;

  /// No description provided for @retry.
  ///
  /// In vi, this message translates to:
  /// **'Thử lại'**
  String get retry;

  /// No description provided for @addWallet.
  ///
  /// In vi, this message translates to:
  /// **'Thêm ví'**
  String get addWallet;

  /// No description provided for @editWallet.
  ///
  /// In vi, this message translates to:
  /// **'Sửa ví'**
  String get editWallet;

  /// No description provided for @walletName.
  ///
  /// In vi, this message translates to:
  /// **'Tên ví'**
  String get walletName;

  /// No description provided for @walletType.
  ///
  /// In vi, this message translates to:
  /// **'Kiểu ví'**
  String get walletType;

  /// No description provided for @walletTypeCash.
  ///
  /// In vi, this message translates to:
  /// **'Tiền mặt'**
  String get walletTypeCash;

  /// No description provided for @walletTypeBank.
  ///
  /// In vi, this message translates to:
  /// **'Ngân hàng'**
  String get walletTypeBank;

  /// No description provided for @walletTypeEwallet.
  ///
  /// In vi, this message translates to:
  /// **'Ví điện tử'**
  String get walletTypeEwallet;

  /// No description provided for @walletTypeOther.
  ///
  /// In vi, this message translates to:
  /// **'Khác'**
  String get walletTypeOther;

  /// No description provided for @initialBalance.
  ///
  /// In vi, this message translates to:
  /// **'Số dư ban đầu'**
  String get initialBalance;

  /// No description provided for @walletReserved.
  ///
  /// In vi, this message translates to:
  /// **'Tiền để dành'**
  String get walletReserved;

  /// No description provided for @walletUsable.
  ///
  /// In vi, this message translates to:
  /// **'Tiền sử dụng'**
  String get walletUsable;

  /// No description provided for @walletTotal.
  ///
  /// In vi, this message translates to:
  /// **'Tổng tiền'**
  String get walletTotal;

  /// No description provided for @archive.
  ///
  /// In vi, this message translates to:
  /// **'Lưu trữ'**
  String get archive;

  /// No description provided for @unarchive.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ lưu trữ'**
  String get unarchive;

  /// No description provided for @archivedSection.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu trữ'**
  String get archivedSection;

  /// No description provided for @emptyWallets.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ví'**
  String get emptyWallets;

  /// No description provided for @addCategory.
  ///
  /// In vi, this message translates to:
  /// **'Thêm danh mục'**
  String get addCategory;

  /// No description provided for @editCategory.
  ///
  /// In vi, this message translates to:
  /// **'Sửa danh mục'**
  String get editCategory;

  /// No description provided for @categoryName.
  ///
  /// In vi, this message translates to:
  /// **'Tên danh mục'**
  String get categoryName;

  /// No description provided for @kindExpense.
  ///
  /// In vi, this message translates to:
  /// **'Chi tiêu'**
  String get kindExpense;

  /// No description provided for @kindIncome.
  ///
  /// In vi, this message translates to:
  /// **'Thu nhập'**
  String get kindIncome;

  /// No description provided for @defaultBadge.
  ///
  /// In vi, this message translates to:
  /// **'Mặc định'**
  String get defaultBadge;

  /// No description provided for @categoryRulesTitle.
  ///
  /// In vi, this message translates to:
  /// **'Quy tắc danh mục'**
  String get categoryRulesTitle;

  /// No description provided for @addRule.
  ///
  /// In vi, this message translates to:
  /// **'Thêm quy tắc'**
  String get addRule;

  /// No description provided for @rulePattern.
  ///
  /// In vi, this message translates to:
  /// **'Mẫu khớp'**
  String get rulePattern;

  /// No description provided for @ruleMatchType.
  ///
  /// In vi, this message translates to:
  /// **'Cách khớp'**
  String get ruleMatchType;

  /// No description provided for @ruleMatchExact.
  ///
  /// In vi, this message translates to:
  /// **'Chính xác'**
  String get ruleMatchExact;

  /// No description provided for @ruleMatchContains.
  ///
  /// In vi, this message translates to:
  /// **'Chứa'**
  String get ruleMatchContains;

  /// No description provided for @ruleMatchRegex.
  ///
  /// In vi, this message translates to:
  /// **'Biểu thức chính quy'**
  String get ruleMatchRegex;

  /// No description provided for @ruleCategory.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục áp dụng'**
  String get ruleCategory;

  /// No description provided for @ruleNeedCategory.
  ///
  /// In vi, this message translates to:
  /// **'Hãy tạo danh mục trước khi thêm quy tắc'**
  String get ruleNeedCategory;

  /// No description provided for @ruleSuggestionsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Gợi ý quy tắc'**
  String get ruleSuggestionsTitle;

  /// No description provided for @ruleSuggestionAccept.
  ///
  /// In vi, this message translates to:
  /// **'Dùng quy tắc này'**
  String get ruleSuggestionAccept;

  /// Số lần người dùng sửa danh mục cho cùng cửa hàng (BR-14)
  ///
  /// In vi, this message translates to:
  /// **'Đã sửa {count} lần'**
  String ruleSuggestionCount(int count);

  /// No description provided for @deleteCategoryTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá danh mục này?'**
  String get deleteCategoryTitle;

  /// No description provided for @deletedCategory.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá danh mục'**
  String get deletedCategory;

  /// No description provided for @emptyCategories.
  ///
  /// In vi, this message translates to:
  /// **'Không có danh mục'**
  String get emptyCategories;

  /// No description provided for @transactionNotFound.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy giao dịch'**
  String get transactionNotFound;

  /// No description provided for @captureTitle.
  ///
  /// In vi, this message translates to:
  /// **'Nhập thông minh'**
  String get captureTitle;

  /// No description provided for @captureHint.
  ///
  /// In vi, this message translates to:
  /// **'Ví dụ: ăn phở 45k hôm qua'**
  String get captureHint;

  /// No description provided for @captureSend.
  ///
  /// In vi, this message translates to:
  /// **'Nhập'**
  String get captureSend;

  /// No description provided for @captureSuggestCoffee.
  ///
  /// In vi, this message translates to:
  /// **'cà phê 30k'**
  String get captureSuggestCoffee;

  /// No description provided for @captureSuggestFuel.
  ///
  /// In vi, this message translates to:
  /// **'đổ xăng 100k'**
  String get captureSuggestFuel;

  /// No description provided for @captureModeA.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ cơ bản'**
  String get captureModeA;

  /// No description provided for @aiModeIndicatorB.
  ///
  /// In vi, this message translates to:
  /// **'AI (máy tính)'**
  String get aiModeIndicatorB;

  /// No description provided for @aiModeIndicatorError.
  ///
  /// In vi, this message translates to:
  /// **'AI (lỗi)'**
  String get aiModeIndicatorError;

  /// No description provided for @captureVoice.
  ///
  /// In vi, this message translates to:
  /// **'Nhập bằng giọng nói'**
  String get captureVoice;

  /// No description provided for @captureVoiceStop.
  ///
  /// In vi, this message translates to:
  /// **'Dừng ghi âm'**
  String get captureVoiceStop;

  /// No description provided for @captureVoiceDenied.
  ///
  /// In vi, this message translates to:
  /// **'Cần cấp quyền micro để nhập bằng giọng nói.'**
  String get captureVoiceDenied;

  /// No description provided for @captureVoiceUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Thiết bị này không hỗ trợ nhập bằng giọng nói.'**
  String get captureVoiceUnavailable;

  /// No description provided for @captureVoiceError.
  ///
  /// In vi, this message translates to:
  /// **'Không nhận được giọng nói — hãy nhập tay.'**
  String get captureVoiceError;

  /// No description provided for @captureFallback.
  ///
  /// In vi, this message translates to:
  /// **'Đang dùng chế độ cơ bản.'**
  String get captureFallback;

  /// No description provided for @captureImage.
  ///
  /// In vi, this message translates to:
  /// **'Chụp ảnh hóa đơn'**
  String get captureImage;

  /// No description provided for @captureGallery.
  ///
  /// In vi, this message translates to:
  /// **'Chọn ảnh hóa đơn'**
  String get captureGallery;

  /// No description provided for @captureImageUnreadable.
  ///
  /// In vi, this message translates to:
  /// **'Ảnh khó đọc'**
  String get captureImageUnreadable;

  /// No description provided for @captureImageRetry.
  ///
  /// In vi, this message translates to:
  /// **'Chụp lại'**
  String get captureImageRetry;

  /// No description provided for @captureImageManual.
  ///
  /// In vi, this message translates to:
  /// **'Nhập tay'**
  String get captureImageManual;

  /// No description provided for @captureParsing.
  ///
  /// In vi, this message translates to:
  /// **'Đang tạo bản nháp…'**
  String get captureParsing;

  /// No description provided for @captureError.
  ///
  /// In vi, this message translates to:
  /// **'Không tạo được bản nháp. Mở form thủ công.'**
  String get captureError;

  /// No description provided for @reviewTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận bản nháp'**
  String get reviewTitle;

  /// No description provided for @reviewAmount.
  ///
  /// In vi, this message translates to:
  /// **'Số tiền'**
  String get reviewAmount;

  /// No description provided for @reviewType.
  ///
  /// In vi, this message translates to:
  /// **'Loại'**
  String get reviewType;

  /// No description provided for @reviewMerchant.
  ///
  /// In vi, this message translates to:
  /// **'Cửa hàng'**
  String get reviewMerchant;

  /// No description provided for @reviewNote.
  ///
  /// In vi, this message translates to:
  /// **'Ghi chú'**
  String get reviewNote;

  /// No description provided for @reviewDate.
  ///
  /// In vi, this message translates to:
  /// **'Ngày'**
  String get reviewDate;

  /// No description provided for @reviewCategoryAuto.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục (tự chọn)'**
  String get reviewCategoryAuto;

  /// No description provided for @reviewWallet.
  ///
  /// In vi, this message translates to:
  /// **'Ví'**
  String get reviewWallet;

  /// No description provided for @reviewConfidence.
  ///
  /// In vi, this message translates to:
  /// **'Độ tin cậy'**
  String get reviewConfidence;

  /// No description provided for @reviewDuplicateWarning.
  ///
  /// In vi, this message translates to:
  /// **'Giao dịch tương tự trong 10 phút'**
  String get reviewDuplicateWarning;

  /// No description provided for @reviewLargeWarning.
  ///
  /// In vi, this message translates to:
  /// **'Khoản lớn — kiểm tra lại đơn vị'**
  String get reviewLargeWarning;

  /// No description provided for @reviewSave.
  ///
  /// In vi, this message translates to:
  /// **'Lưu'**
  String get reviewSave;

  /// No description provided for @reviewSaveAndNext.
  ///
  /// In vi, this message translates to:
  /// **'Lưu và nhập tiếp'**
  String get reviewSaveAndNext;

  /// No description provided for @reviewDiscard.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ'**
  String get reviewDiscard;

  /// No description provided for @draftSaveError.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được bản nháp'**
  String get draftSaveError;

  /// No description provided for @draftNotFound.
  ///
  /// In vi, this message translates to:
  /// **'Không tìm thấy bản nháp'**
  String get draftNotFound;

  /// No description provided for @navDrafts.
  ///
  /// In vi, this message translates to:
  /// **'Bản nháp'**
  String get navDrafts;

  /// No description provided for @draftsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Hộp bản nháp'**
  String get draftsTitle;

  /// No description provided for @draftsEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Không có bản nháp'**
  String get draftsEmpty;

  /// No description provided for @draftsDiscard.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ bản nháp'**
  String get draftsDiscard;

  /// No description provided for @draftUnknownAmount.
  ///
  /// In vi, this message translates to:
  /// **'Chưa rõ số tiền'**
  String get draftUnknownAmount;

  /// No description provided for @draftStatusExtracting.
  ///
  /// In vi, this message translates to:
  /// **'Đang trích xuất'**
  String get draftStatusExtracting;

  /// No description provided for @draftStatusReady.
  ///
  /// In vi, this message translates to:
  /// **'Sẵn sàng'**
  String get draftStatusReady;

  /// No description provided for @draftStatusCreated.
  ///
  /// In vi, this message translates to:
  /// **'Mới tạo'**
  String get draftStatusCreated;

  /// No description provided for @draftStatusFailed.
  ///
  /// In vi, this message translates to:
  /// **'Lỗi'**
  String get draftStatusFailed;

  /// No description provided for @draftStatusConfirmed.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu'**
  String get draftStatusConfirmed;

  /// No description provided for @draftStatusDiscarded.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ'**
  String get draftStatusDiscarded;

  /// No description provided for @draftsSelectMode.
  ///
  /// In vi, this message translates to:
  /// **'Chọn bản nháp'**
  String get draftsSelectMode;

  /// No description provided for @draftsExitSelection.
  ///
  /// In vi, this message translates to:
  /// **'Thoát chế độ chọn'**
  String get draftsExitSelection;

  /// No description provided for @draftsSelectAll.
  ///
  /// In vi, this message translates to:
  /// **'Chọn tất cả bản nháp chờ xác nhận'**
  String get draftsSelectAll;

  /// No description provided for @draftsSaveAll.
  ///
  /// In vi, this message translates to:
  /// **'Lưu tất cả'**
  String get draftsSaveAll;

  /// No description provided for @draftsDiscardAll.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ tất cả'**
  String get draftsDiscardAll;

  /// No description provided for @draftsDiscardAllTitle.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ các bản nháp đã chọn?'**
  String get draftsDiscardAllTitle;

  /// No description provided for @draftsDiscardAllConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Bỏ {count} bản nháp đã chọn? Thao tác này không thể hoàn tác.'**
  String draftsDiscardAllConfirm(int count);

  /// No description provided for @draftsCancel.
  ///
  /// In vi, this message translates to:
  /// **'Huỷ'**
  String get draftsCancel;

  /// No description provided for @draftsConfirm.
  ///
  /// In vi, this message translates to:
  /// **'Đồng ý'**
  String get draftsConfirm;

  /// No description provided for @br04ConfirmTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xác nhận khoản tiền lớn?'**
  String get br04ConfirmTitle;

  /// No description provided for @br04ConfirmBody.
  ///
  /// In vi, this message translates to:
  /// **'Khoản này vượt ngưỡng 50 triệu đồng. Bạn có chắc số tiền là đúng không?'**
  String get br04ConfirmBody;

  /// No description provided for @draftsSelectedCount.
  ///
  /// In vi, this message translates to:
  /// **'Đã chọn {count}'**
  String draftsSelectedCount(int count);

  /// No description provided for @draftsBulkSummary.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu {saved}, bỏ qua {skipped}, lỗi {failed}'**
  String draftsBulkSummary(int saved, int skipped, int failed);

  /// No description provided for @draftsBulkDiscarded.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ {count} bản nháp'**
  String draftsBulkDiscarded(int count);

  /// No description provided for @draftsExpiresAt.
  ///
  /// In vi, this message translates to:
  /// **'Hết hạn vào {date}'**
  String draftsExpiresAt(String date);

  /// No description provided for @draftsInputTypeText.
  ///
  /// In vi, this message translates to:
  /// **'Văn bản'**
  String get draftsInputTypeText;

  /// No description provided for @draftsInputTypeVoice.
  ///
  /// In vi, this message translates to:
  /// **'Giọng nói'**
  String get draftsInputTypeVoice;

  /// No description provided for @draftsInputTypeImage.
  ///
  /// In vi, this message translates to:
  /// **'Hình ảnh'**
  String get draftsInputTypeImage;

  /// No description provided for @reviewNeedsReviewWarning.
  ///
  /// In vi, this message translates to:
  /// **'Thông tin này chưa chắc đúng — hãy kiểm tra trước khi lưu'**
  String get reviewNeedsReviewWarning;

  /// No description provided for @navDashboard.
  ///
  /// In vi, this message translates to:
  /// **'Tổng quan'**
  String get navDashboard;

  /// No description provided for @dashboardTitle.
  ///
  /// In vi, this message translates to:
  /// **'Tổng quan'**
  String get dashboardTitle;

  /// No description provided for @dashboardNetBalance.
  ///
  /// In vi, this message translates to:
  /// **'Số dư tích lũy'**
  String get dashboardNetBalance;

  /// No description provided for @dashboardSpendingByCategory.
  ///
  /// In vi, this message translates to:
  /// **'Chi theo danh mục tháng này'**
  String get dashboardSpendingByCategory;

  /// No description provided for @dashboardRecentTransactions.
  ///
  /// In vi, this message translates to:
  /// **'Giao dịch gần đây'**
  String get dashboardRecentTransactions;

  /// No description provided for @dashboardEmptySpending.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có chi tiêu trong tháng này'**
  String get dashboardEmptySpending;

  /// No description provided for @dashboardEmptyRecent.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có giao dịch'**
  String get dashboardEmptyRecent;

  /// No description provided for @navBudgets.
  ///
  /// In vi, this message translates to:
  /// **'Ngân sách'**
  String get navBudgets;

  /// No description provided for @budgetPeriod.
  ///
  /// In vi, this message translates to:
  /// **'Tháng {month}/{year}'**
  String budgetPeriod(int month, int year);

  /// No description provided for @budgetTotal.
  ///
  /// In vi, this message translates to:
  /// **'Ngân sách tổng'**
  String get budgetTotal;

  /// No description provided for @budgetLimit.
  ///
  /// In vi, this message translates to:
  /// **'Hạn mức'**
  String get budgetLimit;

  /// No description provided for @budgetSpent.
  ///
  /// In vi, this message translates to:
  /// **'Đã chi'**
  String get budgetSpent;

  /// No description provided for @budgetRemaining.
  ///
  /// In vi, this message translates to:
  /// **'Còn lại'**
  String get budgetRemaining;

  /// No description provided for @budgetPercent.
  ///
  /// In vi, this message translates to:
  /// **'{percent}%'**
  String budgetPercent(int percent);

  /// No description provided for @budgetAlertNone.
  ///
  /// In vi, this message translates to:
  /// **'Trong hạn mức'**
  String get budgetAlertNone;

  /// No description provided for @budgetAlertWarning.
  ///
  /// In vi, this message translates to:
  /// **'Sắp chạm hạn mức'**
  String get budgetAlertWarning;

  /// No description provided for @budgetAlertExceeded.
  ///
  /// In vi, this message translates to:
  /// **'Đã vượt hạn mức'**
  String get budgetAlertExceeded;

  /// No description provided for @budgetEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có ngân sách cho tháng này'**
  String get budgetEmpty;

  /// No description provided for @budgetAdd.
  ///
  /// In vi, this message translates to:
  /// **'Thêm ngân sách'**
  String get budgetAdd;

  /// No description provided for @budgetEdit.
  ///
  /// In vi, this message translates to:
  /// **'Sửa ngân sách'**
  String get budgetEdit;

  /// No description provided for @budgetMonth.
  ///
  /// In vi, this message translates to:
  /// **'Tháng (YYYY-MM)'**
  String get budgetMonth;

  /// No description provided for @budgetMonthHint.
  ///
  /// In vi, this message translates to:
  /// **'YYYY-MM'**
  String get budgetMonthHint;

  /// No description provided for @budgetCategoryTotal.
  ///
  /// In vi, this message translates to:
  /// **'Tổng (tất cả danh mục)'**
  String get budgetCategoryTotal;

  /// No description provided for @budgetCategoryDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Danh mục đã xoá'**
  String get budgetCategoryDeleted;

  /// No description provided for @budgetDeleteTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xoá ngân sách này?'**
  String get budgetDeleteTitle;

  /// No description provided for @budgetDeleteMessage.
  ///
  /// In vi, this message translates to:
  /// **'Ngân sách sẽ rời khỏi danh sách tháng này.'**
  String get budgetDeleteMessage;

  /// No description provided for @budgetDeleted.
  ///
  /// In vi, this message translates to:
  /// **'Đã xoá ngân sách'**
  String get budgetDeleted;

  /// No description provided for @currencySuffix.
  ///
  /// In vi, this message translates to:
  /// **'đ'**
  String get currencySuffix;

  /// No description provided for @reportCategoryTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chi theo danh mục'**
  String get reportCategoryTitle;

  /// No description provided for @reportCategoryTotal.
  ///
  /// In vi, this message translates to:
  /// **'Tổng chi trong tháng'**
  String get reportCategoryTotal;

  /// No description provided for @reportCategoryEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Không có giao dịch trong tháng này'**
  String get reportCategoryEmpty;

  /// No description provided for @uncategorized.
  ///
  /// In vi, this message translates to:
  /// **'Không phân loại'**
  String get uncategorized;

  /// No description provided for @back.
  ///
  /// In vi, this message translates to:
  /// **'Quay lại'**
  String get back;

  /// No description provided for @aiSettingsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt AI'**
  String get aiSettingsTitle;

  /// No description provided for @aiModeLabel.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ AI'**
  String get aiModeLabel;

  /// No description provided for @aiModeA.
  ///
  /// In vi, this message translates to:
  /// **'Cơ bản (offline)'**
  String get aiModeA;

  /// No description provided for @aiModeB.
  ///
  /// In vi, this message translates to:
  /// **'Dịch vụ AI (máy tính)'**
  String get aiModeB;

  /// No description provided for @aiModeAOfflineNote.
  ///
  /// In vi, this message translates to:
  /// **'Chế độ A luôn hoạt động offline.'**
  String get aiModeAOfflineNote;

  /// No description provided for @aiBaseUrlLabel.
  ///
  /// In vi, this message translates to:
  /// **'Địa chỉ dịch vụ AI'**
  String get aiBaseUrlLabel;

  /// No description provided for @aiTokenLabel.
  ///
  /// In vi, this message translates to:
  /// **'Token truy cập'**
  String get aiTokenLabel;

  /// No description provided for @aiTokenShow.
  ///
  /// In vi, this message translates to:
  /// **'Hiện token'**
  String get aiTokenShow;

  /// No description provided for @aiTokenHide.
  ///
  /// In vi, this message translates to:
  /// **'Ẩn token'**
  String get aiTokenHide;

  /// No description provided for @aiCheckConnection.
  ///
  /// In vi, this message translates to:
  /// **'Kiểm tra kết nối'**
  String get aiCheckConnection;

  /// No description provided for @aiChecking.
  ///
  /// In vi, this message translates to:
  /// **'Đang kiểm tra…'**
  String get aiChecking;

  /// No description provided for @aiSaveSettings.
  ///
  /// In vi, this message translates to:
  /// **'Lưu cài đặt'**
  String get aiSaveSettings;

  /// No description provided for @aiSaving.
  ///
  /// In vi, this message translates to:
  /// **'Đang lưu…'**
  String get aiSaving;

  /// No description provided for @aiSaved.
  ///
  /// In vi, this message translates to:
  /// **'Đã lưu cài đặt AI'**
  String get aiSaved;

  /// No description provided for @aiHealthOk.
  ///
  /// In vi, this message translates to:
  /// **'Kết nối OK — pipeline {pipeline}, model {model}'**
  String aiHealthOk(String pipeline, String model);

  /// No description provided for @aiHealthUnavailable.
  ///
  /// In vi, this message translates to:
  /// **'Dịch vụ AI chưa sẵn sàng — thử lại sau. Chế độ A vẫn dùng được.'**
  String get aiHealthUnavailable;

  /// No description provided for @aiHealthUnauthorized.
  ///
  /// In vi, this message translates to:
  /// **'Token không hợp lệ — kiểm tra lại token.'**
  String get aiHealthUnauthorized;

  /// No description provided for @aiHealthTimeout.
  ///
  /// In vi, this message translates to:
  /// **'Dịch vụ AI không phản hồi kịp thời.'**
  String get aiHealthTimeout;

  /// No description provided for @aiHealthError.
  ///
  /// In vi, this message translates to:
  /// **'Không kết nối được tới dịch vụ AI.'**
  String get aiHealthError;

  /// No description provided for @aiUrlInvalid.
  ///
  /// In vi, this message translates to:
  /// **'URL không hợp lệ — cần http/https và có máy chủ.'**
  String get aiUrlInvalid;

  /// No description provided for @aiLanPlaintextWarning.
  ///
  /// In vi, this message translates to:
  /// **'HTTP qua mạng LAN truyền dữ liệu dạng rõ (không mã hoá). Nên dùng HTTPS khi không phải máy local.'**
  String get aiLanPlaintextWarning;

  /// No description provided for @aiSaveFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không lưu được cài đặt AI.'**
  String get aiSaveFailed;

  /// No description provided for @aiLoadFailed.
  ///
  /// In vi, this message translates to:
  /// **'Không tải được cài đặt AI.'**
  String get aiLoadFailed;

  /// No description provided for @aiModelUnknown.
  ///
  /// In vi, this message translates to:
  /// **'không rõ'**
  String get aiModelUnknown;

  /// No description provided for @settingsTitle.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt'**
  String get settingsTitle;

  /// No description provided for @settingsTheme.
  ///
  /// In vi, this message translates to:
  /// **'Giao diện'**
  String get settingsTheme;

  /// No description provided for @settingsThemeSystem.
  ///
  /// In vi, this message translates to:
  /// **'Theo hệ thống'**
  String get settingsThemeSystem;

  /// No description provided for @settingsThemeLight.
  ///
  /// In vi, this message translates to:
  /// **'Sáng'**
  String get settingsThemeLight;

  /// No description provided for @settingsThemeDark.
  ///
  /// In vi, this message translates to:
  /// **'Tối'**
  String get settingsThemeDark;

  /// No description provided for @settingsAi.
  ///
  /// In vi, this message translates to:
  /// **'Cài đặt AI'**
  String get settingsAi;

  /// No description provided for @settingsKeepReceiptImage.
  ///
  /// In vi, this message translates to:
  /// **'Giữ ảnh hoá đơn sau khi xác nhận'**
  String get settingsKeepReceiptImage;

  /// No description provided for @settingsKeepReceiptImageSubtitle.
  ///
  /// In vi, this message translates to:
  /// **'Mặc định xoá ảnh đính kèm sau khi xác nhận hoặc bỏ bản nháp (BR-13)'**
  String get settingsKeepReceiptImageSubtitle;

  /// No description provided for @settingsAiQuality.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ số chất lượng AI'**
  String get settingsAiQuality;

  /// No description provided for @aiQualityTitle.
  ///
  /// In vi, this message translates to:
  /// **'Chỉ số chất lượng AI'**
  String get aiQualityTitle;

  /// No description provided for @aiQualityEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có dữ liệu AI'**
  String get aiQualityEmpty;

  /// No description provided for @aiQualityExtracted.
  ///
  /// In vi, this message translates to:
  /// **'Bản nháp đã trích xuất'**
  String get aiQualityExtracted;

  /// No description provided for @aiQualityConfirmed.
  ///
  /// In vi, this message translates to:
  /// **'Đã xác nhận'**
  String get aiQualityConfirmed;

  /// No description provided for @aiQualityDiscarded.
  ///
  /// In vi, this message translates to:
  /// **'Đã bỏ'**
  String get aiQualityDiscarded;

  /// No description provided for @aiQualityEditRate.
  ///
  /// In vi, this message translates to:
  /// **'Tỷ lệ bản nháp bị sửa'**
  String get aiQualityEditRate;

  /// No description provided for @aiQualityConfirmRate.
  ///
  /// In vi, this message translates to:
  /// **'Tỷ lệ xác nhận'**
  String get aiQualityConfirmRate;

  /// No description provided for @aiQualityEditedDrafts.
  ///
  /// In vi, this message translates to:
  /// **'Bản nháp có chỉnh sửa'**
  String get aiQualityEditedDrafts;

  /// No description provided for @aiQualityEditedFields.
  ///
  /// In vi, this message translates to:
  /// **'Số lần sửa trường'**
  String get aiQualityEditedFields;

  /// No description provided for @dashboardTrendTitle.
  ///
  /// In vi, this message translates to:
  /// **'Xu hướng 6 tháng'**
  String get dashboardTrendTitle;

  /// No description provided for @dashboardTrendEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Chưa có dữ liệu xu hướng'**
  String get dashboardTrendEmpty;

  /// No description provided for @dashboardTrendIncome.
  ///
  /// In vi, this message translates to:
  /// **'Thu'**
  String get dashboardTrendIncome;

  /// No description provided for @dashboardTrendExpense.
  ///
  /// In vi, this message translates to:
  /// **'Chi'**
  String get dashboardTrendExpense;

  /// No description provided for @txnAttachImage.
  ///
  /// In vi, this message translates to:
  /// **'Đính ảnh'**
  String get txnAttachImage;

  /// No description provided for @txnRemoveImage.
  ///
  /// In vi, this message translates to:
  /// **'Gỡ ảnh'**
  String get txnRemoveImage;

  /// No description provided for @txnImageAttached.
  ///
  /// In vi, this message translates to:
  /// **'Đã đính ảnh'**
  String get txnImageAttached;

  /// No description provided for @recurringTitle.
  ///
  /// In vi, this message translates to:
  /// **'Giao d?ch ??nh k?'**
  String get recurringTitle;

  /// No description provided for @recurringAdd.
  ///
  /// In vi, this message translates to:
  /// **'Th?m ??nh k?'**
  String get recurringAdd;

  /// No description provided for @recurringApplyDue.
  ///
  /// In vi, this message translates to:
  /// **'?p d?ng ??n h?n'**
  String get recurringApplyDue;

  /// No description provided for @recurringEmpty.
  ///
  /// In vi, this message translates to:
  /// **'Ch?a c? giao d?ch ??nh k?'**
  String get recurringEmpty;

  /// No description provided for @recurringApplied.
  ///
  /// In vi, this message translates to:
  /// **'?? t?o {count} giao d?ch ??nh k?'**
  String recurringApplied(int count);

  /// No description provided for @recurringFrequencyDaily.
  ///
  /// In vi, this message translates to:
  /// **'H?ng ng?y'**
  String get recurringFrequencyDaily;

  /// No description provided for @recurringFrequencyWeekly.
  ///
  /// In vi, this message translates to:
  /// **'H?ng tu?n'**
  String get recurringFrequencyWeekly;

  /// No description provided for @recurringFrequencyMonthly.
  ///
  /// In vi, this message translates to:
  /// **'H?ng th?ng'**
  String get recurringFrequencyMonthly;

  /// No description provided for @recurringNextRun.
  ///
  /// In vi, this message translates to:
  /// **'L?n ch?y t?i'**
  String get recurringNextRun;

  /// No description provided for @recurringInactive.
  ///
  /// In vi, this message translates to:
  /// **'?ang t?t'**
  String get recurringInactive;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['vi'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'vi':
      return AppLocalizationsVi();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
