# M3 Báo cáo và ngân sách Implementation Plan

> **For Claude:** Use `skills/collaboration/executing-plans/SKILL.md` to implement this plan task-by-task.

**Goal:** Mở màn hình Bảng điều khiển, thống kê chi theo danh mục + drill-down, ngân sách/thông báo cho tới mốc MVP M3 (dùng thật hằng ngày trên Android).

**Architecture:** Tái dùng `TransactionRepository.list` với `TransactionQuery.from/to` cho aggregation báo cáo; domain layer thuần (use case) không import UI/Drift; budget mở thêm local `Budget` table + repository (bước riêng để tách model change với tính năng); presentation thin qua provider; money `int` đồng, ngày tháng theo múi giờ local.

**Tech Stack:** Flutter 3 / Dart 3, Riverpod 3.3.2, GoRouter 17.5.0, Drift 2.34.1, flutter_test, intl 0.20.2.

---

## Phạm vi và tiêu chí thoát

**In scope (M3):** FR-RPT-01 (dashboard: số dư tích lũy, chi theo danh mục, giao dịch gần đây), FR-RPT-02 (thống kê theo danh mục trong tháng, drill-down), FR-BUD-01 (ngân sách tháng/tổng/danh mục), FR-BUD-02 (cảnh báo 80%/100%). Exit: `flutter test` xanh + widget test smoke cho dashboard/budget + không phá 5 invariant M1.

**Out of scope (đóng băng):** FR-RPT-03 (biểu đồ so sánh nhiều tháng, priority S v1.0), FR-RPT-04 (AI summary), FR-RPT-05 (AI dashboard stats), FR-BUD-03+ nâng cao, FR-CHAT, FR-SYNC, AI/voice/OCR.

**Rủi ro & giảm nhẹ:**
- Aggregation sai tháng/tỷ lệ → dùng injected `Clock`, test với tháng cố định.
- Budget cần schema mới → tách task model change + ADR nếu cần.
- Drill-down cần dữ liệu transactions đã có → dùng `list` đã hỗ trợ filter.

## Tasks

### Task 1: Dashboard aggregation + monthly category stats (FR-RPT-01/02)

**Files:**
- Create: `app/lib/features/report/domain/dashboard_summary.dart`
- Create: `app/lib/features/report/domain/monthly_category_stats.dart`
- Test: `app/test/features/report/report_aggregation_test.dart`

**Steps:** TDD. Dashboard trả net balance, spending by category, recent transactions; monthly stats group expense by category. Test với transactions tháng 2026-12.

**Commit:** `feat(FR-RPT-01/02): dashboard va thong ke danh muc (M3.1)`

### Task 2: Budget storage + use case (FR-BUD-01)

**Files:**
- Modify: `app/lib/core/database/tables.dart` (+ `app_database.dart`/`.g.dart` cần regen)
- Create: `app/lib/features/budget/domain/budget.dart`, `budget_repository.dart`
- Create: `app/lib/features/budget/data/budget_repository_impl.dart`
- Modify: `app/lib/core/providers.dart`
- Test: `app/test/features/budget/budget_repository_test.dart`

**Steps:** TDD; thêm `Budget` local table + repository CRUD + validate.

**Commit:** `feat(FR-BUD-01): budget repository (M3.2)`

### Task 3: Budget alerts 80%/100% (FR-BUD-02)

**Files:**
- Create: `app/lib/features/budget/domain/budget_alert.dart`
- Test: `app/test/features/budget/budget_alert_test.dart`

**Steps:** TDD; compute spent vs limit; trả mức cảnh báo.

**Commit:** `feat(FR-BUD-02): budget alert 80 100 (M3.3)`

### Task 4: UI Dashboard + thống kê/drill-down (FR-RPT-01/02)

**Files:**
- Create: `app/lib/features/report/presentation/dashboard_screen.dart`
- Create: `app/lib/features/report/presentation/monthly_category_screen.dart` (hoặc đưa stats vào dashboard)
- Modify: `app/lib/core/router/app_router.dart`, `app/lib/core/widgets/app_shell.dart`, `app/lib/l10n/app_vi.arb` + gen-l10n
- Test: `app/test/features/report/report_flow_test.dart`

**Steps:** TDD widget test dashboard + stats; router/nav.

**Commit:** `feat(FR-RPT-01/02): man hinh dashboard va thong ke (M3.4)`

### Task 5: UI Budgets (FR-BUD-01/02)

**Files:**
- Create: `app/lib/features/budget/presentation/budget_screen.dart`
- Modify: router/shell/l10n/tests
- Test: `app/test/features/budget/budget_flow_test.dart`

**Steps:** TDD widget test list/add/alert.

**Commit:** `feat(FR-BUD-01/02): man hinh ngan sach (M3.5)`

### Task 6: Verify M3 + ghi kết quả

**Steps:** format/analyze/test/eval (nếu chạm parser), update plan results, commit `docs: ghi ket qua verify M3`.

---

## Lựa chọn thực thi

Sau khi plan xong: **(1) Subagent-Driven** hoặc **(2) Parallel Session**.

---

## Kết quả verify (M3)

- `dart format .`: 77 files, 0 changed.
- `flutter analyze`: No issues found.
- `flutter test`: **150/150 passed**.
- Eval parser text (không đổi parser từ M2): `amount_exact dev 95.89%`, `date_exact 100%`, `type_acc 90.54%`, `flags_match 90.67%`, `amount_exact test 91.67%`.
- Chuỗi commit M3: `1b4cf00` plan → `0e69e62` Task 1 → `a7a67ed` Task 1 review fix → `9d468f5` Task 2 → `b2368ba` Task 3 → `666053a` Task 2 review fix → `7b6b476` Task 4 → `508f4d3` Task 4 review fix → `434be33` Task 5 → `43211c6` Task 5 review fix.

