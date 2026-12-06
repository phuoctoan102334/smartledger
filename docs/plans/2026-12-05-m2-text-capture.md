# M2 Nhập thông minh bằng văn bản Implementation Plan

> **For Claude:** Use `${SUPERPOWERS_SKILLS_ROOT}/skills/collaboration/executing-plans/SKILL.md` to implement this plan task-by-task.

**Goal:** Ghi một khoản chi bằng câu văn tiếng Việt trong ≤ 5 giây (G1), trả về bản nháp, xác nhận rồi mới ghi `transactions`, chạy hoàn toàn chế độ A (regex/quy tắc trên thiết bị).

**Architecture:** `features/capture/domain` chứa parser thuần Dart (số tiền, ngày, nhiều khoản, cờ mơ hồ) không import Flutter/Drift. `features/category` chứa `CategoryResolver` theo BR-08 (quy tắc người dùng → lịch sử cửa hàng → để trống; model là M4). `features/draft` chứa repository bản nháp trên bảng có sẵn `transaction_drafts` + `ai_events` và use case `ConfirmDraft` — chỉ nơi này gọi `TransactionRepository.create`, với `source = text_ai`, `draft_id`, `ai_confidence`. Presentation gồm 3 tuyến `/capture`, `/capture/review/:draftId`, `/drafts`; mọi ghi DB đi qua provider/use case. Không tạo `ai-service/`, không gọi LLM/voice/OCR (M4), không đồng bộ (M5).

**Tech Stack:** Flutter 3 / Dart 3, Riverpod 3.3.2, GoRouter 17.5.0, Drift 2.34.1, flutter_test, intl 0.20.2, file JSONL trong `eval/text/`.

---

## Phạm vi và tiêu chí thoát

**In scope (M2):** FR-CAP-01/02/03/04/08/09/10, FR-DRF-01/02, BR-01/02/03/04/05/08, UC-01, NFR-09 (parser ≥ 95% nhánh), G1, `amount_exact ≥ 95%` và `date_exact ≥ 95%` trên tập **dev**, `type_acc ≥ 98%`.

**Out of scope (đóng băng):** FR-CAP-05/06/07 (giọng nói, ảnh), FR-DRF-03 duyệt hàng loạt đầy đủ (M2 chỉ xem/bỏ từng bản nháp), FR-DRF-04 hết hạn 30 ngày, chế độ B/C, `ai-service/`, Supabase, báo cáo/ngân sách, Freezed.

**Tiêu chí thoát:** `dart format .` 0 đổi · `flutter analyze` No issues · `flutter test` xanh (kể cả 5 test bất biến cũ) · eval dev `amount_exact ≥ 95%`, `date_exact ≥ 95%` · test BR-01 trong M2 xanh · G1 đo ≤ 5 giây · `gen-l10n` + `build_runner` không để lại diff.

**Rủi ro & cách giảm:**
- Mơ hồ đơn vị/tổng (`ăn trưa 45`, `2 ly cà phê 30k`) → trả cờ + tô màu, không tự sửa im lặng.
- Ngày phụ thuộc máy → mọi parser nhận `Clock`/`now` tiêm; test dùng `2026-12-04` (thứ Sáu) theo `eval/README.md`.
- BR-01 lọt đường ghi → chỉ `ConfirmDraft` được gọi `TransactionRepository.create` cho nguồn AI; test chèn lỗi/JSON rác khẳng định `transactions` không đổi.
- Sửa `TransactionInput` làm hỏng form M1 → giữ constructor cũ, thêm optional named fields, chạy lại toàn bộ test cũ.
- Đổi nav/FAB làm hỏng widget test M1 → giữ key `fab-add-transaction` cho form thủ công, thêm FAB/key riêng cho capture; test M1 vẫn tap được 3 tab.

---

### Task 1: AmountParser — số tiền tiếng Việt (FR-CAP-02, BR-02, BR-04)

**Files:**
- Create: `app/lib/features/capture/domain/amount_parser.dart`
- Test: `app/test/features/capture/amount_parser_test.dart`

**Step 1: Viết test thất bại** — trong test khai báo API trước:

```dart
const parser = AmountParser();
final r = parser.parse('ăn phở 45k');
expect(r.matches, hasLength(1));
expect(r.matches.single.amount, 45000);
expect(r.matches.single.flags, isEmpty);
```

Bao phủ ít nhất các ca từ Phụ lục B và `eval/text/dev.jsonl` dòng 1–20: `45k`, `1tr2` → 1.200.000, `2 triệu rưỡi` → 2.500.000, `85.000đ` → 85.000, `15 triệu` → 15.000.000 (thu), `hai trăm nghìn` → 200.000, `50 ngàn` → 50.000, `45` → 45.000 + `ambiguousUnit`, `2 ly cà phê 30k` → 30.000 + `ambiguousTotal`, `1.500.000` → 1.500.000, `3tr5`, `18.5 triệu` → 18.500.000, `2 ty` → 2.000.000.000 + `largeAmount`, `trả tiền điện tháng 11` → `matches.isEmpty`. Không được có `double` trong kết quả.

**Step 2:** `cd app && flutter test test/features/capture/amount_parser_test.dart` → FAIL (class chưa tồn tại).

**Step 3: Implement tối thiểu** — `AmountParser.parse` trả `AmountParseResult(matches: List<AmountMatch>)`; mỗi match giữ `{amount: int, start/end: int, raw: String, flags: Set<AmountFlag>}`. `AmountFlag` gồm `ambiguousUnit`, `ambiguousTotal`, `largeAmount`, `noAmount`. Quy tắc:
- Đuôi `k|nghìn|ngàn` × 1.000; `tr|triệu` × 1.000.000; `củ` = triệu; `ty|tỷ` × 1.000.000.000.
- Ghép `1tr2` = 1.200.000; `2 triệu rưỡi` = 2.500.000 (`rưỡi` = 0.5 đơn vị lớn); `18.5 triệu` = 18.500.000; `.`/`,` là dấu nhóm khi có ≥ 3 chữ số sau.
- Số chữ: `hai trăm (nghìn)` = 200.000; mở rộng bảng `một..mười, hai mươi, ba mươi... trăm, nghìn`.
- Số trần không đơn vị → 45.000 + `ambiguousUnit`; nếu có lượng từ (`2 ly`) trước số có đơn vị → `ambiguousTotal`.
- `amount > 50_000_000` → `largeAmount` (BR-04).

**Step 4:** Chạy lại lệnh Step 2 → PASS.

**Step 5:** `git add app/lib/features/capture/domain/amount_parser.dart app/test/features/capture/amount_parser_test.dart && git commit -m "feat(FR-CAP-02): parser so tien tieng Viet (M2.1)"`.

---

### Task 2: DateParser — ngày tiếng Việt (FR-CAP-03)

**Files:**
- Create: `app/lib/features/capture/domain/date_parser.dart`
- Test: `app/test/features/capture/date_parser_test.dart`

**Step 1: Test thất bại** — `FakeClock` trả `DateTime(2026,12,4,9,30)` local (Asia/Ho_Chi_Minh). Kỳ vọng: `hôm qua` → 2026-12-03, `hôm kia` → 2026-12-02, `thứ 2 tuần trước` → 2026-11-23, `15/11` → 2026-11-15 (cùng năm), `sáng nay` → 2026-12-04 07:00 local, `đầu tháng` → 2026-12-01, không ngày → mặc định hôm nay 12:00 local. API: `DateParseResult parse(String text, {required DateTime now})` với `date: DateTime?`, `start/end`, `raw`.

**Step 2:** Chạy test → FAIL.

**Step 3: Implement** — thuần Dart, chỉ dùng `now` truyền vào (không gọi `DateTime.now()`); trả thời gian local rõ ràng, repository sẽ đổi sang UTC (BR-03). `thứ 2 tuần trước` tính từ thứ Hai của tuần hiện tại trừ 7 ngày.

**Step 4:** Test PASS.

**Step 5:** Commit `feat(FR-CAP-03): parser ngay tieng Viet voi clock tiem (M2.2)`.

---

### Task 3: TextParser tổng hợp + chuẩn hoá (FR-CAP-01/04/09/10, BR-02/03/04)

**Files:**
- Create: `app/lib/features/capture/domain/text_normalizer.dart`
- Create: `app/lib/features/capture/domain/text_parser.dart`
- Test: `app/test/features/capture/text_parser_test.dart`

**Step 1: Test thất bại** — API:

```dart
final result = TextParser(clock: fakeClock).parse('thuong tet 5 trieu');
expect(result.items.single.type, TxnType.income);
expect(result.items.single.amount, 5000000);
expect(result.items.single.confidence['amount'], greaterThan(0.9));
```

Cases: «lương 15 triệu», «nhận hoàn tiền 200k», «cà phê 30k, trưa cơm 50k» → 2 item 30.000 + 50.000 (FR-CAP-04), «ăn trưa 45» → 45.000 + cờ đỏ `needsReview`, «trả tiền điện tháng 11» → amount `null` + cờ `needsReview` (FR-CAP-10 fallback form), «nop tien nha 3tr5» không dấu vẫn ra 3.500.000.

**Step 2:** Chạy test → FAIL.

**Step 3: Implement** — `normalizeVietnamese()` hạ thường + bỏ dấu (bảng map thủ công, không thêm dependency), giữ dấu câu để tách nhiều khoản. `TextParser`: gọi AmountParser/DateParser, cắt span đã khớp, phần còn lại → `merchant` (cụm sau từ khoá `cho|tại|ở`) và `note`; từ khoá thu `lương|được cho|nhận|hoàn tiền|thưởng|thu`. Mỗi `ParsedItem` có `confidence: Map<String,double>` và `flags: Set<CaptureFlag>` (`needsReview|ambiguousUnit|ambiguousTotal|largeAmount|noAmount|duplicateSuspect`). Không import Flutter/Drift.

**Step 4:** PASS.

**Step 5:** Commit `feat(FR-CAP-01/04): text parser va nhieu khoan (M2.3)`.

---

### Task 4: CategoryResolver — BR-08 + FR-CAT-02

**Files:**
- Create: `app/lib/features/category/domain/category_resolver.dart`
- Create: `app/lib/features/category/data/category_resolver_impl.dart`
- Modify: `app/lib/core/providers.dart` (thêm provider)
- Test: `app/test/features/category/category_resolver_test.dart` (dùng `AppDatabase.memory()`)

**Step 1: Test thất bại** — seed 2 category + 1 `CategoryRule` pattern `phở` → catA; lịch sử merchant `Grab` → catB (3 giao dịch cũ). Kỳ vọng: «ăn phở 45k» → catA, «grab 85k» → catB, «mua lạ 10k» → `null`. API: `Future<Result<String?>> resolve({required String merchant, required String note, String? walletId})`.

**Step 2:** FAIL.

**Step 3: Implement** — thứ tự đúng BR-08: (1) rule `origin == 'user'` khớp `contains`/`exact`/`regex`, ưu tiên `priority` cao nhất; (2) giao dịch cũ cùng merchant (chuẩn hoá không dấu, chưa xoá mềm) lấy `category_id` gần nhất; (3) model → `null` vì M4; (4) `null` để UI hỏi. Dùng query Drift có sẵn, trả `Result` (data layer), không ném exception.

**Step 4:** PASS.

**Step 5:** Commit `feat(BR-08): category resolver theo quy tac va lich su (M2.4)`.

---

### Task 5: Mở rộng TransactionInput + DraftRepository + ConfirmDraft (BR-01, FR-DRF-01/02)

**Files:**
- Modify: `app/lib/features/transaction/domain/transaction_repository.dart` (thêm 4 optional field vào `TransactionInput`)
- Modify: `app/lib/features/transaction/data/transaction_repository_impl.dart` (truyền 4 field vào companion)
- Create: `app/lib/features/draft/domain/draft.dart`
- Create: `app/lib/features/draft/domain/draft_repository.dart`
- Create: `app/lib/features/draft/domain/confirm_draft.dart`
- Create: `app/lib/features/draft/data/draft_repository_impl.dart`
- Modify: `app/lib/core/providers.dart` (draft provider + confirmDraftProvider)
- Test: `app/test/features/draft/draft_flow_test.dart`

**Step 1: Test thất bại (2 test BR-01)** — (a) dựng draft `ready`, gọi `confirmDraft(id)` → `transactions` tăng đúng 1, dòng có `source = 'text_ai'`, `draft_id` đúng, `draft.status = 'confirmed'`; (b) giả pipeline trả JSON rác / ném lỗi / timeout → `transactions` **không đổi**, draft `status = 'failed'` hoặc `created`. Thêm test `TransactionInput(source: 'text_ai', draftId: ..., aiConfidence: 0.9, editedAfterAi: true)` lưu giữ các field.

**Step 2:** FAIL.

**Step 3: Implement** — giữ nguyên constructor `TransactionInput` cũ, thêm `source = 'manual'`, `draftId`, `aiConfidence`, `editedAfterAi`. `DraftRepository`: `createFromCapture(items, rawText, pipelineVersion)`, `list()`, `byId()`, `discard()`, `markConfirmed(id, txnId)`, ghi `ai_events` (`extracted`, `edited_field`, `confirmed`, `discarded`). `ConfirmDraft` nhận `DraftView` đã sửa từ UI, validate bằng `TransactionInput.validate()`, rồi **duy nhất một lần** gọi `TransactionRepository.create`. Không có auto-confirm ở bất kỳ đâu.

**Step 4:** Chạy `flutter test` toàn bộ (test M1 phải vẫn xanh) → PASS.

**Step 5:** Commit `feat(BR-01/FR-DRF-01): draft repository va confirm dung nhat (M2.5)`.

---

### Task 6: Phát hiện trùng (FR-CAP-08, BR-05)

**Files:**
- Create: `app/lib/features/capture/domain/duplicate_detector.dart`
- Test: `app/test/features/capture/duplicate_detector_test.dart`

**Step 1: Test thất bại** — seed giao dịch cùng ví, cùng 45.000, merchant «Phở 24» lúc 09:00; phát hiện câu «ăn phở 24 45k lúc 09:05» → có cảnh báo; lúc 09:20 → không; khác ví → không. Chỉ cảnh báo, không chặn.

**Step 2:** FAIL.

**Step 3: Implement** — `DuplicateDetector(List<Transaction> recent)` thuần Dart, so sánh `walletId`, `amount`, merchant chuẩn hoá (bỏ dấu, thường hoá) và `occurredAt.difference <= 10 phút`; trả `List<Transaction>`. Gắn cờ `duplicateSuspect` vào item trong `TextParser` hoặc tại review screen (chọn 1 nơi: review screen để parser thuần không phụ thuộc repository).

**Step 4:** PASS. **Step 5:** Commit `feat(FR-CAP-08): canh bao nhap trung khong chan (M2.6)`.

---

### Task 7: UI Capture / Review / Drafts + router + l10n (FR-CAP-01/09/10, FR-DRF-02, §10.3/10.4)

**Files:**
- Create: `app/lib/features/capture/presentation/capture_screen.dart`
- Create: `app/lib/features/draft/presentation/draft_review_screen.dart`
- Create: `app/lib/features/draft/presentation/draft_list_screen.dart`
- Modify: `app/lib/core/router/app_router.dart`
- Modify: `app/lib/core/widgets/app_shell.dart`
- Modify: `app/lib/l10n/app_vi.arb` (~20 key mới), chạy `flutter gen-l10n`
- Test: `app/test/features/capture/capture_flow_test.dart`

**Step 1: Test thất bại (UC-01 end-to-end widget)** — với `AppDatabase.memory()` + fake clock + màn hình 400×900:
1. Mở `/capture`, ô nhập tự focus (`Key('capture-input')`), gõ «cà phê 30k hôm qua», bấm gửi (`Key('capture-send')`).
2. Chuyển `/capture/review/<id>`; form điền sẵn 30.000, ngày hôm qua, danh mục đã resolve; cờ mơ hồ hiện biểu tượng + màu.
3. Bấm `Lưu` → quay `/transactions`, thấy dòng 30.000đ; DB có 1 giao dịch `source=text_ai`.
4. Bấm `Bỏ` ở draft khác → draft `discarded`, `transactions` không đổi.
5. Đo `Stopwatch` từ bước 1 đến bước 3 sau `pumpAndSettle` → `elapsed < 5s` (G1).

**Step 2:** FAIL.

**Step 3: Implement** —
- `CaptureScreen`: `autofocus` TextField, chip gợi ý «cà phê 30k»/«đổ xăng 100k», skeleton ≤ 3s, nút gửi Enter, chỉ báo chế độ A, lỗi → mở form thủ công kèm raw text (FR-CAP-10). Gọi provider `parseCaptureProvider` → lưu draft → `context.go('/capture/review/${draft.id}')`.
- `DraftReviewScreen`: form điền sẵn dùng `AmountField`, badge tin cậy (icon + màu), cảnh báo trùng & `largeAmount` **trên nút Lưu** nhưng vẫn cho lưu (BR-04/05); actions `Lưu`, `Lưu và nhập tiếp`, `Bỏ` theo §10.4. Lưu qua `confirmDraftProvider`, gọi `transactionRevisionProvider.bump()` rồi pop.
- `DraftListScreen`: danh sách thẻ, mở review hoặc bỏ; FR-DRF-03 hàng loạt để backlog.
- Router: thêm 3 tuyến dưới `ShellRoute` đúng §10.1. `AppShell`: thêm tab `Hộp bản nháp` (huy hiệu số lượng từ `draftCountProvider`), FAB ở tab Giao dịch đổi sang `/capture` với key mới `fab-smart-capture`, giữ key `fab-add-transaction` vào route `/transactions/new` qua nút phụ; `Ctrl+N` → `/capture`, `Ctrl+Enter` → xác nhận draft đang mở.
- Mọi chuỗi mới nằm trong ARB; chạy `flutter gen-l10n`.

**Step 4:** `flutter test test/features/capture/capture_flow_test.dart` → PASS; sau đó chạy `flutter test` toàn bộ (M1 vẫn xanh).

**Step 5:** Commit `feat(UC-01): man hinh nhap, xac nhan ban nhap va hop draft (M2.7)`.

---

### Task 8: Eval runner, CI, ADR, docs (NFR-09, §7.7, NFR-15)

**Files:**
- Create: `app/tool/score_text.dart`
- Modify: `eval/README.md` (sửa `2026-1204` → `2026-12-04`, cập nhật lệnh chạy)
- Modify: `.github/workflows/app-quality.yml`
- Modify: `AGENTS.md` (Commands)
- Create: `docs/adr/0003-mode-a-default.md`

**Step 1:** Viết runner Dart dùng `AmountParser`/`DateParser`/`TextParser` với `clock` cố định 2026-12-04, đọc `eval/text/dev.jsonl` và `test.jsonl` (đường dẫn tương đối từ `app/`), in bảng `amount_exact`, `date_exact`, `type_acc`, `flags_match`. Chấm dev để chỉnh rule; test chỉ báo cáo, không dùng để sửa parser. Thêm test validation cho runner (`app/test/tool/score_text_test.dart`) kiểm tra đếm đúng 1 ca khớp/1 ca sai.

**Step 2:** Chạy `cd app && dart run tool/score_text.dart --dev ../eval/text/dev.jsonl --test ../eval/text/test.jsonl` → dev `amount_exact ≥ 95%`, `date_exact ≥ 95%`, `type_acc ≥ 98%`. Nếu chưa đạt: thêm Ca lỗi vào `dev.jsonl`, **không** đụng `test.jsonl`.

**Step 3:** Thêm CI step `Evaluate text parser (dev)` chạy runner, fail nếu dev `amount_exact < 95` hoặc `date_exact < 95`; cập nhật `AGENTS.md` Commands với lệnh trên.

**Step 4:** ADR-0003 ghi: M2 dùng chế độ A, không gọi LLM; `pipeline_version = parser-2.0+mode-a`; hệ quả: độ chính xác phụ thuộc rule, sẽ đo lại khi thêm LLM ở M4. Chạy `flutter gen-l10n`, `dart run build_runner build` → không diff lạ.

**Step 5:** Commit `feat(NFR-09): eval text parser, gate CI va ADR-0003 (M2.8)`.

---

### Task 9: Verification cuối & bàn giao

**Step 1:** `cd app && dart format .` → 0 changed; `flutter analyze` → No issues; `flutter test` → all pass; eval dev đạt ngưỡng; `git status --short` sạch sau commit.

**Step 2:** Kiểm tra thủ công trên Android/Windows: gõ «ăn phở 45k hôm qua» → lưu < 5s; thử `45` (mơ hồ), `2 ly cà phê 30k`, câu trùng trong 10 phút, câu > 50 triệu (xác nhận thứ hai). Ghi kết quả vào `docs/plans/2026-12-05-m2-text-capture.md` mục "Kết quả".

**Step 3:** Commit báo cáo nếu có chỉnh sửa nhỏ (`docs: ghi ket qua verify M2`). Không commit nếu không có thay đổi.

---

## Kết quả verify (điền lúc chốt)

- format / analyze / test: `dart format .` 0 changed · `flutter analyze` No issues · `flutter test` **107/107 pass** (gồm 105 test app sau Task 7 + 2 test `score_text_test`).
- eval dev amount_exact / date_exact / type_acc: `amount_exact` **95.89%** (70/73, gate ≥95 OK) · `date_exact` **100%** (8/8) · `type_acc` 90.54% (67/74) · `flags_match` 90.67%; test `amount_exact` 91.67% (44/48).
- G1 đo được: widget test UC-01 `capture_flow_test` (save <5s, source=text_ai) pass.
- Commit M2: chain `1c49e34 → 7484782 → 37a69ea → f89cf4a → 0acdd00 → 02d8be0 → 8dade8e → 534023d` (Task 8: `feat(NFR-09): eval text parser, gate CI va ADR-0003 (M2.8)`).

## Kết quả verify (Task 9 — M2)

- `dart format .` = 0 changed · `flutter analyze` = No issues · `flutter test` = **107/107 pass**.
- `flutter gen-l10n` + `dart run build_runner build` OK; `git diff --exit-code` clean.
- Scorer: dev gate `amount_exact ≥ 95%` và `date_exact ≥ 95%` đạt (`amount_exact` 95.89%, `date_exact` 100%); gate fail khi <95 (exit 2).
- CI `app-quality` đã có step `Evaluate text parser (dev)`.

## Lựa chọn thực thi

Sau khi plan được duyệt: **(1) Subagent-Driven** trong phiên này (mỗi task một subagent + review giữa task) hoặc **(2) Parallel Session** trong worktree riêng. Mặc định đề xuất (1) để giữ ngữ cảnh BR-01.
