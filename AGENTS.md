# SmartLedger — Project adapter

Nguồn sự thật về yêu cầu: `SmartLedger — Tài liệu dự án (tên tạm).md` ở gốc kho (v1.0) — mọi quy tắc được định nghĩa bằng mã `FR-/NFR-/BR-/UC-/R-`; khi nghi vấn, tra cứu tài liệu theo mã, không đoán.

**Entry points**
- `app/lib/main.dart` — Flutter app (tạo ở M0)
- `ai-service/` — FastAPI (tạo ở M4)
- `eval/` — tập dữ liệu + script đánh giá (bắt đầu thu ở M0)

BR-01: mọi kết quả AI là bản nháp; chỉ `ConfirmDraft` do người dùng gọi được ghi `transactions`.
BR-02: tiền luôn `int` theo đơn vị đồng; cấm `double`/`float` trên đường tính tiền.

## Architecture
### Monorepo (§6.3)
```
smartledger/
├── app/                     # Flutter — lib/main.dart, core/, features/
│   └── lib/features/        # transaction, wallet, category, budget, report,
│                            # capture, draft, assistant, sync, settings
├── ai-service/              # FastAPI: routers, pipelines, prompts, models, tests
├── eval/                    # tập dữ liệu và script đánh giá
├── docs/                    # tài liệu dự án, adr/, api/, specs/
└── .github/workflows/
```

- **5 test bất biến (§12.2) không được sửa để cho qua:** pipeline AI hỏng → `transactions` không đổi (BR-01) · không có số thực trên đường tính tiền (BR-02) · 45k không bao giờ lệch đơn vị · xung đột sync đúng BR-11 · `propose_*` không đổi DB (BR-07).

## Naming
- Truy vết: `FR-XXX-nn`, `NFR-nn`, `BR-nn`, `UC-nn`, `R-nn` — test tham chiếu đúng mã.
- Commit: Conventional Commits (`feat|fix|docs|test|refactor|chore`); nhánh `feat/FR-XXX-mô-tả-ngắn`, sống dưới vài ngày; mọi thứ vào `main` qua PR, squash merge (§13.2).

## Hợp đồng
1. Nguồn sự thật duy nhất: `docs/api/ai-service.md` + `docs/api/fixtures/*.json`.
2. Mọi thay đổi `docs/api/**` nằm ở commit riêng, tiền tố `contract:`, trên nhánh `contract/<tên>`, merge vào `main` trước khi hai bên rebase.
3. Nhánh `feat/ai-*` chỉ sửa `ai-service/`, `eval/`; nhánh `feat/app-*` chỉ sửa `app/`, `eval/text/`. Cả hai không sửa `docs/api/**`.
4. `tool/check-scope.ps1 -Slice ai|app` so sánh `git diff --name-only main...HEAD` với luật trên, exit 1 nếu vi phạm.

Governance rules: `C:\Users\admin\.config\opencode\AGENTS.md`
Lát context: `ai-service/AGENTS.md` (Python) · `app/AGENTS.md` (Flutter).
Đổi hợp đồng API: xem mục Hợp đồng ở AGENTS.md gốc.
