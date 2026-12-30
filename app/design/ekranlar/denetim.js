// Yerleşim denetimi: sayfa ?denetim ile açılınca her telefon ekranına bakar ve sonucu <pre id="denetim"> içine yazar.
// tool/l10n.py yerlesim bu raporu okur. Bakılanlar: ekranın dışına taşan ya da kayan öğe, kendi kutusundan taşan yazı,
// çevirisi bulunmayan anahtar (⟦…⟧), boş ekran ve sayfadaki betik hatası. Denetim yalnız okur, ekranı değiştirmez.
(() => {
  if (!new URLSearchParams(location.search).has('denetim')) return;
  const errs = [];
  addEventListener('error', e => errs.push('betik hatası: ' + e.message));
  const visible = el => { const r = el.getBoundingClientRect(), cs = getComputedStyle(el);
    return r.width > 0 && r.height > 0 && cs.visibility !== 'hidden' && cs.display !== 'none' && !el.closest('[hidden],[aria-hidden="true"].home'); };
  const run = () => {
    const out = [...errs];
    document.querySelectorAll('.screen').forEach((sc, n) => {
      const fig = sc.closest('figure'), name = (fig?.querySelector('figcaption')?.textContent || sc.dataset.id || '#' + n).trim();
      const box = sc.getBoundingClientRect(), bad = new Set();
      sc.querySelectorAll('*').forEach(el => {
        if (!visible(el) || el.closest('.say')) return;
        const r = el.getBoundingClientRect();
        if (r.left < box.left - 1 || r.right > box.right + 1) bad.add('ekranın dışına taşıyor: ' + desc(el));
        if (['P', 'SPAN', 'B', 'BUTTON', 'H2', 'SMALL', 'LABEL'].includes(el.tagName) && el.scrollWidth > el.clientWidth + 2 && getComputedStyle(el).overflowX !== 'visible')
          bad.add('yazı kutusundan taşıyor: ' + desc(el));
      });
      if (sc.textContent.includes('⟦')) bad.add('çevirisi olmayan anahtar: ' + (sc.textContent.match(/⟦[^⟧]*⟧/g) || []).join(' '));
      const h = sc.querySelector('h2'), body = sc.querySelector('.body');
      if (h && !h.textContent.trim() && body && !body.textContent.trim()) bad.add('ekran boş');
      bad.forEach(b => out.push(name + ' :: ' + b));
    });
    // Sıra hizası: aynı satırdaki telefonların üst kenarı aynı olmalı, kutu telefondan geniş olmamalı.
    const lines = new Map();
    document.querySelectorAll('figure').forEach(fig => { const ph = fig.querySelector('.phone'); if (!ph || !visible(ph)) return;
      const cap = (fig.querySelector('figcaption')?.textContent || '').trim(), fr = fig.getBoundingClientRect(), pr = ph.getBoundingClientRect();
      if (fr.width > pr.width + 2) out.push(cap + ' :: açıklama kutuyu genişletiyor (telefon kayar)');
      const key = fig.parentElement; if (!lines.has(key)) lines.set(key, []); lines.get(key).push([Math.round(fr.top), Math.round(pr.top), cap]); });
    lines.forEach(list => { const byRow = {}; list.forEach(([ft, pt, cap]) => (byRow[ft] ||= []).push([pt, cap]));
      Object.values(byRow).forEach(r => { const tops = new Set(r.map(x => x[0])); if (tops.size > 1) out.push('hizasız sıra: ' + r.map(x => x[1]).join(' | ')); }); });
    const pre = document.createElement('pre'); pre.id = 'denetim'; pre.textContent = out.length ? out.join('\n') : 'TEMIZ';
    document.body.append(pre);
  };
  const desc = el => (el.tagName.toLowerCase() + (el.className && typeof el.className === 'string' ? '.' + el.className.trim().split(/\s+/).join('.') : '')
    + ' "' + (el.textContent || '').trim().slice(0, 40) + '"');
  addEventListener('load', () => setTimeout(run, 900));
})();
