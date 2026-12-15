import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartledger/core/attachments/attachment_cleaner.dart';
import 'package:smartledger/core/attachments/attachment_repository.dart';
import 'package:smartledger/core/attachments/attachment_repository_impl.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/core/settings_keys.dart';
import 'package:smartledger/features/budget/data/budget_repository_impl.dart';
import 'package:smartledger/features/budget/domain/budget_repository.dart';
import 'package:smartledger/features/recurring/data/recurring_repository_impl.dart';
import 'package:smartledger/features/recurring/domain/recurring_repository.dart';
import 'package:smartledger/features/category/data/category_repository_impl.dart';
import 'package:smartledger/features/category/data/category_resolver_impl.dart';
import 'package:smartledger/features/category/domain/category_repository.dart';
import 'package:smartledger/features/category/domain/category_resolver.dart';
import 'package:smartledger/features/draft/application/bulk_confirm.dart';
import 'package:smartledger/features/draft/data/draft_repository_impl.dart';
import 'package:smartledger/features/draft/domain/confirm_draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:smartledger/features/transaction/data/transaction_repository_impl.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/wallet/data/wallet_repository_impl.dart';
import 'package:smartledger/features/wallet/domain/wallet_repository.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/application/ai_capture.dart';
import 'package:smartledger/features/capture/application/image_capture.dart';
import 'package:smartledger/features/capture/application/parse_capture.dart';
import 'package:smartledger/features/capture/data/ai_client.dart';
import 'package:smartledger/features/capture/data/image_picker_service_impl.dart';
import 'package:smartledger/features/capture/data/image_preparer.dart';
import 'package:smartledger/features/capture/data/speech_voice_recognizer.dart';
import 'package:smartledger/features/capture/domain/ai_gateway.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/capture/domain/image_picker_service.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/capture/domain/voice_recognizer.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/settings/application/ai_settings_controller.dart';
import 'package:smartledger/features/settings/data/ai_settings_repository_impl.dart';
import 'package:smartledger/features/settings/data/secure_token_store.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/features/settings/domain/ai_settings_repository.dart';
import 'package:smartledger/features/settings/domain/token_store.dart';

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

/// BR-13: ảnh nguồn nằm ở bảng `attachments` + file, không nằm trong CSDL AI.
final attachmentRepositoryProvider = Provider<AttachmentRepository>((ref) {
  return AttachmentRepositoryImpl(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  );
});

final attachmentCleanerProvider = Provider<AttachmentCleaner>((ref) {
  return AttachmentCleaner(ref.watch(attachmentRepositoryProvider));
});

final draftRepositoryProvider = Provider<DraftRepository>((ref) {
  return DraftRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
    cleaner: ref.watch(attachmentCleanerProvider),
  );
});

/// FR-CAP-06: plugin chỉ ở data layer; test inject picker/preparer giả.
final imagePickerServiceProvider = Provider<ImagePickerService>((ref) {
  return ImagePickerServiceImpl();
});

final imagePreparerProvider = Provider<ImagePreparer>((ref) {
  return const ImagePreparer();
});

/// FR-BUD-01: kho ngân sách dùng chung cho màn hình ngân sách và cảnh báo.
final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return BudgetRepositoryImpl(
    ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
  );
});

/// FR-TXN-06: giao dịch định kỳ.
final recurringRepositoryProvider = Provider<RecurringRepository>((ref) {
  return RecurringRepositoryImpl(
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

/// FR-DRF-03/UC-04: lưu hàng loạt - vẫn đi qua [confirmDraftProvider] (BR-01).
final bulkConfirmProvider = Provider<BulkConfirm>((ref) {
  return BulkConfirm(
    ref.watch(draftRepositoryProvider),
    ref.watch(confirmDraftProvider),
  );
});

/// FR-CAT-04 mode B: seam hẹp cho [categoryResolverProvider] — tái sử dụng
/// client từ [aiGatewayProvider] (mode A vẫn `null`, không byte nào rời máy).
final aiClassifyGatewayProvider = Provider<AiClassifyGateway?>((ref) {
  // Khai báo Object? để flow analysis promote được (AiClassifyGateway không
  // phải subtype của AiGateway — AiClient implements cả hai).
  final Object? gateway = ref.watch(aiGatewayProvider);
  return gateway is AiClassifyGateway ? gateway : null;
});

/// BR-08: ưu tiên rule người dùng, rồi lịch sử cùng cửa hàng, rồi mô hình
/// cục bộ; mode B hỏi dịch vụ AI chỉ khi vẫn chưa có kết quả (FR-CAT-04).
final categoryResolverProvider = Provider<CategoryResolver>((ref) {
  return CategoryResolverImpl(
    ref.watch(appDatabaseProvider),
    remote: ref.watch(aiClassifyGatewayProvider),
  );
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

/// FR-CAP-05/06: điều phối A/B. Dùng chung parser/repository với UC-01; mode A
/// (hoặc service không khả dụng) vẫn tạo draft local — BR-01 không bị vượt qua.
final aiCaptureProvider = Provider<AiCapture>((ref) {
  return AiCapture(
    parse: ref.watch(parseCaptureProvider),
    settings: ref.watch(aiSettingsProvider).value ?? AiSettings.defaults,
    gateway: ref.watch(aiGatewayProvider),
    categories: ref.watch(categoryRepositoryProvider),
    transactions: ref.watch(transactionRepositoryProvider),
    clock: ref.watch(clockProvider),
  );
});

/// FR-CAP-06: ảnh → OCR → bản nháp. Không tự ghi `transactions` (BR-01).
final imageCaptureProvider = Provider<ImageCapture>((ref) {
  return ImageCapture(
    preparer: ref.watch(imagePreparerProvider),
    attachments: ref.watch(attachmentRepositoryProvider),
    settings: ref.watch(aiSettingsRepositoryProvider),
    gateway: ref.watch(aiGatewayProvider),
    categories: ref.watch(categoryRepositoryProvider),
    transactions: ref.watch(transactionRepositoryProvider),
    parse: ref.watch(parseCaptureProvider),
    clock: ref.watch(clockProvider),
  );
});

/// Huy hiệu số bản nháp chờ xác nhận trên tab Hộp bản nháp.
/// FR-DRF-04: dọn bản nháp hết hạn trước khi đếm để huy hiệu không còn tính
/// các bản nháp đã bị purge.
final draftCountProvider = FutureProvider<int>((ref) async {
  final repository = ref.watch(draftRepositoryProvider);
  await repository.purgeExpired();
  final list = await repository.list();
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

/// FR-CAP-05: mic chỉ tồn tại ở data layer; test override bằng recognizer giả.
final voiceRecognizerProvider = Provider<VoiceRecognizer>((ref) {
  final recognizer = SpeechVoiceRecognizer();
  ref.onDispose(recognizer.dispose);
  return recognizer;
});

/// FR-SET-02: token ở secure storage, mode/URL ở CSDL — fake được trong test.
final tokenStoreProvider = Provider<TokenStore>(
  (ref) => const SecureTokenStore(),
);

final aiSettingsRepositoryProvider = Provider<AiSettingsRepository>((ref) {
  return AiSettingsRepositoryImpl(
    ref.watch(appDatabaseProvider),
    ref.watch(tokenStoreProvider),
  );
});

/// Trạng thái cài đặt — `AsyncNotifier` để save() cập nhật ngay không reload.
final aiSettingsProvider =
    AsyncNotifierProvider<AiSettingsController, AiSettings>(
      AiSettingsController.new,
    );

/// Mode A không tạo `AiClient` (không có byte nào rời thiết bị, NFR-08).
/// Mode B dùng đúng URL/token hiện tại; đổi cài đặt là provider tự rebuild.
final aiGatewayProvider = Provider<AiGateway?>((ref) {
  final settings = ref.watch(aiSettingsProvider).value;
  if (settings == null || settings.mode != AiMode.b) return null;
  final dio = Dio();
  ref.onDispose(() => dio.close());
  return AiClient(dio, settings.baseUrl, settings.token);
});

/// Health trung thực: mode A luôn báo `aiUnavailable` (không tự bật B).
final aiHealthProvider = FutureProvider<Result<AiHealth>>((ref) async {
  final gateway = ref.watch(aiGatewayProvider);
  if (gateway == null) {
    return const Failure<AiHealth>(
      FailureCode.aiUnavailable,
      'Mode A does not use the AI service.',
    );
  }
  return gateway.health();
});

/// FR-SET-01: lựa chọn giao diện được lưu trong bảng `app_settings`.
/// Mặc định theo hệ thống khi chưa có giá trị.
final themeModeProvider = FutureProvider<ThemeMode>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final rows = await (db.select(db.appSettings)
        ..where((t) => t.key.equals('themeMode')))
      .get();
  if (rows.isEmpty) return ThemeMode.system;
  return switch (rows.first.value) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
});

final themeModeSetterProvider =
    Provider<Future<void> Function(ThemeMode)>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (mode) async {
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(key: 'themeMode', value: value),
    );
    ref.invalidate(themeModeProvider);
  };
});

/// BR-13: mặc định không giữ ảnh sau khi xác nhận; người dùng có thể bật giữ.
/// Key khai báo chung tại `core/settings_keys.dart`.
final keepReceiptImageAfterConfirmProvider = FutureProvider<bool>((ref) async {
  final db = ref.watch(appDatabaseProvider);
  final rows = await (db.select(db.appSettings)
        ..where((t) => t.key.equals(kKeepReceiptImageAfterConfirmKey)))
      .get();
  if (rows.isEmpty) return false;
  return rows.first.value == '1';
});

final keepReceiptImageAfterConfirmSetterProvider =
    Provider<Future<void> Function(bool)>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (value) async {
    await db.into(db.appSettings).insertOnConflictUpdate(
      AppSettingsCompanion.insert(
        key: kKeepReceiptImageAfterConfirmKey,
        value: value ? '1' : '0',
      ),
    );
    ref.invalidate(keepReceiptImageAfterConfirmProvider);
  };
});
