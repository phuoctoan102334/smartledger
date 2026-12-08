// Ranh giới nhận dạng giọng nói (FR-CAP-05) — Dart thuần, không plugin/Flutter.
// Mọi kết quả (kể cả lỗi quyền) đi qua Result; plugin chỉ nằm ở data layer.
import 'dart:async';

import 'package:smartledger/core/result.dart';

/// Mã lỗi riêng của mic — UI dịch thành hướng dẫn cụ thể (quyền vs. không hỗ trợ).
abstract final class VoiceFailure {
  static const permissionDenied = 'voicePermissionDenied';
  static const unavailable = 'voiceUnavailable';
  static const error = 'voiceError';
}

/// Phiên nghe phát ra từng đoạn text nhận được (partial/final).
abstract interface class VoiceRecognizer {
  /// Plugin có dùng được trên nền tảng hiện tại không (Windows → false).
  bool get available;

  bool get isListening;

  Stream<Result<String>> start({String locale = 'vi_VN'});

  Future<void> stop();

  void dispose();
}
