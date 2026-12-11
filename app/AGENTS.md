# SmartLedger App — Project adapter

Chỉ đọc `app/`, `docs/api/`, `eval/text/`; không mở `ai-service/`.

Stack: **Flutter** (Android + Windows) · Riverpod · GoRouter · Freezed · Drift (SQLite + SQLCipher) · dio · **Python FastAPI** (`ai-service/`) · Supabase · Ollama/PaddleOCR.

### Phân lớp — bắt buộc (§6.4)

1. `domain/` là Dart thuần — không import Flutter, Drift hay dio.
2. `data/` trả `Result<T>` — không ném exception ra ngoài ranh giới repository.
3. `presentation/` chỉ nói chuyện với provider — không import trực tiếp `data/`.
4. Không import chéo giữa các feature — dùng interface ở `domain/` hoặc provider dùng chung ở `core/`.
5. Feature `capture` **không biết** bảng `transactions`; chỉ `draft` có use case `ConfirmDraft` gọi `TransactionRepository` (BR-01).

## Commands

Xác minh lại khi `app/pubspec.yaml` tồn tại — chỉ chạy lệnh thật từ manifest.

```bash
# app (Flutter)
cd app
flutter pub get
flutter gen-l10n            # sinh lib/l10n/app_localizations*.dart từ ARB (v1: tiếng Việt)
flutter analyze
flutter test
dart run build_runner build   # sinh *.g.dart, *.freezed.dart — KHÔNG dùng --delete-conflicting-outputs (bị gỡ ở build_runner 2.15)
dart run tool/score_text.dart        # eval parser text: gate dev amount/date_exact >= 95%
```

## Testing (§12)

| Tầng | Phạm vi | Công cụ |
| --- | --- | --- |
| Unit | parser, domain, CategoryResolver, DraftValidator | flutter_test |
| Repository | Drift trong bộ nhớ | flutter_test |
| Provider | logic trạng thái | ProviderContainer, mocktail |
| Widget/golden | thành phần chính, theme sáng/tối | flutter_test |
| Tích hợp | UC-01, UC-05, UC-06, UC-08 | integration_test |
| Hợp đồng | app ↔ ai-service | pytest |
| Eval | chỉ số §7.7 | script trong `eval/` |

- Test phải mang mã yêu cầu trong tên hoặc chú thích (`FR-CAP-02` trong test parser); CI liệt kê FR chưa có test (§12.3).
- Agent không được sửa test hiện có chỉ để cho qua; thay đổi test phải có lý do trong PR (§14.6).

## Naming (Flutter)
- Feature = thư mục `snake_case` trong `lib/features/`; file Dart theo chuẩn `lower_snake_case.dart`.
- Task giao cho agent: spec ngắn trong `docs/specs/` theo mẫu phụ lục D — chỉ gồm mã FR, tiêu chí chấp nhận, tệp được phép sửa, test phải qua; không kể bối cảnh dài.

## Quirks và điều cấm

- **Tiền luôn `int` theo đơn vị đồng** — cấm `double`/`float` trên đường tính tiền (BR-02). Giao diện nhập theo nghìn đồng chỉ là cách hiển thị.
- **UUID v7** cho mọi id; `updated_at` lưu UTC, hiển thị theo múi giờ local; sync last-write-wins theo `updated_at` (BR-11).
- Không `DateTime.now()` trực tiếp trong domain — tiêm clock để test fake được.
- Code sinh (`*.g.dart`, `*.freezed.dart`) **được commit**; CI kiểm tra build_runner không để lại diff.
- Bẫy drift/Dart: class **không được `extends` một `mixin`** (`extends_non_class`) → dùng `extends Table with SyncColumns`; cột bool là `BoolColumn` (typedef của drift), **không có** `BooleanColumn`; thiếu `@DriftDatabase(tables: [...])` ⇒ drift không sinh gì, không báo lỗi.
- Bảng cục bộ, không đồng bộ: `transaction_drafts`, `ai_events`, `chat_*`, ảnh gốc (trừ khi người dùng bật).
- Mọi kết quả AI là bản nháp; ghi `transactions` chỉ xảy ra khi người dùng xác nhận (FR-DRF-01).
- Chuỗi giao diện nằm trong file ARB, không viết cứng trong widget (§6.4 l10n).
- Tên file tài liệu chứa em-dash `—` và ngoặc: luôn quote đường dẫn khi truyền lệnh shell.
- Console PowerShell hiển thị tiếng Việt bị mojibake (UTF-8) — nội dung file vẫn đúng; dùng Read/grep để đọc, không kết luận từ output shell.
- Tài liệu v1.0 không còn marker \[ĐÃ CHỐT\]/\[ĐỀ XUẤT\] — mọi nội dung trong đó viết ở dạng đã quyết định.

Đổi hợp đồng API: xem mục Hợp đồng ở AGENTS.md gốc.
