/// Sahip kartının parçaları (design/sahiplik.html, A seçeneği: çerçevesiz düz yazı): açılış ekranındaki kart, saati bulan
/// kişinin ekranındaki kart ve sahiplik ekranının alan satırı.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart' show InputDecoration, InputBorder, TextField;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../kernel/protocol.dart';
import 'desk_scale.dart' show isDesk;
import 'lcd.dart';
import 'parts.dart';

/// Kartın tek satırı: ad 19/800, e-posta ve telefon 19/400 (telefon eşit genişlikli rakam). Satır tek satırda kalır,
/// sığmazsa yalnız o satır küçülür.
Widget ownerLine(String text, OwnerField f, Color ink) {
  final style = lcdStyle(19, f == OwnerField.name ? FontWeight.w800 : FontWeight.w400, ink, height: 1.3, tabular: f == OwnerField.phone);
  return FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(text, maxLines: 1, softWrap: false, style: style),
  );
}

/// Açılış ekranındaki kart: yalnız girilen satırlar, ortalı. [onTap] verilirse kartın tamamı tek dokunma alanıdır
/// (sahiplik ekranı); verilmezse salt okunur (saat bağlı değil). [label]: ekran okuyucunun metni.
class OwnerCardView extends StatelessWidget {
  const OwnerCardView({super.key, required this.card, required this.label, this.onTap});
  final OwnerCard card;
  final String label;
  final VoidCallback? onTap;

  Widget _lines(Color ink) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final f in OwnerField.values)
        if (card.of(f).isNotEmpty) ownerLine(card.of(f), f, ink),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    if (onTap == null) {
      return Semantics(container: true, label: label, excludeSemantics: true, child: _lines(c.ink));
    }
    return Pressable(
      label: label,
      onTap: onTap,
      builder: (context, down) => Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: down ? c.ink : null, borderRadius: BorderRadius.circular(3)),
        child: _lines(down ? c.lcd : c.ink),
      ),
    );
  }
}

/// Saati bulan kişinin ekranındaki kart: ad, e-posta ve telefon yalnız düz yazı (dokunulmaz; kullanıcı kararı,
/// uygulama küçük kalsın diye bağlantı açan paket yok).
class OwnerFoundCard extends StatelessWidget {
  const OwnerFoundCard({super.key, required this.card, required this.groupLabel});
  final OwnerCard card;
  final String groupLabel;

  @override
  Widget build(BuildContext context) {
    final ink = Lcd.of(context).ink;
    return Semantics(
      container: true,
      label: groupLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final f in OwnerField.values)
            if (card.of(f).isNotEmpty) ownerLine(card.of(f), f, ink),
        ],
      ),
    );
  }
}

/// Alana en çok [max] UTF-8 bayt yazılır; çok baytlı karakter sınırda bölünmez. Sona eklenen fazlası kırpılır, ortaya
/// eklenen fazlası kabul edilmez (eski değer kalır).
class OwnerBytesFormatter extends TextInputFormatter {
  const OwnerBytesFormatter(this.max);
  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (utf8.encode(newValue.text).length <= max) return newValue;
    final atEnd = newValue.selection.isCollapsed && newValue.selection.end == newValue.text.length;
    if (!atEnd && utf8.encode(oldValue.text).length <= max) return oldValue;
    final t = ownerFit(newValue.text, max);
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: math.min(newValue.selection.end, t.length).clamp(0, t.length)),
    );
  }
}

/// Sahiplik ekranının alan satırı: kutu yok; solda adı (19/400, 92 genişlik), sağında yazılan (19/800), kare imleç.
/// Alt çizgi 1,5, odakta 3. Boşken "…" (telefonda "+…") ipucu mürekkep renginde. [error] alanın altında kalın yazılır.
class OwnerFieldRow extends StatefulWidget {
  const OwnerFieldRow({
    super.key,
    required this.field,
    required this.controller,
    required this.focus,
    required this.label,
    required this.enabled,
    this.top = false,
    this.error,
    this.onSubmitted,
    this.last = false,
  });
  final OwnerField field;
  final TextEditingController controller;
  final FocusNode focus;
  final String label;
  final bool enabled;

  /// İlk satır: üstünde de çizgi.
  final bool top;
  final String? error;
  final VoidCallback? onSubmitted;

  /// Son alan: klavyede "bitti", değilse "sonraki".
  final bool last;

  @override
  State<OwnerFieldRow> createState() => _OwnerFieldRowState();
}

class _OwnerFieldRowState extends State<OwnerFieldRow> {
  double _kb = 0;

  @override
  void initState() {
    super.initState();
    widget.focus.addListener(_redraw);
    widget.focus.addListener(_focused);
  }

  void _focused() {
    if (widget.focus.hasFocus) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Telefonda klavye açıkken odaktaki satır klavyenin üstüne gelir. Sayfa klavyeyle küçülmez (altına klavye kadar yer
  /// eklenir, page.dart): alanın kendi görünür kılması iç içe kaydırıcılarda dıştakini kaydırmadığı için en dıştaki
  /// kaydırıcı burada kaydırılır.
  void _reveal() {
    if (!mounted || !widget.focus.hasFocus) return;
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final box = context.findRenderObject();
    if (kb <= 0 || box is! RenderBox || !box.hasSize) return;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    final limit = MediaQuery.sizeOf(context).height - kb - 12;
    if (bottom <= limit) return;
    ScrollableState? outer;
    for (var s = Scrollable.maybeOf(context); s != null; s = Scrollable.maybeOf(s.context)) {
      outer = s;
    }
    final pos = outer?.position;
    if (pos == null) return;
    final to = math.min(pos.maxScrollExtent, pos.pixels + bottom - limit);
    unawaited(pos.animateTo(to, duration: const Duration(milliseconds: 150), curve: const Cubic(0.23, 1, 0.32, 1)));
  }

  @override
  void didUpdateWidget(OwnerFieldRow old) {
    super.didUpdateWidget(old);
    if (old.focus != widget.focus) {
      old.focus
        ..removeListener(_redraw)
        ..removeListener(_focused);
      widget.focus
        ..addListener(_redraw)
        ..addListener(_focused);
    }
  }

  @override
  void dispose() {
    widget.focus
      ..removeListener(_redraw)
      ..removeListener(_focused);
    super.dispose();
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final f = widget.field;
    final on = widget.focus.hasFocus;
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    if (kb > _kb && on) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal()); // klavye odaktan sonra açıldı
    _kb = kb;
    final style = lcdStyle(19, FontWeight.w800, c.ink, height: 1.35, ls: 0.01, tabular: f == OwnerField.phone);
    final row = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled ? widget.focus.requestFocus : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          border: Border(
            top: widget.top ? BorderSide(color: c.ink, width: 1.5) : BorderSide.none,
            bottom: BorderSide(color: c.ink, width: on ? 3 : 1.5),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: ExcludeSemantics(
                child: Text(widget.label, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: lcdStyle(19, FontWeight.w400, c.ink, height: 1.35)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                label: widget.label,
                child: TextField(
                  controller: widget.controller,
                  focusNode: widget.focus,
                  enabled: widget.enabled,
                  keyboardType: switch (f) {
                    OwnerField.name => TextInputType.name,
                    OwnerField.mail => TextInputType.emailAddress,
                    OwnerField.phone => TextInputType.phone,
                  },
                  textCapitalization: f == OwnerField.name ? TextCapitalization.words : TextCapitalization.none,
                  textInputAction: widget.last ? TextInputAction.done : TextInputAction.next,
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: [
                    if (f == OwnerField.phone) FilteringTextInputFormatter.allow(kOwnerPhoneChar),
                    OwnerBytesFormatter(kOwnerMaxBytes[f.index]),
                  ],
                  style: style,
                  cursorColor: c.ink,
                  cursorWidth: 12,
                  cursorHeight: 12,
                  cursorRadius: Radius.zero,
                  onSubmitted: (_) => widget.onSubmitted?.call(),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: isDesk ? 11 : 13),
                    hintText: f == OwnerField.phone ? '+…' : '…',
                    hintStyle: style,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (widget.error == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Semantics(liveRegion: true, child: Para(widget.error!, bold: true, size: 16)),
        ),
      ],
    );
  }
}
