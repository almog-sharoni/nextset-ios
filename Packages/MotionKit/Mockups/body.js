const { themes, body, painter, shoot, ltr } = require('./lib');
const out = process.argv[2] || __dirname + '/out';

const weekly = { chest: 14, back: 17, shoulders: 9, sideDelts: 12, rearDelts: 4, biceps: 8, triceps: 10,
  forearms: 0, quads: 12, hamstrings: 6, glutes: 7, calves: 4, abs: 3 };
// The regions a logged group lights (BodyMuscle.lit(by:)): "back" leaves the lower back alone.
const lit = { back: ['lats', 'upperBack'], shoulders: ['frontDelts'] };
const groupOf = m => Object.keys(weekly).find(g => (lit[g] || [g]).includes(m));
const step = n => n < 1 ? 0 : n <= 5 ? 1 : n <= 9 ? 2 : n <= 15 ? 3 : 4;
const legend = ['0', '1–5', '6–9', '10–15', '16+'];

const words = {
  en: { title: 'Body map', sample: 'Sample data', week: 'Sets this week', front: 'Front', back: 'Back',
    names: { chest: 'Chest', back: 'Back', shoulders: 'Front delts', sideDelts: 'Side delts', rearDelts: 'Rear delts',
      biceps: 'Biceps', triceps: 'Triceps', forearms: 'Forearms', quads: 'Quads', hamstrings: 'Hamstrings',
      glutes: 'Glutes', calves: 'Calves', abs: 'Abs', lats: 'Lats', upperBack: 'Upper back', lowerBack: 'Lower back',
      frontDelts: 'Front delts' },
    rule: ['Counts working sets for each exercise’s main muscle.', 'Warm-ups and helping muscles are not counted.'],
    empty: 'No sets yet this week', emptyNote: 'Log a working set and its muscle fills in here.',
    today: 'Muscles in this workout', main: 'Main', also: 'Also', mainList: 'Chest, Back', alsoList: 'Front delts, Biceps, Triceps',
    exercises: ['Dumbbell Bench Press', 'Wide Grip Lat Pulldown', 'Standing Lateral Raises'],
    plan: ['3 × 8–10', '3 × 10–12', '3 × 12–15'], workout: 'Upper A' },
  he: { title: 'מפת הגוף', sample: 'נתוני דוגמה', week: 'סטים השבוע', front: 'מלפנים', back: 'מאחור',
    names: { chest: 'חזה', back: 'גב', shoulders: 'כתף קדמית', sideDelts: 'כתף אמצעית', rearDelts: 'כתף אחורית',
      biceps: 'יד קדמית', triceps: 'יד אחורית', forearms: 'אמות', quads: 'ארבע ראשי', hamstrings: 'ירך אחורית',
      glutes: 'ישבן', calves: 'תאומים', abs: 'בטן' },
    rule: ['נספרים סטים לעבודה, לפי השריר העיקרי של כל תרגיל.', 'סטים לחימום ושרירים מסייעים לא נספרים.'],
    empty: 'עדיין אין סטים השבוע', emptyNote: 'רשמו סט עבודה והשריר שלו ייצבע כאן.',
    today: 'השרירים באימון הזה', main: 'עיקריים', also: 'מסייעים', mainList: 'חזה, גב', alsoList: 'כתף קדמית, יד קדמית, יד אחורית',
    exercises: ['לחיצת חזה עם משקולות', 'פולי עליון באחיזה רחבה', 'הרחקת כתפיים בעמידה'],
    plan: [ltr('3 × 8–10'), ltr('3 × 10–12'), ltr('3 × 12–15')], workout: 'Upper A' },
};

function sheet(t, lang) {
  const w = words[lang], p = painter(t, 500, lang === 'he'), { text, rect, card, figure } = p;
  let s = text(24, 40, w.title, { size: 24, weight: 700 }) + text(476, 40, w.sample, { size: 13, fill: t.sub, anchor: 'end' });
  // The two bodies keep their own direction; in Hebrew the front one comes first from the right.
  const bodies = (top, h, fill) => figure('front', 140 - h / 4, top, h, fill) + figure('back', 360 - h / 4, top, h, fill)
    + text(140, top + h + 20, w.front, { size: 13, fill: t.sub, anchor: 'middle' })
    + text(360, top + h + 20, w.back, { size: 13, fill: t.sub, anchor: 'middle' });
  const key = y => legend.map((l, i) => {
    const x = 40 + i * 88;
    return rect(x, y, 16, 16, 4, t.ramp[i]) + text(x + 22, y + 13, ltr(l), { size: 13, fill: t.sub });
  }).join('');
  // Weekly sets
  s += card(16, 58, 468, 848, w.week);
  s += bodies(108, 440, m => t.ramp[step(weekly[groupOf(m)] || 0)]) + key(590);
  Object.entries(weekly).sort((a, b) => b[1] - a[1]).forEach(([g, n], i) => {
    const x = 32 + (i < 7 ? 0 : 228), y = 644 + (i % 7) * 31;
    s += rect(x, y - 12, 12, 12, 3, t.ramp[step(n)]) + text(x + 20, y, w.names[g])
      + text(x + 204, y, ltr(n), { weight: 700, anchor: 'end' });
  });
  s += w.rule.map((r, i) => text(32, 868 + i * 18, r, { size: 12, fill: t.sub })).join('');
  // Empty week
  s += card(16, 922, 468, 410, w.week);
  s += bodies(966, 260, () => null) + key(1262)
    + text(250, 1302, w.empty, { weight: 600, anchor: 'middle' })
    + text(250, 1320, w.emptyNote, { size: 12, fill: t.sub, anchor: 'middle' });
  // Compact strip above the exercise list
  s += text(24, 1368, w.workout, { size: 20, weight: 700 });
  s += rect(16, 1382, 468, 112, 16, t.card);
  const today = m => ['chest', 'lats', 'upperBack'].includes(m) ? t.accent : ['frontDelts', 'biceps', 'triceps'].includes(m) ? t.help : null;
  s += figure('front', 24, 1388, 100, today) + figure('back', 78, 1388, 100, today);
  s += text(144, 1411, w.today, { weight: 600 })
    + rect(144, 1427, 12, 12, 3, t.accent) + text(163, 1438, w.main, { size: 13, weight: 700 })
    + text(232, 1438, w.mainList, { size: 13, fill: t.sub })
    + rect(144, 1455, 12, 12, 3, t.help) + text(163, 1466, w.also, { size: 13, weight: 700 })
    + text(232, 1466, w.alsoList, { size: 13, fill: t.sub });
  s += rect(16, 1506, 468, 232, 16, t.card);
  ['bench', 'pulldown', 'raise'].forEach((k, i) => {
    const y = 1522 + i * 72;
    s += p.badge(body.exercises[k], 32, y, 56, 'r' + i) + text(102, y + 23, w.exercises[i], { size: 16, weight: 600 })
      + text(102, y + 45, w.names[['chest', 'lats', 'sideDelts'][i]] || w.names.back, { size: 13, fill: t.sub })
      + text(468, y + 34, w.plan[i], { size: 17, weight: 700, anchor: 'end' });
  });
  return s;
}
words.he.names.lats = 'רחב גבי';

function badges() {
  const names = words.en.names, muscles = Object.keys(body.badges);
  const examples = [['pulldown', 'Lat pulldown'], ['row', 'Cable row'], ['bench', 'Bench press'], ['raise', 'Lateral raise'],
    ['curl', 'Curl'], ['pushdown', 'Pushdown'], ['legPress', 'Leg press']];
  return Object.values(themes).map((t, n) => {
    const p = painter(t, 1000), ox = n * 500, { text } = p;
    let s = `<rect x="${ox}" width="500" height="800" fill="${t.page}"/>`
      + text(ox + 20, 30, 'One muscle, 60 pt', { size: 15, weight: 600 });
    s += p.rect(ox + 12, 42, 476, 300, 14, t.card);
    muscles.forEach((m, i) => {
      const x = ox + 28 + (i % 5) * 92, y = 56 + Math.floor(i / 5) * 94;
      s += p.badge(body.badges[m], x, y, 60, `m${n}-${i}`) + text(x + 30, y + 76, names[m], { size: 11, fill: t.sub, anchor: 'middle' });
    });
    s += text(ox + 20, 376, 'Exercises (main + helping), 60, 44 and 32 pt', { size: 15, weight: 600 })
      + p.rect(ox + 12, 388, 476, 396, 14, t.card);
    examples.forEach(([k, label], i) => {
      const y = 394 + i * 53, e = body.exercises[k];
      s += text(ox + 28, y + 28, label, { size: 13 });
      [[60, 160], [44, 250], [32, 320]].forEach(([size, x], j) => {
        s += p.badge(e, ox + x, y + (50 - size) / 2, size === 60 ? 50 : size, `e${n}-${i}-${j}`);
      });
      s += p.badge(e, ox + 390, y + 3, 44, `g${n}-${i}`, t.sub, t.hair);
    });
    s += text(ox + 412, 777, 'soft', { size: 11, fill: t.sub, anchor: 'middle' });
    return s;
  }).join('');
}

(async () => {
  await shoot(`${out}/bodymap-light.png`, 500, 1754, sheet(themes.light, 'en'), themes.light.page);
  await shoot(`${out}/bodymap-dark.png`, 500, 1754, sheet(themes.dark, 'en'), themes.dark.page);
  await shoot(`${out}/bodymap-he.png`, 500, 1754, sheet(themes.light, 'he'), themes.light.page);
  await shoot(`${out}/badges.png`, 1000, 800, badges(), themes.light.page);
})();
