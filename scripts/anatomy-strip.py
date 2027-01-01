#!/usr/bin/env python3
"""One repetition of the living body in 16 pictures, for several exercises: how it moves, seen without a Mac.

    GLM=<folder of https://github.com/g-truc/glm> python3 scripts/anatomy-strip.py <build folder> <out.jpg> [<movement>:<man|woman>:<light|dark> ...]

The app's own scene, life and shader, the pictures equal steps of time apart, from one start of the lift to the next; the last
picture of a row is followed by its first. Below each: seconds, place on the path, tension, chest. KEEP=1 does not build again.
Needs docker, clang++, python3 with numpy and Pillow.
"""
import os, subprocess, sys
from PIL import Image, ImageDraw

COUNT, WIDTH, HEIGHT = 16, 200, 250
CHOICE = ['barbell-back-squat:man:light', 'db-bench-press:woman:light', 'leg-press:man:light', 'goblet-squat:woman:light',
          'db-biceps-curl:man:light', 'wide-grip-lat-pulldown:woman:light', 'standing-lateral-raises:man:dark', 'cable-crunch:woman:dark']
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if len(sys.argv) < 3:
    sys.exit(__doc__)
build, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
if not os.environ.get('KEEP'):
    subprocess.run([os.path.join(root, 'scripts/body-shader-build.sh'), build], check=True)
folder = os.path.join(build, 'out')
choice = sys.argv[3:] or CHOICE
sheet = Image.new('RGB', (COUNT * WIDTH, len(choice) * (HEIGHT + 16)), 'white')
draw = ImageDraw.Draw(sheet)
for row, one in enumerate(choice):
    movement, person, theme = one.split(':')
    main, helping, page = ('2456ff', '9bbbfe', 'ffffff') if theme == 'light' else ('ff3d58', 'f6a4a7', '0b0d11')
    said = subprocess.run(['docker', 'run', '--rm', '-v', build + ':/b', 'swift:6.2', '/b/debug/body-pack', 'strip', movement, person, theme, main, helping,
                           str(COUNT), str(WIDTH * 2), str(HEIGHT * 2), '/b/out/strip'], check=True, capture_output=True, text=True).stdout.split('\n')
    for i in range(COUNT):
        scene, raw = os.path.join(folder, f'strip-{i:02d}.bin'), os.path.join(folder, f'strip-{i:02d}.ppm')
        subprocess.run([os.path.join(folder, 'check'), scene, raw, str(WIDTH * 2), str(HEIGHT * 2), page], check=True, capture_output=True)
        picture = Image.open(raw).convert('RGB').resize((WIDTH, HEIGHT), Image.LANCZOS)
        sheet.paste(picture, (i * WIDTH, row * (HEIGHT + 16)))
        draw.text((i * WIDTH + 4, row * (HEIGHT + 16) + HEIGHT + 2), said[i], fill='black')
        os.remove(scene)
        os.remove(raw)
    print(one, 'done', flush=True)
sheet.save(out, quality=88)
