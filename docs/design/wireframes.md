# Wireframes (M0)

Nguồn: tài liệu dự án §10 (Điều hướng, Danh sách màn hình, Đặc tả nhập/Xác nhận, Nguyên tắc).
Bản đồ nhanh + sketch ASCII cho 11 màn hình. Đây là bản nháp để dựng widget test và
`docs/components/component-spec.md`, không phải pixel-perfect.

Chung cho mọi màn hình (§10.5): 4 trạng thái — đang tải (skeleton), rỗng, lỗi, offline.
Tiền hiển thị `45.000đ`, ngày theo `vi`, mọi chuỗi nằm trong ARB.

## Bán kính điều hướng (§10.1)

```
Mobile (<600dp)                      Desktop (>840dp)
┌──────────────────────┐             ┌────┬──────────────────────────┐
│  TopAppBar           │             │rail│ cột 1        │ cột 2    │
│  ┌────────────────┐  │             │Giao│ danh sách     │ chi tiết │
│  │   nội dung     │  │             │địch│              │          │
│  │                │  │             │Bảng│              │          │
│  │                │  │             │Hộp │              │          │
│  └────────────────┘  │             │Cài │              │          │
│ [Giao][Bảng][Nhập][Hộp][Cài]      │đặt │              │          │
│        ↑ FAB Nhập thông minh      └────┴──────────────────────────┘
└──────────────────────┘             Ctrl+N nhập · Ctrl+K lệnh · Ctrl+Enter xác nhận
```

Tuyến GoRouter: `/transactions`, `/transactions/:id`, `/capture` (modal),
`/capture/review/:draftId`, `/drafts`, `/dashboard`, `/reports/category/:id`,
`/budgets`, `/wallets`, `/categories`, `/assistant`, `/settings`, `/settings/ai`,
`/settings/sync`.

## 1. Danh sách giao dịch — `/transactions`

```
┌──────────────────────────────┐
│ 🔍 tìm giao dịch             │
│ [Chi][Thu] [ví ▾] [danh mục ▾]│  chip lọc
├──────────────────────────────┤
│ Thứ Hai, 01/12        −145.000đ│  nhóm theo ngày + tổng ngày
│ ├ 🍜 Ăn trưa       Ăn uống  −45.000đ│  ← vuốt trái: Sửa / Xoá
│ └ ⛽ Đổ xăng       Di chuyển −100.000đ│
│ Thứ Nhật, 30/11        +15.000.000đ│
│ └ 💰 Lương         Thu nhập +15.000.000đ│
├──────────────────────────────┤
│ [Giao][Bảng][Nhập][Hộp][Cài] │
└──────────────────────────────┘
```

- Trạng thái rỗng: «Chưa có giao dịch» + nút «Nhập thông minh».
- Nhấn thẻ → `/transactions/:id` (desktop: cột phải).

## 2. Nhập thông minh — `/capture` (modal) — §10.3

```
┌──────────────────────────────┐
│ ✕   Nhập thông minh     [A/B/C]│  ← chỉ báo chế độ AI (AiModeIndicator)
│ ┌──────────────────────────┐ │
│ │ ăn trưa 45k          🎤📷 │ │  ← autofocus; Enter gửi
│ └──────────────────────────┘ │
│ [cà phê 30k] [đổ xăng 100k]  │  ← chip gợi ý
│                              │
│ ┌─ skeleton ≤3s ───────────┐ │  ← không vòng quay toàn màn hình
│ │ ▓▓▓▓▓▓  ▓▓▓             │ │
│ └──────────────────────────┘ │
└──────────────────────────────┘
```

- AI lỗi → **không hộp thoại**: chuyển thẳng sang form thủ công kèm nội dung đã gõ (FR-CAP-10).
- Một dòng nhiều khoản → danh sách thẻ, mỗi thẻ sửa/bỏ riêng.
- Xong → `/capture/review/:draftId`.

## 3. Xác nhận bản nháp — `/capture/review/:draftId` — §10.4

```
Mobile                          Desktop
┌────────────────────┐          ┌──────────────┬──────────────┐
│ [ảnh thu nhỏ ▲]     │          │  ảnh nguồn   │ Số tiền      │
│ Số tiền  45.000đ   │          │  (bên trái)  │ 45.000đ      │
│ Danh mục  Ăn uống ⚠│ ← viền  │              │ Danh mục  ⚠  │
│ Ví       Tiền mặt  │   cam    │              │ Ví       Tiền mặt│
│ Ngày     04/12/2026 │          │              │ Ngày     04/12│
│ Ghi chú  [________] │          │              │ Ghi chú [____]│
│ ┌ ⚠ trùng: 45.000đ hôm nay ┐ │          │ ┌ ⚠ trùng ─────┐ │
│ │ [Lưu][Lưu và nhập tiếp][Bỏ]│ │        │ │ [Lưu][Tiếp][Bỏ]│ │
│ └────────────────────┘ │          │ └──────────────┘ │
└────────────────────┘          └──────────────┴──────────────┘
```

- Viền **cam** = nên kiểm tra, **đỏ** = bắt buộc nhập lại — luôn kèm **biểu tượng**, không chỉ màu.
- Cảnh báo trùng/khoản lớn hiện ngay trên nút `Lưu`; bấm vẫn lưu được sau khi đọc (BR-04).

## 4. Hộp bản nháp — `/drafts`

```
┌──────────────────────────────┐
│ Hộp bản nháp (3)    [Chọn tất cả]│
│ ┌──────────────────────────┐ │
│ │ ☐ 45.000đ Ăn uống   ⚠cam │ │  DraftCard + ConfidenceBadge
│ │ ☐ 1.200.000đ Mua sắm 🔴 │ │
│ └──────────────────────────┘ │
│ [Lưu tất cả]        [Bỏ]     │
└──────────────────────────────┘
```

Badge huy hiệu số lượng ở tab `Hộp bản nháp` trên thanh điều hướng mobile.

## 5. Thêm/Sửa giao dịch — `/transactions/:id` (form thủ công)

```
┌──────────────────────────────┐
│ Số tiền [ 45.000 ] nghìn đồng│  ← AmountField: nhập theo nghìn, đổi sang int đồng
│ Loại    (• Chi) ( ) Thu      │
│ Danh mục [Ăn uống ▾]  Ví [Tiền mặt ▾]│
│ Ngày    [04/12/2026]         │
│ Ghi chú [________________]  │
│ [Lưu]                        │
└──────────────────────────────┘
```

## 6. Bảng điều khiển — `/dashboard`

```
┌──────────────────────────────┐
│ Số dư tháng 12      12.450.000đ│ MonthlySummaryCard
│ Chi 3.550.000đ · Thu 15.000.000đ│
│ ┌ Chi theo danh mục ────────┐ │  biểu đồ tròn/bar
│ │ Ăn uống 40% · Di chuyển 25%│ │
│ └──────────────────────────┘ │
│ Giao dịch gần đây            │  TransactionTile × 5
│ Chỉ số AI: edit_rate 18% …   │  chỉ số §7.7 (M4+)
└──────────────────────────────┘
```

## 7. Thống kê danh mục — `/reports/category/:id`

```
┌──────────────────────────────┐
│ Ăn uống · Tháng 12   1.450.000đ│
│ [biểu đồ theo tuần]          │
│ ├ 04/12  Cơm trưa      50.000đ│  drill-down
│ └ 03/12  Cà phê        30.000đ│
│ [Đổi danh mục hàng loạt]      │  chọn nhiều → gom
└──────────────────────────────┘
```

## 8. Ngân sách — `/budgets`

```
┌──────────────────────────────┐
│ Ăn uống      1.450.000/2.000.000│
│ ████████████░░░░  73%         │  thanh tiến độ
│ Di chuyển      300.000/500.000│
│ ██████░░░░░░░░░░  60%         │
│ Mua sắm      900.000/800.000 │  ← vượt ngưỡng: viền + icon cảnh báo
│ ██████████████████ 113% ⚠    │
└──────────────────────────────┘
```

## 9. Ví — `/wallets`

```
┌──────────────────────────────┐
│ Tiền mặt         1.250.000đ  │
│ Ngân hàng       11.200.000đ  │
│ Ví momo            0đ       │
│ [+ Thêm ví]   [Lưu trữ ▾]   │  ví lưu trữ gom nhóm riêng
└──────────────────────────────┘
```

## 10. Trợ lý — `/assistant`

```
┌──────────────────────────────┐
│ User: tháng này tôi ăn uống  │
│       bao nhiêu?             │
│ AI:   1.450.000đ (32 giao    │
│       dịch) — [xem chi tiết] │
│ User: chuyển 200k sang Mua sắm│
│ ┌ ConfirmChangeCard ────────┐│  ← propose_* chỉ là đề xuất
│ │ Đề xuất: sửa 1 giao dịch  ││     (BR-07), user bấm xác nhận
│ │ [Xác nhận]     [Bỏ]       ││
│ └──────────────────────────┘│
│ [Nhập tin nhắn________] 🎤   │
└──────────────────────────────┘
```

## 11. Cài đặt — `/settings`, `/settings/ai`, `/settings/sync`

```
┌──────────────────────────────┐
│ Cài đặt                      │
│ ├ Giao diện  [Sáng/Tối/Hệ thống]│
│ ├ AI         → /settings/ai  │  địa chỉ dịch vụ, chế độ A/B/C,
│ ├ Đồng bộ    → /settings/sync│  nút «Kiểm tra kết nối»
│ ├ Bảo mật   [Mã hoá dữ liệu]│
│ └ Dữ liệu   [Xuất/Nhập CSV] │
└──────────────────────────────┘
```

## Thành phần dùng chung (§10.6)

`AmountField`, `CategoryChip`, `CategorySelector`, `WalletSelector`, `ConfidenceBadge`,
`DraftCard`, `TransactionTile`, `MonthlySummaryCard`, `SyncStatusIndicator`,
`AiModeIndicator`, `ConfirmChangeCard` — đặc tả chi tiết ở
`docs/components/component-spec.md`, mỗi thành phần có widget test.
