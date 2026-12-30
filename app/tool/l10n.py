#!/usr/bin/env python3
"""Uygulama metinleri: denetim ve taslaklar için üretim.

Kaynak: lib/l10n/app_<dil>.arb (Flutter'ın gen-l10n biçimi). Şablon dil Türkçe (app_tr.arb):
her anahtarın açıklaması ve yer tutucuları orada durur.

  python3 tool/l10n.py            denetler, referans ekranların metinler.js dosyasını yeniden üretir
  python3 tool/l10n.py dom DİL    referans ekranları o dilde açar, ekranda başka dilden metin kaldı mı bakar
  python3 tool/l10n.py yerlesim   dört referans sayfayı üç dilde açar: taşan, kayan, boş ekran ya da hizasız sıra var mı
  python3 tool/l10n.py denetle    hepsi: dom tr, dom en, dom de ve yerlesim; bir sorun bile varsa çıkış kodu 1

Referans ekranlar (kalıcı, tek kaynak): app/design/ekranlar/ (uygulama.html, ilk-acilis.html, sahiplik.html,
yazilar.html). Ekran değişikliği önce orada yapılır ve "denetle" temiz çıkmadan uygulamaya geçilmez.

Kurallar (denetim bunlara bakar):
- Her dilde aynı anahtarlar ve aynı yer tutucular bulunur; boş çeviri olmaz.
- Değişkene ek getirilmez ("{version}’i" gibi): ek, değere göre değişir. Cümle ek gerektirmeyecek biçimde kurulur.
- Saatin ekranında yazan metin ({chip}, 00, bOOt, bL OPEn, bL On, LAP) çevrilmez.
- Sayı içeren İngilizce metinde çoğul biçimi kullanılır ({days, plural, one{…} other{…}}).
- Başlıkta satır sonu metnin içindedir (\\n); her dil kendi satırlarını böler.
"""
import json
import pathlib
import re
import subprocess
import sys
from html.parser import HTMLParser

APP = pathlib.Path(__file__).resolve().parent.parent
L10N = APP / "lib" / "l10n"
DESIGN = APP / "design" / "ekranlar"      # referans ekranlar
OUT = DESIGN / "metinler.js"
TEMPLATE = "tr"
WATCH_TEXT = ["00", "bOOt", "bL OPEn", "bL On", "CR2016", "Bluetooth"]


def load():
    cats = {}
    for f in sorted(L10N.glob("app_*.arb")):
        data = json.loads(f.read_text(encoding="utf-8"))
        cats[f.stem[4:]] = data
    return cats


def placeholders(msg):
    """Yer tutucu adları: yalnız en dıştaki {ad} ve {ad, plural, …}; çoğul dallarının içindeki metin ad değildir."""
    out, depth = set(), 0
    for i, c in enumerate(msg):
        if c == "{":
            if depth == 0:
                m = re.match(r"\{(\w+)\s*[},]", msg[i:])
                if m:
                    out.add(m.group(1))
            depth += 1
        elif c == "}":
            depth -= 1
    return out


def check(cats):
    errs = []
    base = cats[TEMPLATE]
    keys = [k for k in base if not k.startswith("@")]
    for lang, cat in cats.items():
        mine = [k for k in cat if not k.startswith("@")]
        for k in keys:
            if k not in cat or not str(cat[k]).strip():
                errs.append(f"{lang}: '{k}' eksik ya da boş")
                continue
            if placeholders(cat[k]) != placeholders(base[k]):
                errs.append(f"{lang}: '{k}' yer tutucuları şablonla aynı değil")
            if re.search(r"\}[’'][a-zçğıöşü]", cat[k]):
                errs.append(f"{lang}: '{k}' değişkene ek getiriyor")
            for w in WATCH_TEXT:
                if w in base[k] and w not in cat[k]:
                    errs.append(f"{lang}: '{k}' içinde '{w}' korunmamış")
            if base[k].count("\n") > 1 or cat[k].count("\n") > 1:
                errs.append(f"{lang}: '{k}' başlığı ikiden çok satır")
        for k in mine:
            if k not in base:
                errs.append(f"{lang}: '{k}' şablonda yok")
    for k in keys:
        meta = base.get("@" + k, {})
        if placeholders(base[k]) != set(meta.get("placeholders", {})):
            errs.append(f"{TEMPLATE}: '{k}' yer tutucu açıklaması eksik ya da fazla")
    return keys, errs


def emit(cats, keys):
    data = {lang: {k: cat[k] for k in keys} for lang, cat in cats.items()}
    OUT.write_text(
        "// ÜRETİLMİŞ DOSYA: elle düzenleme. Kaynak lib/l10n/app_*.arb, üreten tool/l10n.py\n"
        "const L10N = " + json.dumps(data, ensure_ascii=False, indent=1) + ";\n" + HELPERS,
        encoding="utf-8",
    )


HELPERS = r"""
// Dil: ?lang=en gibi; yoksa Türkçe.
const LANG = (l => L10N[l] ? l : 'tr')(new URLSearchParams(location.search).get('lang'));
document.documentElement.lang = LANG;
// t('anahtar', { yerTutucu: değer }): ICU'nun bu projede kullanılan kısmı (yer tutucu ve çoğul).
function t(key, p = {}) {
  let m = L10N[LANG][key];
  if (m == null) return '⟦' + key + '⟧';
  // dalın içinde {ad} olabilir (Flutter # desteklemez): iki kat süslü ayraç
  m = m.replace(/\{(\w+),\s*plural,\s*((?:[^{}]|\{(?:[^{}]|\{\w+\})*\})*)\}/g, (_, n, body) => {
    const forms = {}; body.replace(/(=\d+|\w+)\s*\{((?:[^{}]|\{\w+\})*)\}/g, (_, sel, txt) => { forms[sel] = txt; });
    return (forms['=' + p[n]] ?? forms[new Intl.PluralRules(LANG).select(p[n])] ?? forms.other).replace(/#/g, p[n]);
  });
  return m.replace(/\{(\w+)\}/g, (_, n) => p[n] ?? '{' + n + '}');
}
const pct = n => new Intl.NumberFormat(LANG, { style: 'percent' }).format(n / 100).replace(/\s/g, '');
// sayı ile birimi, gün ile saati satır sonunda ayrılmaz
const nb = s => String(s).replace(/(\d) (?=[\p{L}%µ])/gu, '$1\u00a0').replace(/(dün|bugün|ile|today|yesterday|with|CR2016) (?=[\d%\p{L}])/gu, '$1\u00a0');
"""


class ScreenText(HTMLParser):
    """Telefon ekranının (.screen) içindeki görünen metni ve erişilebilirlik adlarını toplar."""

    VOID = {"input", "br", "img", "meta", "link", "hr"}

    def __init__(self):
        super().__init__()
        self.depth = 0
        self.out = []

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if self.depth == 0 and "screen" in (a.get("class") or "").split():
            self.depth = 1
        elif self.depth and tag not in self.VOID:
            self.depth += 1
        if self.depth:
            for n in ("aria-label", "placeholder"):
                if a.get(n):
                    self.out.append(a[n])

    def handle_endtag(self, tag):
        if self.depth and tag not in self.VOID:
            self.depth -= 1

    def handle_data(self, data):
        if self.depth and data.strip():
            self.out.append(data.strip())


# Dil seçimindeki dil adları kendi dillerinde yazılır, çevrilmez.
ENDONYMS = {"Türkçe", "English"}
# Kişi adları veridir, çevrilmez (geliştirici adı: Hakkında sayfası).
PROPER_NAMES = {"Emek Ulaş"}


def dump(url, budget=1500):
    chrome = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    return subprocess.run(
        [chrome, "--headless=new", "--disable-gpu", "--window-size=1440,1000", f"--virtual-time-budget={budget}", "--dump-dom", url],
        capture_output=True, text=True, timeout=120,
    ).stdout


def dom(lang):
    """Her ekranı o dilde açar; öbür dile özgü harf ya da sözcük, ya da çevrilmemiş anahtar (⟦…⟧) arar."""
    foreign = {"en": r"[çğıöşüäßÇĞİÖŞÜÄ]", "tr": r"\b(the|watch|your|is|of|and|to|die|der|und|Uhr)\b", "de": r"[çğışÇĞİŞ]|\b(the|watch|your|is|of|and)\b"}[lang]
    design = DESIGN
    states = re.findall(r"^\s+(\w+):\s+\{ name:", (design / "ilk-acilis.html").read_text(encoding="utf-8"), re.M)
    urls = [("uygulama.html", f"file://{design}/uygulama.html?lang={lang}")]
    urls += [(f"ilk-acilis.html#{st}", f"file://{design}/ilk-acilis.html?lang={lang}#{st}") for st in states]
    bad, total = 0, 0
    for name, url in urls:
        p = ScreenText()
        p.feed(dump(url))
        texts = sorted(set(p.out))
        total += len(texts)
        hits = [x for x in texts if x not in ENDONYMS and x not in PROPER_NAMES and (re.search(foreign, x) or "⟦" in x)]
        if hits or not texts:
            print(f"{name} [{lang}]: {len(hits)} sorunlu" + ("" if texts else " (ekran boş)"))
            for x in hits:
                print("   ", x)
        bad += len(hits) + (0 if texts else 1)
    print(f"[{lang}] {len(urls)} sayfa, {total} metin, {bad} sorun")
    return bad


PAGES = ["uygulama.html", "ilk-acilis.html", "sahiplik.html", "yazilar.html"]


def yerlesim():
    """Her sayfayı ?denetim ile açar; denetim.js'in yazdığı raporu okur (taşma, kayma, boş ekran, hizasız sıra, betik hatası)."""
    bad = 0
    for lang in ("tr", "en", "de"):
        for page in PAGES:
            m = re.search(r'<pre id="denetim">(.*?)</pre>', dump(f"file://{DESIGN}/{page}?lang={lang}&denetim", 4000), re.S)
            rep = __import__("html").unescape(m.group(1)).strip() if m else "rapor yok (sayfa açılmadı ya da denetim.js yüklenmedi)"
            if rep != "TEMIZ":
                lines = rep.splitlines()
                bad += len(lines)
                print(f"{page} [{lang}]: {len(lines)} sorun")
                for x in lines:
                    print("   ", x)
    print(f"yerleşim: {len(PAGES)} sayfa x 3 dil, {bad} sorun")
    return bad


def main():
    cats = load()
    keys, errs = check(cats)
    for e in errs:
        print("HATA", e)
    if errs:
        return 1
    emit(cats, keys)
    print(f"{len(keys)} anahtar, diller: {', '.join(cats)}; {OUT.name} yazıldı")
    if len(sys.argv) > 2 and sys.argv[1] == "dom":
        return 1 if dom(sys.argv[2]) else 0
    if len(sys.argv) > 1 and sys.argv[1] == "yerlesim":
        return 1 if yerlesim() else 0
    if len(sys.argv) > 1 and sys.argv[1] == "denetle":
        bad = sum(dom(l) for l in ("tr", "en", "de")) + yerlesim()
        print("DENETİM TEMİZ" if not bad else f"DENETİM: {bad} sorun")
        return 1 if bad else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
