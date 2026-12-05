import 'package:flutter/material.dart';

/// Chủ đề Material 3 (§10.5) — app chọn Sáng/Tối/Hệ thống ở cài đặt (M2+),
/// mặc định theo hệ điều hành.
abstract final class AppTheme {
  /// Xanh teal đậm — tương phản AA trên nền sáng/tối.
  static const Color seed = Color(0xFF00695C);

  static ThemeData get light => _base(Brightness.light);

  static ThemeData get dark => _base(Brightness.dark);

  static ThemeData _base(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        isDense: true,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
      visualDensity: VisualDensity.adaptivePlatformDensity,
    );
  }
}
