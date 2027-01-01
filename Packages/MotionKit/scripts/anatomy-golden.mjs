// Golden numbers for the Anatomy tests, computed by the JavaScript of the look (a folder with src/, data/ and
// node_modules, beside the shared ../src). Nothing there is written. The look's own code runs: AnatomyView, Life,
// ribs and Stage (without a canvas: nothing is drawn).
//
//   node anatomy-golden.mjs <look folder> <out file> [step = 32]
//
// Every picture keeps every step-th point of the body and every 2 step-th of the head, starting at another place from
// picture to picture. Step 1 keeps all points (large; for a full check by hand: BODYKIT_ANATOMY_GOLDEN).
//
// File: uint32 length, JSON head of that length (padded to 4), then the blocks in the order of `body()` below.
import fs from 'fs';
import path from 'path';
import { createRequire } from 'module';
import { pathToFileURL } from 'url';

const [,, root, out, stepArgument = '32'] = process.argv;
const step = Number(stepArgument), people = ['man', 'woman'], dt = 1 / 30, at = [12, 50, 95, 150, 437];
const load = f => import(pathToFileURL(path.resolve(root, f)).href);
const json = f => JSON.parse(fs.readFileSync(path.resolve(root, 'data', f)));
// The browser's picture decoder is only needed to fill textures, which nothing here looks at.
globalThis.createImageBitmap = async () => ({ width: 1, height: 1 });
const require = createRequire(path.resolve(root, 'src', 'stage.js'));
const THREE = await import(pathToFileURL(require.resolve('three').replace(/three\.cjs$/, 'three.module.js')).href);
const { loadAnatomy, AnatomyView, TONES } = await load('src/anatomy.js'), { Stage, THEMES } = await load('src/stage.js');
const { Life, ribs } = await load('src/life.js'), { GearView, meetPads } = await load('src/gear.js');
const { loadMovements } = await load('src/movement.js'), studio = await load('src/studio.js');
const { CAMERA, LYING } = await load('src/cameras.js'), lying = [...LYING].sort();
const movements = loadMovements(json('movements.json')), bones = movements.list[0].bones;

// How much is drawn in a picture of this width: uRelief, uFine, uLines.
const details = [34, 92, 150, 250, 320, 400].map(points => { const U = { uFine: {}, uRelief: {}, uLines: {} }; AnatomyView.prototype.detail.call({ uniforms: U }, points); return [points, U.uRelief.value, U.uFine.value, U.uLines.value]; });
const blocks = [], head = { step, at, dt, bones, lying, cameras: CAMERA, details, exercises: [], people: {} };
const pad = () => { const n = blocks.reduce((s, b) => s + b.length, 0); if (n % 4) blocks.push(Buffer.alloc(4 - n % 4)); };
const put = a => { blocks.push(Buffer.from(a.buffer, a.byteOffset, a.byteLength)); pad(); };
const floats = a => put(new Float32Array(a));
const skeleton = (m, u) => { const k = m.skeleton(u), n = []; for (const b of bones) n.push(...k[b].o, ...k[b].up, ...k[b].front); n.push(...k.toeL, ...k.toeR); return n; };
const colour = c => [c.r, c.g, c.b];

// The stage without a renderer: every method of Stage runs as on the page.
const stage = Object.create(Stage.prototype);
const gear = new GearView(() => studio.gearMaterial('#000000', 1));
Object.assign(stage, { gear, camera: new THREE.PerspectiveCamera(22, 1, .3, 30), key: new THREE.DirectionalLight('#fff', 1), floor: { material: studio.floorMaterial() }, renderer: { render() {} }, yaw: 0, pitch: 8, zoom: 1, focus: 0, u: 0 });
for (const name of ['light', 'dark']) {
  stage.body = null; stage.theme(name);
  const L = studio.LIGHT, t = THEMES[name], f = stage.floor.material.uniforms, hex = h => colour(new THREE.Color(h));
  (head.themes ||= {})[name] = {
    tones: Object.fromEntries(Object.entries(t.tones).map(([k, v]) => [k, hex(v)])), gear: Object.fromEntries(Object.entries(gear.materials).map(([k, m]) => [k, colour(m.uniforms.uColour.value)])),
    key: colour(L.uKeyC.value), sky: colour(L.uSkyC.value), ground: colour(L.uGroundC.value), rim: colour(L.uRimC.value),
    shine: L.uSpec.value, edge: L.uEdge.value, shade: L.uShade.value, night: L.uNight.value, floor: colour(f.uTone.value), floorDark: f.uDark.value,
  };
}
stage.theme('light');

// One repetition of life per exercise, the same for both bodies.
for (const m of movements.list) {
  const life = new Life(m), moments = [];
  let done = 0;
  for (const [i, n] of at.entries()) {
    for (; done < n; done++) life.step(dt);
    const moment = life.moment(), bar = m.solids(moment.u).find(s => s.kind === 'bar' && s.holds.includes('trunk'));
    moments.push({ u: moment.u, uRight: moment.uRight, chest: life.chest, load: life.load, short: life.short, share: life.share, lean: moment.lean ? moment.lean.elements.slice() : null, yaw: m.yaw + 41 * i, bar: bar ? [...bar.v] : null });
    floats(skeleton(m, moment.u)); floats(skeleton(m, moment.uRight));
  }
  head.exercises.push({ id: m.id, main: m.main, helping: m.helping, sides: m.sides, flat: m.flat, turned: ['L', 'R'].filter(s => m.hands.turned[s]), moments, shift: {} });
}

let picture = 0;
for (const who of people) {
  const a = await loadAnatomy(json(`body-${who}.json`), json(`anatomy-${who}.json`), json(`head-${who}.json`));
  const view = new AnatomyView(a), body = view.body, rib = ribs(body), g = view.geometry;
  stage.body = view; stage.known = new Map(); view.colours(THEMES.light.tones);
  // The fixed tables of the drawn mesh.
  const corners = view.count;
  const table = new Uint8Array(corners * 9);
  for (let i = 0; i < corners; i++) { for (let c = 0; c < 4; c++) { table[i * 9 + c] = g.attributes.zoneA.array[i * 4 + c]; table[i * 9 + 4 + c] = g.attributes.zoneB.array[i * 4 + c]; } table[i * 9 + 8] = g.attributes.right.array[i] > 0 ? 1 : 0; }
  let hash = 2166136261; for (const v of a.fibres.image.data) hash = Math.imul(hash ^ v, 16777619) >>> 0;
  head.people[who] = { points: body.count, corners, indices: g.index.count, headPoints: view.head.count, fibres: hash, muscles: a.muscles.map(x => x.name), size: a.size };
  put(table); put(new Uint16Array(g.index.array));
  for (const e of head.exercises) {
    const m = movements.get(e.id), n = movements.list.indexOf(m);
    rib.value = 0; body._flat = null;
    stage.setMovement(m);
    e.shift[who] = m.solids(0).map((s, i) => stage.shift(s, i));
    const life = new Life(m); let done = 0;
    for (const [i, count] of at.entries()) {
      for (; done < count; done++) life.step(dt);
      rib.value = life.chest; view.effort(life.short, life.load); stage.pose(life.moment()); stage.yaw = e.moments[i].yaw; stage.render();
      const start = (picture * 7) % step, p = [], q = [];
      for (let v = start; v < body.count; v += step) for (let c = 0; c < 3; c++) { p.push(Math.round(body.position[v * 3 + c] * 12000)); q.push(Math.round(body.normal[v * 3 + c] * 127)); }
      const hs = (picture * 11) % (step * 2) % view.head.count, hp = [], hq = [];
      for (let v = hs; v < view.head.count; v += step * 2) for (let c = 0; c < 3; c++) { hp.push(Math.round(view.head.position.array[v * 3 + c] * 12000)); hq.push(Math.round(view.head.normal.array[v * 3 + c] * 127), Math.round(view.head.side.array[v * 3 + c] * 127)); }
      for (const x of [...p, ...hp]) if (!(Math.abs(x) < 32767)) throw new Error(`${e.id}: a point does not fit`);
      put(new Int16Array(p)); put(new Int8Array(q)); put(new Int16Array(hp)); put(new Int8Array(hq));
      // The uniforms of this picture.
      const L = studio.LIGHT, U = view.uniforms, u = [];
      for (const c of L.uCapA.value) u.push(c.x, c.y, c.z, c.w);
      for (const c of L.uCapB.value) u.push(c.x, c.y, c.z);
      for (const c of U.uMuscle.value) u.push(c.x, c.y, c.z, c.w);
      for (const c of U.uEnds.value) u.push(c.x, c.y, c.z, c.w);
      u.push(U.uRelief.value, U.uFine.value, U.uTense.value, U.uSize.value, U.uSides.value.x, U.uSides.value.y, U.uLines.value);
      for (const k of ['uKey', 'uBack', 'uSide']) u.push(L[k].value.x, L[k].value.y, L[k].value.z);
      floats(u);
      picture++;
    }
    console.error(who, e.id, n);
  }
}
let text = Buffer.from(JSON.stringify(head));
const length = Buffer.alloc(4);
if (text.length % 4) text = Buffer.concat([text, Buffer.alloc(4 - text.length % 4, 32)]);
length.writeUInt32LE(text.length);
fs.writeFileSync(out, Buffer.concat([length, text, ...blocks]));
console.log(head.exercises.length, 'exercises', fs.statSync(out).size, 'bytes');
