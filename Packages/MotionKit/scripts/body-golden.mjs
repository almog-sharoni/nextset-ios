// Golden numbers for BodyKitTests, computed by the JavaScript base of the 3D bodies (the folder with src/, data/ and
// page/src/frame.js; it needs its own `npm install` for three, which gear.js imports). Nothing there is written.
//
//   node body-golden.mjs <body3d folder> <out file> [step = 32]
//
// Every picture keeps every step-th point, starting at another place from picture to picture, so that the pictures
// together check every point many times. Step 1 keeps all points (large; for a full check by hand, see
// BodyKitTests: BODYKIT_GOLDEN).
//
// File: uint32 length, JSON head of that length, zeros up to a multiple of 4, then for every exercise
//   5 x (float32 skeleton[177], float32 equipment[gearNumbers])
//   for man, woman: 5 x (int16 position[3 n] in 1/12000 m, int8 normal[3 n] in 1/127, zeros up to a multiple of 4)
import fs from 'fs';
import path from 'path';
import { pathToFileURL } from 'url';

const [,, root, out, stepArgument = '32'] = process.argv;
const step = Number(stepArgument), at = [0, 0.25, 0.5, 0.75, 1], people = ['man', 'woman'];
const load = f => import(pathToFileURL(path.resolve(root, f)).href);
const { loadMovements } = await load('src/movement.js'), { Body } = await load('src/body.js'), { meetPads } = await load('src/gear.js'), { hull, fit } = await load('page/src/frame.js');
const json = f => JSON.parse(fs.readFileSync(path.resolve(root, 'data', f)));
const movements = loadMovements(json('movements.json')), bodies = people.map(k => new Body(json(`body-${k}.json`)));

// The camera of page/src/app.js: view() without zoom. `deep` is the place on the path.
function shot(h, m, deep) {
  const a = fit(h.all, m.yaw, m.pitch, 22, 0.62);
  if (h.follow) {
    const b = fit(h.low, m.yaw, m.pitch, 22, 0.62), k = deep * .8;
    for (let c = 0; c < 3; c++) a.at[c] += (b.at[c] - a.at[c]) * k;
    a.size *= 1 - .03 * deep;
    if (b.size < a.size) a.size += (b.size - a.size) * .42 * deep;
  }
  return [...a.at, a.size];
}

const blocks = [], head = { step, places: at, bones: movements.list[0].bones, exercises: [] };
const pad = () => { const n = blocks.reduce((s, b) => s + b.length, 0); if (n % 4) blocks.push(Buffer.alloc(4 - n % 4)); };
let picture = 0;
for (const m of movements.list) {
  const hands = m.hands, gear = m.solids(0);
  const entry = { id: m.id, flat: m.flat, turned: ['L', 'R'].filter(s => hands.turned[s]), gear: gear.map(g => ({ kind: g.kind, type: g.type, holds: g.holds, n: g.v.length })), bodies: {} };
  for (const u of at) {
    const k = m.skeleton(u), numbers = [];
    for (const b of movements.list[0].bones) numbers.push(...k[b].o, ...k[b].up, ...k[b].front);
    numbers.push(...k.toeL, ...k.toeR);
    for (const s of m.solids(u)) numbers.push(...s.v);
    blocks.push(Buffer.from(new Float32Array(numbers).buffer));
  }
  bodies.forEach((body, person) => {
    const shift = meetPads(m, u => body.pose(m.skeleton(u), m.hands) && body.position), h = hull(body, m);
    entry.bodies[people[person]] = { shift: gear.map((s, i) => shift(s, i)), shots: [shot(h, m, 0), shot(h, m, 1)] };
    at.forEach((u, i) => {
      body.pose(m.skeleton(u), m.holds(u));
      const start = ((picture + i) * 7) % step, p = [], n = [];
      for (let v = start; v < body.count; v += step) for (let c = 0; c < 3; c++) { p.push(Math.round(body.position[v * 3 + c] * 12000)); n.push(Math.round(body.normal[v * 3 + c] * 127)); }
      if (p.some(q => !(Math.abs(q) < 32767))) throw new Error(`${m.id}: a point does not fit`);
      blocks.push(Buffer.from(new Int16Array(p).buffer), Buffer.from(new Int8Array(n).buffer));
      pad();
    });
  });
  picture += at.length;
  head.exercises.push(entry);
  console.error(m.id);
}
let text = Buffer.from(JSON.stringify(head));
const length = Buffer.alloc(4); length.writeUInt32LE(text.length);
if (text.length % 4) text = Buffer.concat([text, Buffer.alloc(4 - text.length % 4, 32)]);
length.writeUInt32LE(text.length);
fs.writeFileSync(out, Buffer.concat([length, text, ...blocks]));
console.log(head.exercises.length, 'exercises', fs.statSync(out).size, 'bytes');
