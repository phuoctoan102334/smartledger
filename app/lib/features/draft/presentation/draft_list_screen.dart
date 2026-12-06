import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Hộp bản nháp (§10.1) — danh sách thẻ, mở từng bản để xác nhận hoặc bỏ.
/// Duyệt hàng loạt (FR-DRF-03) để backlog; M2 chỉ xem/bỏ từng bản.
class DraftListScreen extends ConsumerWidget {
  const DraftListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.draftsTitle)),
      body: FutureBuilder<Result<List<DraftView>>>(
        future: ref.watch(draftRepositoryProvider).list(),
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return switch (data) {
            Failure(:final message) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message ?? l10n.loadError),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(draftRepositoryProvider),
                    child: Text(l10n.retry),
                  ),
                ],
              ),
            ),
            Success(:final value) =>
              value.isEmpty
                  ? Center(
                      child: Text(
                        l10n.draftsEmpty,
                        key: const Key('drafts-empty'),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final draft in value)
                          _card(context, ref, l10n, draft),
                      ],
                    ),
          };
        },
      ),
    );
  }

  Widget _card(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    DraftView draft,
  ) {
    final first = draft.items.isEmpty ? null : draft.items.first;
    final title = switch ((first?.merchant, first?.note)) {
      (final m?, _) when m.isNotEmpty => m,
      (_, final n?) when n.isNotEmpty => n,
      _ => draft.rawText,
    };
    final subtitle = switch (draft.status) {
      DraftStatus.ready => l10n.draftStatusReady,
      DraftStatus.created => l10n.draftStatusCreated,
      DraftStatus.failed => l10n.draftStatusFailed,
      DraftStatus.confirmed => l10n.draftStatusConfirmed,
      DraftStatus.discarded => l10n.draftStatusDiscarded,
      DraftStatus.extracting => l10n.draftStatusExtracting,
    };
    return Card(
      key: ValueKey('draft-${draft.id}'),
      child: ListTile(
        leading: CircleAvatar(
          child: Icon(first == null ? Icons.edit_note : Icons.receipt_long),
        ),
        title: Text(title.isEmpty ? l10n.draftsEmpty : title),
        subtitle: Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              first == null || first.amount <= 0
                  ? l10n.draftUnknownAmount
                  : formatVnd(first.amount),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            IconButton(
              key: ValueKey('draft-discard-${draft.id}'),
              tooltip: l10n.draftsDiscard,
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await ref.read(draftRepositoryProvider).discard(draft.id);
                ref.invalidate(draftRepositoryProvider);
              },
            ),
          ],
        ),
        onTap: () => context.go('/capture/review/${draft.id}'),
      ),
    );
  }
}
