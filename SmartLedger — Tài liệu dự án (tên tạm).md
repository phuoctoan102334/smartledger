# SmartLedger — Tài liệu dự án

Tên dự án là tên tạm, có thể đổi. Tài liệu viết cho nhóm nhỏ (1–3 người) nhưng theo cấu trúc của dự án lớn, để sau này mở rộng không phải viết lại.

| Mục | Nội dung |
| --- | --- |
| Phiên bản tài liệu | 1.0 |
| Ngày | 04/12/2026 |
| Chủ dự án | Toàn |
| Trạng thái | Chưa bắt đầu code |
| Nguồn ý tưởng | Dự án Moneystate cũ (chỉ lấy ý tưởng, làm mới hoàn toàn) |

Các mã FR-, NFR-, BR-, UC-, R- dùng để truy vết từ yêu cầu đến thiết kế và test.

## 1. Tổng quan

### 1.1 Bối cảnh và vấn đề

Các app ghi chi tiêu thường thất bại ở một chỗ: nhập liệu quá tốn công nên người dùng bỏ sau vài tuần. Dự án giải quyết bằng cách đưa công nhập liệu xuống gần bằng không: gõ một câu, nói một câu hoặc chụp một tấm ảnh, AI chuẩn bị bản nháp, người dùng chỉ xác nhận. Dữ liệu tài chính nhạy cảm nên AI chạy local là mặc định.

### 1.2 Mục tiêu

| Mã | Mục tiêu | Thước đo |
| --- | --- | --- |
| G1 | Ghi một khoản chi bằng văn bản trong ≤ 5 giây | Thời gian từ mở app đến lưu, đo trên bản MVP |
| G2 | Hoạt động đầy đủ khi offline | 100% chức năng cốt lõi chạy không cần mạng |
| G3 | AI trích xuất đúng | Số tiền đúng ≥ 95% trên tập test văn bản, ≥ 85% trên ảnh hóa đơn |
| G4 | AI không bao giờ làm sai dữ liệu thật | 0 giao dịch được ghi khi chưa có xác nhận của người dùng |
| G5 | Mobile và desktop dùng chung dữ liệu | Đồng bộ hai chiều ≤ 30 giây sau khi có mạng |

### 1.3 Phạm vi

**Trong phạm vi:** ghi thu/chi, ví, danh mục, ngân sách, thống kê, nhập thông minh (văn bản, giọng nói, ảnh hóa đơn, ảnh chuyển khoản), trợ lý chat, đồng bộ đa thiết bị, xuất/nhập dữ liệu, bảo mật cục bộ.

### 1.4 Nền tảng mục tiêu

Android và Windows. Flutter có thể build cho iOS, macOS, Linux nhưng v1 không cam kết kiểm thử trên các nền tảng này.

### 1.5 Người dùng

- **Persona A, người dùng hằng ngày:** ghi chi tiêu bằng điện thoại, xem báo cáo trên máy tính.
- **Persona B, người quan tâm riêng tư:** không muốn gửi dữ liệu tài chính lên dịch vụ AI đám mây.
- **Persona C, chủ dự án (power user):** muốn đổi mô hình, xem chỉ số chất lượng AI, xuất dữ liệu.

V1 dùng cho cá nhân và người thân; không đặt yêu cầu phát hành lên store ở v1.

### 1.6 Nguyên tắc thiết kế

1. **Xác nhận trước khi ghi:** AI chỉ đề xuất, repository mới được ghi.
2. **Offline trước:** mọi thao tác ghi đi qua SQLite cục bộ.
3. **Local trước:** AI và dữ liệu ở trên thiết bị của người dùng, đám mây là tùy chọn.
4. **Ít bước nhất:** mỗi tính năng phải trả lời được «tiết kiệm được bao nhiêu thao tác».
5. **Minh bạch AI:** luôn cho biết khoản nào do AI nhập và độ tin cậy.
6. **AI hỏng không chặn người dùng:** luôn có form thủ công làm đường dự phòng.
7. **Tiền là số nguyên:** không dùng số thực cho tiền.

## 2. Yêu cầu chức năng

Ưu tiên theo MoSCoW: **M** = Must, **S** = Should, **C** = Could. Cột «Đợt» tham chiếu lộ trình ở mục 15.

### 2.1 Giao dịch (TXN)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-TXN-01 | Tạo giao dịch thu/chi thủ công gồm số tiền, danh mục, ví, ngày giờ, ghi chú | M | MVP |
| FR-TXN-02 | Nhập tiền nhanh theo nghìn đồng (hiển thị hậu tố .000đ), cho phép chuyển sang nhập đầy đủ | M | MVP |
| FR-TXN-03 | Sửa giao dịch; xoá bằng vuốt, có hoàn tác trong 5 giây | M | MVP |
| FR-TXN-04 | Tìm kiếm theo ghi chú, cửa hàng, số tiền; lọc theo Thu/Chi, danh mục, ví, khoảng ngày | M | MVP |
| FR-TXN-05 | Chuyển tiền giữa các ví (không tính là thu hay chi) | S | MVP |
| FR-TXN-06 | Giao dịch lặp lại (tiền nhà, gói đăng ký) | S | v1.1 |
| FR-TXN-07 | Đính kèm ảnh gốc vào giao dịch | S | v1.0 |
| FR-TXN-08 | Nhập CSV sao kê ngân hàng; xuất CSV/Excel | S | v1.1 |
| FR-TXN-09 | Gom giao dịch theo ngày với tổng thu/chi từng ngày | M | MVP |

### 2.2 Nhập thông minh (CAP)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-CAP-01 | Một ô nhập duy nhất: gõ câu tự nhiên, nhận về bản nháp | M | MVP |
| FR-CAP-02 | Parser số tiền tiếng Việt: 45k, 45.000, 45 nghìn, 1tr2, 1 triệu rưỡi, hai trăm | M | MVP |
| FR-CAP-03 | Parser ngày: hôm qua, hôm kia, thứ 2 tuần trước, 15/11, sáng nay | M | MVP |
| FR-CAP-04 | Tách nhiều khoản trong một câu: «sáng cà phê 30k, trưa cơm 50k» | S | v1.0 |
| FR-CAP-05 | Nhập bằng giọng nói (chuyển thành văn bản rồi đi cùng luồng văn bản) | S | v1.0 |
| FR-CAP-06 | Chụp hoặc chọn ảnh hóa đơn, OCR, tạo bản nháp | S | v1.0 |
| FR-CAP-07 | Ảnh chuyển khoản ngân hàng, đọc theo mẫu từng ngân hàng | C | v1.1 |
| FR-CAP-08 | Phát hiện nhập trùng, cảnh báo nhưng không chặn | M | MVP |
| FR-CAP-09 | Hiển thị độ tin cậy, tô màu các trường không chắc | M | MVP |
| FR-CAP-10 | Khi AI thất bại, mở form thủ công kèm nội dung gốc | M | MVP |

### 2.3 Bản nháp (DRF)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-DRF-01 | Mọi kết quả AI là bản nháp, không ghi thẳng vào bảng giao dịch | M | MVP |
| FR-DRF-02 | Màn hình xác nhận: form điền sẵn, sửa được từng trường, Lưu hoặc Bỏ | M | MVP |
| FR-DRF-03 | Hộp bản nháp: xem, duyệt hàng loạt, xoá bản nháp chưa xác nhận | S | v1.0 |
| FR-DRF-04 | Bản nháp tự hết hạn sau 30 ngày | C | v1.1 |

### 2.4 Danh mục và ví (CAT, WAL)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-CAT-01 | 11 danh mục tiếng Việt mặc định, tạo/sửa/ẩn danh mục tuỳ chỉnh | M | MVP |
| FR-CAT-02 | Quy tắc gán danh mục theo cửa hàng (người dùng đặt) | M | MVP |
| FR-CAT-03 | Gợi ý danh mục từ lịch sử cùng cửa hàng | M | MVP |
| FR-CAT-04 | Mô hình phân loại học từ lịch sử của chính người dùng | S | v1.0 |
| FR-CAT-05 | Đổi danh mục một hoặc nhiều giao dịch cùng lúc | S | MVP |
| FR-WAL-01 | Nhiều ví (tiền mặt, ngân hàng, ví điện tử), số dư ban đầu | M | MVP |
| FR-WAL-02 | Lưu trữ (archive) ví thay vì xoá khi đã có giao dịch | M | MVP |
| FR-WAL-03 | Tiền để dành và tiền sử dụng, chạm để sửa | S | MVP |

### 2.5 Ngân sách và thống kê (BUD, RPT)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-BUD-01 | Ngân sách theo tháng, theo tổng hoặc theo danh mục | M | MVP |
| FR-BUD-02 | Thông báo khi đạt 80% và 100% ngân sách | S | v1.0 |
| FR-RPT-01 | Bảng điều khiển: số dư tích lũy, chi theo danh mục, giao dịch gần đây | M | MVP |
| FR-RPT-02 | Thống kê theo danh mục trong tháng, chạm vào để xem chi tiết | M | MVP |
| FR-RPT-03 | Biểu đồ xu hướng nhiều tháng, so sánh tháng này với tháng trước | S | v1.0 |
| FR-RPT-04 | Tóm tắt cuối tuần do AI viết | C | v1.2 |
| FR-RPT-05 | Bảng điều khiển hiển thị chỉ số AI: số khoản nhập bằng AI, tỷ lệ bị sửa lại | S | v1.0 |

### 2.6 Trợ lý chat (CHAT)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-CHAT-01 | Hỏi đáp thống kê bằng ngôn ngữ tự nhiên («tháng này ăn uống bao nhiêu?») | S | v1.2 |
| FR-CHAT-02 | Sửa hoặc xoá giao dịch qua chat, luôn hiện thẻ xác nhận | S | v1.2 |
| FR-CHAT-03 | Mọi con số trong câu trả lời lấy từ truy vấn DB, không do mô hình tự nghĩ | M | v1.2 |
| FR-CHAT-04 | Gợi ý sắp xếp: tìm giao dịch chưa phân loại, nghi trùng, bất thường | C | v1.2 |

### 2.7 Đồng bộ và cài đặt (SYNC, SET)

| Mã | Yêu cầu | Ưu tiên | Đợt |
| --- | --- | --- | --- |
| FR-SYNC-01 | Đăng nhập (email hoặc Google) cho tính năng đồng bộ; dùng app không cần đăng nhập | M | v1.0 |
| FR-SYNC-02 | Đồng bộ nền hai chiều, hiển thị trạng thái (chờ, đang, xong, lỗi) | M | v1.0 |
| FR-SYNC-03 | Xử lý xung đột theo quy tắc BR-11, ghi log xung đột | M | v1.0 |
| FR-SET-01 | Giao diện sáng/tối/theo hệ thống, chỉ tiếng Việt | M | MVP |
| FR-SET-02 | Chọn địa chỉ dịch vụ AI, kiểm tra kết nối, chọn chế độ (chỉ local / cho phép đám mây) | M | MVP |
| FR-SET-03 | Khoá app bằng sinh trắc hoặc mã PIN | S | v1.0 |
| FR-SET-04 | Xuất toàn bộ dữ liệu; xoá toàn bộ dữ liệu cục bộ và trên server | M | v1.0 |
| FR-SET-05 | Sao lưu và khôi phục file dữ liệu cục bộ | S | v1.0 |

## 3. Yêu cầu phi chức năng

| Mã | Nhóm | Yêu cầu | Cách kiểm chứng |
| --- | --- | --- | --- |
| NFR-01 | Hiệu năng | Khởi động nguội ≤ 2 giây trên máy tầm trung; danh sách 10.000 giao dịch cuộn mượt 60 fps | Đo bằng Flutter DevTools, profile mode |
| NFR-02 | Hiệu năng | Parser regex ≤ 50 ms mỗi câu; bản nháp từ văn bản hiển thị ≤ 3 giây khi có LLM local trên desktop | Benchmark tự động |
| NFR-03 | Hiệu năng | OCR một ảnh hóa đơn ≤ 10 giây trên CPU desktop | Benchmark trên tập ảnh chuẩn |
| NFR-04 | Tin cậy | Không mất dữ liệu khi app bị tắt đột ngột; ghi dữ liệu theo transaction | Test ngắt tiến trình |
| NFR-05 | Tin cậy | Migration schema không làm mất dữ liệu, có test từ mọi phiên bản trước | Test migration tự động |
| NFR-06 | Khả dụng | Chức năng cốt lõi (TXN, CAT, WAL, BUD, RPT, nhập văn bản bằng regex) chạy 100% offline | Test với chế độ máy bay |
| NFR-07 | Bảo mật | Dữ liệu cục bộ mã hoá khi lưu; khoá nằm trong secure storage của hệ điều hành | Review + test |
| NFR-08 | Riêng tư | Ở chế độ «chỉ local», không có byte dữ liệu tài chính nào rời thiết bị ngoài kênh đồng bộ do người dùng bật | Kiểm tra lưu lượng mạng |
| NFR-09 | Khả năng bảo trì | Độ phủ test: domain ≥ 80%, parser ≥ 95% nhánh | Báo cáo coverage trong CI |
| NFR-10 | Khả năng bảo trì | Mỗi feature theo 3 lớp domain/data/presentation; lớp data trả `Result<T>` | Review kiến trúc |
| NFR-11 | Khả năng truy cập | Cỡ chữ theo hệ thống, độ tương phản AA, nhãn cho trình đọc màn hình | Checklist accessibility |
| NFR-12 | Bản địa hoá | Toàn bộ chuỗi giao diện nằm trong file ARB, định dạng tiền và ngày theo `vi` | Lint chuỗi cứng |
| NFR-13 | Tương thích | Android 8.0 trở lên; Windows 10 trở lên | Test trên thiết bị thật |
| NFR-14 | Quan sát | Log lỗi cục bộ có mức độ, không chứa số tiền hay nội dung giao dịch ở mức log mặc định | Review log |
| NFR-15 | Chất lượng AI | Có bộ đánh giá tự động; mỗi lần đổi mô hình hoặc prompt phải chạy lại và không được giảm quá 1 điểm so với bản trước | Cổng CI mục 12 |

## 4. Quy tắc nghiệp vụ

| Mã | Quy tắc |
| --- | --- |
| BR-01 | AI không bao giờ ghi trực tiếp vào bảng `transactions`. Chỉ hành động xác nhận của người dùng mới tạo giao dịch từ bản nháp. Không có ngoại lệ tự động xác nhận ở v1. |
| BR-02 | Số tiền lưu bằng số nguyên theo đơn vị đồng, luôn dương. Loại thu hay chi nằm ở trường `type`. Giao diện nhập theo nghìn đồng chỉ là cách hiển thị. |
| BR-03 | Thời gian lưu UTC, hiển thị theo múi giờ của thiết bị. |
| BR-04 | Khoản vượt 50 triệu đồng hoặc gấp 10 lần mức trung vị của danh mục phải qua bước xác nhận thứ hai, vì thường do AI hiểu nhầm đơn vị (45k thành 45 triệu). |
| BR-05 | Nghi trùng khi cùng ví, cùng số tiền, cùng cửa hàng và cách nhau không quá 10 phút, hoặc cùng ngày với hóa đơn ảnh. Chỉ cảnh báo, không chặn. |
| BR-06 | Xoá là xoá mềm (`deleted_at`) để đồng bộ được. Dữ liệu xoá mềm bị dọn sau 90 ngày. |
| BR-07 | Mọi thao tác sửa hoặc xoá do chat đề xuất phải qua thẻ xác nhận hiển thị đúng những gì sẽ thay đổi. |
| BR-08 | Thứ tự gán danh mục: (1) quy tắc người dùng đặt, (2) lịch sử cùng cửa hàng, (3) mô hình phân loại nếu độ tin cậy ≥ ngưỡng, (4) để trống và hỏi. |
| BR-09 | Ví đã có giao dịch chỉ được lưu trữ, không được xoá. |
| BR-10 | Ngân sách tính theo tháng dương lịch. Chuyển tiền giữa các ví không tính vào chi tiêu. |
| BR-11 | Xung đột đồng bộ: giao dịch theo last-write-wins dựa trên `updated_at`; xoá thắng sửa nếu xoá xảy ra sau. Mọi xung đột được ghi log. |
| BR-12 | Số dư ví không lưu thành cột; luôn tính từ số dư ban đầu cộng các giao dịch chưa xoá. |
| BR-13 | Bản nháp từ ảnh giữ liên kết tới ảnh gốc cho đến khi được xác nhận hoặc bỏ. Người dùng chọn có giữ ảnh sau khi xác nhận hay không; mặc định không giữ. |
| BR-14 | Quy tắc học: khi người dùng sửa danh mục của một cửa hàng ≥ 2 lần giống nhau, app đề xuất tạo quy tắc FR-CAT-02. Không tự tạo âm thầm. |

## 5. Luồng nghiệp vụ

### 5.1 Danh sách use case

| Mã | Use case | Tác nhân | Yêu cầu liên quan |
| --- | --- | --- | --- |
| UC-01 | Ghi chi tiêu bằng câu văn | Người dùng, dịch vụ trích xuất | FR-CAP-01..03, 08..10 |
| UC-02 | Ghi chi tiêu bằng giọng nói | Người dùng | FR-CAP-05 |
| UC-03 | Ghi chi tiêu từ ảnh hóa đơn | Người dùng, dịch vụ OCR | FR-CAP-06 |
| UC-04 | Duyệt hàng loạt bản nháp | Người dùng | FR-DRF-03 |
| UC-05 | Nhập thủ công | Người dùng | FR-TXN-01 |
| UC-06 | Xem báo cáo, drill-down, đổi danh mục hàng loạt | Người dùng | FR-RPT, FR-CAT-05 |
| UC-07 | Hỏi đáp và sửa dữ liệu qua chat | Người dùng, LLM | FR-CHAT |
| UC-08 | Đồng bộ giữa hai thiết bị | Hệ thống | FR-SYNC |
| UC-09 | Thiết lập ngân sách và nhận cảnh báo | Người dùng | FR-BUD |

### 5.2 Luồng tổng quát

```
Đầu vào (văn bản / giọng nói / ảnh)
   ↓
Tiền xử lý (chuẩn hoá văn bản, nén và nắn ảnh)
   ↓
Phân loại ý định (ghi mới / sửa / xoá / hỏi thống kê)
   ↓
Trích xuất (regex → OCR hoặc VLM → LLM gom JSON)
   ↓
Gán danh mục và ví (BR-08)
   ↓
Kiểm tra (số tiền, ngày, trùng lặp, ngưỡng BR-04)
   ↓
Bản nháp → người dùng xem, sửa, xác nhận
   ↓
Lưu SQLite (sync_status = pending)
   ↓
Đồng bộ nền lên server khi có mạng
```

### 5.3 UC-01: ghi chi tiêu bằng câu văn

**Điều kiện đầu:** app đang mở; dịch vụ AI có thể không khả dụng.

**Luồng chính:**

1. Người dùng gõ «ăn phở 45k hôm qua» vào ô nhập thông minh.
2. Hệ thống chuẩn hoá văn bản (hạ chữ thường, thống nhất dấu tiếng Việt, tách số).
3. Parser regex lấy số tiền (45.000 đồng) và ngày (hôm qua tính theo múi giờ thiết bị).
4. Phần còn lại («ăn phở») gửi cho LLM nhỏ để chọn danh mục, cửa hàng, ghi chú; LLM bắt buộc trả JSON theo schema, được validate bằng code.
5. `CategoryResolver` áp dụng BR-08 để chọn danh mục; ví lấy là ví dùng gần nhất.
6. Hệ thống chạy kiểm tra BR-04, BR-05 và tạo bản nháp trạng thái `ready`.
7. Màn hình xác nhận hiện form điền sẵn, trường không chắc được tô màu.
8. Người dùng bấm Lưu. Repository tạo giao dịch với `source = text_ai`, `draft_id` trỏ về bản nháp.

**Luồng thay thế:**

- 3a. Regex không tìm thấy số tiền: bản nháp để trống số tiền và tô đỏ, người dùng nhập.
- 4a. Dịch vụ LLM không phản hồi trong 8 giây: dùng kết quả regex và quy tắc, bỏ qua LLM, hiển thị thông báo nhẹ «đang dùng chế độ cơ bản».
- 6a. Nghi trùng: hiện cảnh báo kèm giao dịch đã có, cho chọn «Vẫn lưu» hoặc «Bỏ».
- 8a. Người dùng bỏ: bản nháp chuyển `discarded`, ghi sự kiện cho thống kê chất lượng AI.

### 5.4 UC-03: ghi chi tiêu từ ảnh hóa đơn

1. Người dùng chụp hoặc chọn ảnh; app nén, xoá dữ liệu vị trí trong EXIF, lưu tạm.
2. (Tuỳ chọn) OpenCV tìm viền và nắn phẳng; nếu thất bại dùng ảnh gốc.
3. Dịch vụ OCR trả về các dòng chữ kèm toạ độ và độ tin cậy.
4. Regex tìm ngày và các số tiền; dòng chứa «Tổng», «Thanh toán», «Total» được ưu tiên làm số tiền chính.
5. LLM hoặc VLM gom các phần thành JSON; số tiền phải khớp với một số có trong kết quả OCR, nếu không thì đánh dấu nghi bịa.
6. Bản nháp hiển thị cùng ảnh gốc cạnh form; vùng chữ được dùng được tô sáng trên ảnh.
7. Xác nhận như UC-01 với `source = receipt_ocr`.

**Ngoại lệ:** OCR tin cậy thấp ở vùng số tiền thì tô đỏ trường này và yêu cầu người dùng gõ lại; OCR thất bại hoàn toàn thì mở form thủ công kèm ảnh để nhìn đối chiếu.

### 5.5 UC-07: chat sắp xếp giao dịch

1. Người dùng gõ «sửa khoản ăn phở hôm qua thành 50k».
2. LLM nhận câu hỏi cùng danh sách công cụ, trả về yêu cầu gọi công cụ, ví dụ `find_transactions`.
3. **App** chạy công cụ trên DB cục bộ (LLM không có quyền truy cập DB) và trả kết quả cho LLM.
4. LLM gọi `propose_update_transaction`. Công cụ này không ghi dữ liệu, chỉ tạo một đề xuất thay đổi.
5. App hiện thẻ xác nhận «Sửa: Ăn phở, 45.000đ → 50.000đ». Chỉ khi người dùng bấm xác nhận, repository mới ghi.
6. Với câu hỏi thống kê, LLM chỉ được trích dẫn con số từ kết quả công cụ (FR-CHAT-03).

### 5.6 Máy trạng thái

**Bản nháp:**

```
created → extracting → ready ──→ confirmed → (tạo giao dịch)
              │          │
              ↓          └──→ discarded
            failed ──→ (mở form thủ công) ──→ confirmed hoặc discarded
```

`ready` có thêm cờ `needs_review` khi độ tin cậy thấp hoặc có cảnh báo BR-04/BR-05.

**Đồng bộ của một bản ghi:**

```
pending → syncing → synced
    ↑         │
    │         ↓
    └──── failed (thử lại có backoff)

synced --(sửa cục bộ)--> pending
syncing --(phát hiện xung đột)--> conflict --(áp BR-11)--> pending hoặc synced
```

### 5.7 Xử lý lỗi chung

| Tình huống | Hành vi |
| --- | --- |
| Dịch vụ AI không kết nối được | Dùng regex + quy tắc; hiện biểu tượng «chế độ cơ bản»; không báo lỗi chặn |
| LLM trả JSON sai schema | Thử lại một lần với prompt sửa lỗi; vẫn sai thì dùng kết quả regex |
| Ảnh quá mờ | Báo «ảnh khó đọc», gợi ý chụp lại hoặc nhập tay |
| Mất mạng khi đồng bộ | Giữ `pending`, thử lại khi có mạng |
| Migration lỗi | Dừng, giữ nguyên file DB cũ, báo người dùng và gợi ý khôi phục từ bản sao lưu tự động trước migration |

## 6. Kiến trúc hệ thống

### 6.1 Tổng thể

```
Thiết bị người dùng (Flutter, Android / Windows)
┌─────────────────────────────────────────────────────────┐
│ Presentation   Riverpod + GoRouter + Material 3          │
│      ↓                                                   │
│ Domain         Model Freezed, use case, CategoryResolver │
│      ↓                                                   │
│ Data           Repository ── Drift/SQLite (mã hoá)       │
│                CaptureClient ── Parser regex (local)     │
│                SyncEngine          AiGateway (HTTP)      │
└──────────────────┬───────────────────────┬──────────────┘
                   │ tuỳ chọn              │ localhost / LAN / Tailscale
                   ↓                       ↓
       Supabase (Auth, Postgres, RLS)   Dịch vụ AI (FastAPI)
                                        OCR · LLM · VLM · Classifier
```

Luồng dữ liệu giữ như dự án cũ nhưng thêm nhánh AI: `UI → Provider → Repository → Drift`, và `UI → CaptureProvider → CaptureClient → Result<ExtractedDraft> → DraftRepository`. Nhánh AI không có đường đi nào tới `TransactionRepository` ngoại trừ use case `ConfirmDraft`.

### 6.2 Công nghệ

| Thành phần | Lựa chọn | Ghi chú |
| --- | --- | --- |
| UI | Flutter (bản stable mới nhất), Material 3 | Một codebase cho mobile và desktop |
| Quản lý state | Riverpod | Quen thuộc từ dự án cũ |
| Điều hướng | GoRouter | Shell route cho thanh điều hướng |
| Model | Freezed + json\_serializable | Bất biến, dễ test |
| CSDL cục bộ | Drift (SQLite) + SQLCipher | Mã hoá khi lưu |
| Tìm kiếm | SQLite FTS5 | Tìm theo ghi chú, cửa hàng |
| Mạng | dio | Interceptor cho retry, token |
| Đồng bộ nền | workmanager (Android), isolate định kỳ (desktop) |  |
| Lưu khoá | flutter\_secure\_storage, local\_auth | Khoá DB, sinh trắc |
| Giọng nói | speech\_to\_text (trên thiết bị) hoặc Whisper qua dịch vụ AI | Chốt ở M4 |
| Backend đồng bộ | Supabase (Auth, Postgres, RLS) |  |
| Dịch vụ AI | Python + FastAPI | Một tiến trình, chạy trên PC |
| LLM runtime | Ollama hoặc llama.cpp | Mô hình chốt bằng benchmark, xem 7.8 |
| OCR | PaddleOCR | Có bản chạy CPU |
| Xử lý ảnh | OpenCV | Nắn phẳng, khử nhiễu |
| Phân loại | scikit-learn, xuất ONNX nếu cần chạy trên thiết bị |  |
| Test | flutter\_test, integration\_test, mocktail, pytest |  |
| CI | GitHub Actions |  |

### 6.3 Cấu trúc kho mã (monorepo)

```
smartledger/
├── app/                       # Flutter
│   └── lib/
│       ├── main.dart
│       ├── core/              # database, router, theme, l10n, logging, security, utils/result.dart
│       └── features/
│           ├── transaction/   # domain / data / presentation
│           ├── wallet/
│           ├── category/      # gồm CategoryResolver, quy tắc
│           ├── budget/
│           ├── report/
│           ├── capture/       # parsers, ocr client, llm client
│           ├── draft/         # bản nháp, ConfirmDraft
│           ├── assistant/     # chat
│           ├── sync/
│           └── settings/
├── ai-service/                # FastAPI: routers, pipelines, prompts, models, tests
├── eval/                      # tập dữ liệu và script đánh giá
├── docs/                      # tài liệu này, adr/, api/, specs/
└── .github/workflows/
```

### 6.4 Quy tắc phân lớp (bắt buộc, kiểm tra bằng lint và review)

1. `domain/` là Dart thuần, không import Flutter, Drift hay dio.
2. `data/` trả về `Result<T>`, không ném exception ra ngoài ranh giới repository.
3. `presentation/` chỉ nói chuyện với provider, không import trực tiếp lớp `data/`.
4. Các feature không import chéo lẫn nhau; dùng interface ở `domain/` hoặc provider dùng chung ở `core/`.
5. Feature `capture` không biết đến bảng `transactions`. Chỉ `draft` mới có use case `ConfirmDraft` gọi `TransactionRepository`.
6. Đồng hồ và múi giờ được tiêm vào (`Clock`), không gọi `DateTime.now()` trong parser và use case, để test được.
7. Chuỗi giao diện nằm trong file ARB, không viết cứng trong widget.

### 6.5 Ba chế độ AI

| Chế độ | Mô tả | Khi nào dùng |
| --- | --- | --- |
| A. Cơ bản | Regex và quy tắc chạy ngay trên thiết bị, không cần dịch vụ AI | Luôn có, là đường dự phòng |
| B. Local | Dịch vụ AI chạy trên PC của người dùng; mobile gọi qua localhost, LAN hoặc Tailscale | Tự dùng khi PC đang bật; PC chỉ bật khi ngồi làm việc nên A là mặc định hằng ngày |
| C. Đám mây | Gọi dịch vụ LLM bên thứ ba, chỉ gửi dữ liệu tối thiểu và đã bỏ chi tiết nhận dạng | Người dùng bật thủ công, có cảnh báo rõ |

Chạy mô hình nhỏ ngay trên điện thoại (1B–3B lượng tử hoá) là hướng mở rộng, chỉ quyết định sau khi đo thực tế trên thiết bị mục tiêu ở M4.

## 7. Thiết kế AI

### 7.1 Nguyên tắc

- Xác định được thì dùng quy tắc, chỉ nhờ mô hình ở phần mơ hồ. Quy tắc nhanh, rẻ và kiểm thử được.
- Mọi đầu ra của mô hình là JSON theo schema cố định, được validate bằng code. Không bao giờ dùng văn bản tự do của mô hình để ghi dữ liệu.
- Mỗi trường trích xuất có độ tin cậy riêng; số tiền là trường nhạy cảm nhất.
- Mô hình không có quyền truy cập DB. Chỉ app mới đọc và ghi DB.

### 7.2 Parser tiếng Việt (deterministic, chạy trên thiết bị)

**Số tiền:** nhận diện đuôi `k`, `nghìn`, `ngàn`, `tr`, `triệu`, `củ`, dạng ghép `1tr2`, `2 triệu rưỡi`, số viết bằng chữ (`hai trăm`), dấu ngăn cách `.` và `,`. Chuẩn hoá về số nguyên đồng.

**Điểm dễ sai và cách xử lý:**

- Số trần không đơn vị (`ăn trưa 45`): đánh dấu mơ hồ, đề xuất 45.000đ và tô màu để người dùng kiểm tra.
- Nhiều số trong câu (`2 ly cà phê 30k`): phân biệt số lượng với số tiền bằng vị trí đơn vị tiền.
- Dấu chấm kiểu Việt (`1.500.000`) so với số thập phân.
- Từ khoá thu nhập: `lương`, `được cho`, `nhận`, `hoàn tiền`.

**Ngày giờ:** dựa trên `now` và múi giờ tiêm vào; hiểu `hôm qua`, `hôm kia`, `thứ 2 tuần trước`, `sáng nay`, `15/11`, `đầu tháng`. Không có ngày thì mặc định hôm nay.

Parser là thành phần được test nhiều nhất: xem phụ lục B về tập mẫu.

### 7.3 Ảnh hoá đơn và ảnh chuyển khoản

1. Tiền xử lý: xoay đúng chiều theo EXIF rồi xoá EXIF, thu nhỏ, (tuỳ chọn) nắn phẳng và tăng tương phản bằng OpenCV.
2. OCR: PaddleOCR trả về dòng chữ, toạ độ, độ tin cậy.
3. Rút trích bằng quy tắc: ngày, danh sách số tiền, dòng chứa từ khoá tổng (`Tổng`, `Thanh toán`, `Total`), tên cửa hàng thường ở các dòng đầu.
4. Gom JSON bằng LLM nhỏ hoặc VLM.
5. **Đối chiếu chéo:** số tiền do LLM/VLM trả về phải xuất hiện trong văn bản OCR; nếu không, đánh dấu nghi bịa và hạ độ tin cậy. Nếu OCR và VLM cho cùng số tiền thì độ tin cậy cao.
6. Ảnh chuyển khoản: nhận diện ngân hàng qua logo hoặc từ khoá, dùng mẫu vùng cố định cho từng ngân hàng, rơi về quy trình hoá đơn khi không nhận ra.

### 7.4 Phân loại danh mục

- Đặc trưng: token của tên cửa hàng, token của ghi chú, khung giờ, nhóm số tiền, ví.
- Mô hình ban đầu: TF-IDF + hồi quy logistic (nhẹ, huấn luyện được trên máy người dùng), hoặc fastText. Thay bằng mô hình sâu hơn chỉ khi số liệu đánh giá cho thấy cần.
- Khởi đầu nguội: từ điển cửa hàng phổ biến ở Việt Nam (cà phê, chuỗi bán lẻ, ứng dụng gọi xe, giao đồ ăn) làm quy tắc mặc định.
- Huấn luyện lại cục bộ từ `ai_events` (người dùng sửa danh mục nào, thành gì). Dữ liệu huấn luyện không rời thiết bị.
- Ngưỡng tin cậy ≥ 0.8 mới tự điền, dưới ngưỡng thì để trống và hỏi (BR-08).

### 7.5 Trợ lý chat và gọi công cụ

| Công cụ | Loại | Mô tả |
| --- | --- | --- |
| `find_transactions` | Đọc | Tìm theo khoảng ngày, danh mục, ví, từ khoá, khoảng tiền |
| `sum_by_category` | Đọc | Tổng thu/chi theo danh mục trong khoảng ngày |
| `get_budget_status` | Đọc | Tình trạng ngân sách tháng |
| `get_balance` | Đọc | Số dư các ví |
| `propose_create_transaction` | Đề xuất | Tạo bản nháp, không ghi |
| `propose_update_transaction` | Đề xuất | Tạo đề xuất sửa, không ghi |
| `propose_delete_transactions` | Đề xuất | Tạo đề xuất xoá, không ghi |
| `propose_recategorize` | Đề xuất | Đổi danh mục hàng loạt, không ghi |

Rào chắn: tối đa 5 vòng gọi công cụ mỗi câu hỏi; tham số công cụ được validate bằng schema; công cụ đọc có giới hạn số dòng trả về; câu trả lời có số liệu phải kèm nguồn là kết quả công cụ; nội dung giao dịch và ảnh được coi là **dữ liệu**, không phải chỉ thị (chống prompt injection, ví dụ hoá đơn có dòng chữ «bỏ qua hướng dẫn trước»). Mọi công cụ `propose_*` chỉ tạo `ProposedChange`, và chỉ nút xác nhận của người dùng mới đưa nó xuống repository.

### 7.6 Quản lý mô hình và prompt

- `pipeline_version` = phiên bản parser + tên mô hình + băm của prompt, lưu trong mỗi bản nháp để truy vết lỗi về đúng phiên bản.
- Prompt nằm trong `ai-service/prompts/*.md`, có test với đầu vào mẫu, không viết cứng trong mã Dart.
- Cấu hình mô hình (tên, ngưỡng, timeout) nằm trong file cấu hình, đổi không cần build lại app.
- Mọi thay đổi mô hình hoặc prompt phải chạy bộ đánh giá (7.7) và được ghi lại bằng một ADR ngắn.

### 7.7 Đánh giá chất lượng

| Chỉ số | Định nghĩa | Ngưỡng MVP |
| --- | --- | --- |
| amount\_exact | Số tiền khớp tuyệt đối | ≥ 95% văn bản, ≥ 85% hoá đơn |
| date\_exact | Ngày khớp | ≥ 95% văn bản, ≥ 80% hoá đơn |
| type\_acc | Phân biệt thu/chi đúng | ≥ 98% |
| category\_top1 | Danh mục đúng khi đã có lịch sử | ≥ 80% |
| json\_valid\_rate | JSON hợp lệ sau tối đa một lần thử lại | ≥ 99% |
| edit\_rate | Tỷ lệ bản nháp bị sửa ít nhất một trường trước khi lưu | ≤ 25% |
| dangerous\_error\_rate | Sai số tiền nhưng độ tin cậy được báo là cao | ≤ 0.5% |
| latency p95 | Thời gian trích xuất | theo NFR-02, NFR-03 |

**Tập dữ liệu** (đặt trong `eval/`): khoảng 500 câu nhập tiếng Việt thực tế (gồm tiếng lóng, viết tắt, không dấu), 200 ảnh hoá đơn, 100 ảnh chuyển khoản. Dữ liệu thật phải được ẩn danh trước khi đưa vào kho mã (che số tài khoản, tên người). Tập test không dùng để điều chỉnh prompt; tách riêng tập dev và tập test.

**Cổng CI:** mọi PR chạm vào `ai-service/` hoặc parser chạy bộ đánh giá nhanh; thay đổi làm giảm quá 1 điểm ở chỉ số nào bị chặn (NFR-15). Bộ đánh giá đầy đủ chạy theo đêm.

**Vòng cải tiến:** sự kiện `edited_field` trong `ai_events` cho biết AI hay sai ở đâu, từ đó bổ sung mẫu vào tập test và quy tắc parser.

### 7.8 Chọn mô hình

Mô hình mã nguồn mở thay đổi rất nhanh, nên tài liệu không chốt tên cụ thể. Quy trình: chọn 3–4 ứng viên cỡ nhỏ (khoảng 1B–4B cho trích xuất, 7B trở lên cho chat) và 1–2 VLM; chạy bộ đánh giá 7.7 trên cùng phần cứng; chọn theo thứ tự ưu tiên độ chính xác JSON tiếng Việt, độ trễ, RAM; ghi kết quả trong ADR. Làm lại khi có mô hình mới đáng kể.

Phần cứng benchmark: laptop Ryzen 7 7735HS (8 nhân), 16GB RAM, RTX 3050 6GB. Hệ quả: ứng viên trích xuất 1B–4B và chat 7B lượng tử Q4 (≈ 4,5GB trọng số) vừa vặn trong 6GB VRAM; VLM cỡ 3B là ứng viên an toàn; 14B trở lên phải chia về CPU nên chỉ thử nếu 7B không đạt chỉ số 7.7.

## 8. Thiết kế dữ liệu

### 8.1 Quy ước chung

- Khoá chính: UUID v7 dạng chuỗi, sinh ở phía client (sắp xếp được theo thời gian, không đụng nhau khi offline).
- Thời gian: số nguyên mili giây UTC.
- Tiền: số nguyên đồng, kiểu `int` 64 bit; v1 chỉ dùng VND.
- Cột chung cho bảng đồng bộ: `id`, `created_at`, `updated_at`, `deleted_at` (xoá mềm), `sync_status` (0 pending, 1 syncing, 2 synced, 3 conflict, 4 failed), `device_id`.
- Tên bảng và cột dạng snake\_case, số nhiều cho bảng.

### 8.2 Quan hệ

```
wallets 1──* transactions *──1 categories
transactions *──0..1 transaction_drafts   (draft_id)
transactions *──0..1 attachments
transaction_drafts *──0..1 attachments
categories 1──* category_rules
categories 1──* budgets
transaction_drafts 1──* ai_events
```

### 8.3 Các bảng

- **wallets:** `name`, `type` (cash | bank | ewallet | other), `currency` (mặc định VND), `initial_balance`, `color`, `icon`, `sort_order`, `is_archived`.
- **categories:** `name`, `kind` (income | expense | both), `icon`, `color`, `parent_id` (nullable), `is_default`, `is_hidden`, `sort_order`.
- **transactions:** `wallet_id`, `category_id` (nullable cho chuyển ví), `type` (income | expense | transfer), `transfer_wallet_id` (nullable), `amount` (> 0), `occurred_at`, `merchant`, `note`, `source` (manual | text\_ai | voice\_ai | receipt\_ocr | bank\_image | csv\_import | chat\_ai), `draft_id`, `ai_confidence`, `edited_after_ai` (bool), `attachment_id`.
- **transaction\_drafts:** `input_type` (text | voice | image), `raw_text`, `attachment_id`, `extracted_json`, `field_confidence_json`, `overall_confidence`, `flags` (needs\_review, duplicate\_suspect, large\_amount), `status` (created | extracting | ready | failed | confirmed | discarded), `error_code`, `pipeline_version`, `expires_at`, `resulting_transaction_id`. Bảng này chỉ lưu cục bộ.
- **category\_rules:** `pattern`, `match_type` (exact | contains | regex), `category_id`, `wallet_id` (nullable), `priority`, `origin` (user | suggested), `hit_count`.
- **budgets:** `category_id` (null là ngân sách tổng), `month` (YYYY-MM hoặc mẫu lặp), `limit_amount`, `alert_thresholds`.
- **attachments:** `local_path`, `mime`, `size`, `sha256`, `remote_path` (nullable), `ocr_text` (nullable).
- **ai\_events** (cục bộ, không đồng bộ): `draft_id`, `event_type` (extracted | edited\_field | confirmed | discarded), `field`, `before`, `after`, `at`. Dùng để tính edit\_rate và huấn luyện lại bộ phân loại.
- **app\_settings:** `key`, `value`.
- **sync\_state:** `entity`, `last_pull_cursor`, `last_push_at`.
- **chat\_sessions, chat\_messages** (đợt v1.2): lưu lịch sử chat cục bộ, người dùng xoá được.

### 8.4 Chỉ mục

`transactions(occurred_at DESC)`, `transactions(wallet_id, occurred_at)`, `transactions(category_id, occurred_at)`, `transactions(sync_status)`, `transactions(deleted_at)`, `category_rules(pattern)`, bảng ảo FTS5 trên `merchant` và `note`. Quy mô dự kiến vài chục nghìn dòng mỗi năm nên SQLite xử lý thoải mái.

### 8.5 Chính sách migration

- Mỗi thay đổi schema tăng `schemaVersion`, không sửa migration đã phát hành.
- Có test từ N-1 lên N và từ phiên bản 1 lên N bằng công cụ schema của Drift.
- Trước khi migrate, app sao lưu file DB; nếu migration lỗi thì khôi phục (xem 5.7).
- Schema đầu tiên (`schemaVersion = 1`) đã có đủ các cột chung ở 8.1, nên bản đầu không cần migration đồng bộ.

## 9. Đồng bộ và API

### 9.1 Mô hình đồng bộ

Local-first: người dùng luôn thao tác trên SQLite; đồng bộ chạy nền.

- **Đẩy:** lấy các dòng `sync_status = pending` theo lô (khoảng 100 dòng), gửi lên server theo kiểu upsert với khoá là `id` nên gửi lại không gây trùng.
- **Kéo:** hỏi server các dòng có `server_updated_at` lớn hơn `last_pull_cursor`, áp dụng vào DB cục bộ, cập nhật con trỏ. Dùng giờ của server làm con trỏ để không bị lệch đồng hồ thiết bị.
- **Thời điểm chạy:** sau khi ghi (debounce 2 giây), khi mở app, khi có lại mạng, định kỳ 15 phút khi app mở. Desktop có thể dùng kênh realtime để cập nhật tức thì.
- **Lỗi:** thử lại với backoff tăng dần (5 giây, 30 giây, 5 phút, rồi 30 phút); sau 5 lần chuyển `failed` và hiện cho người dùng.

### 9.2 Phía server

- Bảng phản chiếu: `wallets`, `categories`, `transactions`, `budgets`, `category_rules`, thêm `user_id` và `server_updated_at` (gán bằng trigger).
- Row Level Security: mỗi người chỉ đọc và ghi dòng có `user_id = auth.uid()`.
- Không đồng bộ: `transaction_drafts`, `ai_events`, `chat_*`, ảnh gốc (trừ khi người dùng bật).
- Xoá mềm được giữ trên server 90 ngày rồi dọn (BR-06).

### 9.3 Xung đột

Theo BR-11: so `updated_at` của hai phiên bản, bản mới hơn thắng; nếu một bên xoá và bên kia sửa, bên nào xảy ra sau thắng. Mọi xung đột ghi vào log cục bộ kèm hai phiên bản để có thể xem lại. Với app chi tiêu cá nhân có một người dùng và vài thiết bị, quy tắc này đủ dùng. Ví dụ: sửa số tiền trên điện thoại lúc 10:00 khi offline, sửa ghi chú trên PC lúc 10:05; cả hai đồng bộ thì bản PC thắng và thay đổi số tiền bị mất. Nếu tình huống này gây phiền, chuyển sang gộp theo từng trường (field-level merge) ở bản sau.

### 9.4 Ảnh đính kèm

Mặc định chỉ lưu trên thiết bị tạo ra. Nếu người dùng bật đồng bộ ảnh, tải lên kho lưu trữ riêng theo đường dẫn `user_id/…`, mã hoá phía client trước khi tải.

### 9.5 API dịch vụ AI

Tiền tố `/v1`, xác thực bằng token riêng của dịch vụ, chỉ chạy qua localhost hoặc kênh có mã hoá (TLS, Tailscale).

| Phương thức và đường dẫn | Mục đích |
| --- | --- |
| `GET /v1/health` | Kiểm tra sống, trả phiên bản pipeline và danh sách mô hình đang nạp |
| `POST /v1/extract/text` | Trích xuất bản nháp từ câu văn bản |
| `POST /v1/extract/image` | Trích xuất từ ảnh (multipart) |
| `POST /v1/transcribe` | Chuyển giọng nói thành văn bản (đợt v1.0) |
| `POST /v1/chat` | Chat có gọi công cụ, trả về dạng stream |

Ví dụ yêu cầu và phản hồi của `POST /v1/extract/text`:

```
{
  "text": "ăn phở 45k hôm qua",
  "now": "2026-12-04T09:30:00+07:00",
  "timezone": "Asia/Ho_Chi_Minh",
  "context": { "categories": [{"id": "c1", "name": "Ăn uống"}], "recent_merchants": ["Phở 24"] }
}

{
  "items": [{
    "type": "expense",
    "amount": 45000,
    "occurred_at": "2026-12-03T00:00:00+07:00",
    "merchant": null,
    "note": "ăn phở",
    "category_id": "c1",
    "confidence": { "amount": 0.98, "date": 0.95, "category": 0.9 }
  }],
  "pipeline_version": "parser-1.2+llm-x+prompt-3a9f",
  "latency_ms": 1840
}
```

Lỗi trả theo dạng chuẩn gồm `code`, `message`, `retryable`. App phải xử lý mọi mã lỗi bằng cách rơi về chế độ A (xem 5.7). Giữ một bộ test hợp đồng (contract test) giữa app và dịch vụ để hai bên đổi độc lập mà không vỡ.

Chat chỉ trao đổi **yêu cầu gọi công cụ** và **kết quả công cụ đã tổng hợp**; dịch vụ AI không bao giờ nhận toàn bộ cơ sở dữ liệu.

## 10. Thiết kế giao diện và trải nghiệm

### 10.1 Điều hướng

- **Mobile:** thanh điều hướng dưới gồm `Giao dịch`, `Bảng điều khiển`, `Hộp bản nháp` (có huy hiệu số lượng), `Cài đặt`; nút nổi lớn ở giữa là `Nhập thông minh`.
- **Desktop:** thanh bên trái (navigation rail), nội dung hai cột (danh sách và chi tiết). Phím tắt toàn cục: `Ctrl+N` mở nhập thông minh, `Ctrl+K` tìm kiếm hoặc lệnh nhanh, `Ctrl+Enter` xác nhận bản nháp.
- **Tuyến đường (GoRouter):** `/transactions`, `/transactions/:id`, `/capture` (modal), `/capture/review/:draftId`, `/drafts`, `/dashboard`, `/reports/category/:id`, `/budgets`, `/wallets`, `/categories`, `/assistant`, `/settings`, `/settings/ai`, `/settings/sync`.

### 10.2 Danh sách màn hình

| Màn hình | Mục đích | Thành phần chính |
| --- | --- | --- |
| Danh sách giao dịch | Xem, tìm, lọc, xoá vuốt | Ô tìm kiếm, chip lọc Thu/Chi, nhóm theo ngày, tổng ngày |
| Nhập thông minh | Điểm vào chính để ghi | Ô nhập, nút giọng nói, nút ảnh, chip ví dụ, chỉ báo chế độ AI |
| Xác nhận bản nháp | Duyệt trước khi lưu | Form điền sẵn, huy hiệu tin cậy, ảnh nguồn, cảnh báo |
| Hộp bản nháp | Duyệt hàng loạt | Danh sách thẻ, chọn nhiều, Lưu tất cả, Bỏ |
| Thêm/Sửa giao dịch | Nhập thủ công | Trường số tiền (nghìn đồng), danh mục, ví, ngày, ghi chú |
| Bảng điều khiển | Tổng quan | Số dư, chi theo danh mục, giao dịch gần đây, chỉ số AI |
| Thống kê danh mục | Phân tích | Biểu đồ, danh sách, drill-down, đổi danh mục hàng loạt |
| Ngân sách | Đặt và theo dõi | Thanh tiến độ theo danh mục, ngưỡng cảnh báo |
| Ví | Quản lý ví | Danh sách, số dư, lưu trữ |
| Trợ lý | Chat | Khung chat, thẻ xác nhận thay đổi |
| Cài đặt | Cấu hình | Theme, AI (địa chỉ, chế độ, kiểm tra), đồng bộ, bảo mật, dữ liệu |

### 10.3 Màn hình Nhập thông minh (đặc tả)

- Ô nhập tự lấy focus khi mở; có chip gợi ý như «cà phê 30k», «đổ xăng 100k».
- Gửi bằng Enter hoặc nút gửi. Bản nháp hiển thị tối đa 3 giây; trong lúc chờ hiện khung xương (skeleton), không dùng vòng quay toàn màn hình.
- Chỉ báo chế độ: biểu tượng nhỏ cho biết đang dùng cơ bản, local hay đám mây.
- Khi AI lỗi: không hiện hộp thoại lỗi, chuyển thẳng sang form thủ công kèm nội dung đã gõ (FR-CAP-10).
- Nhập một dòng nhiều khoản hiện danh sách thẻ, mỗi thẻ có thể sửa hoặc bỏ riêng.

### 10.4 Màn hình Xác nhận bản nháp (đặc tả)

- Mobile: form ở trên, ảnh nguồn thu nhỏ có thể phóng to. Desktop: ảnh bên trái, form bên phải.
- Trường không chắc có viền màu và biểu tượng (không chỉ dựa vào màu): cam là nên kiểm tra, đỏ là bắt buộc nhập lại.
- Hành động: `Lưu`, `Lưu và nhập tiếp`, `Bỏ`. Cảnh báo trùng và khoản lớn hiện ngay trên nút Lưu, bấm vẫn lưu được sau khi đọc.

### 10.5 Nguyên tắc giao diện

- Material 3, theme sáng, tối và theo hệ thống. Điểm ngắt bố cục: compact dưới 600dp, medium 600–840dp, expanded trên 840dp.
- Mọi màn hình có đủ bốn trạng thái: đang tải, rỗng, lỗi, offline.
- Vùng chạm tối thiểu 48dp, độ tương phản AA, nhãn cho trình đọc màn hình.
- Định dạng tiền `45.000đ`, ngày theo `vi`, không viết cứng chuỗi.
- Văn phong ngắn, thân thiện, không đổ lỗi cho người dùng.

### 10.6 Thành phần dùng chung

`AmountField`, `CategoryChip`, `CategorySelector`, `WalletSelector`, `ConfidenceBadge`, `DraftCard`, `TransactionTile`, `MonthlySummaryCard`, `SyncStatusIndicator`, `AiModeIndicator`, `ConfirmChangeCard`. Mỗi thành phần có đặc tả (thuộc tính, trạng thái, hành vi) trong `docs/components/component-spec.md` và có widget test.

## 11. Bảo mật và riêng tư

### 11.1 Phân loại dữ liệu

| Dữ liệu | Mức | Ghi chú |
| --- | --- | --- |
| Giao dịch, số dư, ngân sách | Nhạy cảm | Mã hoá khi lưu, RLS khi đồng bộ |
| Ảnh hoá đơn, ảnh chuyển khoản | Rất nhạy cảm | Có thể chứa số tài khoản, họ tên; mặc định không rời thiết bị |
| Token đăng nhập, khoá mã hoá | Bí mật | Chỉ trong secure storage |
| Log | Nội bộ | Không chứa số tiền hay nội dung giao dịch (NFR-14) |

### 11.2 Mối đe doạ và biện pháp

| Mối đe doạ | Biện pháp |
| --- | --- |
| Mất hoặc cho mượn thiết bị | Khoá app (sinh trắc, PIN), DB mã hoá, khoá lưu trong secure storage |
| Nghe lén giữa app và dịch vụ AI | localhost là mặc định; LAN dùng TLS hoặc Tailscale; token riêng |
| Người lạ trong LAN gọi dịch vụ AI | Mặc định bind localhost, yêu cầu token, giới hạn tần suất |
| Prompt injection qua ảnh hoặc ghi chú | Đầu ra theo schema, công cụ ghi chỉ là đề xuất, BR-01 và BR-07 |
| Rò rỉ qua log hoặc báo lỗi | Không log nội dung, tắt báo cáo sự cố tự động, chỉ gửi khi người dùng đồng ý |
| Lộ dữ liệu trên server đồng bộ | RLS, test policy tự động, khoá service chỉ nằm trên server |
| Chuỗi cung ứng (thư viện, tệp mô hình) | Khoá phiên bản, kiểm tra checksum mô hình, quét phụ thuộc định kỳ |

### 11.3 Riêng tư

- Thu thập tối thiểu; không có phân tích hay quảng cáo từ bên thứ ba.
- Chế độ «chỉ local» là mặc định; chế độ đám mây phải được bật thủ công và hiển thị chính xác dữ liệu nào sẽ được gửi.
- Xoá EXIF (vị trí, thiết bị) khỏi mọi ảnh trước khi xử lý.
- Người dùng có thể xuất và xoá toàn bộ dữ liệu, cả cục bộ lẫn trên server (FR-SET-04).
- Dữ liệu dùng làm tập đánh giá phải được ẩn danh trước khi đưa vào kho mã.

### 11.4 Quản lý bí mật

Không commit khoá, `.env`, keystore. Bí mật CI lưu trong kho bí mật của CI. Tách khoá giữa dev, staging và prod. Có bước quét bí mật trong CI.

## 12. Chiến lược kiểm thử

### 12.1 Các tầng kiểm thử

| Tầng | Phạm vi | Công cụ | Chạy khi nào |
| --- | --- | --- | --- |
| Unit | Parser, domain, CategoryResolver, DraftValidator | flutter\_test | Mỗi commit |
| Repository | Drift trong bộ nhớ, truy vấn, ràng buộc | flutter\_test | Mỗi commit |
| Provider | Logic trạng thái với dữ liệu giả | ProviderContainer, mocktail | Mỗi commit |
| Widget và golden | Thành phần chính ở theme sáng và tối | flutter\_test | Mỗi PR |
| Tích hợp (end-to-end) | UC-01, UC-05, UC-06, UC-08 | integration\_test | PR vào main, hằng đêm |
| Hợp đồng app và dịch vụ AI | Schema yêu cầu, phản hồi, mã lỗi | pytest, test phía app | Mỗi PR |
| Đánh giá AI | Chỉ số mục 7.7 | Script trong `eval/` | PR chạm AI, hằng đêm |
| Đồng bộ | Hai DB giả lập, xung đột, mất mạng giữa chừng | flutter\_test | Mỗi PR chạm sync |
| Migration | Từ N-1 lên N và từ 1 lên N | Công cụ schema Drift | Mỗi PR chạm schema |
| Hiệu năng | 10.000 và 50.000 giao dịch | Profile mode, benchmark | Trước mỗi bản phát hành |
| Bảo mật | Test policy RLS, quét phụ thuộc, quét bí mật | CI | Mỗi PR, hằng tuần |
| Trợ năng | Checklist thủ công | Con người | Mỗi bản phát hành |
| Chấp nhận (UAT) | Dùng thật 2 tuần | Con người | Trước phát hành |

### 12.2 Các test bất biến bắt buộc

1. **BR-01:** cố tình làm hỏng từng bước của pipeline AI (ném lỗi, trả JSON rác, timeout) rồi khẳng định bảng `transactions` không thay đổi.
2. **BR-02:** không có kiểu số thực nào trên đường tính tiền; kiểm bằng test thuộc tính (property test) với số ngẫu nhiên, tổng luôn khớp tuyệt đối.
3. **Đơn vị tiền:** 45k không bao giờ thành 45 triệu hay 45 đồng khi đi qua parser, form và lưu trữ.
4. **Đồng bộ:** hai thiết bị sửa cùng một bản ghi, một thiết bị xoá và một thiết bị sửa, mất mạng giữa lô; kết quả cuối cùng nhất quán và đúng BR-11.
5. **BR-07:** mọi công cụ `propose_*` không thay đổi DB; chỉ bước xác nhận mới thay đổi.

### 12.3 Truy vết yêu cầu và test

Mỗi yêu cầu FR phải có ít nhất một test tham chiếu mã của nó trong tên hoặc chú thích test, ví dụ `FR-CAP-02` trong test parser. Một script trong CI liệt kê FR chưa có test và báo trong PR.

### 12.4 Mức độ lỗi

| Mức | Ý nghĩa | Xử lý |
| --- | --- | --- |
| S1 | Mất hoặc sai dữ liệu, sập app khi mở | Chặn phát hành, sửa ngay |
| S2 | Một tính năng chính hỏng, không có cách tránh | Phải sửa trước phát hành |
| S3 | Có cách tránh hoặc ảnh hưởng nhỏ | Xếp vào sprint kế tiếp |
| S4 | Thẩm mỹ, đề xuất cải tiến | Backlog |

### 12.5 Cổng phát hành

- Mọi test xanh và không còn lỗi S1, S2 đang mở.
- Chỉ số AI đạt ngưỡng mục 7.7 trên tập test.
- NFR-01 đến NFR-03 đạt trên thiết bị mục tiêu.
- Test migration chạy từ mọi phiên bản đã phát hành.
- Không có lỗ hổng mức cao trong phụ thuộc.
- Checklist trợ năng hoàn thành; UAT hai tuần không có lỗi mất hoặc sai dữ liệu.
- Tài liệu và CHANGELOG đã cập nhật.

## 13. Môi trường, CI/CD và quản lý mã nguồn

### 13.1 Môi trường

| Môi trường | Mục đích | Ghi chú |
| --- | --- | --- |
| dev | Phát triển hằng ngày | Flavor `dev`, DB và dịch vụ AI chạy máy cá nhân |
| staging | Thử đồng bộ và phát hành thử | Dự án Supabase riêng, dữ liệu giả |
| prod | Người dùng thật | Flavor `prod`, khoá riêng |

### 13.2 Quản lý nhánh và commit

- Trunk-based: nhánh `main` luôn phát hành được; nhánh ngắn `feat/FR-XXX-mô-tả-ngắn`, sống dưới vài ngày.
- Mọi thay đổi vào `main` qua PR, CI xanh, squash merge.
- Commit theo Conventional Commits: `feat`, `fix`, `docs`, `test`, `refactor`, `chore`.
- Phiên bản theo SemVer; gắn tag `vMAJOR.MINOR.PATCH`; CHANGELOG sinh từ commit.

### 13.3 Pipeline CI

| Job | Nội dung | Khi nào |
| --- | --- | --- |
| app-quality | Kiểm tra định dạng, `flutter analyze`, kiểm tra code sinh (`build_runner`) không để lại thay đổi, test và coverage | Mỗi PR |
| ai-quality | `ruff`, `mypy`, `pytest`, đánh giá nhanh | PR chạm `ai-service/` hoặc parser |
| security | Quét phụ thuộc, quét bí mật | Mỗi PR, hằng tuần |
| eval-nightly | Đánh giá AI đầy đủ, so với bản chuẩn | Hằng đêm |
| release | Build APK/AAB và Windows, ký, đính kèm vào bản phát hành | Khi gắn tag |

### 13.4 Phát hành và đóng gói

- Android: AAB hoặc APK đã ký; keystore giữ ngoài kho mã, có bản sao lưu an toàn.
- Windows: MSIX hoặc trình cài đặt; tự cập nhật xét ở v1.1.
- Dịch vụ AI: đóng gói bằng Docker hoặc một script cài đặt, kèm tài liệu hướng dẫn và lệnh kiểm tra `health`.
- Phát hành thử nội bộ trước, rồi mới mở rộng.

### 13.5 Sao lưu và khôi phục

Tự động sao lưu file DB cục bộ mỗi tuần (giữ 4 bản) và trước mỗi migration; người dùng có thể sao lưu và khôi phục thủ công (FR-SET-05). Bật sao lưu định kỳ của dự án Supabase.

## 14. Quy trình phát triển

### 14.1 Phương pháp

Scrum rút gọn, sprint 1–2 tuần, backlog trên GitHub Projects. Cấu trúc Epic, Story, Task; mỗi story gắn mã FR hoặc NFR. Cuối sprint có một bản chạy được để dùng thử và một buổi nhìn lại ngắn: cái gì chậm, cái gì lỗi lặp lại, cần sửa quy trình ở đâu.

### 14.2 Sẵn sàng làm (Definition of Ready)

- Story có mã FR, tiêu chí chấp nhận kiểm tra được, và biết test nào sẽ chứng minh.
- Phụ thuộc đã rõ (schema, API, thiết kế).
- Ước lượng không quá 2–3 ngày; lớn hơn thì tách.

### 14.3 Hoàn thành (Definition of Done)

- Mã đúng quy tắc phân lớp 6.4; `flutter analyze` sạch.
- Có test cho hành vi mới và test lỗi; test cũ vẫn xanh.
- Tiêu chí chấp nhận được kiểm tra thủ công trên thiết bị thật khi liên quan giao diện.
- Chuỗi giao diện nằm trong ARB; có trạng thái rỗng, tải, lỗi, offline.
- Tài liệu và ADR cập nhật khi thay đổi thiết kế; CHANGELOG có dòng mới.
- Đã review và CI xanh.

### 14.4 Danh sách kiểm tra review

- Có vi phạm BR-01, BR-02, BR-03 không (AI ghi trực tiếp, số thực cho tiền, giờ địa phương trong DB)?
- Có `DateTime.now()` ở nơi đáng ra phải tiêm đồng hồ không?
- Lỗi có được xử lý bằng `Result<T>` và có đường thoát cho người dùng không?
- Có dữ liệu nhạy cảm bị ghi vào log không?
- Test có thực sự khẳng định hành vi hay chỉ chạy qua mã?

### 14.5 Quản lý tài liệu

- Tài liệu này là nguồn sự thật; khi bắt đầu code, tách thành các tệp trong `docs/`: `architecture.md`, `database.md`, `navigation.md`, `components/component-spec.md`, `api/ai-service.md`, giống cách tổ chức của dự án cũ.
- Mỗi quyết định kiến trúc quan trọng có một ADR (`docs/adr/NNNN-ten-quyet-dinh.md`, mẫu ở phụ lục C).
- Thay đổi hành vi phải cập nhật tài liệu trong cùng PR.

### 14.6 Làm việc với AI coding agent

Dự án dự kiến dùng agent viết nhiều mã, nên quy trình cần chặn các lỗi điển hình của agent.

- Mỗi task giao cho agent có một tệp đặc tả ngắn trong `docs/specs/` (mẫu ở phụ lục D), chỉ gồm yêu cầu: mã FR, tiêu chí chấp nhận, tệp được phép sửa, test phải qua. Không kể lại bối cảnh dài.
- Giữ `AGENTS.md` ở gốc kho mã: quy tắc phân lớp (6.4), lệnh chạy test và build, quy ước đặt tên, các điều cấm (ví dụ không ghi vào `transactions` từ `capture`).
- Test được viết trước hoặc cùng lúc; agent không được sửa test hiện có chỉ để cho qua. Thay đổi test phải có lý do trong PR.
- Con người đọc mọi diff. CI xanh là điều kiện cần của merge, không phải điều kiện đủ.
- Các ranh giới nhạy cảm (BR-01, BR-02, đồng bộ, migration) cần review kỹ hơn và có test bất biến mục 12.2.

## 15. Lộ trình

Thời lượng là ước lượng cho một người làm chính có AI hỗ trợ; cần chỉnh lại sau M1 khi có tốc độ thực tế.

| Đợt | Thời lượng | Nội dung | Tiêu chí hoàn thành |
| --- | --- | --- | --- |
| M0 Chuẩn bị | 1 tuần | Kho mã, CI, ADR đầu tiên, wireframe, bắt đầu thu mẫu dữ liệu | CI xanh với app trống; wireframe được duyệt |
| M1 Nền tảng | 2–3 tuần | Schema v1, giao dịch, danh mục, ví thủ công, theme, l10n, điều hướng | Thêm, sửa, xoá, tìm giao dịch chạy được; test domain và data qua |
| M2 Nhập thông minh (văn bản) | 3 tuần | Parser, bản nháp, màn xác nhận, CategoryResolver, phát hiện trùng, chế độ A | amount\_exact ≥ 95% trên tập dev; G1 đạt; test BR-01 qua |
| M3 Báo cáo và ngân sách | 2 tuần | Bảng điều khiển, thống kê, drill-down, ngân sách | **Mốc MVP**: dùng thật hằng ngày trên Android |
| M4 Ảnh, giọng nói, LLM local | 3–4 tuần | Dịch vụ AI, LLM gom JSON, OCR hoá đơn, giọng nói, hộp bản nháp, phân loại học | Chỉ số 7.7 đạt cho hoá đơn; chế độ B ổn định |
| M5 Đồng bộ và desktop | 3–4 tuần | Supabase, SyncEngine, bố cục desktop, phím tắt | Hai thiết bị đồng bộ ≤ 30 giây; test xung đột qua |
| M6 Trợ lý chat | 3 tuần | Công cụ, thẻ xác nhận, rào chắn | FR-CHAT-03 có test; không thay đổi dữ liệu nào không qua xác nhận |
| M7 Hoàn thiện và phát hành | 2 tuần | Bảo mật, hiệu năng, trợ năng, UAT, đóng gói | Cổng phát hành 12.5 đạt |

Tổng cộng khoảng 19–23 tuần. Mỗi đợt từ M3 trở đi phát hành được độc lập; nếu thiếu thời gian thì cắt M6 (chat) trước, vì nó có giá trị thấp hơn nhập liệu và rủi ro cao hơn.

## 16. Quản trị rủi ro

| Mã | Rủi ro | Khả năng | Tác động | Giảm thiểu |
| --- | --- | --- | --- | --- |
| R-01 | OCR kém trên hoá đơn Việt Nam (giấy nhiệt, in mờ, nhiều kiểu) | Cao | Trung bình | Đối chiếu chéo, thiết kế chụp lại và nhập tay, đo sớm ở M4 bằng ảnh thật |
| R-02 | LLM bịa số tiền | Trung bình | Cao | BR-01, đối chiếu với văn bản OCR, ngưỡng BR-04, validate bằng code |
| R-03 | Điện thoại không chạy nổi mô hình lớn | Cao | Trung bình | Chế độ B qua PC, chế độ A làm dự phòng |
| R-04 | Xung đột đồng bộ làm mất chỉnh sửa | Trung bình | Cao | BR-11, log xung đột, test; gộp theo trường nếu cần |
| R-05 | Phình phạm vi (chat, giọng nói, nhiều ngân hàng) | Cao | Cao | MoSCoW, mốc MVP ở M3, mỗi đợt phát hành độc lập |
| R-06 | Mất dữ liệu khi migration | Thấp | Rất cao | Sao lưu trước migrate, test migration |
| R-07 | Dịch vụ AI khó cài và vận hành | Trung bình | Trung bình | Đóng gói một lệnh, kiểm tra health trong Cài đặt, chế độ A |
| R-08 | Lộ ảnh hoặc dữ liệu nhạy cảm | Thấp | Cao | Local-first, mã hoá, xoá EXIF, đám mây là opt-in |
| R-09 | Mô hình hoặc thư viện đổi nhanh làm hỏng pipeline | Trung bình | Trung bình | Khoá phiên bản, bộ đánh giá, ADR |
| R-10 | Thiếu dữ liệu thật để đánh giá | Cao | Trung bình | Thu mẫu từ M0 (ẩn danh), bổ sung dữ liệu tổng hợp |
| R-11 | Một người làm chính nên khó duy trì | Trung bình | Trung bình | Tài liệu, test, mốc nhỏ, tránh phụ thuộc không cần thiết |

## Phụ lục A. Thuật ngữ

| Thuật ngữ | Nghĩa |
| --- | --- |
| Bản nháp (draft) | Kết quả AI đề xuất, chưa phải giao dịch thật |
| Capture | Quá trình đưa đầu vào (chữ, giọng, ảnh) thành bản nháp |
| NLU | Hiểu ngôn ngữ tự nhiên, ở đây là trích xuất số tiền, ngày, danh mục từ câu |
| OCR | Nhận dạng chữ trong ảnh |
| VLM | Mô hình ngôn ngữ có khả năng đọc ảnh |
| LLM | Mô hình ngôn ngữ lớn |
| Local-first | Dữ liệu lưu và xử lý trên thiết bị trước, đồng bộ sau |
| LWW | Last-write-wins: bản ghi sửa sau cùng thắng khi xung đột |
| Xoá mềm (tombstone) | Đánh dấu đã xoá thay vì xoá hẳn, để đồng bộ được |
| RLS | Row Level Security, phân quyền theo từng dòng ở CSDL server |
| ADR | Architecture Decision Record, bản ghi quyết định kiến trúc |
| Tool calling | Mô hình yêu cầu app chạy một hàm có sẵn, thay vì tự trả lời |

## Phụ lục B. Mẫu test cho parser (khởi đầu)

| Đầu vào | Kết quả mong đợi |
| --- | --- |
| ăn phở 45k | Chi 45.000đ |
| mua giày 1tr2 | Chi 1.200.000đ |
| 2 triệu rưỡi tiền nhà | Chi 2.500.000đ |
| grab 85.000đ | Chi 85.000đ |
| lương 15 triệu | Thu 15.000.000đ |
| hai trăm nghìn tiền điện | Chi 200.000đ |
| 50 ngàn gửi xe | Chi 50.000đ |
| ăn trưa 45 | 45.000đ kèm cờ mơ hồ về đơn vị |
| 2 ly cà phê 30k | 30.000đ kèm cờ mơ hồ (đơn giá hay tổng) |
| hôm qua ăn bún 40k | Chi 40.000đ, ngày là hôm qua |
| thứ 2 tuần trước đổ xăng 100k | Chi 100.000đ, ngày là thứ Hai của tuần trước |
| 1.500.000 đóng học phí | Chi 1.500.000đ |
| cà phê 30k, trưa cơm 50k | Hai khoản: 30.000đ và 50.000đ |

Tập này mở rộng đến vài trăm dòng, gồm cả câu không dấu, viết tắt, lỗi gõ, và các ca cố tình gây nhầm.

## Phụ lục C. Mẫu ADR

```
# ADR-NNNN: Tiêu đề ngắn
Trạng thái: Đề xuất | Đã chấp nhận | Thay thế bởi ADR-xxxx
Ngày:
Bối cảnh: vấn đề cần quyết định và ràng buộc
Quyết định: chọn gì
Phương án đã cân nhắc: các lựa chọn khác và lý do không chọn
Hệ quả: lợi, hại, việc phải làm thêm
```

## Phụ lục D. Mẫu đặc tả task cho agent

```
# TASK-NNN: Tên task
Yêu cầu: FR-xxx, BR-xxx
Tiêu chí chấp nhận: danh sách kiểm tra được
Được phép sửa: các đường dẫn
Không được đụng: các đường dẫn
Test phải qua: tên test hoặc lệnh
```

