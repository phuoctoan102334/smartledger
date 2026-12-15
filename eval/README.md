# eval — bộ đánh giá chất lượng AI

Theo tài liệu §7.7. M0: seed tập văn bản. Ảnh hóa đơn (200) và ảnh chuyển khoản (100)
bổ sung ở M4, dữ liệu thật phải ẩn danh trước khi vào kho.

## Cấu trúc

```
eval/
├── README.md          # file này
├── text/
│   ├── dev.jsonl      # tập dev — dùng để chỉnh prompt/quy tắc parser
│   └── test.jsonl     # tập test — KHÔNG dùng để chỉnh; chỉ chấm ngưỡng
├── classify/
│   └── dev.jsonl      # seed phân loại danh mục (FR-CAT-04, category_top1)
├── score_classify.py  # chấm POST /v1/classify (stdlib, cần service chạy)
└── (M4) receipts/     # 200 ảnh hóa đơn
└── (M4) transfers/    # 100 ảnh chuyển khoản
```

## Định dạng mỗi dòng (JSONL)

```json
{"id":"dev-001","input":"ăn phở 45k","type":"chi","amount":45000,"date":null,"items":null,"flags":[],"note":null}
```

| Trường | Ý nghĩa |
| --- | --- |
| `input` | câu nhập như người dùng thật gõ |
| `type` | `chi` \| `thu` \| `null` (không suy ra được) |
| `amount` | số nguyên **đồng** (BR-02); `null` khi không có số tiền |
| `date` | ISO `yyyy-MM-dd` so với **ngày tham chiếu**; `null` nếu không có ngày |
| `items` | mảng các khoản khi một dòng nhiều khoản; `null` nếu một khoản |
| `flags` | `ambiguous_unit`, `ambiguous_total`, `large_amount` (> 50.000.000đ, BR-04), `no_amount`, `typo` |
| `note` | ghi chú cho người đọc, script bỏ qua |

**Ngày tham chiếu:** `2026-12-04` (thứ Sáu). Script eval phải tiêm ngày này vào parser
(thay vì `DateTime.now()` — NFR-04) để câu «hôm qua», «thứ 2 tuần trước» có đáp án cố định.

## Chỉ số (§7.7)

| Chỉ số | Ngưỡng MVP |
| --- | --- |
| amount\_exact | ≥ 95% văn bản |
| date\_exact | ≥ 95% văn bản |
| type\_acc | ≥ 98% |
| category\_top1 | ≥ 80% (khi đã có lịch sử) |
| json\_valid\_rate | ≥ 99% |
| edit\_rate | ≤ 25% |
| dangerous\_error\_rate | ≤ 0.5% |

## Quy tắc

1. **Tách dev/test:** mẫu mới lỗi → thêm vào `dev.jsonl`, chạy lại đến khi đúng rồi
   mới chấm `test.jsonl`. Không bao giờ sửa prompt dựa trên mẫu của `test.jsonl`.
2. **Không có câu trùng** giữa hai file (id và nội dung khác nhau).
3. Mục tiêu mở rộng: **~500 câu** (§7.7) — gồm tiếng lóng, viết tắt, không dấu, lỗi gõ,
   và các ca cố tình gây nhầm. Nguồn bổ sung: sự kiện `edited_field` trong `ai_events`
   sau M4 (câu AI hay sai nhất → thêm vào bộ test).
4. Dữ liệu thật (hóa đơn, chuyển khoản) ẩn danh: che số tài khoản, tên người, địa chỉ.
5. Cổng CI: PR chạm `ai-service/` hoặc parser chạy eval nhanh; giảm > 1 điểm ở chỉ số
   nào thì chặn (NFR-15).

## Chạy

```bash
dart run tool/score_text.dart --dev ../eval/text/dev.jsonl --test ../eval/text/test.jsonl
```

Script in `amount_exact`, `date_exact`, `type_acc`, `flags_match` và `amount_exact` cho test; chấm gate dev (exit 2 nếu `amount_exact < 95%` hoặc `date_exact < 95%`) — NFR-09/NFR-15.

```bash
py -3 eval/score_classify.py --url http://127.0.0.1:8000
```

Chấm `category_top1` cho `POST /v1/classify` trên `eval/classify/dev.jsonl`
(25 seed cases, 11 danh mục mặc định FR-CAT-01). Gate dev: `category_top1 ≥ 80%`
(exit 2 nếu trượt); exit 3 khi service/Ollama không trả lời. Đổi prompt
`classify.v1.md` → chạy script này (§7.7).
