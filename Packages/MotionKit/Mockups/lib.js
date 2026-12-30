// Shared drawing helpers for the SVG mock-ups. Sample data only.
const fs = require('fs'), path = require('path');
const { chromium } = require('playwright');
const body = JSON.parse(fs.readFileSync(path.join(__dirname, 'out/body.json')));

const themes = {
  light: { page: '#f2f2f7', card: '#ffffff', ink: '#111114', sub: '#6c6c72', line: '#e3e3e8',
    skin: '#ececf0', muscle: '#d3d3da', ramp: ['#d3d3da', '#b4cdf6', '#76a1ea', '#3b6fd0', '#173f91'],
    red: '#C8202F', blue: '#1550C0', yellow: '#F4B400', green: '#0B7A3E', positive: '#1d7f3f' },
  dark: { page: '#000000', card: '#1c1c1e', ink: '#f5f5f7', sub: '#9a9aa1', line: '#343438',
    skin: '#2b2b2e', muscle: '#47474c', ramp: ['#47474c', '#2c4a7c', '#3d6fbd', '#5f9af2', '#b4d3ff'],
    red: '#E5484D', blue: '#4B83F0', yellow: '#F4B400', green: '#2FA562', positive: '#43c56a' },
};

const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;');
const text = (x, y, s, o = {}) => `<text x="${x}" y="${y}" font-size="${o.size || 15}" font-weight="${o.weight || 400}"`
  + ` fill="${o.fill}" text-anchor="${o.anchor || 'start'}">${esc(s)}</text>`;
const rect = (x, y, w, h, r, fill, extra = '') => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}" ${extra}/>`;

// A figure `h` pixels tall with its top-left at (x, y). `fill(group)` returns a colour or null.
function figure(t, view, x, y, h, fill = () => null) {
  const k = h / 200, v = body.views[view];
  let out = `<g transform="translate(${x} ${y}) scale(${k})"><path d="${body.silhouette}" fill="${t.skin}"/>`;
  for (const d of v.details) out += `<path d="${d}" fill="${t.muscle}" opacity="0.55"/>`;
  for (const [g, ds] of Object.entries(v.regions))
    for (const d of ds) out += `<path d="${d}" fill="${fill(g) || t.muscle}"/>`;
  return out + '</g>';
}

// Square badge: one muscle highlighted, cropped around it.
function badge(t, group, x, y, size, color, id) {
  const b = body.badges[group], [bx, by, bw, bh] = b.box;
  return `<clipPath id="${id}">${rect(x, y, size, size, size * 0.24, '#000')}</clipPath>`
    + rect(x, y, size, size, size * 0.24, t.card, `stroke="${t.line}"`)
    + `<g clip-path="url(#${id})"><svg x="${x}" y="${y}" width="${size}" height="${size}" viewBox="${bx} ${by} ${bw} ${bh}">`
    + figure(t, b.view, 0, 0, 200, g => g === group ? color : null) + '</svg></g>';
}

async function shoot(name, width, height, content, bg) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${width}" height="${height}" viewBox="0 0 ${width} ${height}"`
    + ` font-family="'SF Pro Rounded', Inter, 'DejaVu Sans', sans-serif" style="font-variant-numeric:tabular-nums">`
    + rect(0, 0, width, height, 0, bg) + content + '</svg>';
  const browser = await chromium.launch(), page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 2 });
  await page.setContent(`<style>body{margin:0}</style>${svg}`);
  await page.screenshot({ path: name });
  await browser.close();
}

module.exports = { themes, text, rect, figure, badge, shoot };
