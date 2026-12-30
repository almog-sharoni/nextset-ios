const { themes, body, painter, shoot, ltr, check } = require('./lib');
const out = process.argv[2] || __dirname + '/out';

const words = {
  en: { title: 'More visuals', sample: 'Sample data',
    plates: 'Load each side', total: '82.5 kg total', lift: 'Barbell Bench Press', sum: '31.25 kg per side · 20 kg bar', middle: 'middle of bar',
    rirTitle: 'Reps in reserve (RIR)', rirSub: 'How many more clean reps you could have done.', rirEx: 'Example: a set where 10 reps is your limit.',
    rirWords: ['none left', '1 left', '2 left', '3 left'], done: 'done', left: 'left in reserve',
    half: ['Between two numbers, such as 1–2: you had one more rep for sure,', 'and maybe a second one.'],
    progress: 'Progress', progressNote: 'top set, last 6 sessions', same: 'no change',
    names: ['Dumbbell Bench Press', 'Leg Press', 'Seated Cable Row'], kg: n => `${n} kg`,
    consist: 'Last 8 weeks', planned: '28 of 31 sessions', missed: 'missed', ahead: 'still to come',
    days: ['Upper A', 'Lower A', 'Upper B', 'Lower B'],
    weeks: ['Nov 8', 'Nov 15', 'Nov 22', 'Nov 29', 'Dec 6', 'Dec 13', 'Dec 20', 'Dec 27'],
    record: 'New record', recordName: 'Dumbbell Bench Press', over: '2.5 kg over 80 kg × 8, Dec 20', today: 'Today',
    rest: 'Rest', over2: 'Rest bar', add: '+0:30', skip: 'Skip', next: 'Next: set 4 of 5' },
  he: { title: 'עוד תצוגות', sample: 'נתוני דוגמה',
    plates: 'להעמיס בכל צד', total: `${ltr('82.5')} ק״ג בסך הכול`, lift: 'לחיצת חזה במוט', sum: `${ltr('31.25')} ק״ג בכל צד · מוט ${ltr('20')} ק״ג`, middle: 'אמצע המוט',
    rirTitle: 'חזרות ברזרבה (RIR)', rirSub: 'כמה חזרות נקיות עוד יכולתם לבצע.', rirEx: 'דוגמה: סט שבו 10 חזרות הן הגבול שלכם.',
    rirWords: ['לא נשארה', 'נשארה אחת', 'נשארו שתיים', 'נשארו שלוש'], done: 'בוצעו', left: 'נשארו ברזרבה',
    half: [`בין שני מספרים, למשל ${ltr('1–2')}: חזרה אחת נוספת הייתה בטוח,`, 'ואולי גם שנייה.'],
    progress: 'התקדמות', progressNote: 'הסט הכבד, 6 אימונים אחרונים', same: 'ללא שינוי',
    names: ['לחיצת חזה עם משקולות', 'לחיצת רגליים', 'חתירה בכבל בישיבה'], kg: n => `${ltr(n)} ק״ג`,
    consist: '8 השבועות האחרונים', planned: '28 מתוך 31 אימונים', missed: 'הוחמץ', ahead: 'עוד לפנינו',
    days: ['Upper A', 'Lower A', 'Upper B', 'Lower B'],
    weeks: ['8.11', '15.11', '22.11', '29.11', '6.12', '13.12', '20.12', '27.12'],
    record: 'שיא חדש', recordName: 'לחיצת חזה עם משקולות', over: `${ltr('2.5')} ק״ג מעל ${ltr('80')} ק״ג × ${ltr('8')}, ${ltr('20.12')}`, today: 'היום',
    rest: 'מנוחה', over2: 'סרגל המנוחה', add: ltr('+0:30'), skip: 'דילוג', next: 'הבא: סט 4 מתוך 5' },
};

const line = (x1, y1, x2, y2, c, w = 1, extra = '') => `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${c}" stroke-width="${w}" ${extra}/>`;
const circle = (x, y, r, fill, extra = '') => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${extra}/>`;
const polyline = (pts, c, w = 2) => `<polyline points="${pts.map(q => q.join(',')).join(' ')}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"/>`;

// The bar is a picture of an object: it is drawn left to right in both languages.
function plates(p, w, y) {
  const { t, text, card } = p, x = 16;
  let s = card(x, y, 468, 272, w.plates, w.total) + text(x + 16, y + 52, w.lift, { size: 13, fill: t.sub });
  const mid = y + 140;
  const raw = (px, py, v, o) => text(px, py, v, { ...o, raw: true });
  const box = (px, py, bw, bh, r, fill, stroke = t.ink, sw = 1.5) =>
    `<rect x="${px}" y="${py}" width="${bw}" height="${bh}" rx="${r}" fill="${fill}" stroke="${stroke}" stroke-width="${sw}"/>`;
  s += box(x + 24, mid - 5, 112, 10, 2, t.sub, 'none') + box(x + 150, mid - 9, 252, 18, 3, t.muscle, t.sub, 1)
    + box(x + 136, mid - 18, 14, 36, 3, t.sub, 'none')
    + raw(x + 24, mid + 28, `← ${w.middle}`, { size: 12, fill: t.sub });
  let px = x + 154;
  // fill and label colour per plate; every plate is outlined, so red never merges with a red header
  [[25, 148, 40, '#C8202F', '#ffffff'], [5, 92, 34, '#ffffff', '#111114'], [1.25, 62, 40, '#c9c9d1', '#111114']]
    .forEach(([kg, h, bw, fill, ink]) => {
      check(ink, fill);
      s += box(px, mid - h / 2, bw, h, 6, fill)
        + raw(px + bw / 2, mid + 5, kg, { size: kg === 1.25 ? 12 : 15, weight: 700, fill: ink, anchor: 'middle' });
      px += bw + 4;
    });
  s += box(px + 1, mid - 15, 12, 30, 3, t.sub, 'none');
  s += raw(p.rtl ? 468 : x + 16, y + 250, '25 + 5 + 1.25', { size: 22, weight: 700, anchor: p.rtl ? 'end' : 'start' })
    + text(x + 452, y + 250, w.sum, { size: 13, fill: t.sub, anchor: 'end' });
  return s;
}

// A help sheet opened from an RIR chip.
function rir(p, w, y) {
  const { t, text, rect, card } = p, x = 16;
  let s = card(x, y, 468, 376) + rect(x + 216, y + 8, 36, 5, 2.5, t.line)
    + text(x + 16, y + 42, w.rirTitle, { size: 19, weight: 700 })
    + text(x + 16, y + 68, w.rirSub, { size: 14 }) + text(x + 16, y + 90, w.rirEx, { size: 13, fill: t.sub });
  w.rirWords.forEach((word, rirN) => {
    const ry = y + 108 + rirN * 44;
    s += text(x + 16, ry + 22, ltr(`RIR ${rirN}`), { weight: 700 }) + text(x + 72, ry + 22, word, { size: 12, fill: t.sub });
    for (let k = 0; k < 10; k++) {
      const bx = x + 150 + k * 30 + (k >= 10 - rirN ? 6 : 0), done = k < 10 - rirN;
      s += done ? rect(bx, ry + 4, 24, 28, 6, t.ink) : rect(bx, ry + 4, 24, 28, 6, 'none', `stroke="${t.sub}" stroke-width="1.5" stroke-dasharray="4 3"`);
      s += text(bx + 12, ry + 23, k + 1, { size: 12, weight: done ? 700 : 400, fill: done ? t.card : t.sub, anchor: 'middle' });
    }
  });
  s += rect(x + 150, y + 290, 12, 12, 3, t.ink) + text(x + 168, y + 301, w.done, { size: 12, fill: t.sub })
    + rect(x + 260, y + 290, 12, 12, 3, 'none', `stroke="${t.sub}" stroke-dasharray="3 2"`) + text(x + 278, y + 301, w.left, { size: 12, fill: t.sub });
  s += line(x + 16, y + 320, x + 452, y + 320, t.line) + w.half.map((h, i) => text(x + 16, y + 342 + i * 18, h, { size: 13 })).join('');
  return s;
}

// The Progress screen's rows with a sparkline added. Time runs left to right in both languages.
function progress(p, w, y) {
  const { t, text, card, rect } = p, x = 16;
  let s = card(x, y, 468, 244, w.progress, w.progressNote);
  [['bench', [72.5, 75, 75, 77.5, 77.5, 80], '80 × 8', 7.5], ['legPress', [160, 160, 160, 160, 160, 160], '160 × 12', 0],
    ['row', [70, 70, 67.5, 65, 67.5, 65], '65 × 10', -5]].forEach(([k, v, now, delta], i) => {
    const ry = y + 48 + i * 64, lo = Math.min(...v), span = Math.max(...v) - lo;
    const left = p.L(x + 252, 82);
    const pts = v.map((n, j) => [left + j * 16, span ? ry + 36 - (n - lo) / span * 28 : ry + 22]);
    const [value, reps] = now.split(' × ');
    const change = delta === 0 ? `${p.rtl ? '←' : '→'} ${w.same}` : `${delta > 0 ? '↑' : '↓'} ${ltr((delta > 0 ? '+' : '−') + Math.abs(delta))} ${p.rtl ? 'ק״ג' : 'kg'}`;
    if (i) s += line(p.X(x + 70), ry - 8, p.X(x + 452), ry - 8, t.line);
    s += p.badge(body.exercises[k], x + 16, ry, 44, `pr${t.dark}${p.rtl}${i}`, t.sub, t.hair)
      + text(x + 70, ry + 18, w.names[i], { size: 14, weight: 600 }) + text(x + 70, ry + 38, change, { size: 13, fill: t.sub })
      + polyline(pts, t.sub) + circle(...pts[5], 3.5, t.ink)
      + text(x + 452, ry + 20, w.kg(value), { size: 16, weight: 700, anchor: 'end' })
      + text(x + 452, ry + 38, `× ${reps}`.replace(/^/, '\u2066') + '\u2069', { size: 13, fill: t.sub, anchor: 'end' });
  });
  return s;
}

// History: one column per week, one bar per planned day, always in the same order. No letters inside.
function consistency(p, w, y) {
  const { t, text, rect, card } = p, x = 16;
  let s = card(x, y, 468, 196, w.consist, w.planned);
  const colours = [t.red, t.blue, t.yellow, t.green], missed = new Set(['1:2', '3:3', '4:1']);
  w.days.forEach((d, j) => s += rect(x + 16, y + 52 + j * 22, 10, 14, 3, colours[j]) + text(x + 32, y + 64 + j * 22, ltr(d), { size: 12, fill: t.sub }));
  w.weeks.forEach((label, i) => {
    const cx = x + 100 + i * 44;
    colours.forEach((c, j) => {
      const cy = y + 52 + j * 22;
      if (i === 7 && j > 2) s += rect(cx, cy, 36, 14, 4, 'none', `stroke="${t.sub}" stroke-width="1.5"`);
      else if (missed.has(i + ':' + j)) s += rect(cx, cy, 36, 14, 4, 'none', `stroke="${t.sub}" stroke-width="1.5" stroke-dasharray="4 3"`);
      else s += rect(cx, cy, 36, 14, 4, c);
    });
    s += text(cx + 18, y + 154, ltr(label), { size: 10, fill: t.sub, anchor: 'middle' });
  });
  s += rect(x + 100, y + 170, 22, 10, 3, 'none', `stroke="${t.sub}" stroke-width="1.5" stroke-dasharray="4 3"`) + text(x + 130, y + 180, w.missed, { size: 12, fill: t.sub })
    + rect(x + 220, y + 170, 22, 10, 3, 'none', `stroke="${t.sub}" stroke-width="1.5"`) + text(x + 250, y + 180, w.ahead, { size: 12, fill: t.sub });
  return s;
}

// Shown once, at Finish. Type does the work: no trophy.
function record(p, w, y) {
  const { t, text, rect, card } = p, x = 16;
  let s = card(x, y, 468, 262);
  s += rect(x + 16, y + 20, 28, 5, 2.5, t.yellow) + text(x + 16, y + 50, w.record, { size: 17, weight: 700 })
    + text(x + 452, y + 50, w.recordName, { size: 13, fill: t.sub, anchor: 'end' });
  const big = p.rtl ? `${ltr('82.5')} ק״ג × ${ltr('8')}` : '82.5 kg × 8';
  s += text(x + 16, y + 106, big, { size: 44, weight: 700 }) + text(x + 16, y + 132, `↑ ${w.over}`, { size: 14, weight: 600, fill: t.positive });
  const hist = [75, 77.5, 77.5, 77.5, 80, 82.5], left = p.L(x + 34, 400);
  const pts = hist.map((v, i) => [left + i * 80, y + 224 - (v - 75) * 7]);
  s += polyline(pts, t.sub);
  hist.forEach((v, i) => {
    const [px, py] = pts[i], last = i === 5;
    s += circle(px, py, last ? 7 : 3.5, last ? t.yellow : t.card, `stroke="${last ? t.ink : t.sub}" stroke-width="2"`)
      + text(px, py - 13, v, { size: 12, weight: last ? 700 : 400, fill: last ? t.ink : t.sub, anchor: 'middle', raw: true });
  });
  s += text(pts[0][0], y + 248, w.weeks[2], { size: 11, fill: t.sub, anchor: 'middle', raw: true })
    + text(pts[5][0], y + 248, w.today, { size: 11, fill: t.sub, anchor: 'middle', raw: true });
  return s;
}

// The app's bottom rest bar with a thin line on top that fills as the rest passes.
function restBar(p, w, y) {
  const { t, text, rect } = p, x = 16;
  let s = text(24, y + 14, w.over2, { size: 13, fill: t.sub });
  [[y + 24, 48 / 120, '1:12'], [y + 110, 108 / 120, '0:12']].forEach(([by, share, time]) => {
    s += rect(x, by, 468, 74, 0, t.card) + rect(x, by, 468, 3, 0, t.line) + rect(x, by, 468 * share, 3, 0, t.ink)
      + text(x + 16, by + 50, ltr(time), { size: 34, weight: 700 })
      + text(x + 112, by + 34, w.rest, { size: 15, weight: 600 }) + text(x + 112, by + 54, w.next, { size: 12, fill: t.sub })
      + rect(x + 302, by + 18, 70, 40, 20, t.page) + text(x + 337, by + 43, w.add, { weight: 600, anchor: 'middle' })
      + rect(x + 382, by + 18, 70, 40, 20, t.page) + text(x + 417, by + 43, w.skip, { weight: 600, anchor: 'middle' });
  });
  return s;
}

// Two columns; in Hebrew the columns swap, too.
function sheet(t, lang) {
  const w = words[lang], rtl = lang === 'he';
  const p = painter(t, 500, rtl);
  const head = painter(t, 1000, rtl);
  const column = (i, content) => `<g transform="translate(${(rtl ? 1 - i : i) * 500} 0)">${content}</g>`;
  return head.text(24, 40, w.title, { size: 24, weight: 700 }) + head.text(976, 40, w.sample, { size: 13, fill: t.sub, anchor: 'end' })
    + column(0, plates(p, w, 58) + progress(p, w, 346) + consistency(p, w, 606) + restBar(p, w, 818))
    + column(1, rir(p, w, 58) + record(p, w, 450));
}

(async () => {
  for (const [name, t, lang] of [['light', themes.light, 'en'], ['dark', themes.dark, 'en'], ['he', themes.light, 'he']])
    await shoot(`${out}/extras-${name}.png`, 1000, 1026, sheet(t, lang), t.page);
})();
