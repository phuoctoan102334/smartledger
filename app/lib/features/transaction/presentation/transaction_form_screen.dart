import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';
import 'package:smartledger/features/transaction/domain/transaction_repository.dart';
import 'package:smartledger/features/transaction/presentation/widgets/amount_field.dart';
import 'package:smartledger/features/wallet/domain/wallet.dart';
import 'package:smartledger/features/capture/domain/image_picker_service.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Form thêm/sửa giao dịch (FR-TXN-01/02/03/05) — §10.2-5. Mọi đường lưu đều
/// qua `TransactionInput.validate()` (BR-01 tay: chỉ người dùng bấm Lưu).
class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({
    super.key,
    this.transactionId,
    this.initialNote,
  });

  /// null = thêm mới.
  final String? transactionId;

  /// Nội dung gốc từ ô nhập thông minh khi AI thất bại (FR-CAP-10).
  final String? initialNote;

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  Transaction? _existing;
  String? _attachmentId;
  // FR-TXN-07 (I10): ảnh đang gắn trong DB + các ảnh chọn trong phiên này —
  // tập này bị xoá best-effort sau khi lưu thành công nếu không còn được
  // tham chiếu ở [_attachmentId] cuối cùng.
  String? _persistedAttachmentId;
  final List<String> _sessionAttachmentIds = <String>[];
  List<Wallet> _wallets = const [];
  List<Category> _categories = const [];
  bool _ready = false;
  bool _failed = false;

  int _amount = 0;
  TxnType _type = TxnType.expense;
  String? _walletId;
  String? _transferWalletId;
  String? _categoryId;
  DateTime _date = DateTime(2026, 12, 4);
  late final TextEditingController _noteController;

  bool get _editing => widget.transactionId != null;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(text: widget.initialNote ?? '');
    _bootstrap();
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    final walletResult = await ref.read(walletRepositoryProvider).list();
    final categoryResult = await ref
        .read(categoryRepositoryProvider)
        .list(includeHidden: true);
    Transaction? existing;
    if (widget.transactionId != null) {
      final byId = await ref
          .read(transactionRepositoryProvider)
          .byId(widget.transactionId!);
      switch (byId) {
        case Success(:final value):
          existing = value;
        case Failure():
          if (mounted) {
            setState(() => _failed = true);
          }
          return;
      }
    }
    if (!mounted) return;

    final wallets = switch (walletResult) {
      Success(:final value) => value,
      Failure() => const <Wallet>[],
    };
    final categories = switch (categoryResult) {
      Success(:final value) => value,
      Failure() => const <Category>[],
    };

    setState(() {
      _wallets = wallets;
      _categories = categories;
      _existing = existing;
      final now = ref.read(clockProvider).now().toLocal();
      _date = DateTime(now.year, now.month, now.day);
      if (existing != null) {
        _amount = existing.amount;
        _type = existing.type;
        _walletId = existing.walletId;
        _transferWalletId = existing.transferWalletId;
        _categoryId = existing.categoryId;
        final local = existing.occurredAt.toLocal();
        _date = DateTime(local.year, local.month, local.day);
        _noteController.text = existing.note ?? '';
        _attachmentId = existing.attachmentId;
        _persistedAttachmentId = existing.attachmentId;
      } else {
        _walletId = wallets.isEmpty ? null : wallets.first.id;
        _categoryId = _defaultCategoryId(categories, _type);
      }
      _ready = true;
    });
  }

  List<Category> _categoriesFor(TxnType type) => switch (type) {
    TxnType.expense =>
      _categories
          .where(
            (c) =>
                c.kind == CategoryKind.expense || c.kind == CategoryKind.both,
          )
          .toList(),
    TxnType.income =>
      _categories
          .where(
            (c) => c.kind == CategoryKind.income || c.kind == CategoryKind.both,
          )
          .toList(),
    TxnType.transfer => const [],
  };

  String? _defaultCategoryId(List<Category> categories, TxnType type) {
    final list = _categoriesFor(type);
    if (list.isEmpty) return null;
    // Ưu tiên mặc định (seed FR-CAT-01) rồi tới thứ tự hiển thị.
    final preferred = list.where((c) => c.isDefault).toList();
    final ordered = preferred.isEmpty ? list : preferred;
    return ordered.first.id;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickAttachment() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final picker = ref.read(imagePickerServiceProvider);
    final picked = await picker.pick(ImagePickSource.gallery);
    if (picked == null || !mounted) return;
    switch (picked) {
      case Failure(:final message):
        messenger.showSnackBar(
          SnackBar(content: Text(message ?? l10n.loadError)),
        );
        return;
      case Success(:final value):
        final saved = await ref.read(attachmentRepositoryProvider).save(
              bytes: value.bytes,
              mime: value.mime,
              filename: value.filename,
            );
        if (!mounted) return;
        switch (saved) {
          case Failure(:final message):
            messenger.showSnackBar(
              SnackBar(content: Text(message ?? l10n.loadError)),
            );
          case Success(:final value):
            setState(() {
              _attachmentId = value.id;
              _sessionAttachmentIds.add(value.id);
            });
        }
    }
  }

  void _removeAttachment() {
    // Chỉ gỡ tham chiếu ở UI; file được xoá trong
    // [_deleteSupersededAttachments] sau khi lưu — nếu người dùng huỷ form,
    // giao dịch cũ vẫn còn ảnh hợp lệ.
    setState(() => _attachmentId = null);
  }

  /// FR-TXN-07 (I10): xoá ảnh bị thay/gỡ sau khi lưu thành công.
  /// Best-effort: lỗi xoá không làm hỏng luồng đã ghi giao dịch.
  Future<void> _deleteSupersededAttachments() async {
    final keep = _attachmentId;
    final superseded = <String>{
      ?_persistedAttachmentId,
      ..._sessionAttachmentIds,
    }..remove(keep);
    if (superseded.isEmpty) return;
    final repo = ref.read(attachmentRepositoryProvider);
    for (final id in superseded) {
      try {
        await repo.delete(id);
      } catch (_) {
        // Best-effort — ảnh mồ côi còn sót sẽ do cleanupOrphans dọn sau.
      }
    }
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (_amount <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.amountPositive)));
      return;
    }
    if (_walletId == null || _walletId!.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.noWallet)));
      return;
    }
    // BR-04: khoản > 50 triệu bắt xác nhận lần 2 trước khi ghi.
    if (_amount > 50000000) {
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

    // Ngày lấy theo ô chọn; giờ giữ nguyên của bản ghi (sửa) hoặc 12:00 (thêm)
    // để không phụ thuộc giờ hệ thống khi test.
    final time = _existing != null
        ? _existing!.occurredAt.toLocal()
        : DateTime(_date.year, _date.month, _date.day, 12);
    final occurredAt = DateTime(
      _date.year,
      _date.month,
      _date.day,
      time.hour,
      time.minute,
      time.second,
    ).toUtc();
    final note = _noteController.text.trim();

    final input = TransactionInput(
      walletId: _walletId!,
      categoryId: _type == TxnType.transfer ? null : _categoryId,
      type: _type,
      transferWalletId: _type == TxnType.transfer ? _transferWalletId : null,
      amount: _amount,
      occurredAt: occurredAt,
      note: note.isEmpty ? null : note,
      attachmentId: _attachmentId,
    );
    final error = input.validate();
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }

    final repo = ref.read(transactionRepositoryProvider);
    final result = _existing == null
        ? await repo.create(input)
        : await repo.update(_existing!.id, input);
    if (!mounted) return;
    switch (result) {
      case Success():
        // Dọn ảnh best-effort chạy nền; context/ref chỉ dùng khi còn mounted.
        unawaited(_deleteSupersededAttachments());
        ref.read(transactionRevisionProvider.notifier).bump();
        Navigator.of(context).pop(true);
      case Failure(:final message):
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message ?? l10n.loadError)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_failed) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.transactionNotFound)),
      );
    }
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? l10n.editTransaction : l10n.addTransaction),
      ),
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AmountField(
              initialAmount: _amount,
              autofocus: true,
              onChanged: (v) => _amount = v,
            ),
            const SizedBox(height: 16),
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
                ButtonSegment(
                  value: TxnType.transfer,
                  label: Text(l10n.typeTransfer),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) => setState(() {
                _type = selection.first;
                _categoryId = _defaultCategoryId(_categories, _type);
                _transferWalletId = null;
              }),
            ),
            const SizedBox(height: 16),
            _walletDropdown(l10n),
            if (_type == TxnType.transfer) ...[
              const SizedBox(height: 12),
              _transferWalletDropdown(l10n),
            ] else ...[
              const SizedBox(height: 12),
              _categoryDropdown(l10n),
            ],
            const SizedBox(height: 12),
            ListTile(
              key: const Key('txn-date'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today),
              title: Text(l10n.date),
              trailing: Text(DateFormat('dd/MM/yyyy').format(_date)),
              onTap: _pickDate,
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('txn-note'),
              controller: _noteController,
              decoration: InputDecoration(labelText: l10n.note),
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('txn-attach-image'),
                    onPressed: _pickAttachment,
                    icon: const Icon(Icons.attach_file),
                    label: Text(
                      _attachmentId == null
                          ? l10n.txnAttachImage
                          : l10n.txnImageAttached,
                    ),
                  ),
                ),
                if (_attachmentId != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    key: const Key('txn-remove-image'),
                    tooltip: l10n.txnRemoveImage,
                    onPressed: _removeAttachment,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('save-transaction'),
              onPressed: _save,
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
  }

  Widget _walletDropdown(AppLocalizations l10n) {
    return DropdownButtonFormField<String>(
      key: const Key('txn-wallet'),
      initialValue: _walletId,
      decoration: InputDecoration(
        labelText: l10n.wallet,
        helperText: _wallets.isEmpty ? l10n.noWallet : null,
      ),
      items: [
        for (final w in _wallets)
          DropdownMenuItem(value: w.id, child: Text(w.name)),
      ],
      onChanged: _wallets.isEmpty ? null : (v) => setState(() => _walletId = v),
    );
  }

  Widget _transferWalletDropdown(AppLocalizations l10n) {
    return DropdownButtonFormField<String>(
      key: const Key('txn-transfer-wallet'),
      initialValue: _transferWalletId,
      decoration: InputDecoration(labelText: l10n.walletTo),
      items: [
        for (final w in _wallets)
          if (w.id != _walletId)
            DropdownMenuItem(value: w.id, child: Text(w.name)),
      ],
      onChanged: (v) => setState(() => _transferWalletId = v),
    );
  }

  Widget _categoryDropdown(AppLocalizations l10n) {
    final list = _categoriesFor(_type);
    final valid = list.any((c) => c.id == _categoryId);
    final value = valid ? _categoryId : null;
    return DropdownButtonFormField<String>(
      key: const Key('txn-category'),
      initialValue: value,
      decoration: InputDecoration(labelText: l10n.category),
      items: [
        for (final c in list)
          DropdownMenuItem(value: c.id, child: Text(c.name)),
      ],
      onChanged: (v) => setState(() => _categoryId = v),
    );
  }
}
