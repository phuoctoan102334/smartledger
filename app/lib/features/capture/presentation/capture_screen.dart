import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/core/widgets/ai_mode_indicator.dart';
import 'package:smartledger/features/capture/domain/image_picker_service.dart';
import 'package:smartledger/features/capture/domain/voice_recognizer.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Màn Nhập thông minh §10.3 — một ô nhập, gửi bằng Enter, skeleton trong lúc
/// chờ, chỉ báo A/B trung thực. Mọi kết quả là bản nháp (BR-01), không ghi DB.
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  StreamSubscription<Result<String>>? _voiceSub;
  bool _busy = false;
  bool _listening = false;
  DraftInputType _inputType = DraftInputType.text;

  @override
  void dispose() {
    _voiceSub?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final recognizer = ref.read(voiceRecognizerProvider);
    if (recognizer.isListening) await recognizer.stop();
    final result = await ref
        .read(aiCaptureProvider)
        .call(text, inputType: _inputType);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _listening = false;
      _inputType = DraftInputType.text;
    });
    // ScaffoldMessenger sống ở gốc MaterialApp, không bị mất khi đổi route.
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    switch (result) {
      case Success(:final value):
        context.go('/capture/review/${value.id}');
        // FR-CAP-10: fallback là snackbar nhẹ, không hộp thoại lỗi.
        if (value.flags.contains('ai_fallback')) {
          messenger.showSnackBar(SnackBar(content: Text(l10n.captureFallback)));
        }
      case Failure(:final message):
        // FR-CAP-10: lỗi parser → form thủ công kèm nội dung gốc.
        context.go('/transactions/new', extra: text);
        messenger.showSnackBar(
          SnackBar(content: Text(message ?? l10n.captureError)),
        );
    }
  }

  Future<void> _pickImage(ImagePickSource source) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final picked = await ref.read(imagePickerServiceProvider).pick(source);
    if (!mounted) return;
    if (picked == null) {
      setState(() => _busy = false);
      return; // Người dùng huỷ chọn ảnh.
    }
    if (picked case Failure(:final message)) {
      setState(() => _busy = false);
      messenger.showSnackBar(
        SnackBar(content: Text(message ?? l10n.captureError)),
      );
      return;
    }
    final image = (picked as Success<PickedImage>).value;
    final result = await ref
        .read(imageCaptureProvider)
        .call(image, timezone: DateTime.now().timeZoneName);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(:final value):
        context.go('/capture/review/${value.id}');
      case Failure(:final code, :final message):
        if (code == FailureCode.imageUnreadable) {
          _showImageRetry(l10n);
        } else {
          messenger.showSnackBar(
            SnackBar(content: Text(message ?? l10n.captureError)),
          );
        }
    }
  }

  void _showImageRetry(AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.captureImageUnreadable),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _pickImage(ImagePickSource.camera);
            },
            child: Text(l10n.captureImageRetry),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _focusNode.requestFocus();
            },
            child: Text(l10n.captureImageManual),
          ),
        ],
      ),
    );
  }

  void _voiceFailure(String code) {
    _voiceSub?.cancel();
    if (!mounted) return;
    setState(() => _listening = false);
    final l10n = AppLocalizations.of(context);
    final message = switch (code) {
      VoiceFailure.permissionDenied => l10n.captureVoiceDenied,
      VoiceFailure.unavailable => l10n.captureVoiceUnavailable,
      _ => l10n.captureVoiceError,
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
    _focusNode.requestFocus();
  }

  Future<void> _toggleVoice() async {
    final recognizer = ref.read(voiceRecognizerProvider);
    if (!recognizer.available) return;
    if (recognizer.isListening) {
      await recognizer.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    setState(() => _listening = true);
    _voiceSub?.cancel();
    _voiceSub = recognizer
        .start(locale: 'vi_VN')
        .listen(
          (event) {
            if (!mounted) return;
            switch (event) {
              case Success(:final value):
                setState(() {
                  _controller.text = value;
                  _inputType = DraftInputType.voice;
                });
              case Failure(:final code):
                _voiceFailure(code);
            }
          },
          onError: (_) => _voiceFailure(VoiceFailure.error),
          onDone: () {
            if (mounted) setState(() => _listening = false);
          },
        );
  }

  Widget _chip(String label, String text) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(label: Text(label), onPressed: () => _submit(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final mode = ref.watch(aiSettingsProvider).value?.mode ?? AiMode.a;
    final health = ref.watch(aiHealthProvider).value;
    final recognizer = ref.read(voiceRecognizerProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.captureTitle),
        actions: [
          AiModeIndicator(
            mode: mode,
            health: health,
            onTap: () => context.go('/settings/ai'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('capture-input'),
                      controller: _controller,
                      focusNode: _focusNode,
                      autofocus: true,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: l10n.captureHint,
                        prefixIcon: const Icon(Icons.edit_note),
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => _inputType = DraftInputType.text,
                      onSubmitted: _submit,
                    ),
                  ),
                  IconButton(
                    key: const Key('capture-voice'),
                    icon: Icon(_listening ? Icons.stop : Icons.mic),
                    tooltip: !recognizer.available
                        ? l10n.captureVoiceUnavailable
                        : _listening
                        ? l10n.captureVoiceStop
                        : l10n.captureVoice,
                    onPressed: recognizer.available ? _toggleVoice : null,
                  ),
                  if (Theme.of(context).platform ==
                          TargetPlatform.android ||
                      Theme.of(context).platform == TargetPlatform.iOS)
                    IconButton(
                      key: const Key('capture-camera'),
                      icon: const Icon(Icons.camera_alt),
                      tooltip: l10n.captureImage,
                      onPressed: _busy
                          ? null
                          : () => _pickImage(ImagePickSource.camera),
                    ),
                  IconButton(
                    key: const Key('capture-gallery'),
                    icon: const Icon(Icons.photo_library),
                    tooltip: l10n.captureGallery,
                    onPressed: _busy
                        ? null
                        : () => _pickImage(ImagePickSource.gallery),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _chip(l10n.captureSuggestCoffee, 'cà phê 30k'),
                  _chip(l10n.captureSuggestFuel, 'đổ xăng 100k'),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('capture-send'),
                onPressed: _busy ? null : () => _submit(_controller.text),
                icon: const Icon(Icons.send),
                label: Text(l10n.captureSend),
              ),
              if (_busy) ...[
                const SizedBox(height: 24),
                Wrap(
                  key: const Key('capture-loading'),
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Text(l10n.captureParsing),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
