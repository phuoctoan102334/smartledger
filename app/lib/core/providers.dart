import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/features/budget/data/budget_repository_impl.dart';
import 'package:smartledger/features/budget/domain/budget_repository.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/data/category_resolver_impl.dart';
import 'package:smartledger/features/category/domain/category_repository.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/confirm_draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet_repository.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/application/parse_capture.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/draft/domain/draft.dart';

/// CSDL của app — `main()` mở bản file rồi override; test override bằng
/// [AppDatabase.memory]. Mặc định ném lỗi để không ai vô tình chạy app mà
/// không có nơi lưu dữ liệu.
final appDatabaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('main() phải mở AppDatabase rồi override'),
);

/// Đồng hồ tiêm vào được (NFR-04) — test fake thời gian.
final clockProvider = Provider<Clock>((ref) => const SystemClock());

/// Bộ đếm phiên bản giao dịch: form lưu xong `bump()`, danh sách đang mở
/// `listen` để tải lại. Cần thiết vì màn hình thêm là route con — pop về không
/// tự gọi lại `initState` của danh sách.
final transactionRevisionProvider = NotifierProvider<TransactionRevision, int>(
  TransactionRevision.new,
);

class TransactionRevision extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return WalletRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

final draftRepositoryProvider = Provider<DraftRepository>((ref) {
  return DraftRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// FR-BUD-01: kho ngân sách dùng chung cho màn hình ngân sách và cảnh báo.
final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return BudgetRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// BR-01: đây là provider duy nhất được phép tạo giao dịch từ bản nháp AI.
final confirmDraftProvider = Provider<ConfirmDraft>((ref) {
  return ConfirmDraft(
    ref.watch(draftRepositoryProvider),
    ref.watch(transactionRepositoryProvider),
  );
});

/// BR-08: ưu tiên rule người dùng, rồi lịch sử cùng cửa hàng.
final categoryResolverProvider = Provider<CategoryResolver>((ref) {
  return CategoryResolverImpl(ref.watch(appDatabaseProvider));
});

/// UC-01: chuẩn hoá văn bản → bản nháp. Không ghi `transactions` (BR-01).
final parseCaptureProvider = Provider<ParseCapture>((ref) {
  return ParseCapture(
    TextParser(clock: ref.watch(clockProvider)),
    ref.watch(draftRepositoryProvider),
    ref.watch(categoryResolverProvider),
    ref.watch(walletRepositoryProvider),
    ref.watch(transactionRepositoryProvider),
  );
});

/// Huy hiệu số bản nháp chờ xác nhận trên tab Hộp bản nháp.
final draftCountProvider = FutureProvider<int>((ref) async {
  final list = await ref.watch(draftRepositoryProvider).list();
  return switch (list) {
    Success(:final value) =>
      value
          .where(
            (d) =>
                d.status == DraftStatus.ready ||
                d.status == DraftStatus.created,
          )
          .length,
    _ => 0,
  };
});
