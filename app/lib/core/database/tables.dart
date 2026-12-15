import 'package:drift/drift.dart';

/// Cột chung cho bảng đồng bộ (§8.1): `id` UUID v7, thời gian là mili giây
/// UTC, xoá mềm theo `deleted_at`, trạng thái sync 0–4, thiết bị tạo dòng.
mixin SyncColumns on Table {
  TextColumn get id => text()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();

  IntColumn get deletedAt => integer().nullable()();

  IntColumn get syncStatus => integer().withDefault(const Constant(0))();

  TextColumn get deviceId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Ví tiền mặt / tài khoản (§8.3).
@DataClassName('Wallet')
class Wallets extends Table with SyncColumns {
  TextColumn get name => text()();

  /// cash | bank | ewallet | other
  TextColumn get type => text()();

  TextColumn get currency => text().withDefault(const Constant('VND'))();

  IntColumn get initialBalance => integer().withDefault(const Constant(0))();

  /// FR-WAL-03: tiền để dành, mặc định 0 (đơn vị đồng — BR-02).
  IntColumn get reservedAmount => integer().withDefault(const Constant(0))();

  TextColumn get color => text().nullable()();

  TextColumn get icon => text().nullable()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
}

/// Danh mục (§8.3).
@DataClassName('Category')
class Categories extends Table with SyncColumns {
  TextColumn get name => text()();

  /// income | expense | both
  TextColumn get kind => text()();

  TextColumn get icon => text().nullable()();

  TextColumn get color => text().nullable()();

  TextColumn get parentId => text().nullable()();

  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();

  BoolColumn get isHidden => boolean().withDefault(const Constant(false))();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Giao dịch (§8.3). `amount` luôn là số nguyên đồng > 0 (BR-02);
/// quan hệ với ví/danh mục là logic, không khai báo FK ở DB — đồng bộ kéo
/// có thể nhận dòng về sai thứ tự (xem ADR-0002).
@DataClassName('Transaction')
class Transactions extends Table with SyncColumns {
  TextColumn get walletId => text()();

  TextColumn get categoryId => text().nullable()();

  /// income | expense | transfer
  TextColumn get type => text()();

  TextColumn get transferWalletId => text().nullable()();

  IntColumn get amount => integer()();

  /// Mili giây UTC.
  IntColumn get occurredAt => integer()();

  TextColumn get merchant => text().nullable()();

  TextColumn get note => text().nullable()();

  /// manual | text_ai | voice_ai | receipt_ocr | bank_image | csv_import |
  /// chat_ai
  TextColumn get source => text().withDefault(const Constant('manual'))();

  TextColumn get draftId => text().nullable()();

  RealColumn get aiConfidence => real().nullable()();

  BoolColumn get editedAfterAi =>
      boolean().withDefault(const Constant(false))();

  TextColumn get attachmentId => text().nullable()();
}

/// Bảng cục bộ, không đồng bộ (§8.3): inbox nháp do AI trích xuất.
@DataClassName('TransactionDraft')
class TransactionDrafts extends Table {
  TextColumn get id => text()();

  /// text | voice | image
  TextColumn get inputType => text()();

  TextColumn get rawText => text()();

  TextColumn get attachmentId => text().nullable()();

  TextColumn get extractedJson => text().nullable()();

  TextColumn get fieldConfidenceJson => text().nullable()();

  RealColumn get overallConfidence => real().nullable()();

  /// Mảng JSON cờ: needs_review | duplicate_suspect | large_amount
  TextColumn get flags => text().withDefault(const Constant('[]'))();

  /// created | extracting | ready | failed | confirmed | discarded
  TextColumn get status => text().withDefault(const Constant('created'))();

  TextColumn get errorCode => text().nullable()();

  TextColumn get pipelineVersion => text().nullable()();

  IntColumn get expiresAt => integer().nullable()();

  TextColumn get resultingTransactionId => text().nullable()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Quy tắc gán danh mục tự học (§8.3).
@DataClassName('CategoryRule')
class CategoryRules extends Table with SyncColumns {
  TextColumn get pattern => text()();

  /// exact | contains | regex
  TextColumn get matchType => text()();

  TextColumn get categoryId => text()();

  TextColumn get walletId => text().nullable()();

  IntColumn get priority => integer().withDefault(const Constant(0))();

  /// user | suggested
  TextColumn get origin => text().withDefault(const Constant('user'))();

  IntColumn get hitCount => integer().withDefault(const Constant(0))();
}

/// Ngân sách (§8.3). `category_id` null là ngân sách tổng; `month` dạng
/// YYYY-MM.
@DataClassName('Budget')
class Budgets extends Table with SyncColumns {
  TextColumn get categoryId => text().nullable()();

  TextColumn get month => text()();

  IntColumn get limitAmount => integer()();

  TextColumn get alertThresholds => text().nullable()();
}

/// Ảnh đính kèm — cục bộ, không đồng bộ (§9.4).
@DataClassName('Attachment')
class Attachments extends Table {
  TextColumn get id => text()();

  TextColumn get localPath => text()();

  TextColumn get mime => text()();

  IntColumn get size => integer()();

  TextColumn get sha256 => text()();

  TextColumn get remotePath => text().nullable()();

  TextColumn get ocrText => text().nullable()();

  IntColumn get createdAt => integer()();

  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Nhật ký sự kiện AI — cục bộ, dùng tính `edit_rate` và huấn luyện lại
/// (§7.7, §8.3).
@DataClassName('AiEvent')
class AiEvents extends Table {
  TextColumn get id => text()();

  TextColumn get draftId => text()();

  /// extracted | edited_field | confirmed | discarded
  TextColumn get eventType => text()();

  TextColumn get field => text().nullable()();

  TextColumn get before => text().nullable()();

  TextColumn get after => text().nullable()();

  /// Mili giây UTC.
  IntColumn get at => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cài đặt ứng dụng — khoá/chuỗi (§8.3).
@DataClassName('AppSetting')
class AppSettings extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Con trỏ đồng bộ theo thực thể — cục bộ (§8.3, §9.1).
@DataClassName('SyncState')
class SyncStates extends Table {
  TextColumn get entity => text()();

  IntColumn get lastPullCursor => integer().nullable()();

  IntColumn get lastPushAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {entity};
}

/// Quy tắc giao dịch định kỳ (FR-TXN-06).
@DataClassName('RecurringRuleRow')
class RecurringRules extends Table with SyncColumns {
  TextColumn get walletId => text()();
  TextColumn get categoryId => text().nullable()();

  /// income | expense | transfer
  TextColumn get type => text()();
  TextColumn get transferWalletId => text().nullable()();

  /// Đồng, int > 0 (BR-02).
  IntColumn get amount => integer()();
  TextColumn get merchant => text().nullable()();
  TextColumn get note => text().nullable()();

  /// daily | weekly | monthly
  TextColumn get frequency => text()();

  /// Mốc chạy kế tiếp (ms UTC). Mỗi lần apply sẽ đẩy về tương lai.
  IntColumn get nextRunAt => integer()();
  IntColumn get lastRunAt => integer().nullable()();

  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
}
