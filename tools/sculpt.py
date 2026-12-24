"""Small modelling kit for build_playroom.py: rounded solids, sculpted fields, cords,
simulated cloth (Blender), baked shading, and a plain GLB writer.

Everything is in the game's own units and axes: y up, front towards +z.
"""
import json, math, struct
from multiprocessing import Pool
import numpy as np

def linear(code):
    c = np.array([int(code[i:i+2], 16)/255 for i in (0, 2, 4)])
    return np.where(c < .04045, c/12.92, ((c+.055)/1.055)**2.4)

def unit(v):
    return v/np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)

def turn(x=0.0, y=0.0, z=0.0):
    """Rotation matrix; y is applied last, like Godot's euler order."""
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Y@X@Z

def align(direction, up=(0, 1, 0)):
    """Rotation taking +y to a direction."""
    a, b = np.array(up, float), unit(np.array(direction, float))
    v, c = np.cross(a, b), float(a@b)
    if c < -.9999: return turn(x=math.pi)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3)+k+k@k/(1+c)

class Part:
    """One mesh of one material. `skin` is cm along the cloth or the grain."""
    def __init__(self, pos, nor, tri, mat, color, uv=None, uv2=None):
        self.pos, self.nor, self.tri, self.mat = np.asarray(pos, float), unit(np.asarray(nor, float)), np.array(tri, int), mat
        n = len(self.pos)
        c = linear(color) if isinstance(color, str) else np.asarray(color, float)
        self.col = np.broadcast_to(c, (n, 3)).copy()
        self.uv = np.zeros((n, 2)) if uv is None else np.asarray(uv, float)
        self.uv2 = np.zeros((n, 2)) if uv2 is None else np.asarray(uv2, float)
        self.ao = np.ones(n)
        p = self.pos[self.tri]
        face = np.cross(p[:, 1]-p[:, 0], p[:, 2]-p[:, 0])
        flip = (face*self.nor[self.tri].sum(1)).sum(1) < 0
        self.tri[flip] = self.tri[flip][:, ::-1]
        self.tri = self.tri[np.linalg.norm(face, axis=1) > 1e-7]
    def at(self, move=(0, 0, 0), R=None):
        if R is not None: self.pos, self.nor = self.pos@R.T, self.nor@R.T
        self.pos = self.pos+np.array(move, float)
        return self
    def paint(self, where, color):
        self.col[where(self.pos)] = linear(color)
        return self

def place(parts, move=(0, 0, 0), R=None):
    for p in parts: p.at(move, R)
    return parts

def grid_tris(rows, cols, start=0, wrap=False):
    r, c = np.meshgrid(np.arange(rows-1), np.arange(cols if wrap else cols-1), indexing='ij')
    a, b = r*cols+c, r*cols+(c+1) % cols
    d, e = a+cols, b+cols
    return start+np.concatenate([np.stack([a, d, b], -1).reshape(-1, 3), np.stack([b, d, e], -1).reshape(-1, 3)])

def grain(p, seed, along):
    side = [i for i in range(3) if i != along]
    return p[:, [along, side[0]]], np.stack([p[:, side[1]], np.full(len(p), seed)], -1)

def rbox(at, size, r, mat, color, seed=.3, along=None, step=8.0, R=None):
    """Box with one edge radius all round and enough points to hold soft shading."""
    half = np.array(size, float)/2; r = min(r, half.min()*.999)
    pos, nor, tri = [], [], []; count = 0
    def lines(h):
        corner = r*np.array([0, .3, 1.0] if r < .55 else [0, .08, .3, .62, 1.0]); inner = np.linspace(-h+r, h-r, max(2, math.ceil(2*(h-r)/step)+1))
        return np.concatenate([-h+corner[:-1], inner, (h-corner[:-1])[::-1]])
    for axis in range(3):
        u, v = (axis+1) % 3, (axis+2) % 3
        a, b = np.meshgrid(lines(half[u]), lines(half[v]), indexing='ij')
        for side in (-1, 1):
            p = np.zeros((a.size, 3)); p[:, axis] = half[axis]*side; p[:, u] = a.ravel(); p[:, v] = b.ravel()
            core = np.clip(p, -half+r, half-r); n = unit(p-core)
            pos.append(core+n*r); nor.append(n); tri.append(grid_tris(*a.shape, count)); count += len(p)
    pos = np.concatenate(pos)
    uv, uv2 = grain(pos, seed, int(np.argmax(half)) if along is None else along)
    return Part(pos, np.concatenate(nor), np.concatenate(tri), mat, color, uv, uv2).at(at, R)

def soften(points, times=2):
    p = np.array(points, float)
    for _ in range(times):
        q = [p[0]]
        for a, b in zip(p[:-1], p[1:]): q += [a*.75+b*.25, a*.25+b*.75]
        p = np.array(q+[p[-1]])
    return p

def lathe(at, outline, mat, color, seed=.3, segs=40, soft=2, R=None, wave=None):
    """Turn (radius, height) points round the y axis."""
    line = soften(outline, soft) if soft else np.array(outline, float)
    d = np.gradient(line, axis=0); normal = unit(np.stack([d[:, 1], -d[:, 0]], -1))
    if wave is None and soft:  # Rings only where the outline bends.
        keep, last = [0], 0
        for i in range(1, len(line)-1):
            if normal[i]@normal[last] < .985 or np.linalg.norm(line[i]-line[last]) > 5: keep.append(i); last = i
        keep = keep+[len(line)-1]; line, normal = line[keep], normal[keep]
    a = np.linspace(0, 2*np.pi, segs+1)
    rad, high = np.repeat(line[:, 0], segs+1), np.repeat(line[:, 1], segs+1); A = np.tile(a, len(line))
    if wave is not None: rad = rad+wave(A, high)
    pos = np.stack([rad*np.cos(A), high, rad*np.sin(A)], -1)
    nr, ny = np.repeat(normal[:, 0], segs+1), np.repeat(normal[:, 1], segs+1)
    nor = np.stack([nr*np.cos(A), ny, nr*np.sin(A)], -1)
    uv, uv2 = grain(pos, seed, 1)
    part = Part(pos, nor, grid_tris(len(line), segs+1), mat, color, uv, uv2)
    if wave is not None: part.nor = smooth_normals(part)
    return part.at(at, R)

def smooth_normals(part):
    p = part.pos[part.tri]; face = np.cross(p[:, 1]-p[:, 0], p[:, 2]-p[:, 0]); n = np.zeros_like(part.pos)
    # Points that share a place share a normal, whatever seams run through it.
    _, same = np.unique(np.round(part.pos, 3), axis=0, return_inverse=True)
    total = np.zeros((same.max()+1, 3))
    for k in range(3): np.add.at(total, same[part.tri[:, k]], face)
    n = total[same]
    return unit(n)

def spline(points, step, closed=False):
    p = np.array(points, float); n = len(p); out = []
    for i in range(n if closed else n-1):
        if closed: a, b, c, d = (p[(i+k) % n] for k in (-1, 0, 1, 2))
        else: a, b, c, d = p[max(i-1, 0)], p[i], p[i+1], p[min(i+2, n-1)]
        for t in np.arange(0, 1, 1/max(1, int(np.ceil(np.linalg.norm(c-b)/step)))):
            out.append(.5*((2*b)+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(-a+3*b-3*c+d)*t**3))
    if not closed: out.append(p[-1])
    return np.array(out)

def cord(points, r, mat, color, closed=False, step=None, sides=8, flat=1.0, smooth=True):
    line = spline(points, step or r*2.2, closed) if smooth else np.array(points, float)
    n = len(line)
    way = unit(np.roll(line, -1, 0)-np.roll(line, 1, 0)) if closed else unit(np.gradient(line, axis=0))
    side = np.zeros_like(line); s = np.cross(way[0], [0, 1, .01]); s = s if np.linalg.norm(s) > .05 else np.array([1., 0, 0])
    for i in range(n):
        s = unit(s-way[i]*(s@way[i])); side[i] = s
    up = np.cross(way, side); a = np.arange(sides)*2*np.pi/sides
    thick = np.full(n, float(r))
    if not closed: thick[[0, -1]] *= .45
    offs = side[:, None]*np.cos(a)[None, :, None]+up[:, None]*np.sin(a)[None, :, None]*flat
    pos = (line[:, None]+offs*thick[:, None, None]).reshape(-1, 3)
    tri = grid_tris(n, sides, wrap=True)
    if closed:
        last = np.arange(sides)+(n-1)*sides; first = np.arange(sides)
        shift = int(np.argmin(np.linalg.norm(pos[first]-pos[last[0]], axis=1)))
        f = np.roll(first, -shift); tri = np.concatenate([tri, np.stack([last, f, np.roll(last, -1)], -1), np.stack([np.roll(last, -1), f, np.roll(f, -1)], -1)])
    return Part(pos, offs.reshape(-1, 3), tri, mat, color)

# --- Sculpted fields: distances to forms that melt into each other.
def f_ball(P, c, r, R=None):
    q = P-np.array(c, float)
    if R is not None: q = q@R
    r = np.array(r, float)*np.ones(3); a = np.linalg.norm(q/r, axis=-1); b = np.linalg.norm(q/r**2, axis=-1)
    return a*(a-1)/np.maximum(b, 1e-9)
def f_box(P, c, half, r, R=None):
    q = P-np.array(c, float)
    if R is not None: q = q@R
    q = np.abs(q)-np.array(half, float)+r
    return np.linalg.norm(np.maximum(q, 0), axis=-1)+np.minimum(q.max(-1), 0)-r
def f_rod(P, a, b, ra, rb=None):
    a, b = np.array(a, float), np.array(b, float); rb = ra if rb is None else rb
    t = np.clip(((P-a)@(b-a))/((b-a)@(b-a)), 0, 1)
    return np.linalg.norm(P-a-t[..., None]*(b-a), axis=-1)-(ra+(rb-ra)*t)
def f_disc(P, c, axis, half, radius, r):
    q = P-np.array(c, float); along = np.abs(q[..., axis])-half+r
    out = np.linalg.norm(np.delete(q, axis, -1), axis=-1)-radius+r
    return np.linalg.norm(np.maximum(np.stack([along, out], -1), 0), axis=-1)+np.minimum(np.maximum(along, out), 0)-r
def melt(a, b, k):
    h = np.maximum(k-np.abs(a-b), 0)/k
    return np.minimum(a, b)-h*h*k*.25
def dent(P, c, depth, wide):
    return depth*np.exp(-((P-np.array(c, float))**2).sum(-1)/(2*wide*wide))
def fold(P, a, b, depth, wide):
    return depth*np.exp(-(f_rod(P, a, b, 0)**2)/(2*wide*wide))

def slope(f, P, e=.05):
    return np.stack([f(P+np.eye(3)[k]*e)-f(P-np.eye(3)[k]*e) for k in range(3)], -1)/(2*e)

def settle(f, P, lift=0.0, times=4):
    """Pull points onto a sculpted surface."""
    for _ in range(times):
        g = slope(f, P); P = P-((f(P)-lift)/np.maximum((g*g).sum(-1), .05))[:, None]*g
    return P

def sculpt(f, lo, hi, cell, mat, color):
    lo = np.array(lo, float); n = np.ceil((np.array(hi)-lo)/cell).astype(int)+1
    axes = [lo[k]+cell*np.arange(n[k]) for k in range(3)]
    V = np.stack([f(np.stack(np.meshgrid([x], axes[1], axes[2], indexing='ij'), -1).reshape(-1, 3)).reshape(n[1], n[2]) for x in axes[0]])
    inside = V < 0; size = n-1; total = np.zeros((*size, 3)); hits = np.zeros(size)
    corner = np.array([[i, j, k] for i in (0, 1) for j in (0, 1) for k in (0, 1)])
    def take(c): return V[c[0]:c[0]+size[0], c[1]:c[1]+size[1], c[2]:c[2]+size[2]]
    for a in corner:
        for axis in range(3):
            if a[axis]: continue
            b = a.copy(); b[axis] = 1; va, vb = take(a), take(b); cross = (va < 0) != (vb < 0)
            t = np.where(cross, va/np.where(cross, va-vb, 1), 0)
            for k in range(3): total[..., k] += np.where(cross, a[k]+(t if k == axis else 0), 0)
            hits += cross
    used = hits > 0; index = np.full(size, -1); index[used] = np.arange(used.sum())
    P = lo+cell*(np.stack(np.nonzero(used), -1)+total[used]/hits[used][:, None]); tri = []
    for axis in range(3):
        u, v = (axis+1) % 3, (axis+2) % 3; s = [slice(None)]*3; s2 = [slice(None)]*3; s[axis] = slice(0, -1); s2[axis] = slice(1, None)
        c = np.stack(np.nonzero(inside[tuple(s)] != inside[tuple(s2)]), -1)
        c = c[(c[:, u] > 0) & (c[:, v] > 0) & (c[:, u] < size[u]) & (c[:, v] < size[v])]
        def cell_at(du, dv):
            q = c.copy(); q[:, u] -= du; q[:, v] -= dv; return index[q[:, 0], q[:, 1], q[:, 2]]
        a, b, d, e = cell_at(1, 1), cell_at(0, 1), cell_at(0, 0), cell_at(1, 0)
        tri += [np.stack([a, b, d], -1), np.stack([a, d, e], -1)]
    P = settle(f, P, times=2)
    return Part(P, slope(f, P), np.concatenate(tri), mat, color)

def outline(f, start, across, step=.6, lift=.25, limit=900):
    """Walk once round a sculpted form within a plane."""
    across = unit(np.array(across, float)); p = np.array([start], float); path = []
    for i in range(limit):
        for _ in range(3):
            g = slope(f, p); g = g-(g@across)[:, None]*across; p = p-((f(p)-lift)/np.maximum((g*g).sum(-1), .05))[:, None]*g
        path.append(p[0].copy())
        if i > 8 and np.linalg.norm(p[0]-path[0]) < step*.8: break
        g = slope(f, p); p = p+unit(np.cross(g, across))*step
    return np.array(path[:-1])

# --- Cloth, simulated by Blender at twice life size, where its solver is happiest.
U = .02
def to_b(p): p = np.asarray(p, float)*U; return np.stack([p[:, 0], -p[:, 2], p[:, 1]], -1)
def from_b(p): p = np.asarray(p, float)/U; return np.stack([p[:, 0], p[:, 2], -p[:, 1]], -1)

def _object(name, pos, faces):
    import bpy
    mesh = bpy.data.meshes.new(name); mesh.from_pydata(to_b(pos).tolist(), [], np.asarray(faces).tolist()); mesh.update()
    o = bpy.data.objects.new(name, mesh); bpy.context.scene.collection.objects.link(o); return o

def cloth(pos, faces, frames, pressure=0.0, shrink=0.0, gravity=1.0, bend=.5, stiff=15.0, solid=(), mass=.3, pin=None, thick=.5):
    import bpy
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    scene = bpy.context.scene; scene.frame_start, scene.frame_end = 1, frames; scene.frame_set(1)
    for part in solid:
        c = _object('Solid', part.pos, part.tri); c.modifiers.new('Collision', 'COLLISION')
        c.collision.thickness_outer = .012; c.collision.cloth_friction = 30
    o = _object('Cloth', pos, faces); m = o.modifiers.new('Cloth', 'CLOTH'); s = m.settings
    s.quality = 10; s.mass = mass; s.tension_stiffness = s.compression_stiffness = stiff; s.shear_stiffness = stiff*.4; s.bending_stiffness = bend; s.air_damping = 2
    s.effector_weights.gravity = gravity; s.shrink_min = shrink
    if pressure: s.use_pressure = True; s.uniform_pressure_force = pressure
    if pin is not None:
        g = o.vertex_groups.new(name='pin'); g.add([int(i) for i in pin], 1, 'REPLACE'); s.vertex_group_mass = 'pin'
    c = m.collision_settings; c.use_collision = bool(solid); c.distance_min = thick*U; c.collision_quality = 5; c.use_self_collision = bool(solid); c.self_distance_min = thick*U
    m.point_cache.frame_start, m.point_cache.frame_end = 1, frames
    for i in range(1, frames+1): scene.frame_set(i)
    done = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    out = np.empty(len(done.vertices)*3); done.vertices.foreach_get('co', out)
    return from_b(out.reshape(-1, 3))

def relax(pos, faces, times=1, amount=.5):
    """Even out simulation jitter."""
    e = np.concatenate([np.stack([faces[:, k], faces[:, (k+1) % faces.shape[1]]], -1) for k in range(faces.shape[1])]); e = np.concatenate([e, e[:, ::-1]])
    n = np.bincount(e[:, 0], minlength=len(pos))
    for _ in range(times):
        total = np.zeros_like(pos); np.add.at(total, e[:, 0], pos[e[:, 1]]); pos = pos*(1-amount)+total/np.maximum(n, 1)[:, None]*amount
    return pos

def pillow(size, pressure, shrink, mat, color, n=34, frames=45):
    """Two squares sewn along the edge and stuffed."""
    a = np.linspace(-.5, .5, n); x, y = np.meshgrid(a*size[0], a*size[1], indexing='ij'); flat = np.stack([x.ravel(), y.ravel()], -1)
    rim = (np.abs(flat[:, 0]) > size[0]*.4999) | (np.abs(flat[:, 1]) > size[1]*.4999)
    inner = np.nonzero(~rim)[0]; back = np.arange(n*n); back[inner] = n*n+np.arange(len(inner))
    bulge = .6*(1-(2*flat[:, 0]/size[0])**2)*(1-(2*flat[:, 1]/size[1])**2)
    pos = np.concatenate([np.column_stack([flat, bulge]), np.column_stack([flat[inner], -bulge[inner]])])
    i, j = np.meshgrid(np.arange(n-1), np.arange(n-1), indexing='ij'); q = i*n+j; quad = np.stack([q, q+n, q+n+1, q+1], -1).reshape(-1, 4)
    faces = np.concatenate([quad, back[quad][:, ::-1]])
    pos = relax(cloth(pos, faces, frames, pressure, shrink, 0, .9, 14), faces, 3, .4)
    tri = np.concatenate([faces[:, :3], faces[:, [0, 2, 3]]]); uv = np.concatenate([flat, flat[inner]])
    part = Part(pos, np.ones_like(pos), tri, mat, color, uv, np.column_stack([np.zeros(len(uv)), np.ones(len(uv))])); part.tri = tri; part.nor = smooth_normals(part)
    if ((part.pos-part.pos.mean(0))*part.nor).sum() < 0: part.nor *= -1; part.tri = part.tri[:, ::-1]
    k = np.arange(n); loop = np.concatenate([k*n, (n-1)*n+k[1:], k[::-1][1:]*n+n-1, k[::-1][1:-1]])
    return part, part.pos[loop]

def sheet(pos, rows, cols, uv, thick, mat, color):
    """Give a simulated sheet two sides and a rounded edge."""
    tri = grid_tris(rows, cols); p = Part(pos, np.tile([0, 1., 0], (len(pos), 1)), tri.copy(), mat, color); p.tri = tri; n = smooth_normals(p)
    i = np.arange(rows*cols).reshape(rows, cols); loop = np.concatenate([i[0, :-1], i[:-1, -1], i[-1, :0:-1], i[:0:-1, 0]])
    N = len(pos); flag = np.ones(N); all_pos = np.concatenate([pos+n*thick/2, pos-n*thick/2]); all_n = np.concatenate([n, -n])
    out = Part(all_pos, all_n, np.concatenate([tri, tri[:, ::-1]+N]), mat, color, np.tile(uv, (2, 1)), np.tile(np.column_stack([flag*0, flag]), (2, 1)))
    hem = cord(pos[loop], thick*.55, mat, color, True, smooth=False, sides=6); hem.uv = np.repeat(uv[loop], 6, 0); hem.uv2[:, 1] = 1
    return [out, hem]

# --- Shading: how much of the room each point can see.
_tree = None; _rays = None
def _look(job):
    from mathutils import Vector
    P, N, reach, seed = job; rng = np.random.default_rng(seed); out = np.ones(len(P))
    for i in range(len(P)):
        n = N[i]; t = np.cross(n, [0, 0, 1.] if abs(n[2]) < .9 else [1., 0, 0]); t /= np.linalg.norm(t); b = np.cross(n, t); a = rng.uniform(0, 6.283)
        c, s = math.cos(a), math.sin(a); t, b = t*c+b*s, b*c-t*s; origin = Vector(P[i]+n*.12); dark = 0.0
        for r in _rays:
            hit = _tree.ray_cast(origin, Vector(t*r[0]+b*r[1]+n*r[2]), reach)
            if hit[0] is not None: dark += (1-hit[3]/reach)
        out[i] = 1-dark/len(_rays)
    return out

def shade(parts, reach=34.0, rays=72, extra=()):
    global _tree, _rays
    from mathutils.bvhtree import BVHTree
    P, T, n = [], [], 0
    for p in list(parts)+list(extra): P.append(p.pos); T.append(p.tri+n); n += len(p.pos)
    _tree = BVHTree.FromPolygons(np.concatenate(P).tolist(), np.concatenate(T).tolist(), all_triangles=True)
    i = np.arange(rays)+.5; r = np.sqrt(i/rays); a = i*2.399963; _rays = np.column_stack([r*np.cos(a), r*np.sin(a), np.sqrt(1-r*r)])
    pos = np.concatenate([p.pos for p in parts]); nor = np.concatenate([p.nor for p in parts])
    chunks = np.array_split(np.arange(len(pos)), 48)
    with Pool(12) as pool: ao = np.concatenate(pool.map(_look, [(pos[c], nor[c], reach, k) for k, c in enumerate(chunks)]))
    n = 0
    for p in parts:
        p.ao = ao[n:n+len(p.pos)]; n += len(p.pos)
        p.ao = np.clip(relax(p.ao[:, None], p.tri, 1, .5)[:, 0], 0, 1)

def save(path, items):
    """items: name -> (position, yaw, parts). One mesh each, one surface a material."""
    blob = bytearray(); views, acc, meshes, nodes, mats = [], [], [], [], []
    def put(a, kind, comp, target, bounds=False, norm=False):
        while len(blob) % 4: blob.append(0)
        views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': a.nbytes, 'target': target}); blob.extend(a.tobytes())
        x = {'bufferView': len(views)-1, 'componentType': comp, 'count': len(a), 'type': kind}
        if norm: x['normalized'] = True
        if bounds: x['min'], x['max'] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(x); return len(acc)-1
    count = 0
    for name, (at, parts) in items.items():
        prims = []
        for mat in sorted({p.mat for p in parts}):
            group = [p for p in parts if p.mat == mat]; n = 0; T = []
            for p in group: T.append(p.tri+n); n += len(p.pos)
            if mat not in mats: mats.append(mat)
            cat = lambda k: np.concatenate([getattr(p, k) for p in group])
            col = np.column_stack([cat('col'), cat('ao')]); count += n
            prims.append({'attributes': {'POSITION': put((cat('pos')-np.array(at)).astype('<f4'), 'VEC3', 5126, 34962, True), 'NORMAL': put(cat('nor').astype('<f4'), 'VEC3', 5126, 34962),
                'TEXCOORD_0': put(cat('uv').astype('<f4'), 'VEC2', 5126, 34962), 'TEXCOORD_1': put(cat('uv2').astype('<f4'), 'VEC2', 5126, 34962), 'COLOR_0': put(np.round(np.clip(col, 0, 1)*65535).astype('<u2'), 'VEC4', 5123, 34962, norm=True)},
                'indices': put(np.concatenate(T).astype('<u4').ravel(), 'SCALAR', 5125, 34963), 'material': mats.index(mat)})
        meshes.append({'name': name, 'primitives': prims}); nodes.append({'name': name, 'mesh': len(meshes)-1, 'translation': [float(v) for v in at]})
    head = {'asset': {'version': '2.0', 'generator': 'build_playroom.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes,
        'materials': [{'name': m, 'pbrMetallicRoughness': {'metallicFactor': 0}} for m in mats], 'accessors': acc, 'bufferViews': views, 'buffers': [{'byteLength': len(blob)}]}
    text = json.dumps(head, separators=(',', ':')).encode(); text += b' '*(-len(text) % 4); blob += b'\0'*(-len(blob) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 28+len(text)+len(blob))); f.write(struct.pack('<II', len(text), 0x4E4F534A)+text); f.write(struct.pack('<II', len(blob), 0x004E4942)+bytes(blob))
    return count
