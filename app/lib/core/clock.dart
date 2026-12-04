/// Đồng hồ tiêm vào (§6.4 luật 6): parser, use case và repository không gọi
/// `DateTime.now()` trực tiếp để test giả lập được thời gian.
abstract interface class Clock {
  /// Thời gian hiện tại — nơi lưu DB quy về UTC (BR-03).
  DateTime now();
}

/// Đồng hồ hệ thống, dùng ngoài test.
class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}
