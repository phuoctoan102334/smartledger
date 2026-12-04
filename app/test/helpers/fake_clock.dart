import 'package:smartledger/core/clock.dart';

/// Đồng hồ giả cho test — chỉnh giờ bằng [advance] (§6.4 luật 6: không gọi
/// `DateTime.now()` trong repository/use case).
class FakeClock implements Clock {
  FakeClock(this._now);

  DateTime _now;

  @override
  DateTime now() => _now;

  void advance(Duration d) => _now = _now.add(d);
}
