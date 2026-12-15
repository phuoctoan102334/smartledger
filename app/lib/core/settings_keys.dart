/// Key của bảng `app_settings` — khai báo một lần cho cả UI lẫn Data layer
/// để không bị lệch giá trị (I9).
library;

/// BR-13: `1` = giữ ảnh hoá đơn sau khi xác nhận; vắng mặt / `0` = xoá ảnh
/// (mặc định). Người dùng đổi được ở Settings.
const kKeepReceiptImageAfterConfirmKey = 'receipt.keep_after_confirm';
