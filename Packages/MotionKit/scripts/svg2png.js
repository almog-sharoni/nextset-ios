// node svg2png.js a.svg [b.svg ...] : writes a.png next to each file, at twice the size.
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ deviceScaleFactor: +(process.env.SCALE || 2) });
  for (const f of process.argv.slice(2)) {
    const s = fs.readFileSync(f, 'utf8'), [, w, h] = s.match(/width="([\d.]+)" height="([\d.]+)"/);
    await p.setViewportSize({ width: Math.ceil(w), height: Math.ceil(h) });
    await p.setContent(`<body style="margin:0">${s}</body>`);
    await p.screenshot({ path: f.replace(/\.svg$/, '.png') });
  }
  await b.close();
})();
