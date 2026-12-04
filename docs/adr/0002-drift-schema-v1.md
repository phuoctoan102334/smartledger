# ADR-0002: Drift schema v1
Trạng thái: Đã chấp nhận
Ngày: 04/12/2026

Bối cảnh: M1 cần mô hình dữ liệu cục bộ đúng tài liệu §8 (quy ước §8.1, quan hệ §8.2, bảng §8.3, chỉ mục §8.4, migration §8.5). Drift đã được chọn từ ADR-0001; quyết định còn lại là chốt cụ thể từng bảng và các lựa chọn kỹ thuật bên trong.

Quyết định:

- 10 bảng ở schema v1, đúng danh sách §8.3: `wallets`, `categories`, `transactions`, `transaction_drafts`, `category_rules`, `budgets`, `attachments`, `ai_events`, `app_settings`, `sync_state`. Bảng `chat_sessions`/`chat_messages` là đợt v1.2 (§8.3) nên chưa tạo — sẽ là `schemaVersion = 2`.
- Cột chung §8.1 (`id`, `created_at`, `updated_at`, `deleted_at`, `sync_status`, `device_id`) đóng thành mixin `SyncColumns` chỉ gán cho 5 bảng đồng bộ (`wallets`, `categories`, `transactions`, `category_rules`, `budgets`). Bảng cục bộ chỉ có cột thời gian cần thiết.
- Khoá chính UUID v7 dạng chuỗi, sinh ở ứng dụng (`package:uuid`); thời gian là mili giây UTC; `amount` là `integer` (int64) — không có kiểu số thực nào trên đường tiền (BR-02).
- FTS5 (§8.4) tạo bằng SQL thủ công trong `onCreate`: bảng standalone `transactions_fts(merchant, note, transaction_id UNINDEXED)` + trigger INSERT/UPDATE/DELETE, tokenizer `unicode61 remove_diacritics 2` để truy vấn không dấu khớp tiếng Việt. Không dùng dạng `content=` (external content) vì khoá chính `transactions.id` là chuỗi, không phải rowid số.
- 6 chỉ mục §8.4 tạo cùng chỗ, bằng SQL thủ công thay vì `@TableIndex` để giữ toàn quyền thứ tự/cột (kể cả `DESC`).
- Không khai báo khoá ngoại ở DB: đồng bộ kéo (§9.1) có thể nhận dòng về sai thứ tự (transaction trước wallet), FK sẽ chặn ghi bất hợp lệ; quan hệ §8.2 được giữ ở tầng domain/repository.
- `schemaVersion = 1`; mỗi thay đổi sau này tăng version theo §8.5, migration test (N-1 → N) bắt đầu có ý nghĩa từ version 2.

Phương án đã cân nhắc:

- Khai báo FTS5 trong Dart API Drift — Drift không có API bảng ảo FTS5 mức table; SQL thủ công là cách được hỗ trợ (custom statement trong migration).
- Khai báo `references()` cho cột khoá ngoại — bỏ, vì lý do thứ tự đồng bộ ở trên.
- Nâng Flutter SDK lên bản mới để dùng drift 2.35.x/drift_dev mới nhất — chưa làm: Flutter đang ghim `meta 1.17.0` (Dart 3.11.5), `drift_dev ≥2.34.6` cần analyzer ≥13 (yêu cầu `meta ^1.18`). Ghim `drift 2.34.1` + `drift_dev 2.34.0` + `build_runner 2.15.1` là cặp tương thích; gỡ ghim sau `flutter upgrade` (lần tới rà `flutter pub outdated`).

Hệ quả:

- Mã sinh (`*.g.dart`) được commit; CI `app-quality` chạy `build_runner` rồi `git diff --exit-code`.
- Mã hoá SQLCipher (§11, NFR-08) chưa wiring ở bước này — sẽ nối khi mở file DB thật ở task repository (cùng `path_provider`), giữ schema không đổi.
- `CHECK (amount > 0)` không đặt ở DB; điều kiện `amount > 0` (§8.3) được kiểm ở domain/repository + test.
- Bảng FTS không nằm trong schema export của Drift — test migration tương lai cần thêm assertion riêng cho trigger/FTS nếu có thay đổi.
