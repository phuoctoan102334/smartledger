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
