const { themes, text, rect, badge, shoot } = require('./lib');
const out = process.argv[2] || __dirname + '/out';
const card = (t, x, y, w, h, title) => rect(x, y, w, h, 16, t.card) + text(x + 16, y + 30, title, { size: 17, weight: 600, fill: t.ink });
const line = (x1, y1, x2, y2, c, w = 1, extra = '') => `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${c}" stroke-width="${w}" ${extra}/>`;
const circle = (x, y, r, fill, extra = '') => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${extra}/>`;
const onFill = (t, c) => c === t.yellow ? '#111114' : '#ffffff';
// Arc clockwise from 12 o'clock over `share` of the circle.
function arc(x, y, r, from, to, color, width, cap = 'round') {
  const p = a => `${x + r * Math.sin(a * 2 * Math.PI)} ${y - r * Math.cos(a * 2 * Math.PI)}`;
  return `<path d="M${p(from)}A${r} ${r} 0 ${to - from > 0.5 ? 1 : 0} 1 ${p(to)}" fill="none" stroke="${color}" stroke-width="${width}" stroke-linecap="${cap}"/>`;
}

function consistency(t, x, y) {
  let s = card(t, x, y, 468, 372, 'Consistency') + text(x + 452, y + 30, '28 of 31 planned', { size: 13, fill: t.sub, anchor: 'end' });
  const plan = { 0: ['UA', t.red], 1: ['LA', t.blue], 3: ['UB', t.yellow], 4: ['LB', t.green] };
  const missed = new Set(['1:3', '3:4', '4:1']), days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const weeks = ['Nov 8', '15', '22', '29', 'Dec 6', '13', '20', '27'];
  weeks.forEach((w, i) => s += text(x + 70 + i * 49 + 20, y + 58, w, { size: 11, fill: t.sub, anchor: 'middle' }));
  days.forEach((d, j) => {
    const cy = y + 68 + j * 36;
    s += text(x + 16, cy + 21, d, { size: 13, fill: t.sub });
    weeks.forEach((w, i) => {
      const cx = x + 70 + i * 49, p = plan[j], future = i === 7 && j > 3;
      if (!p) s += circle(cx + 20, cy + 16, 2, t.line);
      else if (future) s += rect(cx + 4, cy, 32, 32, 8, 'none', `stroke="${t.line}" stroke-width="1.5"`) + text(cx + 20, cy + 21, p[0], { size: 11, fill: t.sub, anchor: 'middle' });
      else if (missed.has(i + ':' + j)) s += rect(cx + 4, cy, 32, 32, 8, 'none', `stroke="${t.sub}" stroke-width="1.5" stroke-dasharray="4 3"`) + text(cx + 20, cy + 21, '–', { fill: t.sub, anchor: 'middle' });
      else s += rect(cx + 4, cy, 32, 32, 8, p[1]) + text(cx + 20, cy + 21, p[0], { size: 12, weight: 700, fill: onFill(t, p[1]), anchor: 'middle' });
    });
  });
  const key = [['UA Upper A', t.red], ['LA Lower A', t.blue], ['UB Upper B', t.yellow], ['LB Lower B', t.green]];
  key.forEach(([n, c], i) => s += rect(x + 16 + i * 92, y + 336, 10, 10, 3, c) + text(x + 31 + i * 92, y + 346, n, { size: 11, fill: t.sub }));
  s += rect(x + 390, y + 335, 12, 12, 3, 'none', `stroke="${t.sub}" stroke-dasharray="3 2"`) + text(x + 408, y + 346, 'missed', { size: 11, fill: t.sub });
  return s;
}

function sparklines(t, x, y) {
  let s = card(t, x, y, 468, 250, 'Recent results') + text(x + 452, y + 30, 'top set, last 6 sessions', { size: 13, fill: t.sub, anchor: 'end' });
  [['chest', 'Bench Press', [72.5, 75, 75, 77.5, 77.5, 80], '80 kg × 8', '+7.5 kg'],
   ['quads', 'Leg Press', [150, 160, 160, 160, 160, 160], '160 kg × 12', 'same'],
   ['back', 'Barbell Row', [70, 70, 67.5, 65, 67.5, 65], '65 kg × 10', '−5 kg']].forEach(([g, n, v, now, d], i) => {
    const ry = y + 52 + i * 64, lo = Math.min(...v), span = Math.max(...v) - lo || 1;
    const pts = v.map((n, k) => [x + 222 + k * 17, ry + 36 - (n - lo) / span * 26]);
    s += badge(t, g, x + 16, ry, 44, t.ink, `sp${t.card}${i}`) + text(x + 70, ry + 19, n, { weight: 600, fill: t.ink })
      + text(x + 70, ry + 38, d, { size: 13, fill: t.sub })
      + `<polyline points="${pts.map(p => p.join(',')).join(' ')}" fill="none" stroke="${t.sub}" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>`
      + circle(...pts[5], 4, t.ink) + text(x + 452, ry + 29, now, { size: 17, weight: 700, fill: t.ink, anchor: 'end' });
  });
  return s;
}

function rings(t, x, y) {
  let s = card(t, x, y, 468, 236, 'Set progress and rest timer');
  const cx = x + 122, cy = y + 130, done = 3, total = 5, gap = 0.028;
  for (let i = 0; i < total; i++) s += arc(cx, cy, 68, i / total + gap, (i + 1) / total - gap, i < done ? t.red : t.line, 12);
  s += text(cx, cy + 6, '3 / 5', { size: 30, weight: 700, fill: t.ink, anchor: 'middle' })
    + text(cx, cy + 28, 'sets', { size: 13, fill: t.sub, anchor: 'middle' });
  const rx = x + 346;
  s += circle(rx, cy, 68, 'none', `stroke="${t.line}" stroke-width="12"`) + arc(rx, cy, 68, 0, 72 / 120, t.ink, 12)
    + text(rx, cy + 8, '1:12', { size: 34, weight: 700, fill: t.ink, anchor: 'middle' })
    + text(rx, cy + 30, 'rest of 2:00', { size: 13, fill: t.sub, anchor: 'middle' });
  return s;
}

function plates(t, x, y) {
  let s = card(t, x, y, 468, 262, 'Load each side') + text(x + 452, y + 30, '82.5 kg total', { size: 17, weight: 700, fill: t.ink, anchor: 'end' });
  const mid = y + 126, edge = `stroke="${t.sub}" stroke-width="1"`;
  // shaft from the middle of the bar, collar, then the sleeve with the heaviest plate inside
  s += rect(x + 24, mid - 5, 112, 10, 2, t.sub) + rect(x + 136, mid - 18, 14, 36, 3, t.sub)
    + rect(x + 150, mid - 9, 250, 18, 3, t.line, edge)
    + text(x + 24, mid + 24, '← middle of bar', { size: 12, fill: t.sub });
  // competition colours, and each plate carries its number
  let px = x + 153;
  [[25, 150, 36, t.red], [5, 84, 28, t.card], [1.25, 56, 30, t.muscle]].forEach(([kg, h, w, c]) => {
    s += rect(px, mid - h / 2, w, h, 6, c, edge)
      + text(px + w / 2, mid + 5, kg, { size: kg === 1.25 ? 10 : 14, weight: 700, fill: c === t.red ? '#fff' : t.ink, anchor: 'middle' });
    px += w + 3;
  });
  s += rect(px + 1, mid - 15, 12, 30, 3, t.sub);
  s += text(x + 16, y + 232, '25 + 5 + 1.25', { size: 22, weight: 700, fill: t.ink })
    + text(x + 452, y + 232, '31.25 per side · 20 kg bar', { size: 13, fill: t.sub, anchor: 'end' });
  return s;
}

function reserve(t, x, y) {
  let s = card(t, x, y, 468, 280, 'Reps in reserve (RIR)')
    + text(x + 16, y + 54, 'How many more good reps you could have done. Here you can do 10.', { size: 12, fill: t.sub });
  [[0, 'all out'], [1, 'very hard'], [2, 'hard'], [3, 'moderate']].forEach(([rir, word], i) => {
    const ry = y + 72 + i * 44;
    s += text(x + 16, ry + 21, `RIR ${rir}`, { weight: 700, fill: t.ink }) + text(x + 72, ry + 21, word, { size: 12, fill: t.sub });
    for (let k = 0; k < 10; k++) {
      const bx = x + 150 + k * 30 + (k >= 10 - rir ? 6 : 0);
      s += k < 10 - rir ? rect(bx, ry + 4, 24, 26, 6, t.ink) + text(bx + 12, ry + 22, k + 1, { size: 11, weight: 700, fill: t.card, anchor: 'middle' })
        : rect(bx, ry + 4, 24, 26, 6, 'none', `stroke="${t.sub}" stroke-width="1.5" stroke-dasharray="4 3"`) + text(bx + 12, ry + 22, k + 1, { size: 11, fill: t.sub, anchor: 'middle' });
    }
  });
  s += rect(x + 150, y + 256, 12, 12, 3, t.ink) + text(x + 168, y + 267, 'done', { size: 12, fill: t.sub })
    + rect(x + 220, y + 256, 12, 12, 3, 'none', `stroke="${t.sub}" stroke-dasharray="3 2"`) + text(x + 238, y + 267, 'left in reserve', { size: 12, fill: t.sub });
  return s;
}

function record(t, x, y) {
  let s = card(t, x, y, 468, 250, 'New record') + text(x + 452, y + 30, 'Bench Press', { size: 13, fill: t.sub, anchor: 'end' });
  // our own trophy
  s += `<g transform="translate(${x + 24} ${y + 56}) scale(1.6)" fill="${t.yellow}"><path d="M10 2H30V14C30 21 25.5 26 20 26S10 21 10 14Z"/>`
    + `<path d="M10 6H4V9C4 14 7 17 12 18M30 6H36V9C36 14 33 17 28 18" fill="none" stroke="${t.yellow}" stroke-width="2.6"/>`
    + `<path d="M18 25H22V31H27V36H13V31H18Z"/></g>`;
  s += text(x + 106, y + 90, '82.5 kg × 8', { size: 32, weight: 700, fill: t.ink })
    + text(x + 106, y + 116, '▲ 2.5 kg over 80 kg × 8 (Dec 20)', { size: 13, weight: 600, fill: t.positive });
  const hist = [['Nov 22', 75], ['Nov 29', 77.5], ['Dec 6', 77.5], ['Dec 13', 77.5], ['Dec 20', 80], ['Today', 82.5]];
  const at = (v, i) => [x + 51 + i * 73, y + 202 - (v - 75) * 7];
  s += `<polyline points="${hist.map(([, v], i) => at(v, i).join(',')).join(' ')}" fill="none" stroke="${t.sub}" stroke-width="2" stroke-linejoin="round"/>`;
  hist.forEach(([d, v], i) => {
    const [px, py] = at(v, i), last = i === 5;
    s += circle(px, py, last ? 7 : 4, last ? t.yellow : t.card, `stroke="${last ? t.ink : t.sub}" stroke-width="2"`)
      + text(px, py - 13, v, { size: 12, weight: last ? 700 : 400, fill: last ? t.ink : t.sub, anchor: 'middle' })
      + text(px, y + 236, d, { size: 11, fill: t.sub, anchor: 'middle' });
  });
  return s;
}

(async () => {
  for (const [name, t] of Object.entries(themes)) {
    const s = text(24, 40, 'More visuals', { size: 24, weight: 700, fill: t.ink }) + text(976, 40, 'Sample data', { size: 13, fill: t.sub, anchor: 'end' })
      + consistency(t, 16, 58) + sparklines(t, 16, 446) + rings(t, 16, 712)
      + plates(t, 516, 58) + reserve(t, 516, 336) + record(t, 516, 632);
    await shoot(`${out}/extras-${name}.png`, 1000, 964, s, t.page);
  }
})();
