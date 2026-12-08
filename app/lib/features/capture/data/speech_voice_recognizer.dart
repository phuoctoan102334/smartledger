// Bọc plugin speech_to_text — domain không biết plugin tồn tại (§6.4 luật 1).
// Không có plugin / bị từ chối quyền → Failure, KHÔNG ném exception lên UI.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/voice_recognizer.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class SpeechVoiceRecognizer implements VoiceRecognizer {
  SpeechVoiceRecognizer([stt.SpeechToText? plugin])
    : _speech = plugin ?? stt.SpeechToText();

  final stt.SpeechToText _speech;
  StreamController<Result<String>>? _controller;
  bool _initialized = false;
  bool _listening = false;

  /// Windows/không có engine nhận dạng → nút mic bị khoá, không gọi plugin.
  @override
  bool get available {
    if (kIsWeb) return false;
    return Platform.isAndroid || Platform.isIOS;
  }

  @override
  bool get isListening => _listening;

  Future<void> _initialize() async {
    if (_initialized) return;
    try {
      _initialized = await _speech.initialize(
        onError: (error) => _fail(_mapError(error.errorMsg)),
        onStatus: (status) {
          if (status == stt.SpeechToText.doneStatus ||
              status == stt.SpeechToText.notListeningStatus) {
            _listening = false;
            _close();
          }
        },
      );
    } on MissingPluginException catch (_) {
      _initialized = false;
    } catch (_) {
      _initialized = false;
    }
  }

  @override
  Stream<Result<String>> start({String locale = 'vi_VN'}) {
    final controller = StreamController<Result<String>>.broadcast();
    _controller = controller;
    _listening = true;
    unawaited(_begin(locale, controller));
    return controller.stream;
  }

  Future<void> _begin(
    String locale,
    StreamController<Result<String>> out,
  ) async {
    if (!available) {
      _emit(out, const Failure<String>(VoiceFailure.unavailable));
      return;
    }
    await _initialize();
    if (!_initialized) {
      _emit(out, const Failure<String>(VoiceFailure.unavailable));
      return;
    }
    final permitted = await _speech.hasPermission.onError(
      (Object error, StackTrace stack) => false,
    );
    if (!permitted) {
      _emit(out, const Failure<String>(VoiceFailure.permissionDenied));
      return;
    }
    try {
      await _speech.listen(
        listenOptions: stt.SpeechListenOptions(
          localeId: locale,
          partialResults: true,
          cancelOnError: true,
        ),
        onResult: (result) {
          final words = result.recognizedWords.trim();
          if (words.isNotEmpty) _emit(out, Success<String>(words));
        },
      );
    } catch (_) {
      _emit(out, const Failure<String>(VoiceFailure.error));
    }
  }

  @override
  Future<void> stop() async {
    _listening = false;
    try {
      await _speech.stop();
    } catch (_) {
      // Dừng mic là best-effort — không làm fail giao dịch đang nhập.
    }
    _close();
  }

  @override
  void dispose() {
    unawaited(_speech.cancel());
    _close();
  }

  String _mapError(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('permission')) return VoiceFailure.permissionDenied;
    return VoiceFailure.error;
  }

  void _fail(String code) {
    final controller = _controller;
    if (controller != null && !controller.isClosed) {
      _emit(controller, Failure<String>(code));
    }
  }

  void _emit(StreamController<Result<String>> out, Result<String> event) {
    if (!out.isClosed) out.add(event);
  }

  void _close() {
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
  }
}
