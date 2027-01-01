#!/usr/bin/env python3
"""The ten pictures of the Anatomy look, drawn on Linux with the app's own scene and shader, against those of the page.

    GLM=<folder of https://github.com/g-truc/glm> python3 scripts/anatomy-pictures.py <build folder> <out folder>

Takes the list and the pictures of Tests/NextSetTests/AnatomyPictures, where AnatomyPicturesTests draws the same with Metal.
Prints how far each picture is from the page's and fails when one is more than MARGIN further away than the list says
(`near`, measured when the look was joined); writes <out>/<name>.png and <out>/compare.jpg (page,
drawn, difference times 4). KEEP=1 does not build again. Needs docker, clang++, python3 with numpy and Pillow; about a minute.
"""
import json, os, subprocess, sys
import numpy as np
from PIL import Image

MARGIN = 0.1  # of the mean difference: steps of 255, the largest of the three colours of a pixel
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
pages = os.path.join(root, 'Tests/NextSetTests/AnatomyPictures')
if len(sys.argv) != 3:
    sys.exit(__doc__)
build, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
os.makedirs(out, exist_ok=True)
if not os.environ.get('KEEP'):
    subprocess.run([os.path.join(root, 'scripts/body-shader-build.sh'), build], check=True)
scenes = os.path.join(build, 'out')
subprocess.run(['docker', 'run', '--rm', '-v', build + ':/b', '-v', pages + ':/p:ro', 'swift:6.2', '/b/debug/body-pack', 'pictures',
                '/p/anatomy-pictures.json', '/b/out'], check=True)
wrong, rows = [], []
for q in json.load(open(os.path.join(pages, 'anatomy-pictures.json'))):
    name = q['file'][:-4]
    scene, raw = os.path.join(scenes, name + '.bin'), os.path.join(scenes, name + '.ppm')
    said = subprocess.run([os.path.join(scenes, 'check'), scene, raw, str(q['width']), str(q['height']), q['page'][1:]], capture_output=True, text=True)
    if said.returncode != 0:
        sys.exit(f'{name}: {said.stdout}{said.stderr}')
    drawn = Image.open(raw).convert('RGB')
    drawn.save(os.path.join(out, name + '.png'))
    page = Image.open(os.path.join(pages, q['file'])).convert('RGB')
    a, b = np.asarray(page).astype(int), np.asarray(drawn).astype(int)
    d = np.abs(a - b)
    worst = d.max(2)
    print(f'{name}: mean {worst.mean():.2f} of 255, over 24: {(worst > 24).mean() * 100:.2f} %, {said.stdout.strip()}', flush=True)
    if not worst.mean() <= q['near']['linux'] + MARGIN:
        wrong.append(f"{name}: {worst.mean():.2f} from the page, was {q['near']['linux']:.2f}")
    rows.append(np.concatenate([a, b, np.minimum(d * 4, 255)], axis=1).astype(np.uint8))
    os.remove(scene)
    os.remove(raw)
Image.fromarray(np.concatenate(rows)).resize((rows[0].shape[1] // 2, sum(r.shape[0] for r in rows) // 2)).save(os.path.join(out, 'compare.jpg'), quality=85)
if wrong:
    sys.exit('\n'.join(wrong))
