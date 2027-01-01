#!/usr/bin/env python3
"""The pictures and tables of the Anatomy look, as the app reads them (docs/ANATOMY_LAYOUT.md).

    python3 -I anatomy-pack.py <data folder> <out folder>

<data folder> holds anatomy-{man,woman}.json and head-{man,woman}.json. Writes anatomy-<who>.nsanat and
head-<who>.nshead. The body with the muscle bellies is written by `body-pack <body.json> <out> <anatomy.json>`;
scripts/anatomy.sh does both. Needs numpy and Pillow (to open the WebP pictures). Reads its input, never writes there.
"""
import base64, gzip, io, json, os, struct, sys, zlib
import numpy as np
from PIL import Image

PEOPLE = ('man', 'woman')
# MuscleKit's Muscle.allCases, in order.
MUSCLES = ('chest lats midBack traps lowerBack frontDelts sideDelts rearDelts biceps triceps forearms abs glutes quads '
           'hamstrings calves').split()
PICTURE_LIMIT = 4096


def need(ok, what):
    if not ok:
        sys.exit(f'anatomy-pack: {what}')


def b64(s):
    return base64.b64decode(s)


def deflate_up(planes):
    """planes: (n, height, width) bytes. Each byte minus the byte above it, then raw DEFLATE."""
    d = planes.copy()
    d[:, 1:] -= planes[:, :-1]
    c = zlib.compressobj(9, zlib.DEFLATED, -15, 9)
    return c.compress(d.tobytes()) + c.flush()


def sums(sections, planes):
    """CRC-32 of every picture as it must come out, for the tests."""
    return raw('SUMS', b''.join(struct.pack('<I', zlib.crc32(p.tobytes())) for p in planes))


def container(magic, numbers, sections):
    """magic, uint32 version, numbers (10 uint32), uint32 count; per section tag, offset, stored length, plain length."""
    assert len(numbers) == 10
    head = magic + struct.pack('<12I', 1, *numbers, len(sections))
    offset = (len(head) + 16 * len(sections) + 15) // 16 * 16
    table, body = b'', b''
    first = offset
    for tag, data, plain in sections:
        table += tag.encode() + struct.pack('<3I', offset, len(data), plain)
        pad = (-len(data)) % 16
        body += data + bytes(pad)
        offset += len(data) + pad
    return head + table + bytes(first - len(head) - len(table)) + body


def raw(tag, data):
    return (tag, data, len(data))


def packed(tag, planes):
    return (tag, deflate_up(planes), planes.size)


def bits(x):
    return struct.unpack('<I', struct.pack('<f', x))[0]


def anatomy(data, who, out):
    j = json.load(open(os.path.join(data, f'anatomy-{who}.json')))
    body = json.load(open(os.path.join(data, f'body-{who}.json')))
    points, drawn, size, small = body['vertices'], j['count'], j['size'], j['mapSize']
    need(j['kind'] == who, f'anatomy-{who}.json is of another body')
    need(0 < size <= PICTURE_LIMIT and 0 < small <= PICTURE_LIMIT, 'picture sizes')
    vertex, index, uv = b64(j['vertex']), b64(j['index']), b64(j['uv'])
    need(len(vertex) == drawn * 2 and len(uv) == drawn * 4 and len(index) % 6 == 0, 'drawn mesh')
    need(np.frombuffer(vertex, '<u2').max() < points and np.frombuffer(index, '<u2').max() < drawn, 'drawn mesh points outside')
    per_point = [b64(j[k]) for k in ('strap', 'along', 'edge')]
    need(all(len(a) == points for a in per_point), 'strap, along, edge')
    need(len(b64(j['shift'])) == points * 3, 'shift')
    names, table = [], b''
    need(len(j['muscles']) <= 63, 'the shader has room for 63 muscles')
    need(max(per_point[0]) <= len(j['muscles']), 'strap names a muscle that is not there')
    for m in j['muscles']:
        need(set(m) == {'name', 'group', 'bone', 'width', 'length', 'ends'}, f"muscle {m['name']}: unknown or missing values")
        need(m['group'] == '' or m['group'] in MUSCLES, f"unknown muscle group {m['group']}")
        names.append(m['name'])
        table += struct.pack('<BBHffff', MUSCLES.index(m['group']) if m['group'] else 255, 1 if m['bone'] else 0, 0, m['width'], m['length'], *m['ends'])

    relief = Image.open(io.BytesIO(b64(j['relief'])))
    need(relief.size == (size, size * 3), 'relief picture size')
    relief = np.asarray(relief.convert('RGB'))[:, :, 0]               # the shader reads the red channel
    planes = np.frombuffer(zlib.decompress(b64(j['fibres']), -15), 'u1')
    need(planes.size == 4 * small * small, 'fibre map size')
    planes = planes.reshape(4, small, small)
    fibres = np.cumsum(planes.astype(np.uint32), axis=2).astype('u1')   # the JSON holds left differences
    need(fibres[0].max() <= len(j['muscles']), 'fibre map names a muscle that is not there')

    sections = [raw('NAME', '\n'.join(names).encode()), raw('MUST', table), raw('VERT', vertex), raw('INDX', index),
                raw('UVCO', uv), raw('STRP', per_point[0]), raw('ALNG', per_point[1]), raw('EDGE', per_point[2])]
    sections += [packed(f'RLF{i}', relief[i * size:(i + 1) * size][None]) for i in range(3)]
    sections.append(packed('FIBR', fibres))
    sections.append(sums(sections, [relief[i * size:(i + 1) * size] for i in range(3)] + [fibres]))
    numbers = [PEOPLE.index(who), points, drawn, len(index) // 6, size, small, len(names), 0, 0, 0]
    write(os.path.join(out, f'anatomy-{who}.nsanat'), container(b'NSAN', numbers, sections))


HEAD_SECTIONS = {  # name in the JSON: tag, dtype, numbers per point
    'tri': ('TRI_', 'uint16', 1), 'bary': ('BARY', 'uint8', 2), 'offset': ('OFFS', 'int16', 3), 'normal': ('NORM', 'int16', 2),
    'tangent': ('TANG', 'int8', 2), 'uv': ('UVCO', 'uint16', 2), 'zone': ('ZONE', 'uint8', 1), 'own': ('OWN_', 'uint8', 1),
}
# The second place of the knot of hair, for a head that lies on something: one run of points from `knot` on.
KNOT_SECTIONS = {'upOffset': ('UPOF', 'int16', 3), 'upNormal': ('UPNO', 'int16', 2), 'upTangent': ('UPTA', 'int8', 2)}


def head(data, who, out):
    j = json.load(open(os.path.join(data, f'head-{who}.json')))
    triangles = json.load(open(os.path.join(data, f'body-{who}.json')))['triangles']
    blob = gzip.decompress(b64(j['bin']))
    n = struct.unpack_from('<I', blob)[0]
    h = json.loads(blob[4:4 + n])
    need(h['kind'] == who, f'head-{who}.json is of another body')
    at, found, corners = 4 + n, {}, 0
    known, knot, raised = {**HEAD_SECTIONS, **KNOT_SECTIONS}, h.get('knot', -1), 0
    for name, kind, length, width in h['sections']:
        size = np.dtype(kind).itemsize
        # Bytes are stored split: all first bytes, then all second bytes.
        a = np.frombuffer(blob, 'u1', length * size, at).reshape(size, length).T.tobytes()
        at += length * size
        a = np.frombuffer(a, np.dtype(kind).newbyteorder('<'))
        if name == 'index':
            a = np.cumsum(a.astype(np.uint64)).astype('<u2')
            corners = length
        else:
            need(name in known, f'head: unknown table {name}')
            tag, want, per = known[name]
            if name in KNOT_SECTIONS:
                need(knot >= 0 and length % per == 0 and raised in (0, length // per), f'head: table {name} has another form')
                raised = length // per
            need(kind == want and width == per and (name in KNOT_SECTIONS or length == h['count'] * per),
                 f'head: table {name} has another form')
            a = a.reshape(per, -1).T.ravel() if per > 1 else a        # stored one component after another
        found[name] = a.tobytes()
    has_knot = set(KNOT_SECTIONS) if knot >= 0 else set()
    need(set(found) == set(HEAD_SECTIONS) | has_knot | {'index'} and corners % 3 == 0, 'head: a table is missing')
    need(knot < 0 or knot + raised <= h['count'], 'head: the knot is outside')
    knot, raised = (knot, raised) if knot >= 0 else (0, 0)
    need(np.frombuffer(found['tri'], '<u2').max() < triangles, 'head: triangle outside the body')
    need(np.frombuffer(found['index'], '<u2').max() < h['count'], 'head: point outside')
    picture = Image.open(io.BytesIO(b64(j['map']))).convert('RGB')
    need(max(picture.size) <= PICTURE_LIMIT, 'head picture size')
    sections = [raw(tag, found[name]) for name, (tag, _, _) in known.items() if name in found] + [raw('INDX', found['index'])]
    rgb = np.moveaxis(np.asarray(picture), 2, 0)
    sections.append(packed('PMAP', rgb))
    sections.append(sums(sections, [rgb]))
    numbers = [PEOPLE.index(who), h['count'], corners // 3, triangles, h['perMetre'], bits(h['seam']), *picture.size, knot, raised]
    write(os.path.join(out, f'head-{who}.nshead'), container(b'NSHD', numbers, sections))


def write(path, data):
    with open(path, 'wb') as f:
        f.write(data)
    print(f'{path}: {len(data)} bytes')


if __name__ == '__main__':
    need(len(sys.argv) == 3, 'usage: anatomy-pack.py <data folder> <out folder>')
    os.makedirs(sys.argv[2], exist_ok=True)
    for who in PEOPLE:
        anatomy(sys.argv[1], who, sys.argv[2])
        head(sys.argv[1], who, sys.argv[2])
