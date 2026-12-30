const { themes, text, rect, figure, badge, shoot } = require('./lib');
const out = process.argv[2] || __dirname + '/out';

const weekly = { chest: 14, back: 17, shoulders: 9, sideDelts: 12, rearDelts: 4, biceps: 8, triceps: 10,
  forearms: 0, quads: 12, hamstrings: 6, glutes: 7, calves: 4, abs: 3 };
const names = { chest: 'Chest', back: 'Back', shoulders: 'Front delts', sideDelts: 'Side delts', rearDelts: 'Rear delts',
  biceps: 'Biceps', triceps: 'Triceps', forearms: 'Forearms', quads: 'Quads', hamstrings: 'Hamstrings',
  glutes: 'Glutes', calves: 'Calves', abs: 'Abs' };
const step = n => n < 1 ? 0 : n <= 5 ? 1 : n <= 9 ? 2 : n <= 15 ? 3 : 4;
const legend = ['0', '1–5', '6–9', '10–15', '16+'];

function sheet(t) {
  let s = text(24, 40, 'Body map', { size: 24, weight: 700, fill: t.ink })
    + text(476, 40, 'Sample data', { size: 13, fill: t.sub, anchor: 'end' });
  // Weekly sets
  s += rect(16, 58, 468, 800, 16, t.card) + text(32, 90, 'Sets this week', { size: 18, weight: 600, fill: t.ink });
  const fill = g => t.ramp[step(weekly[g])];
  s += figure(t, 'front', 30, 108, 440, fill) + figure(t, 'back', 250, 108, 440, fill);
  s += text(140, 568, 'Front', { size: 13, fill: t.sub, anchor: 'middle' }) + text(360, 568, 'Back', { size: 13, fill: t.sub, anchor: 'middle' });
  legend.forEach((l, i) => {
    const x = 40 + i * 88;
    s += rect(x, 586, 16, 16, 4, t.ramp[i]) + text(x + 22, 599, l, { size: 13, fill: t.sub });
  });
  Object.entries(weekly).sort((a, b) => b[1] - a[1]).forEach(([g, n], i) => {
    const x = 32 + (i < 7 ? 0 : 228), y = 640 + (i % 7) * 31;
    s += rect(x, y - 12, 12, 12, 3, t.ramp[step(n)]) + text(x + 20, y, names[g], { fill: t.ink })
      + text(x + 204, y, n, { weight: 700, fill: t.ink, anchor: 'end' });
  });
  // Today's workout
  s += rect(16, 874, 468, 330, 16, t.card) + rect(16, 874, 468, 6, 3, t.red);
  s += text(32, 914, 'Today · Upper A', { size: 18, weight: 600, fill: t.ink });
  const today = { chest: 1, back: 1, shoulders: 2, triceps: 2, biceps: 2 };
  const tfill = g => today[g] === 1 ? t.red : today[g] === 2 ? t.red + '80' : null;
  s += figure(t, 'front', 20, 932, 260, tfill) + figure(t, 'back', 150, 932, 260, tfill);
  s += rect(330, 960, 14, 14, 4, t.red) + text(352, 972, 'Main', { weight: 700, fill: t.ink })
    + text(330, 996, 'Chest, Back', { fill: t.sub })
    + rect(330, 1022, 14, 14, 4, t.red + '80') + text(352, 1034, 'Also', { weight: 700, fill: t.ink })
    + text(330, 1058, 'Front delts,', { fill: t.sub }) + text(330, 1078, 'Biceps, Triceps', { fill: t.sub });
  // Badges in exercise rows
  s += rect(16, 1220, 468, 232, 16, t.card);
  [['chest', 'Bench Press', '80 kg × 8'], ['back', 'Lat Pulldown', '60 kg × 10'], ['sideDelts', 'Lateral Raise', '10 kg × 15']]
    .forEach(([g, n, w], i) => {
      const y = 1236 + i * 72;
      s += badge(t, g, 32, y, 56, t.red, 'r' + i) + text(102, y + 23, n, { size: 17, weight: 600, fill: t.ink })
        + text(102, y + 45, names[g], { size: 13, fill: t.sub }) + text(468, y + 34, w, { size: 20, weight: 700, fill: t.ink, anchor: 'end' });
    });
  return s;
}

function small(t, ox) {
  let s = rect(ox, 0, 500, 560, 0, t.page) + text(ox + 20, 28, 'Figures at 60 pt and 120 pt', { size: 14, fill: t.sub });
  const push = g => ['chest', 'triceps', 'shoulders', 'sideDelts'].includes(g) ? t.blue : null;
  s += rect(ox + 16, 40, 468, 140, 14, t.card);
  s += figure(t, 'front', ox + 36, 80, 60, push) + figure(t, 'back', ox + 72, 80, 60, push)
    + figure(t, 'front', ox + 180, 48, 120, push) + figure(t, 'back', ox + 250, 48, 120, push);
  s += text(ox + 20, 212, 'Badges at 32, 44 and 60 pt', { size: 14, fill: t.sub }) + rect(ox + 16, 224, 468, 320, 14, t.card);
  Object.keys(names).forEach((g, i) => {
    const x = ox + 32 + (i % 5) * 92, y = 236 + Math.floor(i / 5) * 100;
    s += badge(t, g, x, y, 60, t.blue, `s${ox}-${i}`) + text(x + 30, y + 78, names[g], { size: 11, fill: t.sub, anchor: 'middle' });
  });
  [32, 44, 60].forEach((z, i) => { s += badge(t, 'back', ox + 318 + [0, 40, 92][i], 436 + 60 - z, z, t.blue, `z${ox}-${i}`); });
  return s;
}

(async () => {
  for (const [name, t] of Object.entries(themes)) await shoot(`${out}/bodymap-${name}.png`, 500, 1470, sheet(t), t.page);
  await shoot(`${out}/small.png`, 1000, 560, small(themes.light, 0) + small(themes.dark, 500), themes.light.page);
})();
