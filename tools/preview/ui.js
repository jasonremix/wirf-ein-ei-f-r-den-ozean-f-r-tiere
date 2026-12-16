// UI-Vorschau: rendert den von ui-export.luau geschriebenen Baum der ScreenGuis als HTML.
// Eine Annäherung an Roblox' Layout:
// - UDim2 wird zu calc().
// - UIListLayout wird Flexbox, UIGridLayout wird Grid.
// - UICorner, UIStroke und UIGradient werden zu CSS.
// - TextScaled und UIAspectRatioConstraint werden nach dem Layout per JS nachgemessen.
const params = new URLSearchParams(location.search);
const data = await (await fetch(params.get('data'))).json();
document.body.style.width = data.width + 'px';
document.body.style.height = data.height + 'px';
if (params.get('bg')) {
  document.body.style.background = `url(/file?p=${encodeURIComponent(params.get('bg'))}) center / cover`;
}

const FONTS = {
  FredokaOne: ['Fredoka', 400],
  GothamBlack: ['Gotham', 900],
  GothamBold: ['Gotham', 700],
  GothamMedium: ['Gotham', 500],
  Gotham: ['Gotham', 400],
  SourceSansBold: ['Gotham', 700],
  SourceSans: ['Gotham', 400],
};
const rgba = (c, t = 0) => `rgba(${c[0]},${c[1]},${c[2]},${Math.max(0, Math.min(1, 1 - t))})`;
const ucalc = (s, o) => (s === 0 ? `${o}px` : o === 0 ? `${s * 100}%` : `calc(${s * 100}% + ${o}px)`);
const MOD = new Set(['UICorner', 'UIStroke', 'UIGradient', 'UIPadding', 'UIListLayout', 'UIGridLayout', 'UIScale',
  'UIAspectRatioConstraint', 'UISizeConstraint', 'UITextSizeConstraint']);
const post = []; // Nachmessungen in Baumreihenfolge

function mods(node) {
  const m = {};
  for (const c of node.children || []) if (MOD.has(c.class)) m[c.class] = c;
  return m;
}

// Wert einer Farb- bzw. Zahlenfolge an Stelle t (linear)
function sample(seq, t) {
  if (!seq || !seq.length) return null;
  if (t <= seq[0][0]) return seq[0][1];
  for (let i = 1; i < seq.length; i++) {
    const [t1, v1] = seq[i], [t0, v0] = seq[i - 1];
    if (t <= t1) {
      const a = (t - t0) / Math.max(1e-6, t1 - t0);
      return Array.isArray(v0) ? v0.map((x, k) => x + (v1[k] - x) * a) : v0 + (v1 - v0) * a;
    }
  }
  return seq[seq.length - 1][1];
}

// UIGradient als CSS-Verlauf über einer Grundfarbe (Roblox multipliziert Farbe und Transparenz)
function gradientCss(g, base, baseT) {
  const times = new Set([0, 1]);
  for (const [t] of g.color || []) times.add(t);
  for (const [t] of g.transparency || []) times.add(t);
  const off = g.offset ? (Math.abs(g.rotation % 180) === 90 ? g.offset[1] : g.offset[0]) : 0;
  const stops = [...times].sort((a, b) => a - b).map((t) => {
    const gc = sample(g.color, t) || [255, 255, 255];
    const gt = sample(g.transparency, t) || 0;
    const c = base.map((x, k) => Math.round((x * gc[k]) / 255));
    const alpha = (1 - baseT) * (1 - gt);
    return `${rgba(c, 1 - alpha)} ${((t + off) * 100).toFixed(1)}%`;
  });
  return `linear-gradient(${(g.rotation || 0) + 90}deg, ${stops.join(', ')})`;
}

function escapeHtml(s) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
}
function richText(s) {
  return escapeHtml(s)
    .replace(/&lt;font color="(#[0-9a-fA-F]{6}|rgb\([^)]*\))"&gt;/g, '<span style="color:$1">')
    .replace(/&lt;font[^&]*&gt;/g, '<span>')
    .replace(/&lt;\/font&gt;/g, '</span>')
    .replace(/&lt;(\/?)(b|i|u|s)&gt;/g, '<$1$2>')
    .replace(/&lt;br ?\/?&gt;/g, '<br>')
    .replace(/\n/g, '<br>')
    .replace(/&lt;\/?(stroke|uppercase|smallcaps|mark)[^&]*&gt;/g, '');
}

function buildText(node, el, m) {
  const isText = node.text !== undefined;
  if (!isText || node.text === '') return;
  const box = document.createElement('div');
  box.className = 'txt';
  const xa = { Left: 'flex-start', Center: 'center', Right: 'flex-end' }[node.xa] || 'center';
  const ya = { Top: 'flex-start', Center: 'center', Bottom: 'flex-end' }[node.ya] || 'center';
  box.style.justifyContent = xa;
  box.style.alignItems = ya;
  box.style.textAlign = { Left: 'left', Center: 'center', Right: 'right' }[node.xa] || 'center';
  const [family, weight] = FONTS[node.font] || ['Gotham', 700];
  const tw = document.createElement('div');
  tw.className = 'tw';
  tw.style.fontFamily = `${family}, 'Noto Color Emoji', sans-serif`;
  tw.style.fontWeight = weight;
  tw.style.fontSize = (node.textSize || 14) + 'px';
  tw.style.whiteSpace = node.wrapped ? 'normal' : 'nowrap';
  tw.style.maxWidth = '100%';
  const html = node.rich ? richText(node.text) : escapeHtml(node.text).replace(/\n/g, '<br>');
  // Umriss: UIStroke (Contextual) oder TextStroke
  const st = m.UIStroke && m.UIStroke.enabled !== false && m.UIStroke.mode !== 'Border' ? m.UIStroke : null;
  let strokeColor = null, strokeW = 0, strokeT = 0;
  if (st) { strokeColor = st.color; strokeW = st.thickness || 1; strokeT = st.t || 0; }
  else if (node.strokeT !== undefined && node.strokeT < 1) { strokeColor = node.strokeColor; strokeW = 1; strokeT = node.strokeT; }
  if (strokeColor) {
    const s = document.createElement('span');
    s.className = 'stroke';
    s.innerHTML = html;
    const shadows = [];
    for (let i = 0; i < 16; i++) {
      const a = (i / 16) * Math.PI * 2;
      shadows.push(`${(Math.cos(a) * strokeW).toFixed(2)}px ${(Math.sin(a) * strokeW).toFixed(2)}px 0 ${rgba(strokeColor, strokeT)}`);
    }
    s.style.textShadow = shadows.join(',');
    tw.appendChild(s);
  }
  const f = document.createElement('span');
  f.className = 'fill';
  f.innerHTML = html;
  const tc = node.textColor || [0, 0, 0];
  const g = m.UIGradient && m.UIGradient.enabled !== false ? m.UIGradient : null;
  if (g && (node.bgT ?? 1) >= 1) {
    f.style.backgroundImage = gradientCss(g, tc, node.textT || 0);
    f.style.webkitBackgroundClip = 'text';
    f.style.backgroundClip = 'text';
    f.style.color = 'transparent';
  } else {
    f.style.color = rgba(tc, node.textT || 0);
  }
  f.style.position = 'relative';
  tw.appendChild(f);
  box.appendChild(tw);
  el.appendChild(box);
  if (node.scaled) post.push(() => fitText(el, tw, m.UITextSizeConstraint));
}

function fitText(el, tw, constraint) {
  const W = el.clientWidth, H = el.clientHeight;
  if (W <= 0 || H <= 0) return;
  let lo = constraint?.minText || 1, hi = Math.min(100, constraint?.maxText || 100);
  tw.style.whiteSpace = tw.style.whiteSpace || 'nowrap';
  while (hi - lo > 0.5) {
    const mid = (lo + hi) / 2;
    tw.style.fontSize = mid + 'px';
    if (tw.scrollWidth <= W + 0.5 && tw.offsetHeight <= H + 0.5) lo = mid; else hi = mid;
  }
  tw.style.fontSize = lo + 'px';
}

// Nach dem Layout: Seitenverhältnis, Eckenradius mit Skalenanteil
function fixBox(el, node, m) {
  const ar = m.UIAspectRatioConstraint;
  if (ar) {
    const r = ar.ratio || 1;
    let w = el.offsetWidth, h = el.offsetHeight;
    if (ar.atype === 'ScaleWithParentSize') {
      if (ar.axis === 'Height') w = h * r; else h = w / r;
    } else if (w / Math.max(h, 1e-6) > r) w = h * r; else h = w / r;
    el.style.width = w + 'px';
    el.style.height = h + 'px';
  }
  const sc = m.UISizeConstraint;
  if (sc) {
    const [minW, minH] = sc.min || [0, 0], [maxW, maxH] = sc.max || [1e9, 1e9];
    el.style.width = Math.min(Math.max(el.offsetWidth, minW), maxW) + 'px';
    el.style.height = Math.min(Math.max(el.offsetHeight, minH), maxH) + 'px';
  }
  const c = m.UICorner;
  if (c && c.radius) {
    const min = Math.min(el.offsetWidth, el.offsetHeight);
    el.style.borderRadius = Math.min(c.radius[0] * min + c.radius[1], min / 2) + 'px';
  }
}

function render(node, parent, layout) {
  if (node.class === 'ScreenGui') {
    if (node.enabled === false) return;
    const el = document.createElement('div');
    el.className = 'g';
    el.style.inset = '0';
    el.dataset.name = node.name;
    parent.appendChild(el);
    for (const c of node.children || []) if (!MOD.has(c.class)) render(c, el, null);
    return;
  }
  if (node.visible === false) return;
  const m = mods(node);
  const el = document.createElement('div');
  el.className = 'g';
  el.dataset.name = node.name;
  const [xs, xo, ys, yo] = node.size || [0, 100, 0, 100];
  const auto = node.auto && node.auto !== 'None' ? node.auto : null;
  const autoX = auto === 'X' || auto === 'XY', autoY = auto === 'Y' || auto === 'XY';
  if (autoX) { el.style.minWidth = ucalc(xs, xo); el.style.width = 'max-content'; } else el.style.width = ucalc(xs, xo);
  if (autoY) { el.style.minHeight = ucalc(ys, yo); el.style.height = 'auto'; } else el.style.height = ucalc(ys, yo);
  if (layout) {
    el.style.position = 'relative';
    el.style.flexShrink = '0';
    if (layout === 'grid') { el.style.width = '100%'; el.style.height = '100%'; }
  } else {
    const [px, pxo, py, pyo] = node.pos || [0, 0, 0, 0];
    el.style.left = ucalc(px, pxo);
    el.style.top = ucalc(py, pyo);
  }
  const [ax, ay] = node.anchor || [0, 0];
  const sc = m.UIScale ? m.UIScale.scale : 1;
  const tf = [];
  if (!layout && (ax || ay)) tf.push(`translate(${-ax * 100}%, ${-ay * 100}%)`);
  if (node.rot) tf.push(`rotate(${node.rot}deg)`);
  if (sc !== 1) tf.push(`scale(${sc})`);
  if (tf.length) { el.style.transform = tf.join(' '); el.style.transformOrigin = `${ax * 100}% ${ay * 100}%`; }
  el.style.zIndex = String(node.z ?? 1);
  if (node.order !== undefined && layout) el.style.order = String(node.order);
  // Hintergrund
  const g = m.UIGradient && m.UIGradient.enabled !== false ? m.UIGradient : null;
  if (node.bg && node.bgT !== undefined && node.bgT < 1) {
    el.style.background = g ? gradientCss(g, node.bg, node.bgT) : rgba(node.bg, node.bgT);
  }
  if (node.class === 'CanvasGroup' && node.groupT) el.style.opacity = String(1 - node.groupT);
  // Rand (UIStroke im Border-Modus bzw. bei Rahmen ohne Text)
  const st = m.UIStroke;
  if (st && st.enabled !== false && (st.mode === 'Border' || node.text === undefined)) {
    el.style.boxShadow = `0 0 0 ${st.thickness || 1}px ${rgba(st.color || [0, 0, 0], st.t || 0)}`;
  }
  if (m.UICorner && m.UICorner.radius && m.UICorner.radius[0] === 0) el.style.borderRadius = m.UICorner.radius[1] + 'px';
  if (node.clip || node.class === 'ScrollingFrame') el.style.overflow = 'hidden';
  if (node.image) {
    // Bilder (rbxassetid) sind offline nicht verfügbar: angedeutet als getönte Fläche
    el.style.backgroundImage = `radial-gradient(circle, ${rgba(node.imageColor || [255, 255, 255], 0.55 + (node.imageT || 0) * 0.45)} 0 55%, transparent 56%)`;
  }
  if (node.class === 'ViewportFrame') {
    el.style.backgroundImage = 'radial-gradient(circle, rgba(255,255,255,.55) 0 35%, transparent 36%)';
  }
  parent.appendChild(el);
  // Innenfläche (UIPadding, Leinwand der ScrollingFrame, Layout)
  const inner = document.createElement('div');
  inner.className = 'inner';
  const p = m.UIPadding || {};
  const pad = (u) => (u ? ucalc(u[0], u[1]) : '0px');
  if (auto) {
    inner.style.position = 'relative';
    inner.style.padding = `${pad(p.t)} ${pad(p.r)} ${pad(p.b)} ${pad(p.l)}`;
    inner.style.minWidth = '100%';
    inner.style.minHeight = '100%';
  } else {
    inner.style.left = pad(p.l); inner.style.right = pad(p.r); inner.style.top = pad(p.t); inner.style.bottom = pad(p.b);
  }
  if (node.class === 'ScrollingFrame' && node.canvas) {
    const [cxs, cxo, cys, cyo] = node.canvas;
    if (cxs !== 0 || cxo !== 0) { inner.style.right = 'auto'; inner.style.width = ucalc(cxs, cxo); }
    if (cys !== 0 || cyo !== 0) { inner.style.bottom = 'auto'; inner.style.height = ucalc(cys, cyo); }
  }
  let childLayout = null;
  const list = m.UIListLayout, grid = m.UIGridLayout;
  if (list) {
    childLayout = 'list';
    const vertical = list.dir !== 'Horizontal';
    inner.style.display = 'flex';
    inner.style.flexDirection = vertical ? 'column' : 'row';
    if (list.wraps) inner.style.flexWrap = 'wrap';
    inner.style.gap = list.padding ? ucalc(list.padding[0], list.padding[1]) : '0px';
    const h = { Left: 'flex-start', Center: 'center', Right: 'flex-end' }[list.ha] || 'flex-start';
    const v = { Top: 'flex-start', Center: 'center', Bottom: 'flex-end' }[list.va] || 'flex-start';
    inner.style.justifyContent = vertical ? v : h;
    inner.style.alignItems = vertical ? h : v;
  } else if (grid) {
    childLayout = 'grid';
    const [cxs, cxo, cys, cyo] = grid.cell || [0, 100, 0, 100];
    const [pxs, pxo, pys, pyo] = grid.cellPad || [0, 5, 0, 5];
    inner.style.display = 'grid';
    inner.style.gridTemplateColumns = `repeat(auto-fill, ${ucalc(cxs, cxo)})`;
    inner.style.gridAutoRows = ucalc(cys, cyo);
    inner.style.columnGap = ucalc(pxs, pxo);
    inner.style.rowGap = ucalc(pys, pyo);
    inner.style.justifyContent = { Left: 'start', Center: 'center', Right: 'end' }[grid.ha] || 'start';
    inner.style.alignContent = { Top: 'start', Center: 'center', Bottom: 'end' }[grid.va] || 'start';
  }
  // Text liegt wie in Roblox unter den Kind-Elementen
  buildText(node, el, m);
  el.appendChild(inner);
  post.push(() => fixBox(el, node, m));
  let kids = (node.children || []).filter((c) => !MOD.has(c.class));
  const sortName = (list && list.sort === 'Name') || (grid && grid.sort === 'Name');
  if (sortName) kids = [...kids].sort((a, b) => a.name.localeCompare(b.name));
  else if (childLayout) kids = [...kids].sort((a, b) => (a.order || 0) - (b.order || 0));
  for (const c of kids) render(c, inner, childLayout);
}

for (const g of data.guis) render(g, document.body, null);
await document.fonts.ready;
for (const fn of post) fn();
// Text erst nach festen Boxen einpassen (zweiter Durchgang)
for (const fn of post) fn();
// Prüfung: ragt etwas aus einem Menüfenster heraus (ohne abschneidenden Vorfahren)?
function pathOf(el) {
  const parts = [];
  for (let e = el; e && e !== document.body; e = e.parentElement) if (e.dataset.name) parts.unshift(e.dataset.name);
  return parts.slice(-4).join('/');
}
const issues = [];
for (const win of document.querySelectorAll('[data-name^="Panel_"]')) {
  const wr = win.getBoundingClientRect();
  if (wr.width === 0) continue;
  for (const el of win.querySelectorAll('.g')) {
    let clipped = false;
    for (let e = el.parentElement; e && e !== win; e = e.parentElement) {
      if (e.classList.contains('g') && getComputedStyle(e).overflow === 'hidden') { clipped = true; break; }
    }
    if (clipped || el.closest('[data-name="Close"]')) continue;
    const r = el.getBoundingClientRect();
    if (r.width === 0 || r.height === 0) continue;
    const out = Math.max(wr.left - r.left, r.right - wr.right, wr.top - r.top, r.bottom - wr.bottom);
    if (out > 3) issues.push(`${pathOf(el)} ragt ${Math.round(out)}px heraus`);
  }
}
// Überlappende Texte (Geschwister mit Text, die sich deutlich überschneiden)
for (const win of document.querySelectorAll('[data-name^="Panel_"]')) {
  const texts = [...win.querySelectorAll('.tw')].filter((t) => t.offsetParent !== null);
  for (let i = 0; i < texts.length; i++) {
    const a = texts[i].getBoundingClientRect();
    for (let j = i + 1; j < texts.length; j++) {
      const b = texts[j].getBoundingClientRect();
      const ox = Math.min(a.right, b.right) - Math.max(a.left, b.left);
      const oy = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
      if (ox > 4 && oy > 4 && texts[i].closest('.g') !== texts[j].closest('.g')) {
        const ea = texts[i].closest('.g'), eb = texts[j].closest('.g');
        if (ea.contains(eb) || eb.contains(ea)) continue;
        issues.push(`Text überlappt: ${pathOf(ea)} | ${pathOf(eb)}`);
      }
    }
  }
}
window.__issues = issues;
for (const i of issues.slice(0, 25)) console.error('PRÜFUNG: ' + i);
if (issues.length > 25) console.error(`PRÜFUNG: … ${issues.length - 25} weitere`);
window.__done = true;
