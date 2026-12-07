# Model LLM cho chế độ B

Thư mục này chỉ chứa tài liệu. **Không commit weight** (`.gguf`, `.bin`,
`.safetensors`, `.onnx`, ...); `.gitignore` ở gốc đã chặn các định dạng này.

## Tag mặc định

| Tag | Dung lượng tải | VRAM dự kiến (`num_ctx=2048`) | License | Khi nào dùng |
| --- | --- | --- | --- | --- |
| `qwen2.5:3b-instruct-q4_K_M` | ~2.0 GB | ~3.5–4.5 GB | Apache-2.0 | **Mặc định** cho M4 |
| `qwen2.5:7b-instruct-q4_K_M` | ~4.7 GB | ~5.5–6.5 GB | Apache-2.0 | Chỉ khi 3B trượt ngưỡng §7.7 và máy đủ VRAM |

Qwen2.5 được phát hành theo giấy phép **Apache-2.0**. Ollama chỉ là công cụ
chạy model; tag ở trên là tag chính thức của Ollama, không phải file tự đóng
gói.

RTX 3050 6 GB: 3B Q4 + context 2048 là cấu hình an toàn. 7B Q4 có thể tràn VRAM
khi Windows còn giữ bộ nhớ cho desktop; đo lại trước khi đổi mặc định và cập
nhật ADR-0004.

## Kéo model

```powershell
ollama pull qwen2.5:3b-instruct-q4_K_M
ollama list
ollama show qwen2.5:3b-instruct-q4_K_M
```

`ollama list` phải hiện đúng tag mà `AI_LLM_MODEL` cấu hình. Health probe
(`GET /api/tags`) so khớp **nguyên tag**; thiếu tag ⇒ `/v1/health` trả
`status = "degraded"` và app rơi về chế độ A.

## Kiểm tra checksum

Ollama lưu blob trong `%USERPROFILE%\.ollama\models\blobs`. Sau khi kéo, ghi
lại SHA-256 thật của blob để đối chiếu giữa các máy:

```powershell
Get-ChildItem "$env:USERPROFILE\.ollama\models\blobs" |
  Where-Object { $_.Length -gt 1GB } |
  Get-FileHash -Algorithm SHA256 |
  Format-Table Hash, Path -AutoSize
```

Ghi kết quả vào bảng dưới (điền sau khi kéo trên máy thật; không bịa hash):

| Tag | SHA-256 blob | Ngày kiểm | Máy |
| --- | --- | --- | --- |
| `qwen2.5:3b-instruct-q4_K_M` | *(chưa ghi)* | | |

Checksum thay đổi khi Ollama cập nhật tag; nếu hash khác giữa hai máy, chạy
eval §7.7 trước khi tin kết quả.

## Ghi chú

- Prompt hash trong `pipeline_version` **không** phải hash model; nó là SHA-256
  của `prompts/extract_text.v1.md` + `prompts/repair_json.v1.md`.
- Đổi tag model hoặc nội dung prompt ⇒ chạy bộ đánh giá trong `eval/` và cập
  nhật ADR-0004 (R-09).
- Không đặt weight trong repo, không commit file tải từ Hugging Face.
