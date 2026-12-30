/// Uygulama ekranının iskeleti: üst satır, sabit gezinme satırı, dev başlık, 3 px çizgi, gövde, düğme, sekmeler.
/// Her ekran bir [Spec] verir; çizim yalnız burada yapılır (design/uygulama.html paint() karşılığı).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'desk_scale.dart';
import 'lcd.dart';
import 'parts.dart';
import 'segments.dart';
import 'titles.dart';

// ------------------------------------------------------------------ başlık boyu
/// Başlığın yalnız iki boyu var: tek satırlılar ve iki satırlılar, dil başına en geniş başlığa göre.
class HeadSizes {
  HeadSizes(this.one, this.two);
  final double one;
  final double two;

  double of(int lines) => lines >= 2 ? two : one;

  static final _cache = <String, HeadSizes>{};

  static HeadSizes measure(AppLocalizations l, double screenWidth) {
    final key = '${l.localeName}/${screenWidth.round()}';
    return _cache[key] ??= _measure(l, screenWidth);
  }

  static HeadSizes _measure(AppLocalizations l, double screenWidth) {
    final w = screenWidth - 48;
    var one = 108.0, two = 108.0;
    for (final (t, cursor) in allTitles(l)) {
      final lines = t.split('\n');
      var widest = 0.0;
      for (final line in lines) {
        final tp = TextPainter(
          text: TextSpan(text: line, style: headStyle(100, const Color(0xFF000000))),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        final lw = tp.width + (cursor ? 24 : 0);
        if (lw > widest) widest = lw;
        tp.dispose();
      }
      final fit = 100 * w / widest;
      if (lines.length >= 2) {
        if (fit < two) two = fit;
      } else if (fit < one) {
        one = fit;
      }
    }
    return HeadSizes(one.floorToDouble(), two.floorToDouble());
  }
}

TextStyle headStyle(double size, Color color, {bool live = false}) => lcdStyle(size, FontWeight.w900, color, height: 0.86, ls: -0.05, tabular: live);

/// Dev başlık: satır satır, satır sonu çevirinin içindedir. İmleçli başlıkta son satırın sonunda kare yanıp söner.
class Headline extends StatelessWidget {
  const Headline(this.lines, {super.key, this.cursor = false, this.live = false, this.semantic, this.size, this.nameLocale});
  final List<String> lines;
  final bool cursor;
  final bool live;
  final String? semantic;
  final double? size;

  /// Başlıktaki yazar metni (yabancı modun adı) ve dili: okunuşta o parça kendi diliyle işaretlenir.
  final (String, Locale)? nameLocale;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final l = AppLocalizations.of(context);
    final fs = size ?? HeadSizes.measure(l, MediaQuery.sizeOf(context).width).of(lines.length);
    final style = headStyle(fs, c.ink, live: live);
    final said = semantic ?? lines.join(' ');
    final nl = nameLocale;
    final at = nl == null || nl.$1.isEmpty ? -1 : said.lastIndexOf(nl.$1);
    return Semantics(
      header: true,
      label: at < 0 ? said : null,
      attributedLabel: at < 0
          ? null
          : AttributedString(said, attributes: [LocaleStringAttribute(range: TextRange(start: at, end: at + nl!.$1.length), locale: nl.$2)]),
      excludeSemantics: true,
      // Tek metin: satır yüksekliği 0.86 iki satırın arasına da uygulanır (CSS line-height: 0.86).
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            TextSpan(text: lines.join('\n')),
            if (cursor)
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: Padding(
                  padding: EdgeInsets.only(left: fs * 0.05),
                  child: Blink(size: fs * 0.19),
                ),
              ),
          ],
        ),
        softWrap: false,
        overflow: TextOverflow.visible,
      ),
    );
  }
}

// ------------------------------------------------------------------ satırlar
sealed class RowSpec {
  const RowSpec();
}

/// Bilgi satırı: solda ad, sağda değer.
class InfoRow extends RowSpec {
  const InfoRow(this.label, this.value, {this.chip, this.semantic, this.valueLocale, this.labelLocale, this.wrap = false});
  final String label;
  final String value;
  final String? chip;

  /// Değerin ekran okuyucu metni, ekrandakinden farklıysa (parmak izi karakter karakter).
  final String? semantic;

  /// Değerin dili (yazarın tuş metni: veri, çevrilmez); ekran okuyucu değeri o dilde okur.
  final Locale? valueLocale;

  /// Ad yazarın metniyse (başka yazarın modunun ayarı) onun dili; ad kendi diliyle okunur.
  final Locale? labelLocale;

  /// Uzun değer (yazarın yazdığı metin) sağda sarılır; ad kendi genişliğinde kalır.
  final bool wrap;
}

/// Satırların arasında ya da altında düz paragraf (denetim sayfasında yazar cümlesi, ad notu). Ekran okuyucu okur.
class ParaRow extends RowSpec {
  const ParaRow(this.text, {this.bold = false});
  final String text;
  final bool bold;
}

/// Satırların arasında özel parça (denetim sayfasında parmak izleri).
class WidgetRow extends RowSpec {
  const WidgetRow(this.child);
  final Widget child;
}

/// Gezinme satırı: adın altı çizili, satırın tamamı dokunulur.
class NavRow extends RowSpec {
  const NavRow(this.label, this.value, this.onTap, {this.chip, this.semantic, this.maxLines});
  final String label;

  /// Ad en çok bu kadar satır (yazarın yazdığı ad listede); null: sınırsız.
  final int? maxLines;
  final String value;
  final VoidCallback? onTap;
  final String? chip;

  /// Adın ekran okuyucu metni, ekrandakinden farklıysa ("*dE" yerine "Dosyadan eklenen mod: dE").
  final String? semantic;
}

/// Listenin altındaki küçük açıklama ("* Dosyadan eklendi."). Ekran okuyucu okumaz: satırlar kendisi söyler.
class NoteRow extends RowSpec {
  const NoteRow(this.text);
  final String text;
}

/// Seçim satırı: parçalardan tam biri yanar. İki seçenekte satırın tamamı öbür seçeneğe geçer.
class ChoiceRow extends RowSpec {
  const ChoiceRow(
    this.label,
    this.options,
    this.selected,
    this.onSelect, {
    this.flip = true,
    this.pending,
    this.segPadding,
    this.minSegWidth = 44,
    this.optionLocales,
    this.labelLocale,
    this.disabled = const {},
  });
  final String label;
  final List<String> options;

  /// Seçili parça; hiçbiri seçili değilse -1.
  final int selected;
  final void Function(int)? onSelect;
  final bool flip;

  /// Baştan basılmayan parçalar (dolu menü): sönük çizilir, dokunulunca bir şey olmaz.
  final Set<int> disabled;

  /// Saate yazılan seçenek: onay gelene kadar yanıp söner.
  final int? pending;
  final EdgeInsets? segPadding;
  final double minSegWidth;

  /// Dil adları kendi dillerinde okunur.
  final List<Locale>? optionLocales;

  /// Ad yazarın metniyse (başka yazarın modunun ayarı) onun dili.
  final Locale? labelLocale;
}

/// Seçilebilir satır (mod ekle, dil): seçilen satır yanar. Rozet ve sağdaki değer isteğe bağlı.
class PickRow extends RowSpec {
  const PickRow(this.chip, this.label, this.picked, this.onTap, {this.value = '', this.locale, this.valueSemantic});
  final String? chip;
  final String label;
  final bool picked;
  final VoidCallback onTap;
  final String value;

  /// Dil adı kendi dilinde okunur.
  final Locale? locale;

  /// Ekran okuyucunun değeri, ekrandakinden farklıysa ("4/5" yerine "5 yerden 4 tanesi dolu").
  final String? valueSemantic;
}

/// Birim başına artır-azalt (− +); basılı tutulunca yinelenir.
class StepRow extends RowSpec {
  const StepRow(this.label, this.onStep, {this.enabled = true, required this.decLabel, required this.incLabel, this.labelLocale});
  final String label;

  /// Ad yazarın metniyse (başka yazarın modunun ayarı) onun dili.
  final Locale? labelLocale;
  final void Function(int delta) onStep;
  final bool enabled;
  final String decLabel;
  final String incLabel;
}

/// Alarm satırı: solda saat ve günleri (dokununca düzenleyici), sağda kapalı / açık.
class AlarmRow extends RowSpec {
  const AlarmRow(
    this.time,
    this.days,
    this.on,
    this.options, {
    required this.onTap,
    required this.onSet,
    this.chip,
    this.pending = false,
    required this.switchLabel,
  });
  final String time, days;
  final bool on;

  /// Kapalı, açık.
  final List<String> options;
  final VoidCallback onTap;
  final void Function(bool on) onSet;
  final String? chip;
  final bool pending;
  final String switchLabel;
}

/// Gün seçimi: yedi parça, her biri ayrı açılıp kapanır.
class DayRow extends RowSpec {
  const DayRow(this.label, this.summary, this.names, this.fullNames, this.picked, this.onTap);
  final String label, summary;
  final List<String> names, fullNames;
  final List<bool> picked;
  final void Function(int)? onTap;
}

/// Kumanda satırı: adı ve değeri, sağında düğmeler (başlat, sıfırla).
class ActionsRow extends RowSpec {
  const ActionsRow(this.label, this.value, this.actions);
  final String label, value;
  final List<(String, VoidCallback?)> actions;
}

/// Boşluk: geri alınamayan bir satırı (Ayarlar > Saati unut) öbür satırlardan ayırır. Dokunulmaz, okunmaz.
class GapRow extends RowSpec {
  const GapRow();
}

/// Liste grubu başlığı (yazı listesi: Sol üst, Ana satır …).
class GroupRow extends RowSpec {
  const GroupRow(this.label, {this.locale});
  final String label;

  /// Başlık yazarın metniyse onun dili.
  final Locale? locale;
}

/// Yazı satırı: adı, değiştiyse küçük not, sağda yazının saatteki çizgileri. Satırın tamamı dokunulur.
class GlyphRow extends RowSpec {
  const GlyphRow(this.label, this.positions, this.masks, this.onTap, {this.note, this.reading});
  final String label;
  final List<int> positions;
  final List<int> masks;
  final VoidCallback? onTap;
  final String? note;

  /// Ekran okuyucu: çizgilerin okunuşu ("PA").
  final String? reading;
}

const double _rowH = 52;

BoxDecoration _rowLine(Color ink, {bool top = false}) => BoxDecoration(
  border: Border(
    bottom: BorderSide(color: ink, width: 1.5),
    top: top ? BorderSide(color: ink, width: 1.5) : BorderSide.none,
  ),
);

class RowView extends StatelessWidget {
  const RowView(this.row, {super.key, this.topLine = false});
  final RowSpec row;
  final bool topLine;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final label = lcdStyle(19, FontWeight.w400, c.ink);
    final value = lcdStyle(19, FontWeight.w800, c.ink, tabular: true);
    Widget chipOf(String? s, {bool rev = false}) => s == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Inv(s, size: 19, minWidth: 19 * 2.3, reversed: rev),
          );

    switch (row) {
      case InfoRow r:
        final lang = r.valueLocale;
        final info = Container(
          constraints: const BoxConstraints(minHeight: _rowH),
          padding: r.wrap ? const EdgeInsets.symmetric(vertical: 8) : null,
          decoration: _rowLine(c.ink, top: topLine),
          child: Row(
            children: r.wrap
                ? [
                    chipOf(r.chip),
                    Text(r.label, style: label, locale: r.labelLocale),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(nb(r.value), style: value, textAlign: TextAlign.right, locale: lang),
                    ),
                  ]
                : [
                    chipOf(r.chip),
                    Expanded(child: Text(r.label, style: label, locale: r.labelLocale)),
                    const SizedBox(width: 12),
                    Text(nb(r.value), style: value, textAlign: TextAlign.right, locale: lang),
                  ],
          ),
        );
        if (lang != null || r.labelLocale != null) {
          // ad ekranın dilinde, değer yazarın dilinde: iki parça ayrı dil işaretiyle
          final said = r.semantic ?? r.value;
          return Semantics(
            container: true,
            excludeSemantics: true,
            attributedLabel: AttributedString(
              '${r.label}, $said',
              attributes: [
                if (r.labelLocale != null) LocaleStringAttribute(range: TextRange(start: 0, end: r.label.length), locale: r.labelLocale!),
                if (lang != null) LocaleStringAttribute(range: TextRange(start: r.label.length + 2, end: r.label.length + 2 + said.length), locale: lang),
              ],
            ),
            child: info,
          );
        }
        return r.semantic == null ? info : Semantics(label: '${r.label}, ${r.semantic}', excludeSemantics: true, child: info);
      case ParaRow r:
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Para(r.text, bold: r.bold),
        );
      case WidgetRow r:
        return Padding(padding: const EdgeInsets.only(top: 14), child: r.child);
      case NoteRow r:
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: ExcludeSemantics(child: Para(r.text, size: 15)),
        );
      case NavRow r:
        final said = r.semantic ?? r.label;
        return Pressable(
          label: r.value.isEmpty ? said : '$said, ${r.value}',
          onTap: r.onTap,
          builder: (context, down) {
            final ink = down ? c.lcd : c.ink;
            return Container(
              constraints: const BoxConstraints(minHeight: _rowH),
              decoration: _rowLine(c.ink, top: topLine).copyWith(color: down ? c.ink : null),
              child: Row(
                children: [
                  chipOf(r.chip, rev: down),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        r.label,
                        maxLines: r.maxLines,
                        overflow: r.maxLines == null ? null : TextOverflow.ellipsis,
                        style: label.copyWith(
                          color: ink,
                          decoration: r.onTap == null ? null : TextDecoration.underline,
                          decorationColor: ink,
                          decorationThickness: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    nb(r.value),
                    style: value.copyWith(color: ink),
                    textAlign: TextAlign.right,
                  ),
                ],
              ),
            );
          },
        );
      case ChoiceRow r:
        // sığmayan parçalar alt satıra geçer (büyük yazı, uzun çeviri)
        final segs = Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (var i = 0; i < r.options.length; i++)
              IntrinsicWidth(
                child: Seg(
                  on: r.selected == i,
                  minHeight: 44,
                  minWidth: r.minSegWidth,
                  padding: r.segPadding ?? const EdgeInsets.fromLTRB(10, 2, 10, 0),
                  pending: r.pending == i,
                  label: r.options[i],
                  disabled: r.disabled.contains(i),
                  onTap: r.disabled.contains(i) ? null : (r.onSelect == null || r.selected == i ? (r.onSelect == null ? null : () {}) : () => r.onSelect!(i)),
                  child: r.optionLocales == null ? Text(r.options[i]) : Text(r.options[i], locale: r.optionLocales![i]),
                ),
              ),
          ],
        );
        final body = Container(
          constraints: const BoxConstraints(minHeight: _rowH),
          decoration: _rowLine(c.ink, top: topLine),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            spacing: 12,
            children: [
              Text(r.label, style: label, locale: r.labelLocale),
              segs,
            ],
          ),
        );
        final flip = r.flip && r.options.length == 2 && r.onSelect != null && r.disabled.isEmpty && r.selected >= 0;
        final lang = r.labelLocale;
        return Semantics(
          container: true,
          label: lang == null ? r.label : null,
          attributedLabel: lang == null
              ? null
              : AttributedString(r.label, attributes: [LocaleStringAttribute(range: TextRange(start: 0, end: r.label.length), locale: lang)]),
          child: flip ? GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => r.onSelect!(1 - r.selected), child: body) : body,
        );
      case AlarmRow r:
        return Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: _rowLine(c.ink, top: topLine),
          child: Row(
            children: [
              Expanded(
                child: Pressable(
                  label: '${r.time}, ${r.days}',
                  onTap: r.onTap,
                  builder: (context, down) => Container(
                    constraints: const BoxConstraints(minHeight: 60),
                    color: down ? c.ink : null,
                    child: Row(
                      children: [
                        chipOf(r.chip, rev: down),
                        Flexible(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.time,
                                style: lcdStyle(
                                  24,
                                  FontWeight.w800,
                                  down ? c.lcd : c.ink,
                                  height: 1.15,
                                  tabular: true,
                                ).copyWith(decoration: TextDecoration.underline, decorationColor: down ? c.lcd : c.ink, decorationThickness: 1.5),
                              ),
                              Text(r.days, style: lcdStyle(15, FontWeight.w400, down ? c.lcd : c.ink, height: 1.2)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                container: true,
                label: r.switchLabel,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, o) in r.options.indexed) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Seg(
                        on: r.on == (i == 1),
                        minHeight: 44,
                        label: o,
                        pending: r.pending && r.on == (i == 1),
                        onTap: () => r.on == (i == 1) ? null : r.onSet(i == 1),
                        child: Text(o),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      case DayRow r:
        return Container(
          padding: const EdgeInsets.only(top: 12, bottom: 8),
          decoration: _rowLine(c.ink, top: topLine),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(r.label, style: label),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(r.summary, style: value, textAlign: TextAlign.right),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < r.names.length; i++) ...[
                    if (i > 0) const SizedBox(width: 4),
                    Expanded(
                      child: Seg(
                        on: r.picked[i],
                        minHeight: 48,
                        minWidth: 0,
                        padding: const EdgeInsets.fromLTRB(1, 2, 1, 0),
                        label: r.fullNames[i],
                        onTap: r.onTap == null ? null : () => r.onTap!(i),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(r.names[i], maxLines: 1, style: lcdStyle(16, FontWeight.w800, r.picked[i] ? c.lcd : c.ink, height: 1.2)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      case ActionsRow r:
        return Container(
          constraints: const BoxConstraints(minHeight: _rowH),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: _rowLine(c.ink, top: topLine),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            spacing: 12,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: r.label, style: label),
                    if (r.value.isNotEmpty) TextSpan(text: '  ${r.value}', style: value),
                  ],
                ),
              ),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  for (final a in r.actions)
                    IntrinsicWidth(
                      child: Seg(on: false, minHeight: 44, label: '${r.label}: ${a.$1}', disabled: a.$2 == null, onTap: a.$2, child: Text(a.$1)),
                    ),
                ],
              ),
            ],
          ),
        );
      case PickRow r:
        return Pressable(
          label: [?r.chip, r.label].join(' ') + (r.value.isEmpty ? '' : ', ${r.valueSemantic ?? r.value}'),
          selected: r.picked,
          onTap: r.onTap,
          builder: (context, down) {
            final lit = r.picked || down;
            final ink = lit ? c.lcd : c.ink;
            return Container(
              constraints: const BoxConstraints(minHeight: _rowH),
              decoration: _rowLine(c.ink, top: topLine).copyWith(color: lit ? c.ink : null),
              // rozet yoksa yazı yanan bloğun kenarına yapışmasın
              padding: r.chip == null ? const EdgeInsets.symmetric(horizontal: 12) : null,
              child: Row(
                children: [
                  chipOf(r.chip, rev: lit),
                  Expanded(
                    child: Text(
                      r.label,
                      locale: r.locale,
                      style: label.copyWith(color: ink),
                    ),
                  ),
                  if (r.value.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Text(
                      nb(r.value),
                      style: value.copyWith(color: ink),
                      textAlign: TextAlign.right,
                    ),
                  ],
                ],
              ),
            );
          },
        );
      case GapRow():
        return ExcludeSemantics(child: Container(height: 22, decoration: _rowLine(c.ink)));
      case GroupRow r:
        return Container(
          padding: const EdgeInsets.only(top: 18, bottom: 6),
          decoration: _rowLine(c.ink),
          child: Semantics(header: true, child: Text(r.label, locale: r.locale, style: lcdStyle(16, FontWeight.w800, c.ink, height: 1.2))),
        );
      case GlyphRow r:
        return Pressable(
          label: [r.label, ?r.reading, ?r.note].join(', '),
          onTap: r.onTap,
          builder: (context, down) {
            final ink = down ? c.lcd : c.ink;
            return Container(
              constraints: const BoxConstraints(minHeight: _rowH),
              decoration: _rowLine(c.ink, top: topLine).copyWith(color: down ? c.ink : null),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: r.label,
                            style: label.copyWith(
                              color: ink,
                              decoration: r.onTap == null ? null : TextDecoration.underline,
                              decorationColor: ink,
                              decorationThickness: 1.5,
                            ),
                          ),
                          if (r.note != null) TextSpan(text: '  ${r.note}', style: lcdStyle(15, FontWeight.w800, ink)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Lcd(
                    colors: down ? c.inverted : c,
                    child: SegView(positions: r.positions, masks: r.masks, width: 120, maxHeight: 26, pad: 3),
                  ),
                ],
              ),
            );
          },
        );
      case StepRow r:
        return Container(
          constraints: const BoxConstraints(minHeight: _rowH),
          decoration: _rowLine(c.ink, top: topLine),
          child: Row(
            children: [
              Expanded(child: Text(r.label, style: label, locale: r.labelLocale)),
              _Repeat(enabled: r.enabled, onStep: () => r.onStep(-1), label: r.decLabel, text: '−'),
              const SizedBox(width: 5),
              _Repeat(enabled: r.enabled, onStep: () => r.onStep(1), label: r.incLabel, text: '+'),
            ],
          ),
        );
    }
  }
}

/// Basılı tutulunca 400 ms sonra 90 ms'de bir yineleyen parça.
class _Repeat extends StatefulWidget {
  const _Repeat({required this.enabled, required this.onStep, required this.label, required this.text});
  final bool enabled;
  final VoidCallback onStep;
  final String label;
  final String text;

  @override
  State<_Repeat> createState() => _RepeatState();
}

class _RepeatState extends State<_Repeat> {
  Timer? _wait, _rep;
  bool _down = false;

  void _stop() {
    _wait?.cancel();
    _rep?.cancel();
    if (_down && mounted) setState(() => _down = false);
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final lit = _down && widget.enabled;
    return Semantics(
      button: true,
      enabled: widget.enabled,
      label: widget.label,
      onTap: widget.enabled ? widget.onStep : null,
      excludeSemantics: true,
      child: DeskFocus(
        onActivate: widget.enabled ? widget.onStep : null,
        child: Listener(
          onPointerDown: widget.enabled
              ? (_) {
                  setState(() => _down = true);
                  widget.onStep();
                  _wait = Timer(const Duration(milliseconds: 400), () {
                    _rep = Timer.periodic(const Duration(milliseconds: 90), (_) => widget.onStep());
                  });
                }
              : null,
          onPointerUp: (_) => _stop(),
          onPointerCancel: (_) => _stop(),
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: lit ? c.ink : c.ghost, borderRadius: BorderRadius.circular(3)),
            child: Text(widget.text, style: lcdStyle(22, FontWeight.w800, lit ? c.lcd : c.ink, height: 1.1)),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ ekran tanımı
class BackTo {
  const BackTo(this.target, this.onTap);

  /// Ekran okuyucu için: nereye dönülür.
  final String target;
  final VoidCallback onTap;
}

class CtaSpec {
  const CtaSpec(this.label, this.onTap, {this.busy = false, this.busyLabel});
  final String label;

  /// null: basılamaz (sönük parça).
  final VoidCallback? onTap;
  final bool busy;

  /// Beklerken düğmenin yazısı; verilmezse "Yazılıyor".
  final String? busyLabel;
}

class MoreSpec {
  const MoreSpec(this.label, this.onTap);
  final String label;
  final VoidCallback? onTap;
}

enum Tab { saat, yuzler, ayarlar }

class Spec {
  const Spec({
    required this.tab,
    required this.head,
    this.cursor = false,
    this.live = false,
    this.headSemantic,
    this.face,
    this.back,
    this.off = false,
    this.done = false,
    this.list = false,
    this.notabs = false,
    this.paras = const [],
    this.rows = const [],
    this.extra,
    this.menu,
    this.cta,
    this.more,
    this.scan = false,
    this.progress,
    this.err,
    this.firstRowLine,
    this.hero,
    this.navRight,
    this.note,
    this.paraSemantics = const [],
    this.card,
    this.timer,
    this.paraLocales = const [],
    this.headName,
  });

  /// Aynı sayfa, gövdenin başında kısa bir onay satırıyla ("Ana menüye eklendi."). Yerleşim değişmez (liste ya da değil):
  /// sayfa ilk açılışta başka bir düzene sıçramasın; uzarsa dış kaydırma kayar.
  Spec withNote(String text) => Spec(
    tab: tab,
    head: head,
    cursor: cursor,
    live: live,
    headSemantic: headSemantic,
    face: face,
    back: back,
    off: off,
    done: done,
    list: list,
    notabs: notabs,
    paras: paras,
    rows: rows,
    extra: extra,
    menu: menu,
    cta: cta,
    more: more,
    scan: scan,
    progress: progress,
    err: err,
    firstRowLine: firstRowLine,
    hero: hero,
    navRight: navRight,
    note: text,
    paraSemantics: paraSemantics,
    card: card,
    timer: timer,
    paraLocales: paraLocales,
    headName: headName,
  );

  final Tab tab;
  final List<String> head;
  final bool cursor;

  /// Başlık değişen bir sayı (saat, süre): rakamlar eşit genişlikte.
  final bool live;
  final String? headSemantic;

  /// Başlıktaki yazar metni (yabancı modun adı) ve dili ([Headline.nameLocale]). null: başlık ekranın dilinde.
  final (String, Locale)? headName;

  /// Gezinme satırının sağındaki ters parça: bu ekranın saatteki yüzü.
  final String? face;
  final BackTo? back;

  /// Saat bağlı değil: üstteki LAP söner.
  final bool off;

  /// Bütün parçalar yandı: ekran tersine döner.
  final bool done;

  /// Liste ekranı: çizgi daha yukarıda, gövde kayar.
  final bool list;

  /// Onay isteyen ya da yarıda bırakılamayan ekran: sekmeler yok, yerinde [more].
  final bool notabs;
  final List<String> paras;
  final List<RowSpec> rows;

  /// Satırlardan önce çizilen özel parça (numara alanı, menü listesi).
  final Widget? extra;

  /// Yüzler sekmesinin üç görünümünden hangisi (0 ana, 1 ikinci, 2 modlar).
  final int? menu;
  final CtaSpec? cta;
  final MoreSpec? more;
  final bool scan;

  /// 0–1: yükleme ilerlemesi.
  final double? progress;
  final String? err;

  /// İlk satırın üst çizgisi (paragraftan sonra gelen satır listesi); verilmezse paragraf varsa çizilir.
  final bool? firstRowLine;

  /// Başlığın yerinde çizilen özel parça (yazı düzenleyicisi); kalan yüksekliği alır. Verilirse [head] yalnız
  /// ekran okuyucu içindir.
  final Widget Function(double maxHeight)? hero;

  /// Gezinme satırının sağında [face] yerine çizilen parça (yazının saatteki yeri).
  final Widget? navRight;

  /// Gövdenin başındaki kalın onay satırı (yapılan işin sonucu).
  final String? note;

  /// Paragrafların ekran okuyucu metni, ekrandakinden farklıysa (sırayla; null ya da eksik: ekrandaki).
  final List<String?> paraSemantics;

  /// Paragrafların dili, ekranın dilinden farklı olabiliyorsa (sırayla; null ya da eksik: ekranın dili). Yazarın açıklaması
  /// veridir, çevrilmez: ekran okuyucu onu yazıldığı dilde okur.
  final List<Locale?> paraLocales;

  /// Gezinme satırının yerinde, ortalı ve en üste dayalı parça (açılış ekranındaki sahip kartı ya da "Sahiplik ekle").
  /// Yalnız geri tuşu olmayan ekranlarda; en geniş 338. Gezinme satırından uzunsa fark başlığın üstündeki boşluktan alınır.
  final Widget? card;

  /// Geri sayım (saatte onay): yanan parça sayısı (12'den), kalan süre ("29 sn") ve ekran okuyucu metni.
  final ({int lit, String text, String label})? timer;
}

// ------------------------------------------------------------------ çizim
class LcdPage extends StatelessWidget {
  const LcdPage({super.key, required this.spec, required this.onTab, this.onMenu, this.fade = 1, this.scroll});

  final Spec spec;
  final void Function(Tab) onTab;
  final void Function(int)? onMenu;

  /// Uygulamanın kendi yaptığı geçişte başlık ve gövde solar (0–1).
  final double fade;
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    final base = Lcd.of(context);
    final colors = spec.done ? base.inverted : base;
    return Lcd(
      colors: colors,
      child: _Body(page: this),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.page});
  final LcdPage page;

  @override
  Widget build(BuildContext context) {
    final s = page.spec;
    final c = Lcd.of(context);
    final l = AppLocalizations.of(context);
    final pad = MediaQuery.paddingOf(context);
    final fadeDur = Duration(milliseconds: page.fade < 1 ? 100 : 180);
    const ease = Cubic(0.23, 1, 0.32, 1);

    Widget swap(Widget w) => AnimatedOpacity(opacity: page.fade, duration: fadeDur, curve: ease, child: w);

    final top = SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('BLE91', style: lcdStyle(19, FontWeight.w800, c.ink, height: 1.2, ls: -0.01)),
            Semantics(
              label: s.off ? l.a11yWatchNotConnected : l.a11yWatchConnected,
              excludeSemantics: true,
              child: s.off
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(6, 1, 6, 0),
                      child: Text('LAP', style: lcdStyle(16, FontWeight.w800, c.ghost, height: 1.3, ls: 0.04)),
                    )
                  : const Inv('LAP'),
            ),
          ],
        ),
      ),
    );

    final nav = s.card != null && s.back == null
        ? Container(
            margin: const EdgeInsets.only(top: 8),
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.fromLTRB(26, 6, 26, 0),
            alignment: Alignment.topCenter,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 338), child: s.card),
          )
        : Container(
            height: 56,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 26),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (s.back != null)
                  BackKey(label: l.commonBack, semantic: l.a11yBack(s.back!.target), onTap: s.cta?.busy == true ? null : s.back!.onTap)
                else
                  const SizedBox.shrink(),
                if (s.navRight != null) s.navRight! else if (s.face != null) Inv(s.face!, size: 19, padding: const EdgeInsets.fromLTRB(9, 3, 9, 2)),
              ],
            ),
          );

    // ParaRow ve WidgetRow kendi üst boşluğunu getirir: son paragraf onlardan önce boşluk bırakmaz (iki kat olmasın)
    final rowsSpaced = s.rows.isNotEmpty && (s.rows.first is ParaRow || s.rows.first is WidgetRow);
    final paras = [
      for (var i = 0; i < s.paras.length; i++)
        Padding(
          padding: EdgeInsets.only(bottom: i == s.paras.length - 1 && ((s.rows.isEmpty || rowsSpaced) && s.extra == null) ? 0 : 14),
          child: Para(
            s.paras[i],
            semantic: i < s.paraSemantics.length ? s.paraSemantics[i] : null,
            locale: i < s.paraLocales.length ? s.paraLocales[i] : null,
          ),
        ),
    ];
    final firstLine = s.firstRowLine ?? s.paras.isNotEmpty;
    final rows = [for (var i = 0; i < s.rows.length; i++) RowView(s.rows[i], topLine: i == 0 && firstLine && s.extra == null)];
    final bodyChildren = <Widget>[
      if (s.note != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Para(s.note!, bold: true), // ekran okuyucuya yazma bitince duyurulur
        ),
      ...paras,
      ?s.extra,
      ...rows,
      if (s.err != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(liveRegion: true, child: Para(s.err!, bold: true)),
        ),
    ];

    final mbar = s.menu == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(26, 16, 26, 0),
            child: Semantics(
              container: true,
              label: l.a11yMenus,
              child: Row(
                children: [
                  for (final (i, k) in [l.menuMain, l.menuSecond, l.menuModes].indexed) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: Seg(
                        on: i == s.menu,
                        minHeight: 48,
                        minWidth: 0,
                        padding: const EdgeInsets.fromLTRB(2, 2, 2, 0),
                        label: k,
                        onTap: () => page.onMenu?.call(i),
                        child: Text(
                          k,
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: lcdStyle(16, FontWeight.w800, i == s.menu ? c.lcd : c.ink, height: 1.2, ls: -0.01),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );

    final bodyPad = EdgeInsets.fromLTRB(26, mbar != null ? 12 : 16, 26, 0);
    Widget body;
    if (s.list) {
      body = Expanded(
        child: swap(
          RawScrollbar(
            controller: page.scroll,
            // masaüstünde fareyle kaydırılır: içerik sığmıyorsa çubuk hep görünür (sığıyorsa çizilmez)
            thumbVisibility: isDesk && page.scroll != null,
            thumbColor: c.ink,
            thickness: 3,
            radius: const Radius.circular(2),
            child: SingleChildScrollView(
              controller: page.scroll,
              padding: bodyPad.copyWith(bottom: 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: bodyChildren),
            ),
          ),
        ),
      );
    } else {
      body = swap(
        Padding(
          padding: bodyPad,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: bodyChildren),
        ),
      );
    }

    Widget? footChild;
    if (s.progress != null) {
      footChild = Semantics(
        label: s.cta?.busy == true ? (s.cta?.busyLabel ?? s.head.join(' ')) : s.head.join(' '), // mod eklerken "Ekleniyor"
        value: pct(l.localeName, (s.progress! * 100).round()),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 58,
                child: Center(
                  child: Chips(mode: ChipsMode.progress, value: s.progress!),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Text(pct(l.localeName, (s.progress! * 100).round()), style: lcdStyle(19, FontWeight.w800, c.ink, tabular: true)),
          ],
        ),
      );
    } else if (s.timer != null) {
      final t = s.timer!;
      footChild = Semantics(
        label: t.label,
        excludeSemantics: true,
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 58,
                child: Center(
                  child: Chips(mode: ChipsMode.count, value: t.lit.toDouble()),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Text(t.text, style: lcdStyle(19, FontWeight.w800, c.ink, tabular: true)),
          ],
        ),
      );
    } else if (s.scan) {
      footChild = const SizedBox(
        height: 58,
        child: Center(child: Chips(mode: ChipsMode.scan)),
      );
    } else if (s.cta != null) {
      footChild = Cta(label: s.cta!.label, onTap: s.cta!.onTap, busyLabel: s.cta!.busy ? (s.cta!.busyLabel ?? l.statusWriting) : null);
    }
    final foot = footChild == null
        ? const SizedBox.shrink()
        : Container(constraints: const BoxConstraints(minHeight: 76), padding: const EdgeInsets.fromLTRB(26, 18, 26, 0), child: footChild);

    final rule = Container(height: 3, margin: const EdgeInsets.symmetric(horizontal: 26), color: c.ink);
    // Liste ekranı 428 px; masaüstünde pencere telefondan uzunsa liste aradaki kadar uzar (çizgi yine yerinde durur,
    // pencereyle birlikte yalnız liste uzar).
    final listH = 428 + (isDesk ? (MediaQuery.sizeOf(context).height - kDesignHeight).clamp(0.0, double.infinity) : 0.0);
    final low = s.list
        ? SizedBox(
            height: listH,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [rule, ?mbar, body, foot]),
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 225),
            child: IntrinsicHeight(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  rule,
                  ?mbar,
                  Expanded(
                    child: Align(alignment: Alignment.topLeft, child: body),
                  ),
                  foot,
                ],
              ),
            ),
          );

    final bottomPad = pad.bottom > 30 ? pad.bottom - 4 : 30.0;
    final tabs = s.notabs
        ? Container(
            constraints: BoxConstraints(minHeight: 60 + bottomPad),
            padding: const EdgeInsets.symmetric(horizontal: 22),
            alignment: Alignment.topLeft,
            child: s.more == null
                ? null
                : Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: MoreLink(label: s.more!.label, onTap: s.cta?.busy == true ? null : s.more!.onTap),
                  ),
          )
        : _Tabs(current: s.tab, onTab: s.cta?.busy == true ? null : page.onTab, bottom: bottomPad);

    // Klavye açılınca sayfa kendi boyunu korur, altına klavye kadar yer eklenir ve kayar: odaktaki alan görünür yere
    // gelir. Ağaç klavyeyle değişmez (alan odağını kaybetmesin diye kaydırıcı hep yerinde).
    final kb = MediaQuery.viewInsetsOf(context).bottom;
    final busy = s.cta?.busy == true;
    return _DeskKeys(
      back: busy ? null : s.back?.onTap,
      onTab: s.notabs || busy ? null : page.onTab,
      child: ColoredBox(
        color: c.lcd,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              children: [
                SizedBox(
                  height: s.hero != null && box.maxHeight < 800
                      ? 800
                      : (s.list && box.maxHeight < 667 ? 667 : box.maxHeight), // düzenleyici kısa ekranda kayar, tuval küçülmez
                  child: Padding(
                    padding: EdgeInsets.only(top: pad.top),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        top,
                        nav,
                        if (s.hero != null)
                          Expanded(
                            child: LayoutBuilder(
                              // en az 200 px'lik bütçe; sığmazsa ezilmez, orantılı küçülür (küçük telefon, büyük yazı)
                              builder: (context, box) => Align(
                                alignment: Alignment.bottomLeft,
                                child: swap(
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 22),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.bottomLeft,
                                      child: s.hero!(box.maxHeight < 200 ? 200 : box.maxHeight),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomLeft,
                              child: swap(
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 22),
                                  // kullanıcının yazdığı başlık (hesap adı) sığmazsa yalnız o küçülür; bilinen başlıklar zaten sığar
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.bottomLeft,
                                    child: Headline(s.head, cursor: s.cursor, live: s.live, semantic: s.headSemantic, nameLocale: s.headName),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                        low,
                        tabs,
                      ],
                    ),
                  ),
                ),
                SizedBox(height: kb),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Masaüstünde klavye: Esc ve ⌘[ geri tuşuyla aynı yere götürür, ⌘1, ⌘2, ⌘3 sekmeleri açar (Windows ve Linux'ta
/// Ctrl). Geri tuşu yoksa ya da sekme yoksa (onay ekranı, saate yazılırken) tuş bir şey yapmaz. Telefonda dinlenmez.
class _DeskKeys extends StatefulWidget {
  const _DeskKeys({required this.back, required this.onTab, required this.child});
  final VoidCallback? back;
  final void Function(Tab)? onTab;
  final Widget child;

  @override
  State<_DeskKeys> createState() => _DeskKeysState();
}

class _DeskKeysState extends State<_DeskKeys> {
  static final _digits = [LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit3];
  late final bool _on = isDesk;

  @override
  void initState() {
    super.initState();
    if (_on) HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void dispose() {
    if (_on) HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent) return false;
    final kb = HardwareKeyboard.instance;
    final cmd = defaultTargetPlatform == TargetPlatform.macOS ? kb.isMetaPressed : kb.isControlPressed;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape || (cmd && k == LogicalKeyboardKey.bracketLeft)) {
      final back = widget.back;
      if (back == null) return false;
      back();
      return true;
    }
    final i = _digits.indexOf(k);
    final onTab = widget.onTab;
    if (cmd && i >= 0 && onTab != null) {
      onTab(Tab.values[i]);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.current, required this.onTab, required this.bottom});
  final Tab current;
  final void Function(Tab)? onTab;
  final double bottom;

  @override
  Widget build(BuildContext context) {
    final c = Lcd.of(context);
    final l = AppLocalizations.of(context);
    final names = {Tab.saat: l.tabWatch, Tab.yuzler: l.tabFaces, Tab.ayarlar: l.tabSettings};
    return Semantics(
      container: true,
      label: l.a11yTabs,
      child: Padding(
        padding: EdgeInsets.fromLTRB(26, 10, 26, bottom),
        child: Row(
          children: [
            for (final (i, t) in Tab.values.indexed) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Pressable(
                  label: names[t],
                  selected: t == current,
                  onTap: onTab == null ? null : () => onTab!(t),
                  builder: (context, down) => SizedBox(
                    height: 50,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          height: 12,
                          decoration: BoxDecoration(color: t == current || down ? c.ink : c.ghost, borderRadius: BorderRadius.circular(2)),
                        ),
                        const SizedBox(height: 8),
                        // büyük yazıda sekme adı taşmaz, sığacak kadar küçülür
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(names[t]!, style: lcdStyle(16, t == current ? FontWeight.w800 : FontWeight.w600, c.ink, height: 1.4)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
