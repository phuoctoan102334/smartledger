import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:smartledger/core/attachments/attachment.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/presentation/widgets/amount_field.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Màn Xác nhận bản nháp §10.4 — form điền sẵn, có thể sửa từng trường,
/// Lưu / Lưu và nhập tiếp / Bỏ. Ghi DB chỉ qua ConfirmDraft (BR-01).
class DraftReviewScreen extends ConsumerStatefulWidget {
  const DraftReviewScreen({super.key, required this.draftId});

  final String draftId;

  @override
  ConsumerState<DraftReviewScreen> createState() => _DraftReviewScreenState();
}

class _DraftReviewScreenState extends ConsumerState<DraftReviewScreen> {
  late Future<Result<DraftView>> _draftFuture;

  int _amount = 0;
  String _merchant = '';
  String _note = '';
  String? _categoryId;
  String? _walletId;
  DateTime _date = DateTime.now();
  TxnType _type = TxnType.expense;
  DraftView? _draft;
  bool _saving = false;
  late Future<List<Result<dynamic>>> _optionsFuture;

  @override
  void initState() {
    super.initState();
    _draftFuture = ref.read(draftRepositoryProvider).byId(widget.draftId);
    _optionsFuture = Future.wait<Result<dynamic>>([
      ref.read(categoryRepositoryProvider).list(includeHidden: true),
      ref.read(walletRepositoryProvider).list(includeArchived: true),
    ]);
  }

  void _fill(DraftView draft) {
    final item = draft.items.firstOrNull;
    if (item == null) return;
    _amount = item.amount;
    _merchant = item.merchant ?? '';
    _note = item.note ?? '';
    _categoryId = item.categoryId;
    _walletId = item.walletId;
    _date = item.occurredAt.toLocal();
    _type = item.type;
  }

  DraftItem _editedItem() => DraftItem(
    type: _type,
    amount: _amount,
    occurredAt: _date.toUtc(),
    walletId: _walletId,
    categoryId: _categoryId,
    merchant: _merchant.trim().isEmpty ? null : _merchant.trim(),
    note: _note.trim().isEmpty ? null : _note.trim(),
    confidence: _draft?.items.firstOrNull?.confidence ?? const {},
    flags: _draft?.items.firstOrNull?.flags ?? const {},
  );

  Future<void> _save({bool again = false}) async {
    final draft = _draft;
    if (draft == null || _saving) return;
    // BR-04: khoản > 50 triệu bắt xác nhận lần 2 trước khi ghi.
    if (_editedItem().amount > 50000000) {
      final l10n = AppLocalizations.of(context);
      final agreed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.br04ConfirmTitle),
          content: Text(l10n.br04ConfirmBody),
          actions: [
            TextButton(
              key: const Key('br04-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.draftsCancel),
            ),
            FilledButton(
              key: const Key('br04-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.draftsConfirm),
            ),
          ],
        ),
      );
      if (agreed != true) return;
    }
    setState(() => _saving = true);
    try {
      final result = await ref
          .read(confirmDraftProvider)
          .call(draft, editedItem: _editedItem());
      if (!mounted) return;
      if (result case Failure(:final message)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              message ?? AppLocalizations.of(context).draftSaveError,
            ),
          ),
        );
        return;
      }
      ref.read(transactionRevisionProvider.notifier).bump();
      if (again) {
        context.go('/capture');
      } else {
        context.go('/transactions');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discard() async {
    final result = await ref
        .read(draftRepositoryProvider)
        .discard(widget.draftId);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message ?? AppLocalizations.of(context).draftSaveError),
        ),
      );
      return;
    }
    context.go('/drafts');
  }

  Widget _inputInfo(DraftView draft) {
    final icon = switch (draft.inputType) {
      DraftInputType.text => Icons.text_fields,
      DraftInputType.voice => Icons.mic,
      DraftInputType.image => Icons.image,
    };
    final label = switch (draft.inputType) {
      DraftInputType.text => AppLocalizations.of(context).draftsInputTypeText,
      DraftInputType.voice => AppLocalizations.of(context).draftsInputTypeVoice,
      DraftInputType.image => AppLocalizations.of(context).draftsInputTypeImage,
    };
    final inputKey = Key('draft-input-type-${draft.inputType.dbValue}');
    return Row(
      children: [
        Icon(icon, key: inputKey),
        const SizedBox(width: 8),
        Text(label),
      ],
    );
  }

  Widget _expiresInfo(DraftView draft) {
    if (draft.expiresAt == null) return const SizedBox.shrink();
    final now = ref.read(clockProvider).now().toLocal();
    final diff = draft.expiresAt!.toLocal().difference(now);
    if (diff.inDays < 3 && diff.inDays >= 0) {
      final dateStr = DateFormat('dd/MM/yyyy', 'vi').format(draft.expiresAt!.toLocal());
      return Row(
        children: [
          Icon(Icons.warning_amber, size: 14, color: Colors.orange),
          const SizedBox(width: 4),
          Text(
            AppLocalizations.of(context).draftsExpiresAt(dateStr),
            key: const Key('draft-expiry'),
            style: TextStyle(color: Colors.orange),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }

  Widget _confidence(AppLocalizations l10n, String? value) {
    final score = value == null ? 0.0 : (double.tryParse(value) ?? 0.0);
    final low = score < 0.9;
    return Wrap(
      spacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(
          low ? Icons.warning_amber : Icons.verified,
          size: 16,
          color: low ? Colors.orange : Colors.green,
        ),
        Text(l10n.reviewConfidence),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('draft-review-back'),
          icon: const Icon(Icons.arrow_back),
          tooltip: l10n.back,
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/drafts'),
        ),
        title: Text(l10n.reviewTitle),
      ),
      body: FutureBuilder<Result<DraftView>>(
        future: _draftFuture,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return switch (data) {
            Failure(:final message) => Center(
              child: Text(message ?? l10n.draftNotFound),
            ),
            Success(:final value) => _form(context, l10n, value),
          };
        },
      ),
    );
  }

  Widget _form(BuildContext context, AppLocalizations l10n, DraftView draft) {
    if (_draft != draft) {
      _draft = draft;
      _fill(draft);
    }
    final flags = draft.items.firstOrNull?.flags ?? const <String>{};
    final duplicate = flags.contains('duplicate_suspect');
    final large = flags.contains('large_amount');
    final needsReview =
        flags.contains('needs_review') || flags.contains('no_amount');
    final attachmentId = draft.attachmentId;
    final attachmentFuture = attachmentId == null
        ? null
        : ref.read(attachmentRepositoryProvider).byId(attachmentId);

    return FutureBuilder<List<Result<dynamic>>>(
      future: _optionsFuture,
      builder: (context, snap) {
        final results = snap.data;
        final categories = <Category>[];
        final wallets = <Wallet>[];
        if (results != null) {
          if (results[0] case Success(:final value)) {
            categories.addAll(value as List<Category>);
          }
          if (results[1] case Success(:final value)) {
            wallets.addAll(value as List<Wallet>);
          }
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [_inputInfo(draft), _expiresInfo(draft)],
            ),
            Text(draft.rawText, style: Theme.of(context).textTheme.bodySmall),
            if (attachmentFuture != null) ...[
              const SizedBox(height: 12),
              FutureBuilder<Result<Attachment?>>(
                future: attachmentFuture,
                builder: (context, attachmentSnapshot) {
                  final result = attachmentSnapshot.data;
                  if (result is! Success<Attachment?>) {
                    return const SizedBox.shrink();
                  }
                  final path = result.value?.localPath;
                  if (path == null || !File(path).existsSync()) {
                    // Ảnh đã bị dọn hoặc file mất — ẩn khung, không crash.
                    return const SizedBox.shrink();
                  }
                  return SizedBox(
                    height: 220,
                    child: InteractiveViewer(
                      child: Image.file(
                        File(path),
                        key: const Key('draft-image'),
                        fit: BoxFit.contain,
                      ),
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            SegmentedButton<TxnType>(
              segments: [
                ButtonSegment(
                  value: TxnType.expense,
                  label: Text(l10n.typeExpense),
                ),
                ButtonSegment(
                  value: TxnType.income,
                  label: Text(l10n.typeIncome),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (v) => setState(() => _type = v.first),
            ),
            const SizedBox(height: 12),
            AmountField(
              initialAmount: _amount,
              onChanged: (v) => setState(() => _amount = v),
            ),
            const SizedBox(height: 8),
            _confidence(
              l10n,
              draft.items.firstOrNull?.confidence['amount']?.toString(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('draft-merchant'),
              controller: TextEditingController(text: _merchant),
              decoration: InputDecoration(
                labelText: l10n.reviewMerchant,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _merchant = v),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('draft-note'),
              controller: TextEditingController(text: _note),
              decoration: InputDecoration(
                labelText: l10n.reviewNote,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _note = v),
            ),
            const SizedBox(height: 12),
            ListTile(
              title: Text(l10n.reviewDate),
              subtitle: Text(DateFormat('dd/MM/yyyy', 'vi').format(_date)),
              trailing: IconButton(
                icon: const Icon(Icons.calendar_today),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _date = picked);
                },
              ),
            ),
            DropdownButtonFormField<String?>(
              key: const Key('draft-category-field'),
              initialValue: _categoryId,
              decoration: InputDecoration(labelText: l10n.reviewCategoryAuto),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(l10n.reviewCategoryAuto),
                ),
                for (final c in categories)
                  DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
                if (_categoryId != null &&
                    !categories.any((c) => c.id == _categoryId))
                  DropdownMenuItem<String?>(
                    value: _categoryId,
                    child: Text(l10n.reviewCategoryAuto),
                  ),
              ],
              onChanged: (v) {
                final before = _categoryId;
                setState(() => _categoryId = v);
                // BR-14: ghi nhật ký sửa danh mục để đề xuất quy tắc. Chỉ là
                // telemetry — best-effort, không chặn Lưu và không đụng transactions (BR-01).
                if (before != v) {
                  ref
                      .read(draftRepositoryProvider)
                      .recordEdit(widget.draftId, 'categoryId', before, v);
                }
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: _walletId,
              decoration: InputDecoration(labelText: l10n.reviewWallet),
              items: [
                for (final w in wallets)
                  DropdownMenuItem<String?>(value: w.id, child: Text(w.name)),
                if (_walletId != null &&
                    !wallets.any((w) => w.id == _walletId))
                  DropdownMenuItem<String?>(
                    value: _walletId,
                    child: Text(l10n.reviewWallet),
                  ),
              ],
              onChanged: (v) => setState(() => _walletId = v),
            ),
            if (duplicate)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  l10n.reviewDuplicateWarning,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (large)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l10n.reviewLargeWarning,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (needsReview)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l10n.reviewNeedsReviewWarning,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('draft-save'),
              onPressed: () => _save(),
              child: Text(l10n.reviewSave),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('draft-save-next'),
              onPressed: () => _save(again: true),
              child: Text(l10n.reviewSaveAndNext),
            ),
            TextButton(
              key: const Key('draft-discard'),
              onPressed: _discard,
              child: Text(l10n.reviewDiscard),
            ),
          ],
        );
      },
    );
  }
}
