# SmartLedger AI — Project adapter

Chỉ đọc `ai-service/`, `eval/`, `docs/api/`; không mở `app/`.

Stack: Python 3.11 · FastAPI · Ollama · PaddleOCR.

**Env / config:** chưa có file env. Khi scaffold `ai-service/`, thêm `.env.example` chỉ ghi **tên** biến; `.env` nằm trong `.gitignore`, không bao giờ commit. Backend Supabase và endpoint AI xem tài liệu §9.

### Ba chế độ AI (§6.5)
- **A** — regex/quy tắc chạy trên thiết bị, luôn có; đây là mặc định hằng ngày.
- **B** — dịch vụ AI trên PC, mobile gọi qua localhost/LAN/Tailscale; chỉ dùng khi PC đang bật.
- **C** — đám mây, người dùng bật tay, có cảnh báo rõ.

## Bất biến
- Dịch vụ stateless, không DB; mọi kết quả là bản nháp, không ghi `transactions` (BR-01).
- Tiền là `int` theo đơn vị đồng (BR-02).
- Log không chứa nội dung người dùng, OCR hay token (NFR-14).
- Không commit weights hay `.env`.

Chạy không cần model: đặt `AI_OCR_ENGINE=fake` với `AI_FAKE_OCR_TEXT` (dòng OCR giả, phân tách bằng xuống dòng).

## Lệnh Python
```bash
# ai-service (Python — tạo ở M4)
cd ai-service
ruff check . && mypy .
pytest
```

CI (`.github/workflows/`): `app-quality` mỗi PR · `ai-quality` khi chạm `ai-service/` hoặc parser · `eval-nightly` hằng đêm · `release` khi tag (§13.3).

- ADR: `docs/adr/NNNN-ten-quyet-dinh.md`, mẫu ở phụ lục C; mọi thay đổi mô hình/prompt phải có ADR + chạy bộ đánh giá §7.7.

Đổi hợp đồng API: xem mục Hợp đồng ở AGENTS.md gốc.
