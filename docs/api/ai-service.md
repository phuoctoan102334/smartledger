# Hợp đồng app ↔ ai-service v1

Trạng thái: đã chốt cho M4 (chế độ B) · `schema_version = 1`

Nguồn sự thật cho cả hai bộ contract test: `docs/api/fixtures/*.json` (Python:
M4.3/M4.4, Dart: M4.6). Tài liệu này và fixture phải đổi cùng nhau; không copy
fixture sang cây test khác.

Dịch vụ AI là tiến trình Python **stateless, không có DB**. Nó chỉ nhận dữ liệu
và trả JSON theo hợp đồng này; **không bao giờ** ghi `transactions` (BR-01). Mọi
kết quả là bản nháp cho người dùng duyệt.

## 1. Bất biến

- **Tiền là `int` theo đơn vị đồng VNĐ** (BR-02). Không có `float`/`double` trên
  đường tính tiền; JSON trả `amount` là số nguyên. `amount = 0` chỉ hợp lệ khi
  không tìm thấy số tiền và item có cờ `no_amount`.
- `confidence` của từng trường nằm trong `[0, 1]`.
- Dịch vụ không giữ trạng thái giữa các request, không đọc/ghi DB, không gọi
  công cụ ghi dữ liệu.
- Ảnh chỉ xử lý trong RAM; không ghi ảnh ra đĩa. EXIF (GPS, thiết bị) bị xoá ở
  cả app và service trước khi xử lý.
- Log không chứa số tiền, câu nhập, OCR text, token hay nội dung giao dịch
  (NFR-14). Chỉ có `request_id`, route, status, latency, mã lỗi.

## 2. Vận chuyển, xác thực, giới hạn

| Hạng mục | Quy ước |
| --- | --- |
| Tiền tố | `/v1` |
| Bind mặc định | `127.0.0.1:8000` |
| Token | `Authorization: Bearer <token>`; `AI_SERVICE_TOKEN` rỗng ⇒ chỉ nhận request từ loopback. Ra LAN/Tailscale **bắt buộc** đặt token. Token sai/thiếu khi bắt buộc → `401 unauthorized`. |
| CORS | Tắt mặc định (app native không cần); chỉ bật origin cấu hình qua `AI_CORS_ORIGINS`. |
| Timeout client | connect 2 s · receive/send 9 s (dio). Server gọi LLM tối đa 8 s. |
| Timeout server | LLM 8 s, retry 1 lần; OCR/health probe ngắn hơn và không chặn khởi động. |
| Ảnh | multipart, JPEG/PNG; tối đa `AI_MAX_IMAGE_MB = 10`; PDF và định dạng khác → `415`. |
| Request id | Server nhận `X-Request-Id` nếu có, ngược lại tự sinh; trả lại trong envelope lỗi. |

`GET /v1/health` chịu cùng luật xác thực như các route khác.

## 3. Endpoints

| Method | Path | Nội dung |
| --- | --- | --- |
| `GET` | `/v1/health` | sống, `pipeline_version`, model LLM/OCR đang nạp, `capabilities` |
| `POST` | `/v1/extract/text` | JSON: `text`, `now`, `timezone`, `input_type`, `context`, `client` |
| `POST` | `/v1/extract/image` | multipart: `file`, `now`, `timezone`, `context` (JSON string) |
| `POST` | `/v1/classify` | JSON: gợi ý danh mục (Mode B, FR-CAT-04) |

**Không có trong M4:** `/v1/transcribe` (giọng nói chạy `speech_to_text` trên
thiết bị, transcript đi qua `/v1/extract/text` với `input_type = "voice"`) và
`/v1/chat` (thuộc M6). App **không được** gọi hai route này ở M4.

### 3.1 `GET /v1/health`

```json
{
  "schema_version": 1,
  "status": "ok",
  "pipeline_version": "parser-3.0+qwen2.5:3b-instruct-q4_K_M+prompt-a1b2c3d4",
  "models": {
    "llm": "qwen2.5:3b-instruct-q4_K_M",
    "ocr": "paddle:vi"
  },
  "capabilities": {
    "text": true,
    "image": true,
    "voice": false
  }
}
```

| Trường | Kiểu | Ghi chú |
| --- | --- | --- |
| `schema_version` | int | luôn `1` với hợp đồng này |
| `status` | `"ok" \| "degraded"` | `degraded` khi thiếu model/OCR; dịch vụ vẫn sống |
| `pipeline_version` | string | `parser-<major>.<minor>+<model>+prompt-<8 hex>` |
| `models.llm` / `models.ocr` | string \| null | tag thực tế đang nạp; `null` nếu chưa có |
| `capabilities.text` | bool | luôn `true` |
| `capabilities.image` | bool | theo OCR engine đang dùng |
| `capabilities.voice` | bool | `false` ở M4 (voice xử lý on-device) |

App dùng health để hiển thị chỉ báo chế độ và quyết định có gọi B hay không;
health lỗi **không** tự bật/tắt chế độ B của người dùng.

### 3.2 `POST /v1/extract/text`

Request (xem `extract_text_request.json`, `extract_text_request_voice.json`):

| Trường | Kiểu | Bắt buộc | Ghi chú |
| --- | --- | --- | --- |
| `text` | string | có | câu người dùng gõ, hoặc transcript giọng nói đã có trên thiết bị |
| `now` | ISO 8601 có offset | có | "hôm nay" theo đồng hồ người dùng; server không dùng giờ hệ thống thay thế |
| `timezone` | string | có | IANA, ví dụ `Asia/Ho_Chi_Minh` |
| `input_type` | `"text" \| "voice"` | có | nguồn nhập; chỉ để phân loại/logic, pipeline giống nhau |
| `context.categories` | array `{id, name}` | có | danh mục người dùng; `category_id` trả về **phải** thuộc danh sách này |
| `context.recent_merchants` | string[] | không | gợi ý merchant gần đây |
| `client.app_version` | string | không | thông tin, không dùng để quyết định kết quả |
| `client.platform` | string | không | `android` / `windows` / ... |
| `client.locale` | string | không | mặc định `vi` |

Response: xem mục 4; với text, `ocr_text` là `null`.

### 3.3 `POST /v1/extract/image`

Multipart form:

| Phần | Kiểu | Ghi chú |
| --- | --- | --- |
| `file` | file | JPEG/PNG, ≤ 10 MB; bytes rác/ảnh hỏng → `422 image_unreadable` |
| `now` | string ISO 8601 | như text |
| `timezone` | string IANA | như text |
| `context` | JSON string | cùng cấu trúc `context` của text |

Response dùng chung schema mục 4, nhưng `ocr_text` là chuỗi OCR đã gom (không
null) và `diagnostics.ocr_engine` cho biết engine đã dùng. Số tiền do OCR/dòng
"Tổng" quyết định; số LLM phải khớp một số trong `ocr_text`.

### 3.4 `POST /v1/classify` (FR-CAT-04, Mode B)

Gợi ý danh mục từ merchant/note/amount. Stateless, không DB, không ghi `transactions` (BR-01).

Request (xem `classify_request.json`):

| Trường | Kiểu | Bắt buộc | Ghi chú |
| --- | --- | --- | --- |
| `merchant` | string \| null | không | tên cửa hàng/merchant |
| `note` | string \| null | không | ghi chú/gốc văn bản |
| `amount` | int \| null | không | VND nguyên đồng (BR-02), `>= 0` |
| `type` | `"expense" \| "income" \| null` | không | loại giao dịch nếu biết |
| `context.categories` | array `{id, name}` | có | `category_id` trả về **phải** thuộc danh sách này |
| `context.recent_merchants` | string[] | không | gợi ý ngữ cảnh |
| `client.*` | string | không | metadata, không quyết định kết quả |

Response (xem `classify_response.json`):

| Trường | Kiểu | Ghi chú |
| --- | --- | --- |
| `schema_version` | int | `1` |
| `suggestions` | array | top-k gợi ý, có thể rỗng; sắp xếp `confidence` giảm dần |
| `suggestions[].category_id` | string | phải thuộc `context.categories` |
| `suggestions[].confidence` | number `[0,1]` | độ tin cậy |
| `suggestions[].margin` | number `[0,1]` | `confidence_top1 - confidence_top2` (0 nếu <2 gợi ý) |
| `suggestions[].reason` | string | nhãn ngắn (`merchant_note`, `rule`, `fallback`, ...) |
| `pipeline_version` | string | cùng quy ước với extract |
| `mode` | `"llm" \| "degraded"` | degraded khi không gọi được LLM |
| `latency_ms` | int | >= 0 |
| `warnings` | string[] | mã cảnh báo theo §4.2; classify dùng `llm_unavailable` (không gọi được LLM) và `invalid_model_output` (model trả JSON hỏng/sai schema) |
| `diagnostics.llm_attempts` | int | >= 0 |
| `diagnostics.json_valid_first_try` | bool | |

App chỉ nhận gợi ý có `confidence` đủ ngưỡng và `margin` đủ tách biệt (BR-08/FR-CAT-04); rule người dùng và lịch sử merchant vẫn ưu tiên trước.

## 4. Schema response extract

Áp dụng cho cả text và image (`extract_text_response.json`,
`extract_image_response.json`):

```json
{
  "schema_version": 1,
  "items": [
    {
      "type": "expense",
      "amount": 45000,
      "occurred_at": "2026-12-03T12:00:00+07:00",
      "merchant": null,
      "note": "ăn phở",
      "category_id": "c1",
      "confidence": {"amount": 0.98, "date": 0.95, "type": 0.9, "category": 0.9},
      "flags": ["needs_review"],
      "evidence": {"amount_text": "45k", "date_text": "hôm qua", "source": "llm"}
    }
  ],
  "pipeline_version": "parser-3.0+qwen2.5:3b-instruct-q4_K_M+prompt-a1b2c3d4",
  "mode": "llm",
  "latency_ms": 1840,
  "warnings": [],
  "diagnostics": {"llm_attempts": 1, "json_valid_first_try": true, "ocr_engine": null},
  "ocr_text": null
}
```

| Trường | Kiểu | Ghi chú |
| --- | --- | --- |
| `schema_version` | int | `1` |
| `items` | array Item | ít nhất 1 item khi thành công; mỗi item là một khoản |
| `pipeline_version` | string | `parser-<major>.<minor>+<model>+prompt-<8 hex>`; hash prompt thật |
| `mode` | `"llm" \| "degraded"` | `degraded` khi LLM không dùng được nhưng OCR/rule vẫn trả kết quả |
| `latency_ms` | int | thời gian xử lý phía service |
| `warnings` | string[] | mã cảnh báo mức response, ví dụ `llm_unavailable` |
| `diagnostics` | object | chỉ số kỹ thuật, **không** chứa nội dung người dùng |
| `ocr_text` | string \| null | text: `null`; image: chuỗi OCR đã gom |

### 4.1 Item

| Trường | Kiểu | Ghi chú |
| --- | --- | --- |
| `type` | `"expense" \| "income"` | |
| `amount` | int | VNĐ, `>= 0`; `0` chỉ khi không tìm thấy + `no_amount` |
| `occurred_at` | ISO 8601 \| null | offset theo `timezone` của request; `null` khi không suy ra được ngày |
| `merchant` | string \| null | |
| `note` | string \| null | |
| `category_id` | string \| null | phải nằm trong `context.categories`, nếu không thì `null` |
| `confidence` | object `field -> [0,1]` | thường có `amount`, `date`, `type`, `category` |
| `flags` | string[] | xem 4.2 |
| `evidence` | object | `amount_text`, `date_text` (string \| null) và `source` (`llm`, `ocr`, `ocr+llm`, `rule`) để app đối chiếu |

### 4.2 Cờ (flags) và cảnh báo (warnings)

Cờ M4: `needs_review`, `duplicate_suspect`, `large_amount`, `no_amount`,
`multiple_amounts`, `low_ocr_quality`, `amount_not_in_ocr`, `amount_unverified`,
`ai_amount_conflict`, `ai_structure_mismatch`, `ai_fallback`, `llm_unavailable`.

`warnings` là mã mức response (ví dụ `llm_unavailable`, `low_ocr_quality`,
`invalid_model_output`).
Client bỏ qua cờ/mã lạ để hợp đồng tiến hoá không phá vỡ (mục 7).

### 4.3 Diagnostics

| Trường | Kiểu | Ghi chú |
| --- | --- | --- |
| `llm_attempts` | int | 0 khi chỉ dùng rule/OCR; 1–2 khi có gọi LLM |
| `json_valid_first_try` | bool | lần gọi LLM đầu có trả JSON hợp lệ không |
| `ocr_engine` | string \| null | `paddle`, `fake`, ...; `null` với text |

## 5. Quy tắc hợp nhất ở app

Service chỉ đề xuất; app quyết định bằng parser/OCR local (BR-02, BR-04, BR-08):

| Trường | Văn bản / giọng nói | Ảnh hóa đơn |
| --- | --- | --- |
| `amount` | **Parser local quyết định**. AI chỉ điền khi local không có số và `evidence.amount_text` xuất hiện trong câu; khi đó confidence ≤ 0.6 + `needs_review`. Lệch số → giữ local + `ai_amount_conflict`. | **OCR/dòng "Tổng" quyết định.** Số LLM phải khớp một số trong `ocr_text`, nếu không → `amount_not_in_ocr`, confidence ≤ 0.5. |
| `occurred_at` | **DateParser local quyết định**; bỏ qua ngày của AI. | Ngày từ OCR; LLM phải khớp, nếu không giữ OCR + hạ confidence. Không có → hôm nay + `needs_review`. |
| `type` | Từ khoá thu nhập local thắng; nếu không có mới dùng AI với confidence ≥ 0.9. | AI nếu hợp lệ; mặc định `expense` + `needs_review`. |
| `merchant` / `note` | AI được ghi đè khi trả chuỗi không rỗng; ngược lại giữ local. | Dòng đầu có chữ + các dòng còn lại; LLM có thể sửa nếu khớp OCR. |
| `category_id` | Theo BR-08: rule người dùng → lịch sử → classifier local; **chỉ khi vẫn null** mới nhận AI với confidence ≥ 0.8. ID không nằm trong `context.categories` → bỏ. | Như văn bản. |
| `pipeline_version` | `parser-2.0+mode-b@<service pipeline_version>`; fallback `parser-2.0+mode-a` | `<service pipeline_version>` (không có parser local cho ảnh) |
| `flags` | Hợp của local + AI + `ai_fallback` / `ai_amount_conflict` | Hợp + `amount_not_in_ocr` / `low_ocr_quality` / `llm_unavailable` |

Mọi lỗi/timeout/JSON rác từ service → app rơi về chế độ A; draft vẫn được tạo
bằng parser local (text) hoặc báo lỗi thân thiện kèm chụp lại/nhập tay (ảnh)
(FR-CAP-10). Không có nhánh nào để service tạo `transactions` (BR-01).

## 6. Envelope lỗi

Mọi response lỗi dùng đúng một envelope:

```json
{
  "code": "model_unavailable",
  "message": "Mô hình LLM chưa sẵn sàng. Vui lòng thử lại.",
  "retryable": true,
  "request_id": "req_01JQ8Z3K4M5N6P7Q8R9S0T1V2W"
}
```

| code | HTTP | retryable | App làm gì |
| --- | --- | --- | --- |
| `invalid_request` | 400 | false | fallback A; log mã lỗi, không log nội dung |
| `unauthorized` | 401 | false | fallback A; mở Cài đặt AI |
| `payload_too_large` | 413 | false | báo ảnh quá lớn |
| `unsupported_media` | 415 | false | báo định dạng không hỗ trợ |
| `image_unreadable` | 422 | false | gợi ý chụp lại / nhập tay (FR-CAP-10) |
| `rate_limited` | 429 | true | fallback A |
| `ocr_unavailable` | 503 | true | fallback A (text không bị ảnh hưởng) |
| `model_unavailable` | 503 | true | fallback A; ảnh → degraded OCR-only |
| `invalid_model_output` | 502 | false | fallback A; ảnh → degraded OCR-only |
| `timeout` | 504 | true | fallback A |
| `internal` | 500 | false | fallback A |

## 7. Quy ước versioning

- `schema_version` tăng khi **breaking**: đổi tên/xoá trường, đổi nghĩa, đổi
  kiểu (đặc biệt mọi thay đổi chạm kiểu tiền). Chỉ tăng khi có bộ fixture +
  contract test mới cho cả Python và Dart.
- Thay đổi **tương thích** (thêm trường optional, thêm cờ/mã lỗi mới, thêm giá
  trị enum mới) không tăng `schema_version`; client phải bỏ qua trường/cờ/mã lạ.
- `pipeline_version` độc lập với `schema_version`: nó ghi parser + model + hash
  prompt. Đổi model hoặc nội dung prompt phải chạy eval §7.7 và cập nhật ADR.
- Không đổi nghĩa của trường đã có. Muốn đổi nghĩa → thêm trường mới + bump
  `schema_version`.

## 8. Fixture dùng chung

| Tệp | Dùng cho |
| --- | --- |
| `health_response.json` | health contract test (Python + Dart) |
| `extract_text_request.json` | input text mode, `input_type = "text"` |
| `extract_text_request_voice.json` | input giọng nói (transcript), `input_type = "voice"` |
| `extract_text_response.json` | response text; kiểm tra `amount` int, confidence, `ocr_text = null` |
| `extract_image_response.json` | response ảnh; kiểm tra `ocr_text` khác null, `amount` int |
| `error_model_unavailable.json` | envelope 503 retryable |
| `error_invalid_request.json` | envelope 400 không retryable |
| `error_image_unreadable.json` | envelope 422, đường thoát chụp lại/nhập tay |
| `classify_request.json` | request gợi ý danh mục (FR-CAT-04) |
| `classify_response.json` | response gợi ý danh mục; kiểm tra confidence/margin `[0,1]`, category_id thuộc context |

Kiểm tra tự động: `py -3 eval/contract_fixtures.py` (stdlib, không cần cài
`ai-service`). Script kiểm tra sự tồn tại, `schema_version`, kiểu tiền `int`,
khoảng confidence, regex `pipeline_version`, và mã lỗi thuộc bảng mục 6. Chạy
lại script này mỗi khi sửa fixture hoặc tài liệu.

## 9. Nhật ký thay đổi

- v1 (M4.1): chốt endpoint text/image/health, schema response chung, bảng mã lỗi,
  quy tắc hợp nhất, fixture dùng chung. `/v1/transcribe` và `/v1/chat` ngoài M4.
- v1 (FR-CAT-04): thêm `/v1/classify` + fixture gợi ý danh mục (Mode B).
