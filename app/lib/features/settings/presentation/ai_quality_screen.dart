import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/features/report/domain/ai_quality_metrics.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// FR-RPT-05: chỉ số chất lượng AI cục bộ từ ai_events.
class AiQualityScreen extends ConsumerWidget {
  const AiQualityScreen({super.key});

  Future<AiQualityMetrics> _load(WidgetRef ref) async {
    final db = ref.read(appDatabaseProvider);
    final rows = await db.select(db.aiEvents).get();
    return const AiQualityCalculator().calculate(
      rows.map((r) => AiEventRow(draftId: r.draftId, eventType: r.eventType)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        // I11: màn mở bằng context.go nên không có route để pop — cần nút
        // chủ động, cùng pattern với ai_settings_screen.
        leading: IconButton(
          key: const Key('ai-quality-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.back,
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/settings'),
        ),
        title: Text(l10n.aiQualityTitle),
      ),
      body: FutureBuilder<AiQualityMetrics>(
        future: _load(ref),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            // Lỗi tải phải hiện lỗi — không được giả là "chưa có dữ liệu".
            return Center(
              child: Text(l10n.loadError, key: const Key('aiq-error')),
            );
          }
          final m = snapshot.data ?? AiQualityMetrics.empty;
          if (m.extractedCount == 0 && m.decidedCount == 0 && m.totalEditedFields == 0) {
            return Center(child: Text(l10n.aiQualityEmpty));
          }
          String pct(double v) => '${(v * 100).toStringAsFixed(1)}%';
          Widget row(String label, String value, Key key) => ListTile(
                title: Text(label),
                trailing: Text(value, key: key),
              );
          return ListView(
            children: [
              row(l10n.aiQualityExtracted, '${m.extractedCount}', const Key('aiq-extracted')),
              row(l10n.aiQualityConfirmed, '${m.confirmedCount}', const Key('aiq-confirmed')),
              row(l10n.aiQualityDiscarded, '${m.discardedCount}', const Key('aiq-discarded')),
              row(l10n.aiQualityEditedDrafts, '${m.editedDraftCount}', const Key('aiq-edited-drafts')),
              row(l10n.aiQualityEditedFields, '${m.totalEditedFields}', const Key('aiq-edited-fields')),
              row(l10n.aiQualityEditRate, pct(m.editRate), const Key('aiq-edit-rate')),
              row(l10n.aiQualityConfirmRate, pct(m.confirmRate), const Key('aiq-confirm-rate')),
            ],
          );
        },
      ),
    );
  }
}
