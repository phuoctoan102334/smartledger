# SmartLedger `app/` — adapter

Flutter app local-first của SmartLedger. Phiên bản hiện tại: Dart `^3.11.5`, Flutter 3.41.9, Drift `2.34.1` (ghim — xem ADR-0002), Riverpod `3.3.2`, go_router `17.5.0`.

**Entry points:** `lib/main.dart` (mở CSDL file, override `appDatabaseProvider`, `runApp`) · `lib/app.dart` (`SmartLedgerApp`, MaterialApp + router + l10n) · `lib/core/router/app_router.dart`.

**Config/đầu ra sinh:** `pubspec.yaml` (deps, danh sách `assets`/l10n), `l10n.yaml` (template `lib/l10n/app_vi.arb`, output `lib/l10n/app_localizations.dart`), `analysis_options.yaml` (flutter_lints), `lib/core/database/` (Drift tables + `app_database.g.dart` được track).

**Nguồn sự thật yêu cầu:** tài liệu dự án v1.0 ở gốc kho, tra theo mã `FR-/NFR-/BR-/UC-/R-`. Kế hoạch triển khai: `docs/plans/2026-12-13-full-v1.md`. Quy tắc ứng xử nằm ở `C:\Users\admin\.config\opencode\AGENTS.md` — không nhân bản vào đây; hợp đồng API và luật nhánh đọc ở `AGENTS.md` gốc.

## Architecture

```
app/lib/
├── main.dart, app.dart
├── core/
│   ├── database/          app_database.dart, tables.dart, app_database.g.dart
│   ├── providers.dart     ProviderScope graph — mọi repository/resolver/clock ở đây
│   ├── clock.dart         Clock/SystemClock (tiêm time cho NFR-04)
│   ├── result.dart        Result<T> = Success | Failure(code, message, cause?)
│   ├── format.dart        formatVnd/formatVndSigned — int đồng, không double
│   ├── default_categories.dart
│   ├── attachments/       AttachmentRepository + AttachmentCleaner (BR-13)
│   ├── router/, theme/, widgets/
│   └── l10n/              app_vi.arb (template) + app_localizations*.dart (generated, tracked)
└── features/<name>/
    ├── domain/            entity + interface repository + logic thuần Dart
    ├── data/              implementation Drift/HTTP, không import Flutter widget
    ├── application/       use-case phối hợp nhiều repository
    └── presentation/      ConsumerStatefulWidget/screen + widgets
```

Feature: `budget`, `capture`, `category`, `draft`, `report`, `settings`, `transaction`, `wallet`.

Luồng dữ liệu: UI → provider trong `core/providers.dart` → repository (`data/`) → Drift. Domain thuần Dart không import `flutter/*` hay `drift`; logic dùng lại (ví dụ `foldCategoryText` trong `category/domain/category_text.dart`) đặt ở domain để resolver và suggester cùng dùng.

`AppDatabase.memory()` là CSDL test; `main()` dùng `NativeDatabase` file. Mọi provider phụ thuộc CSDL đều lấy `ref.watch(appDatabaseProvider)`, nên test override đúng một provider là đủ (xem `test/helpers/`).

`transactionRevisionProvider.bump()` sau khi ghi giao dịch — màn hình thêm là route con, pop về không tự chạy lại `initState` của danh sách.

## Data model (`core/database/tables.dart`)

`SyncColumns` (id, createdAt, updatedAt, deletedAt, syncStatus, deviceId) được mix vào `Wallets`, `Categories`, `Transactions`, `CategoryRules`, `Budgets` — xoá mềm là `deletedAt`, không xoá cứng khi feature còn tham chiếu.

- `Wallets`: tên, loại, `initialBalance`, `reservedAmount` (FR-WAL-03), `isArchived`.
- `Categories`: tên, `kind`, `parentId`, `isDefault`, `isHidden`.
- `Transactions`: `walletId`, `categoryId?`, `type`, `amount` (int), `occurredAt`, `merchant?`, `note?`, `source` (`manual`/`ai_confirmed`/`csv_import`/…), `draftId?`, `aiConfidence?`, `editedAfterAi`, `attachmentId?`.
- `TransactionDrafts`: inputType, rawText, `extractedJson`, `fieldConfidenceJson`, flags, status, expiresAt, resultingTransactionId.
- `CategoryRules`: `pattern`, `matchType` (`exact|contains|regex`), `categoryId`, `walletId?`, `priority`, `origin` (`user|suggested`), `hitCount`.
- `Budgets`: `categoryId?`, `month` (`yyyy-MM`), `limitAmount`, `alertThresholds`.
- `Attachments`: `localPath`, mime, size, sha256, remotePath?, `ocrText?` — ảnh không nằm trong `extractedJson` (BR-13).
- `AiEvents`: `eventType` (`extracted|edited_field|confirmed|discarded`), `field?`, `before?`, `after?`, `at` (ms UTC) — nguồn của BR-14 và audit trail AI.

Mọi timestamp trong DB là **int ms UTC**, chuyển sang local chỉ ở presentation (`format.dart`, `DateFormat`).

## Bắt đầu theo tác vụ

- Thêm FR/BR mới vào `transaction`: đọc `domain/transaction.dart` + `domain/transaction_repository.dart`, sửa interface trước rồi implementation, test repository trước khi đụng UI.
- Sửa luồng AI/draft:Reader `features/capture/application/`, `features/draft/domain/`, `features/draft/data/draft_repository_impl.dart`; nhớ mọi kết quả AI là nháp và chỉ `ConfirmDraft` do người dùng gọi được ghi `transactions`.
- Thêm text localized: sửa `app_vi.arb`, chạy `flutter gen-l10n`, commit cả file sinh.
- Thêm migration schema: sửa `tables.dart`, chạy `dart run build_runner build`, restore diff CRLF, test bằng `AppDatabase.memory()`.
- Test UI cần bấm một widget cụ thể: thêm `Key` có ý nghĩa thay vì tìm theo text tiếng Việt (text dễ đổi khi sửa ARB).

## Commands

Chạy từ `app/` trừ khi ghi rõ khác.

| Việc | Lệnh |
|---|---|
| Dependencies | `flutter pub get` |
| Analyze | `flutter analyze` — phải `No issues found!` |
| Test toàn bộ | `flutter test` — baseline hiện tại 278 passed, không được giảm |
| Test một file | `flutter test test/features/<name>/<file>_test.dart` |
| Sinh Drift | `dart run build_runner build` — sinh `app_database.g.dart` |
| Sinh l10n | `flutter gen-l10n` — đọc `lib/l10n/app_vi.arb`, ghi đè `app_localizations*.dart` |
| So phạm vi | Từ gốc kho: `tool/check-scope.ps1 -Slice app -BranchName feat/app-m4-11 -Paths <danh sách path từ git status>` — kỳ vọng `OK: scope clean` |

`build_runner` trên Windows ghi lại 3 file `lib/core/database/generated_*` chỉ khác CRLF → `git restore` các file đó sau khi sinh; không commit diff CRLF.

## Testing

- Helper: `test/helpers/fake_clock.dart` (`FakeClock`), `test/helpers/result_matchers.dart` (`unwrap`, matcher `Success`/`Failure`), `test/helpers/recording_http_adapter.dart` (giả Dio HTTP cho AI client).
- Test repository: mở `AppDatabase.memory()`, inject `clock: FakeClock(...)`; đóng DB trong `tearDown`.
- Test widget: `ProviderScope(overrides: [appDatabaseProvider.overrideWithValue(db), clockProvider.overrideWithValue(clock)])`, `MaterialApp` hoặc `SmartLedgerApp` với `locale: Locale('vi')` + `AppLocalizations.localizationsDelegates`, surface `400x900` cho flow test.
- Convention key để test: `<feature>-<action>`, `txn-<id>`, `draft-<field>`, `txn-checkbox-${id}`, `bulk-category-field`, `csv-import-save`. Thêm key khi cần điều khiển widget từ test thay vì đi sâu vào cây widget.
- Test mang mã yêu cầu trong tên (`BR-14: ...`, `FR-TXN-08: ...`) để truy vết ngược ra tài liệu.
- `DropdownButtonFormField` trong dialog hẹp cần `isExpanded: true` + item `Text(overflow: TextOverflow.ellipsis)`; nếu không, render flex overflow 75px dù ListTile bên ngoài ổn.
- 5 test bất biến §12.2 nằm trong `test/` — đọc danh sách ở `AGENTS.md` gốc; tuyệt đối không sửa để cho qua.

## Naming & commits

- File/source snake_case; class UpperCamelCase; provider `final xProvider = Provider<T>(...)`; hàm parse/format thuần Dart đặt ở `domain/`.
- ARB key lowerCamelCase; placeholder số khai báo `"@": {"count": {"type": "int"}}` rồi chạy `flutter gen-l10n`. Không sửa tay file generated — chỉ commit kết quả sinh.
- Commit Conventional Commits (`feat|fix|docs|test|refactor|chore`), nhánh `feat/app-*`, chỉ sửa `app/`, `eval/text/`; mọi thứ vào `main` qua PR. Không push khi đang chạy slice.

## Framework quirks

- Tiền là `int` đơn vị đồng. `double` chỉ được phép ở ranh giới hiển thị/format, không được phép trên đường tính tiền (BR-02). Mọi test parse/import phải có case chống số thập phân.
- `Result` dùng `Success`/`Failure`; repository trả `Failure(FailureCode.db, ...)` khi query Drift lỗi. Không swallow lỗi trong data layer.
- `DraftRepositoryImpl.recordEdit` ghi `ai_events` (`edited_field`); chỉ gọi từ UI khi người dùng thực sửa field. Sự kiện này không gated việc lưu và không đụng `transactions` (BR-01).
- `CategoryResolverImpl` chỉ áp rule `origin='user'`; rule do đề xuất BR-14 khi chấp nhận phải chuyển `origin` sang `user` qua `CategoryRuleSuggestion.toInput()`.
- PowerShell ở máy này làm mojibake tiếng Việt. Đọc file/log bằng tool `read` hoặc `grep`; nếu cần log từ lệnh, ghi `... 2>&1 | Out-File -Encoding utf8 <file>` rồi đọc lại — đừng kết luận từ output console.
- `Drift` `Value` import từ `package:drift/drift.dart`; không viết `sql.Value` (không tồn tại).

## Liên kết

- Quy tắc quản trị chung: `C:\Users\admin\.config\opencode\AGENTS.md`
- Adapter root/nhánh/hợp đồng: `../AGENTS.md`
- Khi đổi hợp đồng API: làm trên nhánh `contract/*` theo mục Hợp đồng của `../AGENTS.md`.
