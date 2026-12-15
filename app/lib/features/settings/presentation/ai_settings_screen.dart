import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Màn cài đặt AI (FR-SET-02): chọn A/B, địa chỉ/token, health check.
///
/// Presentation chỉ nói chuyện với provider (§6.4 luật 3). Mọi chuỗi lấy từ
/// ARB — không hardcode tiếng Việt trong widget. Health lỗi chỉ báo lỗi,
/// không tự đổi chế độ; mode A luôn dùng được offline.
class AiSettingsScreen extends ConsumerStatefulWidget {
  const AiSettingsScreen({super.key});

  @override
  ConsumerState<AiSettingsScreen> createState() => _AiSettingsScreenState();
}

class _AiSettingsScreenState extends ConsumerState<AiSettingsScreen> {
  final _urlController = TextEditingController();
  final _tokenController = TextEditingController();

  bool _seeded = false;
  bool _modeB = false;
  bool _obscureToken = true;
  bool _checking = false;
  bool _saving = false;
  String? _urlError;
  Result<AiHealth>? _health;

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  /// Điền giá trị đã lưu vào field đúng một lần sau khi provider có data.
  void _seed(AiSettings settings) {
    if (_seeded) return;
    _seeded = true;
    _modeB = settings.mode == AiMode.b;
    _urlController.text = settings.baseUrl;
    _tokenController.text = settings.token;
  }

  String _healthMessage(AppLocalizations l10n, Result<AiHealth> result) =>
      switch (result) {
        Success(:final value) => l10n.aiHealthOk(
          value.pipelineVersion,
          value.llmModel ?? l10n.aiModelUnknown,
        ),
        Failure(:final code) => switch (code) {
          FailureCode.aiUnavailable => l10n.aiHealthUnavailable,
          FailureCode.unauthorized => l10n.aiHealthUnauthorized,
          FailureCode.timeout => l10n.aiHealthTimeout,
          _ => l10n.aiHealthError,
        },
      };

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _health = null;
    });
    final result = await ref.read(aiHealthProvider.future);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _health = result;
    });
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final rawUrl = _urlController.text;
    if (AiSettings.validateBaseUrl(rawUrl) != null) {
      setState(() => _urlError = l10n.aiUrlInvalid);
      return;
    }
    final settings = AiSettings(
      mode: _modeB ? AiMode.b : AiMode.a,
      baseUrl: AiSettings.normalizeBaseUrl(rawUrl),
      token: _tokenController.text,
    );
    setState(() {
      _saving = true;
      _urlError = null;
    });
    final result = await ref.read(aiSettingsProvider.notifier).save(settings);
    if (!mounted) return;
    setState(() => _saving = false);
    final message = switch (result) {
      Success() => l10n.aiSaved,
      Failure(:final code) =>
        code == FailureCode.validation ? l10n.aiUrlInvalid : l10n.aiSaveFailed,
    };
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _form(
    BuildContext context,
    AppLocalizations l10n,
    AiSettings settings,
  ) {
    _seed(settings);
    final busy = _saving || _checking;
    // Cảnh báo theo giá trị đang sửa, không đợi phải lưu mới thấy.
    final pending = AiSettings(
      mode: _modeB ? AiMode.b : AiMode.a,
      baseUrl: AiSettings.normalizeBaseUrl(_urlController.text),
      token: '',
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.aiModeLabel)),
              Switch(
                key: const Key('ai-mode-switch'),
                value: _modeB,
                onChanged: busy
                    ? null
                    : (value) => setState(() => _modeB = value),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              _modeB ? l10n.aiModeB : l10n.aiModeA,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('ai-url-field'),
            controller: _urlController,
            keyboardType: TextInputType.url,
            enabled: !busy,
            decoration: InputDecoration(
              labelText: l10n.aiBaseUrlLabel,
              errorText: _urlError,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ai-token-field'),
                  controller: _tokenController,
                  obscureText: _obscureToken,
                  enabled: !busy,
                  decoration: InputDecoration(labelText: l10n.aiTokenLabel),
                ),
              ),
              IconButton(
                key: const Key('ai-token-visibility'),
                icon: Icon(
                  _obscureToken ? Icons.visibility : Icons.visibility_off,
                ),
                tooltip: _obscureToken ? l10n.aiTokenShow : l10n.aiTokenHide,
                onPressed: busy
                    ? null
                    : () => setState(() => _obscureToken = !_obscureToken),
              ),
            ],
          ),
          if (pending.warnsPlaintextLan)
            Padding(
              key: const Key('ai-lan-warning'),
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.aiLanPlaintextWarning,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            l10n.aiModeAOfflineNote,
            key: const Key('ai-mode-a-note'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 20),
          if (_health != null)
            Padding(
              key: const Key('ai-health-result'),
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_healthMessage(l10n, _health!)),
            ),
          ElevatedButton.icon(
            key: const Key('ai-health-check'),
            onPressed: busy ? null : _check,
            icon: const Icon(Icons.network_check),
            label: Text(_checking ? l10n.aiChecking : l10n.aiCheckConnection),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            key: const Key('ai-save'),
            onPressed: busy ? null : _save,
            child: Text(_saving ? l10n.aiSaving : l10n.aiSaveSettings),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(aiSettingsProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('ai-settings-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.back,
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/settings'),
        ),
        title: Text(l10n.aiSettingsTitle),
      ),
      body: switch (state) {
        AsyncData(:final value) => _form(context, l10n, value),
        AsyncLoading() => const Center(child: CircularProgressIndicator()),
        AsyncError() => Center(child: Text(l10n.aiLoadFailed)),
      },
    );
  }
}
