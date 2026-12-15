import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Hộp bản nháp — hiển thị danh sách, duyệt hàng loạt (FR-DRF-03) và xóa hết hạn (FR-DRF-04).
class DraftListScreen extends ConsumerStatefulWidget {
  const DraftListScreen({super.key});

  @override
  ConsumerState<DraftListScreen> createState() => _DraftListScreenState();
}

class _DraftListScreenState extends ConsumerState<DraftListScreen> {
  late Future<List<DraftView>> _draftsFuture;
  final Set<String> _selected = {};
  bool _selectionMode = false;
  bool _busy = false;
  List<DraftView> _drafts = [];

  int get _draftsCandidateCount => _drafts.where((d) => d.canConfirm).length;

  @override
  void initState() {
    super.initState();
    _draftsFuture = Future.value(<DraftView>[]);
    _loadDrafts();
  }

  Future<void> _loadDrafts() async {
    final repo = ref.read(draftRepositoryProvider);
    await repo.purgeExpired();
    final result = await repo.list();
    final drafts = switch (result) {
      Success(:final value) => value.where((d) => d.status != DraftStatus.discarded).toList(),
      _ => <DraftView>[],
    };
    if (!mounted) return;
    setState(() {
      _drafts = drafts;
      _draftsFuture = Future.value(drafts);
    });
  }

  void _selectAll() {
    setState(() {
      _selected.addAll(
        _drafts.where((d) => d.canConfirm).map((d) => d.id),
      );
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) {
        _selected.clear();
      }
    });
  }

  Future<void> _confirmDiscardAll() async {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final count = _selected.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l10n.draftsDiscardAllTitle),
        content: Text(l10n.draftsDiscardAllConfirm(count)),
        actions: [
          TextButton(
            key: const Key('drafts-discard-cancel'),
            onPressed: () => Navigator.pop(c, false),
            child: Text(l10n.draftsCancel),
          ),
          FilledButton(
            key: const Key('drafts-discard-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(l10n.draftsConfirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    int saved = 0;
    for (final id in _selected.toList()) {
      final result = await ref.read(draftRepositoryProvider).discard(id);
      if (result case Success()) {
        saved++;
      }
    }
    setState(() {
      _busy = false;
      _selected.clear();
      _selectionMode = false;
    });
    _loadDrafts();
    if (saved > 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.draftsBulkDiscarded(saved),
            key: const Key('drafts-bulk-summary'),
          ),
        ),
      );
    }
  }

  Future<void> _saveAll() async {
    if (!mounted || _busy) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    final bulk = ref.read(bulkConfirmProvider);
    final result = await bulk(_selected.toList());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _selectionMode = false;
      _selected.clear();
    });
    _loadDrafts();
    if (result.saved > 0 || result.failed > 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.draftsBulkSummary(
              result.saved,
              result.skipped,
              result.failed,
            ),
            key: const Key('drafts-bulk-summary'),
          ),
        ),
      );
    }
  }

  void _onDraftTap(DraftView draft) {
    if (_selectionMode) {
      _toggleSelection(draft.id);
    } else {
      context.go('/capture/review/${draft.id}');
    }
  }

  String _statusLabel(AppLocalizations l10n, DraftStatus status) => switch (status) {
    DraftStatus.ready => l10n.draftStatusReady,
    DraftStatus.created => l10n.draftStatusCreated,
    DraftStatus.failed => l10n.draftStatusFailed,
    DraftStatus.confirmed => l10n.draftStatusConfirmed,
    DraftStatus.discarded => l10n.draftStatusDiscarded,
    DraftStatus.extracting => l10n.draftStatusExtracting,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.draftsTitle),
        actions: _selectionMode
            ? [
                TextButton(
                  key: const Key('drafts-exit-selection'),
                  onPressed: _toggleSelectionMode,
                  child: Text(l10n.draftsExitSelection),
                ),
                IconButton(
                  key: const Key('drafts-select-all'),
                  onPressed: _busy ? null : _selectAll,
                  icon: const Icon(Icons.select_all),
                  tooltip: l10n.draftsSelectAll,
                ),
                if (_selected.isNotEmpty && _draftsCandidateCount == _selected.length)
                  IconButton(
                    key: const Key('drafts-save-all'),
                    onPressed: _busy ? null : _saveAll,
                    icon: const Icon(Icons.save),
                    tooltip: l10n.draftsSaveAll,
                  ),
                IconButton(
                  key: const Key('drafts-discard-all'),
                  onPressed: _busy ? null : _confirmDiscardAll,
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.draftsDiscardAll,
                ),
              ]
            : [
                IconButton(
                  key: const Key('drafts-select-mode'),
                  onPressed: _toggleSelectionMode,
                  icon: const Icon(Icons.checklist),
                  tooltip: l10n.draftsSelectMode,
                ),
              ],
      ),
      body: FutureBuilder<List<DraftView>>(
        future: _draftsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            // Lỗi tải phải hiện lỗi — không được hiển thị thành "rỗng".
            return Center(
              child: Text(l10n.loadError, key: const Key('drafts-error')),
            );
          }
          final drafts = snapshot.data ?? <DraftView>[];
          if (drafts.isEmpty) {
            return Center(child: Text(l10n.draftsEmpty, key: const Key('drafts-empty')));
          }
          return ListView.builder(
            itemCount: drafts.length,
            itemBuilder: (c, i) {
              final draft = drafts[i];
              final canSelect = draft.status == DraftStatus.created || draft.status == DraftStatus.ready;
              final first = draft.items.isEmpty ? null : draft.items.first;
              return Card(
                key: ValueKey('draft-${draft.id}'),
                child: ListTile(
                  leading: canSelect
                      ? Checkbox(
                          key: Key('drafts-checkbox-${draft.id}'),
                          value: _selected.contains(draft.id),
                          onChanged: _selectionMode ? (_) => _toggleSelection(draft.id) : null,
                        )
                      : const CircleAvatar(
                          child: Icon(Icons.edit_note),
                        ),
                  title: Text(draft.rawText.isEmpty ? l10n.draftsEmpty : draft.rawText),
                  subtitle: Text(_statusLabel(l10n, draft.status)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        first == null || first.amount <= 0
                            ? l10n.draftUnknownAmount
                            : formatVnd(first.amount),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (!_selectionMode)
                        IconButton(
                          key: ValueKey('draft-discard-${draft.id}'),
                          tooltip: l10n.draftsDiscard,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            await ref.read(draftRepositoryProvider).discard(draft.id);
                            if (mounted) _loadDrafts();
                          },
                        ),
                    ],
                  ),
                  onTap: () => _onDraftTap(draft),
                ),
              );
            },
          );
        },
      ),
    );
  }

}
