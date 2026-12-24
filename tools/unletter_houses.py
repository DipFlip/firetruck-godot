"""Swap the lettering on the bakery and fire station signs for small raised pictures.

build_art.py makes the lettered originals in Blender. This edits the exported
models in place, keeps every other triangle, and does nothing on a second run.
"""
import json, math, struct, sys
from pathlib import Path

MODELS = Path(__file__).resolve().parents[1] / 'assets/models'
DEPTH = .05

def star(cx, cy, r):
    ring = [(cx + math.sin(i*math.pi/5)*(r if i % 2 == 0 else r*.46), cy + math.cos(i*math.pi/5)*(r if i % 2 == 0 else r*.46)) for i in range(10)]
    return [[(cx, cy), ring[i], ring[(i+1) % 10]] for i in range(10)], [ring]

def rounded(cx, cy, w, h):
    r = h/2
    ring = [(cx + (w/2-r)*s + math.sin(a)*r, cy + math.cos(a)*r) for s, start in ((1, 0), (-1, math.pi)) for a in (start+k*math.pi/8 for k in range(9))]
    return [[(cx, cy), ring[i], ring[(i+1) % len(ring)]] for i in range(len(ring))], [ring]

def loaf(cx, cy):
    # A domed loaf in four slanted slices; the gaps read as the baker's cuts.
    faces, rings = [], []
    top = lambda x: .20*math.sqrt(max(0, 1-(x/.80)**2))**.7
    for a, b in ((-.78, -.44), (-.38, -.03), (.03, .38), (.44, .78)):
        low = lambda x: x-.05
        ring = [(cx+low(a), cy-.16)]
        ring += [(cx+min(.80, max(-.80, x+.05)), cy+top(min(.80, max(-.80, x+.05)))-.01) for x in (a+(b-a)*k/6 for k in range(7))]
        ring += [(cx+low(b), cy-.16)]
        mid = (sum(p[0] for p in ring)/len(ring), sum(p[1] for p in ring)/len(ring))
        faces += [[mid, ring[i], ring[(i+1) % len(ring)]] for i in range(len(ring))]
        rings.append(ring)
    return faces, rings

def merge(*shapes):
    return [f for s in shapes for f in s[0]], [r for s in shapes for r in s[1]]

JOBS = {
    'bakery': (lambda p: 3.9 < p[1] < 4.5 and 3.99 < p[2] < 4.02 and abs(p[0]) < 1.4, loaf(0, 4.20), 3.985),
    'station': (lambda p: 1.55 < p[1] < 2.05 and 3.262 < p[2] < 3.32 and abs(p[0]) < 2.7,
                merge(star(0, 1.80, .27), rounded(-.95, 1.80, .95, .09), rounded(.95, 1.80, .95, .09)), 3.25),
}
FMT = {5120: 'b', 5121: 'B', 5122: 'h', 5123: 'H', 5125: 'I', 5126: 'f'}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}

def rows(gltf, data, index):
    a = gltf['accessors'][index]; v = gltf['bufferViews'][a['bufferView']]
    f = '<%d%s' % (WIDTH[a['type']], FMT[a['componentType']])
    start = v.get('byteOffset', 0)+a.get('byteOffset', 0); step = v.get('byteStride', struct.calcsize(f))
    return [struct.unpack_from(f, data, start+i*step) for i in range(a['count'])]

def edit(name):
    is_letter, (faces, rings), wall = JOBS[name]
    path = MODELS/(name+'.glb')
    raw = path.read_bytes()
    size = struct.unpack_from('<I', raw, 12)[0]
    gltf = json.loads(raw[20:20+size]); data = raw[28+size:]
    out, views, accessors, changed = bytearray(), [], [], 0
    def put(values, old, target):
        f = '<%d%s' % (WIDTH[old['type']], FMT[old['componentType']])
        while len(out) % 4: out.append(0)
        views.append({'buffer': 0, 'byteOffset': len(out), 'byteLength': len(values)*struct.calcsize(f), 'target': target})
        for value in values: out.extend(struct.pack(f, *value))
        new = {k: v for k, v in old.items() if k not in ('bufferView', 'byteOffset', 'count', 'min', 'max')}
        new.update(bufferView=len(views)-1, count=len(values))
        if 'min' in old:
            new['min'] = [min(v[i] for v in values) for i in range(WIDTH[old['type']])]
            new['max'] = [max(v[i] for v in values) for i in range(WIDTH[old['type']])]
        accessors.append(new)
        return len(accessors)-1
    for primitive in gltf['meshes'][0]['primitives']:
        attributes = {k: rows(gltf, data, i) for k, i in primitive['attributes'].items()}
        index = [i[0] for i in rows(gltf, data, primitive['indices'])]
        triangles = [index[t:t+3] for t in range(0, len(index), 3)]
        kept = [t for t in triangles if not all(is_letter(attributes['POSITION'][i]) for i in t)]
        if len(triangles)-len(kept) > 300:
            changed += len(triangles)-len(kept)
            used = sorted({i for t in kept for i in t}); where = {old: new for new, old in enumerate(used)}
            attributes = {k: [v[i] for i in used] for k, v in attributes.items()}
            kept = [[where[i] for i in t] for t in kept]
            def corner(p, normal):
                attributes['POSITION'].append(p); attributes['NORMAL'].append(normal)
                for k in attributes:
                    if k not in ('POSITION', 'NORMAL'): attributes[k].append((0.,)*WIDTH[gltf['accessors'][primitive['attributes'][k]]['type']])
                return len(attributes['POSITION'])-1
            def add(points, normal):
                a, b, c = points
                u = [b[i]-a[i] for i in range(3)]; v = [c[i]-a[i] for i in range(3)]
                n = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
                if sum(n[i]*normal[i] for i in range(3)) < 0: points = [a, c, b]
                kept.append([corner(p, normal) for p in points])
            front = wall+DEPTH
            for face in faces: add([(x, y, front) for x, y in face], (0., 0., 1.))
            for ring in rings:
                turn = sum(ring[i][0]*ring[(i+1) % len(ring)][1]-ring[(i+1) % len(ring)][0]*ring[i][1] for i in range(len(ring)))
                for i, a in enumerate(ring):
                    b = ring[(i+1) % len(ring)]
                    dx, dy = b[0]-a[0], b[1]-a[1]; far = math.hypot(dx, dy)
                    if far < 1e-5: continue
                    way = 1 if turn > 0 else -1
                    n = (dy/far*way, -dx/far*way, 0.)
                    add([(*a, wall-.01), (*b, wall-.01), (*b, front)], n)
                    add([(*a, wall-.01), (*b, front), (*a, front)], n)
        kinds = {k: gltf['accessors'][i] for k, i in primitive['attributes'].items()}
        flat = gltf['accessors'][primitive['indices']]
        primitive['attributes'] = {k: put(v, kinds[k], 34962) for k, v in attributes.items()}
        primitive['indices'] = put([(i,) for t in kept for i in t], flat, 34963)
    if not changed:
        print(name, 'has no lettering'); return
    gltf['bufferViews'], gltf['accessors'] = views, accessors
    while len(out) % 4: out.append(0)
    gltf['buffers'] = [{'byteLength': len(out)}]
    text = json.dumps(gltf, separators=(',', ':')).encode(); text += b' '*(-len(text) % 4)
    path.write_bytes(struct.pack('<4sII', b'glTF', 2, 28+len(text)+len(out))+struct.pack('<I4s', len(text), b'JSON')+text+struct.pack('<I4s', len(out), b'BIN\0')+out)
    print(name, 'letter triangles removed:', changed, 'size', len(raw), '->', path.stat().st_size)

if __name__ == '__main__':
    for job in JOBS: edit(job)
