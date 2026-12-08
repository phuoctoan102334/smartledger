import 'package:flutter/material.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/capture/domain/ai_models.dart';
import 'package:smartledger/features/settings/domain/ai_settings.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Chỉ báo chế độ AI trên màn nhập (FR-CAP-05/FR-SET-02).
/// Icon + nhãn + màu cùng đổi — không dùng màu làm tín hiệu duy nhất (NFR-15).
/// Mode B mà health lỗi vẫn báo rõ, nhưng KHÔNG khoá ô nhập (fallback A).
class AiModeIndicator extends StatelessWidget {
  const AiModeIndicator({
    super.key,
    required this.mode,
    required this.health,
    required this.onTap,
  });

  final AiMode mode;
  final Result<AiHealth>? health;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final (IconData icon, String label, Color color) = switch (mode) {
      AiMode.a => (Icons.bolt, l10n.captureModeA, colors.primary),
      AiMode.b => switch (health) {
        Success() => (Icons.cloud_done, l10n.aiModeIndicatorB, colors.primary),
        _ => (Icons.cloud_off, l10n.aiModeIndicatorError, colors.error),
      },
    };

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        key: const Key('ai-mode-indicator'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
