# ADR-0003: Chế độ A mặc định cho parser nhập văn bản

Trạng thái: Đã chấp nhận
Ngày: 06/12/2026

Bối cảnh: M2 cần nhập thông minh bằng văn bản (FR-CAP-01..10) trước khi dịch vụ AI
và model LLM tổng hợp có sẵn trong M4. Chi phí vận hành + rủi ro pipeline hai tầng
cần tách rõ để M2 ship được ngay và M4 nâng cấp độc lập.

Quyết định:

- M2 chạy **chế độ A** (regex/quy tắc trên thiết bị, §6.5): parser tiền/date/chuẩn hoá
  và `CategoryResolver` theo BR-08 trên thiết bị; không gọi `ai-service/`, không dùng LLM,
  không gọi voice/OCR.
- `pipeline_version = "parser-2.0+mode-a"` cho các bản nháp sinh từ chế độ A.
- Khi M4 thêm LLM, pipeline sẽ nâng lên mode B/C mà không thay đổi contract bản nháp
  (`DraftView`/`TransactionInput` đã giữ trạng thái `editedAfterAi`).

Phương án đã cân nhắc:

- Dùng LLM ngay từ M2 để giảm bước code — loại bỏ vì: M4 chưa có model ổn định, latency
  cao, cần benchmark §7.8 trước, và chạy dev được 5 giây (G1) là mục tiêu riêng.

Hệ quả:

- Độ chính xác parser phụ thuộc hoàn toàn rule code; phải chạy eval §7.7 (`tool/score_text.dart`,
  gate CI `amount_exact`/`date_exact ≥ 95%`) mỗi lần đổi parser; thêm LLM thì lại đánh giá §7.7.
- `FR-CAP-10` (AI lỗi → form thủ công kèm nội dung gốc) vẫn nằm sau parser.
