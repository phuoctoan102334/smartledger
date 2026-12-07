/// Cài đặt chế độ AI (FR-SET-02) — Dart thuần, không Flutter/Drift/dio.
///
/// Token chỉ là giá trị tạm trên đường đi tới [TokenStore]; repository không
/// bao giờ ghi nó vào bảng `app_settings` (NFR-07).
///
/// [TokenStore]: ai_settings_repository.dart cùng thư mục.
enum AiMode { a, b }

/// Lý do URL bị từ chối — UI dịch sang chuỗi địa phương hoá.
enum AiUrlProblem { empty, scheme, host }

/// Cài đặt bất biến cho hai chế độ A (regex trên máy) và B (dịch vụ AI).
class AiSettings {
  const AiSettings({
    required this.mode,
    required this.baseUrl,
    required this.token,
  });

  static const String defaultBaseUrl = 'http://127.0.0.1:8000';

  static const AiSettings defaults = AiSettings(
    mode: AiMode.a,
    baseUrl: defaultBaseUrl,
    token: '',
  );

  final AiMode mode;
  final String baseUrl;
  final String token;

  AiSettings copyWith({AiMode? mode, String? baseUrl, String? token}) =>
      AiSettings(
        mode: mode ?? this.mode,
        baseUrl: baseUrl ?? this.baseUrl,
        token: token ?? this.token,
      );

  /// Chỉ chấp nhận http/https có host — ftp, rỗng, "not-a-url" bị từ chối.
  static AiUrlProblem? validateBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return AiUrlProblem.empty;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return AiUrlProblem.host;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') return AiUrlProblem.scheme;
    if (uri.host.isEmpty) return AiUrlProblem.host;
    return null;
  }

  /// Bỏ khoảng trắng và dấu `/` thừa ở cuối để khớp `AiClient`.
  static String normalizeBaseUrl(String raw) =>
      raw.trim().replaceFirst(RegExp(r'/+$'), '');

  /// `tryParse` để URL đang gõ dở (hoặc giá trị hỏng trong DB) không làm crash UI.
  Uri get _uri => Uri.tryParse(baseUrl) ?? Uri();

  /// IPv6 dạng `[::1]` trả về kèm ngoặc — bỏ để so sánh.
  String get _host => _uri.host.toLowerCase().replaceAll(RegExp(r'[\[\]]'), '');

  bool get isLoopback => switch (_host) {
    'localhost' || '127.0.0.1' || '::1' => true,
    _ => false,
  };

  /// RFC1918, link-local và `*.local`; loopback không tính là LAN.
  bool get isPrivateHost {
    if (isLoopback) return false;
    if (_host.endsWith('.local')) return true;
    final parts = _host.split('.');
    if (parts.length != 4) return false;
    final bytes = [for (final part in parts) int.tryParse(part)];
    if (bytes.any((b) => b == null || b < 0 || b > 255)) return false;
    final a = bytes[0]!;
    final b = bytes[1]!;
    return a == 10 ||
        (a == 172 && b >= 16 && b <= 31) ||
        (a == 192 && b == 168) ||
        (a == 169 && b == 254);
  }

  /// HTTP tới host không loopback (LAN hoặc public) là plaintext — cần cảnh báo.
  bool get warnsPlaintextLan =>
      mode == AiMode.b && _uri.scheme == 'http' && !isLoopback;
}
