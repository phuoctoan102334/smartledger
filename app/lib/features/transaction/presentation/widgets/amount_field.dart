import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:smartledger/core/format.dart';
import 'package:smartledger/l10n/app_localizations.dart';

/// Ô nhập số tiền (FR-TXN-02): mặc định nhập theo **nghìn đồng** — hiển thị
/// hậu tố `.000đ`; nút chuyển đổi sang nhập đầy đủ đồng. Giá trị trả ra luôn
/// số nguyên đồng (BR-02), không bao giờ qua số thực.
class AmountField extends StatefulWidget {
  const AmountField({
    super.key,
    this.initialAmount,
    this.onChanged,
    this.autofocus = false,
  });

  /// Tiền hiện tại (đồng) khi sửa — null = ô trống.
  final int? initialAmount;

  /// Gọi mỗi khi giá trị (đồng) đổi — 0 nghĩa là rỗng/không hợp lệ.
  final ValueChanged<int>? onChanged;

  final bool autofocus;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  late final TextEditingController _controller;

  /// true = đang nhập theo nghìn (suffix .000đ).
  bool _thousand = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    final initial = widget.initialAmount;
    if (initial != null && initial > 0) {
      if (initial % 1000 == 0) {
        _controller.text = (initial ~/ 1000).toString();
      } else {
        // Không chẵn nghìn — chỉ hiển thị đúng ở chế độ đầy đủ.
        _thousand = false;
        _controller.text = initial.toString();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Số nguyên đồng theo chế độ hiện tại; 0 khi rỗng hoặc không đọc được.
  int get amountDong {
    final digits = digitsOnly(_controller.text);
    if (digits.isEmpty) return 0;
    final value = int.tryParse(digits);
    if (value == null) return 0;
    return _thousand ? value * 1000 : value;
  }

  void _emit() => widget.onChanged?.call(amountDong);

  void _toggle() {
    final dong = amountDong;
    if (_thousand) {
      // Nghìn → đầy đủ: giá trị giữ nguyên.
      _controller.text = dong == 0 ? '' : dong.toString();
      _thousand = false;
    } else {
      // Đầy đủ → nghìn: chỉ đổi được khi chẵn nghìn, nếu không mất số lẻ.
      if (dong % 1000 != 0) return;
      _controller.text = dong == 0 ? '' : (dong ~/ 1000).toString();
      _thousand = true;
    }
    setState(() {});
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TextField(
      key: const Key('amount-field'),
      controller: _controller,
      autofocus: widget.autofocus,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d. ]'))],
      decoration: InputDecoration(
        labelText: l10n.amount,
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_thousand)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  l10n.amountSuffixThousand,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            IconButton(
              key: const Key('amount-mode-toggle'),
              tooltip: _thousand
                  ? l10n.amountThousandModeTooltip
                  : l10n.amountFullModeTooltip,
              icon: const Icon(Icons.swap_horiz),
              onPressed: _toggle,
            ),
          ],
        ),
      ),
      onChanged: (_) => _emit(),
    );
  }
}
