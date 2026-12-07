# ai-service — SmartLedger local AI (M4 mode B)

Dịch vụ Python **stateless, không có DB**. Nó chỉ nhận dữ liệu và trả JSON theo
hợp đồng `docs/api/ai-service.md`; **không bao giờ** ghi `transactions` (BR-01).
Mọi kết quả là bản nháp cho người dùng duyệt.

Phạm vi M4.2: khung FastAPI, `/v1/health`, xác thực Bearer, CORS, rate limit,
envelope lỗi, log không chứa nội dung. Các endpoint trích xuất văn bản/ảnh được
thêm ở M4.3/M4.4.

## Yêu cầu

- Python 3.11 hoặc 3.12
- Ollama (tuỳ chọn khi phát triển với `AI_OCR_ENGINE=fake`)

## Cài đặt

```powershell
cd ai-service
py -3.11 -m venv .venv
.\.venv\Scripts\python -m pip install --upgrade pip
.\.venv\Scripts\python -m pip install -e ".[dev]"
```

## Chạy

```powershell
cd ai-service
.\.venv\Scripts\python -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Mặc định bind `127.0.0.1`. Địa chỉ/cổng do **cờ uvicorn** quyết định, không đọc
từ `AI_SERVICE_HOST/PORT`. Muốn dùng qua LAN/Tailscale **bắt buộc** đặt
`AI_SERVICE_TOKEN` và bind ra interface LAN:

```powershell
$env:AI_SERVICE_TOKEN = "<token-dai-ngau-nhien>"
.\.venv\Scripts\python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Nếu token rỗng, dịch vụ chỉ nhận request từ loopback. **Không** đặt dịch vụ sau
reverse proxy trên loopback (`tailscale serve`, nginx) khi token rỗng: proxy sẽ
trông như `127.0.0.1` và vô hiệu hoá lớp bảo vệ loopback.

Kiểm tra:

```powershell
curl.exe http://127.0.0.1:8000/v1/health
```

Nếu đặt token:

```powershell
curl.exe -H "Authorization: Bearer <token>" http://127.0.0.1:8000/v1/health
```

## Model LLM (khi dùng mode B thật)

```powershell
ollama pull qwen2.5:3b-instruct-q4_K_M
```

## OCR hoá đơn (khi dùng Paddle thật)

PaddleOCR là extra tuỳ chọn, không cài mặc định hay trong CI. Để chạy OCR thật:

```powershell
.\.venv\Scripts\python -m pip install -e ".[paddle]"
```

Sau đó đặt `AI_OCR_ENGINE=paddle` và `AI_OCR_LANG=vi`. Nếu Paddle/Ollama tắt,
`/v1/extract/image` trả `503 ocr_unavailable` và app rơi về chế độ A. Để phát
triển không cần model, dùng `AI_OCR_ENGINE=fake` với `AI_FAKE_OCR_TEXT` (các dòng
OCR giả, phân tách bằng xuống dòng).

Mặc định dùng Qwen2.5 3B Q4; 7B chỉ khi 3B trượt ngưỡng eval §7.7. Health probe
gọi `GET /api/tags` với timeout 1 giây và không chặn khởi động. Nếu thiếu model
hoặc Ollama tắt, `/v1/health` trả `status = "degraded"` và app rơi về chế độ A.

## Biến môi trường

Sao chép `.env.example` thành `.env`. Giá trị để trống sẽ dùng mặc định trong
`app/config.py`; chỉ điền token hoặc biến cần đổi. File `.env` nằm trong
`.gitignore`; không commit token hay bí mật. Tên biến:

| Biến | Ý nghĩa |
| --- | --- |
| `AI_SERVICE_TOKEN` | token Bearer cho LAN/Tailscale |
| `AI_OLLAMA_URL` | URL Ollama local |
| `AI_LLM_MODEL` | tag model LLM |
| `AI_LLM_TIMEOUT_SECONDS` | timeout gọi LLM |
| `AI_LLM_RETRY` | số lần retry JSON hỏng |
| `AI_OCR_ENGINE` | `fake` hoặc `paddle` |
| `AI_OCR_LANG` | ngôn ngữ OCR |
| `AI_FAKE_OCR_TEXT` | các dòng OCR giả cho dev/test (fake engine) |
| `AI_MAX_IMAGE_MB` | kích thước ảnh tối đa |
| `AI_CORS_ORIGINS` | origin CORS, phân tách bằng dấu phẩy |
| `AI_RATE_LIMIT_PER_MINUTE` | giới hạn request/IP/phút |
| `AI_PIPELINE_PARSER_VERSION` | phiên bản parser trong `pipeline_version` |
| `AI_LOG_LEVEL` | mức log |

`AI_OCR_ENGINE=fake` là chế độ dev/test không cần GPU; nó vẫn báo
`capabilities.image = true` để app thử luồng ảnh.

## Kiểm thử và chất lượng

```powershell
cd ai-service
.\.venv\Scripts\python -m pytest -q
.\.venv\Scripts\python -m ruff check .
.\.venv\Scripts\python -m mypy app
```

CI dùng job `ai-quality` (`.github/workflows/ai-quality.yml`), chạy trên Ubuntu
không cần model/GPU.

## Bảo mật và riêng tư

- Ảnh chỉ xử lý trong RAM; không ghi ảnh ra đĩa; EXIF bị xoá (M4.4).
- Log chỉ có `request_id`, route, status, latency, mã lỗi — không có số tiền,
  câu nhập, OCR text hay token (NFR-14).
- CORS tắt mặc định; chỉ bật origin cấu hình.
- `/v1/transcribe` và `/v1/chat` **không** thuộc M4; app không được gọi.
