// Shared drawing helpers for the SVG mock-ups. Sample data only.
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const body = JSON.parse(fs.readFileSync(path.join(__dirname, 'out/body.json')));

const themes = {
  light: { dark: false, page: '#f2f2f7', card: '#ffffff', ink: '#111114', sub: '#66666c', line: '#e3e3e8',
    skin: '#e9e9ee', muscle: '#d1d1d8', hair: '#b9b9c2', ramp: body.ramp.light, accent: '#C8202F', help: '#e59aa1',
    red: '#C8202F', blue: '#1550C0', yellow: '#F4B400', green: '#0B7A3E', positive: '#146c34', onFill: '#ffffff' },
  dark: { dark: true, page: '#000000', card: '#1c1c1e', ink: '#f5f5f7', sub: '#a1a1a8', line: '#3a3a3f',
    skin: '#3d3d43', muscle: '#57575f', hair: '#6c6c75', ramp: body.ramp.dark, accent: '#E5484D', help: '#8e4a4f',
    red: '#E5484D', blue: '#4B83F0', yellow: '#F4B400', green: '#2FA562', positive: '#43c56a', onFill: '#111114' },
};

// Text contrast of at least 4.5:1, checked for every pair the sheets use.
const lum = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255)
  .map(v => v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4).reduce((s, v, i) => s + v * [0.2126, 0.7152, 0.0722][i], 0);
const contrast = (a, b) => (Math.max(lum(a), lum(b)) + 0.05) / (Math.min(lum(a), lum(b)) + 0.05);
function check(fg, bg) {
  const c = contrast(fg, bg);
  if (c < 4.5) throw new Error(`contrast ${c.toFixed(2)} for ${fg} on ${bg}`);
}
for (const t of Object.values(themes)) {
  for (const bg of [t.card, t.page]) { check(t.ink, bg); check(t.sub, bg); }
  check(t.positive, t.card);
  check(t.onFill, t.red); check(t.onFill, t.ink === '#111114' ? t.blue : t.green);
  check('#111114', t.yellow);
}

const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
// Keeps numbers and units in their left-to-right order inside Hebrew text.
const ltr = s => `\u2066${s}\u2069`;

// One sheet of `width` units. In Hebrew the layout is mirrored: every x is counted from the right, while the
// drawings themselves (bodies, bar, charts marked `ltr`) keep their own direction.
function painter(t, width, rtl = false) {
  const X = x => rtl ? width - x : x;
  const L = (x, w) => rtl ? width - x - w : x; // left edge of a mirrored box
  const rect = (x, y, w, h, r, fill, extra = '') =>
    `<rect x="${L(x, w)}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}" ${extra}/>`;
  // `anchor` is logical: start is the reading start in either direction.
  const text = (x, y, s, o = {}) => `<text x="${o.raw ? x : X(x)}" y="${y}" font-size="${o.size || 15}" font-weight="${o.weight || 400}"`
    + ` fill="${o.fill || t.ink}" text-anchor="${o.anchor || 'start'}" direction="${rtl && !o.raw ? 'rtl' : 'ltr'}">${esc(s)}</text>`;
  const card = (x, y, w, h, title, note) => rect(x, y, w, h, 16, t.card)
    + (title ? text(x + 16, y + 30, title, { size: 17, weight: 600 }) : '')
    + (note ? text(x + w - 16, y + 30, note, { size: 13, fill: t.sub, anchor: 'end' }) : '');
  return { t, rtl, width, X, L, rect, text, card,
    figure: (view, x, y, h, fill) => figure(t, view, L(x, h / 2), y, h, fill),
    badge: (entry, x, y, size, id, color, help) => badge(t, entry, L(x, size), y, size, id, color, help),
  };
}

// A figure `h` units tall with its top-left at (x, y). `fill(muscle)` returns a colour or null.
function figure(t, view, x, y, h, fill = () => null) {
  const k = h / 200, v = body.views[view];
  let out = `<g transform="translate(${x} ${y}) scale(${k})"><path d="${body.silhouette}" fill="${t.skin}"/>`;
  for (const d of v.hair) out += `<path d="${d}" fill="${t.hair}"/>`;
  for (const d of v.details) out += `<path d="${d}" fill="${t.muscle}" opacity="0.5"/>`;
  for (const [m, ds] of Object.entries(v.regions))
    for (const d of ds) out += `<path d="${d}" fill="${fill(m) || t.muscle}"/>`;
  return out + '</g>';
}

// Square badge around the main muscles of an exercise; helpers are tinted more softly.
function badge(t, entry, x, y, size, id, color = t.accent, help = t.help) {
  const [bx, by, bw, bh] = entry.box, r = size * 0.24;
  const square = f => `<rect x="${x}" y="${y}" width="${size}" height="${size}" rx="${r}" ${f}/>`;
  const fill = m => entry.muscles.includes(m) ? color : (entry.helping || []).includes(m) ? help : null;
  return `<clipPath id="${id}">${square('')}</clipPath>` + square(`fill="${t.card}"`)
    + `<g clip-path="url(#${id})"><svg x="${x}" y="${y}" width="${size}" height="${size}" viewBox="${bx} ${by} ${bw} ${bh}">`
    + figure(t, entry.view, 0, 0, 200, fill) + '</svg></g>' + square(`fill="none" stroke="${t.line}"`);
}

async function shoot(name, width, height, content, bg) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}"`
    + ` font-family="'SF Pro Rounded', Inter, 'DejaVu Sans', sans-serif" style="font-variant-numeric:tabular-nums">`
    + `<rect width="${width}" height="${height}" fill="${bg}"/>` + content + '</svg>';
  const browser = await chromium.launch(), page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 2 });
  await page.setContent(`<style>body{margin:0}</style>${svg}`);
  await page.screenshot({ path: name });
  await browser.close();
}

module.exports = { themes, body, painter, figure, badge, shoot, ltr, check };
