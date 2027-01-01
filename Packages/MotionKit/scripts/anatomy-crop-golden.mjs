// Golden numbers for the crop of small pictures (`Stage.near` of the look), computed by the page's own JavaScript:
// all exercises, both bodies, at the start, half way and at the turning point, for 48, 92 and 160 points, from the
// camera of the exercise and from one other side. Nothing in the look folder is written.
//
//   node anatomy-crop-golden.mjs <look folder> <out file>
import fs from 'fs';
import path from 'path';
import { createRequire } from 'module';
import { pathToFileURL } from 'url';

const [,, root, out] = process.argv;
const load = f => import(pathToFileURL(path.resolve(root, f)).href);
const json = f => JSON.parse(fs.readFileSync(path.resolve(root, 'data', f)));
globalThis.createImageBitmap = async () => ({ width: 1, height: 1 });
const require = createRequire(path.resolve(root, 'src', 'stage.js'));
const THREE = await import(pathToFileURL(require.resolve('three').replace(/three\.cjs$/, 'three.module.js')).href);
const { loadAnatomy, AnatomyView, TONES } = await load('src/anatomy.js'), { Stage } = await load('src/stage.js');
const { GearView } = await load('src/gear.js'), { loadMovements } = await load('src/movement.js'), studio = await load('src/studio.js');
const { CAMERA } = await load('src/cameras.js');
const movements = loadMovements(json('movements.json'));

const round = x => Math.round(x * 1e6) / 1e6, three = v => [v.x, v.y, v.z].map(round);
const stage = Object.create(Stage.prototype);
Object.assign(stage, { gear: new GearView(() => studio.gearMaterial('#000000', 1)), yaw: 0, pitch: 8, zoom: 1, focus: 0, u: 0 });
const head = { places: [0, .5, 1], widths: [48, 92, 160], other: [150, 35], people: {} };
for (const who of ['man', 'woman']) {
  const view = new AnatomyView(await loadAnatomy(json(`body-${who}.json`), json(`anatomy-${who}.json`), json(`head-${who}.json`)));
  view.colours(TONES);
  stage.body = view; stage.known = new Map();
  head.people[who] = movements.list.map(m => {
    stage.setMovement(m);
    const known = stage.known.get(who + m.id);
    const shots = head.places.map(u => {
      stage.pose({ sk: m.skeleton(u), u });
      return [[0, 0], head.other].map(([turn, tilt], i) => {
        stage.yaw = CAMERA[m.id][0] + turn; stage.pitch = i ? tilt : CAMERA[m.id][1];
        return head.widths.map(w => { const n = stage.near(w); return [...n.at, n.size].map(round); });
      });
    });
    return { id: m.id, focus: [...three(known.focusBox.min), ...three(known.focusBox.max)], whole: [...three(known.box.min), ...three(known.box.max)], shots };
  });
}
fs.writeFileSync(out, JSON.stringify(head));
console.log(head.people.man.length, 'exercises', fs.statSync(out).size, 'bytes');
