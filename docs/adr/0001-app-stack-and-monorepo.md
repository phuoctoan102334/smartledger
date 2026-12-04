# ADR-0001: Stack ứng dụng và cấu trúc monorepo

Trạng thái: Đã chấp nhận
Ngày: 04/12/2026

Bối cảnh: SmartLedger cần chạy offline-first trên Android + Windows dùng chung một codebase, lưu dữ liệu cục bộ an toàn (mã hóa), và sau này nối với dịch vụ AI cục bộ trên PC. Tài liệu dự án §6 chốt hướng Flutter; cần một ADR gốc để tham chiếu từ các ADR sau (schema, sync, model AI).

Quyết định:

- Ứng dụng: **Flutter** (stable) cho Android + Windows, monorepo một repo duy nhất.
- Trạng thái: **Riverpod**; điều hướng **GoRouter**; model bất biến **Freezed**.
- Lưu trữ cục bộ: **Drift (SQLite)** + **SQLCipher** mã hóa, FTS5 cho tìm kiếm.
- Network: **dio**; backend **Supabase** (Postgres + Auth + Storage + Realtime).
- Cấu trúc: `app/` (Flutter), `ai-service/` (FastAPI, M4), `eval/` (bộ đo §7.7), `docs/` (tài liệu + adr + specs), `.github/workflows/` — xem §6.3.
- Phân lớp 5 tầng và luật cấm (domain thuần, Result<T>, presentation qua provider, không import chéo feature, capture không biết `transactions`) theo §6.4.

Phương án đã cân nhắc:

- Electron + React Native riêng cho desktop: hai codebase, chi phí gấp đôi — không chọn.
- Repo tách cho app và AI: tăng chi phí đồng bộ — gộp vào monorepo, CI tách job theo đường dẫn (§13.3).

Hệ quả:

- Mọi code Dart nằm trong `app/`; test chạy bằng `flutter test`; CI `app-quality` mỗi PR.
- Drift schema + code sinh sẽ có ADR riêng (ADR-0002, M1) khi dựng bảng v1 §8.
- Chưa dùng đến Supabase/ai-service ở M0–M1 local-first; chúng chỉ bắt đầu ở M3/M4.
