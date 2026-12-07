import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Tiêu đề hiển thị của một giao dịch: cửa hàng, rồi ghi chú, cuối cùng là tên
/// loại — dùng chung cho dashboard (FR-RPT-01) và drill-down (FR-RPT-02).
String transactionDisplayTitle(AppLocalizations l10n, Transaction tx) {
  return switch ((tx.merchant, tx.note)) {
    (final merchant?, _) => merchant,
    (_, final note?) => note,
    _ => switch (tx.type) {
      TxnType.expense => l10n.typeExpense,
      TxnType.income => l10n.typeIncome,
      TxnType.transfer => l10n.typeTransfer,
    },
  };
}
