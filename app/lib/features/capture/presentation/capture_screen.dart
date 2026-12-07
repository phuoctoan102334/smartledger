import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Màn Nhập thông minh §10.3 — một ô nhập, gửi bằng Enter, skeleton trong lúc
/// chờ, chỉ báo chế độ A. Mọi kết quả là bản nháp (BR-01), không ghi DB.
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key});

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  final _controller = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit(String raw) async {
    final text = raw.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final result = await ref.read(parseCaptureProvider).call(text);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(:final value):
        context.go('/capture/review/${value.id}');
      case Failure(:final message):
        // FR-CAP-10: AI lỗi → form thủ công kèm nội dung gốc, không hộp thoại lỗi.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message ?? AppLocalizations.of(context).captureError),
          ),
        );
        context.go('/transactions/new', extra: text);
    }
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
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.captureTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              child: Row(
                children: [
                  const Icon(Icons.bolt, size: 16),
                  const SizedBox(width: 4),
                  Text(l10n.captureModeA),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('capture-input'),
                controller: _controller,
                autofocus: true,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: l10n.captureHint,
                  prefixIcon: const Icon(Icons.edit_note),
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: _submit,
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
