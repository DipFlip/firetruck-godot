"""Sculpt the furniture and toys that stand round the play mat.

    uv venv --python 3.11 room && uv pip install --python room/bin/python bpy==4.5.4 pillow
    room/bin/python tools/build_playroom.py

Writes assets/models/playroom_set.glb and assets/textures/kid_drawing.png. Blender
only simulates the cloth; sculpt.py does the rest. Things are arranged here rather than
in the game, because each one darkens its neighbours and the floor beneath it.
scripts/room_props.gd supplies the materials, matched by name.
"""
import math, os, sys
from pathlib import Path
import numpy as np
sys.path.insert(0, str(Path(__file__).parent))
from sculpt import *

ROOT = Path(__file__).resolve().parents[1]
CREAM, RED, BLUE, GOLD, LEAF, INK = 'f1e6cf', 'c9503f', '4b86a3', 'e0ac45', '7fa06a', '33282a'
OAK, BEECH = 'b5814f', 'd3a46c'

def noise(P, scale, seed):
    r = np.random.default_rng(seed); total = np.zeros(P.shape[:-1])
    for k in range(9):
        w = unit(r.normal(size=3))*r.uniform(.7, 1.6)/scale*6.283; total += np.sin(P@w+r.uniform(0, 6.3))
    return total/4.2

def surf(fn, us, vs, mat, color, uv=None):
    a, b = np.meshgrid(us, vs, indexing='ij'); p = fn(a.ravel(), b.ravel())
    part = Part(p, np.ones_like(p), grid_tris(*a.shape), mat, color, uv); part.tri = grid_tris(*a.shape); part.nor = smooth_normals(part); return part

def outward(part, centre):
    if ((part.pos-np.array(centre))*part.nor).sum() < 0: part.nor *= -1; part.tri = part.tri[:, ::-1]
    return part

def ball(at, r, mat, color, segs=20, R=None):
    a = np.linspace(-math.pi/2, math.pi/2, segs//2+2); p = lathe((0, 0, 0), np.column_stack([np.cos(a), np.sin(a)]), mat, color, segs=segs, soft=0)
    r = np.array(r, float)*np.ones(3); p.pos, p.nor = p.pos*r, unit(p.pos/r); return p.at(at, R)

# ---------------------------------------------------------------- armchair
def armchair():
    cover, trim = 'cc7a5f', 'f3dfc4'
    R = turn(x=-.17); hinge = np.array([0, 17, -16.5])
    tufts = [(-10.5, 53), (10.5, 53), (-19, 43.5), (0, 43.5), (19, 43.5), (-10.5, 34), (10.5, 34)]
    pleats = [(0, 2), (0, 3), (1, 3), (1, 4), (2, 5), (3, 5), (3, 6), (4, 6)]
    def back(P):
        q = (P-hinge)@R; x, y, z = q[..., 0], q[..., 1], q[..., 2]-.0075*q[..., 0]**2
        a, b = np.abs(x)-27+17, np.abs(y-33)-33+17
        edge = np.hypot(np.maximum(a, 0), np.maximum(b, 0))+np.minimum(np.maximum(a, b), 0)-17
        u, v = edge+4.6, np.abs(z)-5.6+4.6
        d = np.hypot(np.maximum(u, 0), np.maximum(v, 0))+np.minimum(np.maximum(u, v), 0)-4.6
        front = 1/(1+np.exp(-(z-2.5)*1.6))
        soft = 3.4*np.clip(1-(x/26)**2, 0, 1)*np.clip(1-((y-42)/24)**2, 0, 1)
        flat = np.stack([x, y, 0*x], -1)
        for i, (tx, ty) in enumerate(tufts): soft = soft-3.2*np.exp(-((x-tx)**2+(y-ty)**2)/(2*2.3**2))
        for i, j in pleats: soft = soft-1.25*np.exp(-f_rod(flat, (*tufts[i], 0), (*tufts[j], 0), 0)**2/(2*.85**2))
        for i, s in ((0, -1), (1, 1)): soft = soft-1.0*np.exp(-f_rod(flat, (*tufts[i], 0), (tufts[i][0]+s*3, 66, 0), 0)**2/(2*.85**2))
        return d-soft*front
    def arm(s):
        return lambda P: melt(f_box(P, (s*25.6, 30.5, 1), (4.7, 18, 23.6), 3), f_disc(P, (s*27, 48.5, 1), 2, 24.2, 7.2, 2.4), 3.5)
    left, right = arm(-1), arm(1)
    def frame(P): return melt(melt(f_box(P, (0, 20, .5), (25, 7.5, 23), 3.5), np.minimum(left(P), right(P)), .7), back(P), .9)
    body = sculpt(frame, (-38, 10, -36), (38, 90, 30), 1.2, 'weave', cover)
    parts = [body]
    for x, y in tufts:
        p = settle(frame, (np.array([[x, y, 9.]])@R.T)+hinge, .25); parts.append(ball(p[0], (1.25, 1.25, .7), 'weave', trim, 14, R))
    for f, s in ((left, -1), (right, 1)):
        parts.append(cord(outline(f, (s*27, 56, 23.6), (0, 0, 1), .8, .15), .5, 'weave', trim, True, step=1.1))
    rim = []
    for a in np.linspace(0, 1, 60):
        t = a*3
        if t < 1: q = (-27+.8, 22+(49-22)*t)
        elif t < 2: w = math.pi*(1-(t-1)); q = (0+(10 if math.cos(w) > 0 else -10)*min(1, abs(math.cos(w))*4)+16.2*math.cos(w), 49+16.2*math.sin(w))
        else: q = (27-.8, 49-(49-22)*(t-2))
        rim.append((q[0], q[1], 4.6+.0075*q[0]**2))
    parts.append(cord(settle(back, np.array(rim)@R.T+hinge, .15), .5, 'weave', trim, step=1.1))
    # A stuffed seat, blown up like a real one, so its cloth pulls at the seams.
    size = np.array([41.2, 8.6, 38.0]); n = (size/1.5).astype(int)+1; pts, quads, count = [], [], 0
    for axis in range(3):
        u, v = (axis+1) % 3, (axis+2) % 3
        for side in (-1, 1):
            a, b = np.meshgrid(np.linspace(-.5, .5, n[u]), np.linspace(-.5, .5, n[v]), indexing='ij'); p = np.zeros((a.size, 3)); p[:, axis] = side*.5; p[:, u] = a.ravel(); p[:, v] = b.ravel()
            i, j = np.meshgrid(np.arange(n[u]-1), np.arange(n[v]-1), indexing='ij'); q = i*n[v]+j; q = np.stack([q, q+n[v], q+n[v]+1, q+1], -1).reshape(-1, 4)
            pts.append(p); quads.append((q if side > 0 else q[:, ::-1])+count); count += len(p)
    flat, back_to = np.unique(np.round(np.concatenate(pts), 5), axis=0, return_inverse=True); quads = back_to.ravel()[np.concatenate(quads)]
    pos = relax(cloth(flat*size, quads, 30, 1.3, 0, 0, 1.6, 20), quads, 1, .3)
    seat = Part(pos, np.ones_like(pos), np.concatenate([quads[:, :3], quads[:, [0, 2, 3]]]), 'weave', cover); seat.tri = np.concatenate([quads[:, :3], quads[:, [0, 2, 3]]]); seat.nor = smooth_normals(seat); outward(seat, (0, 0, 0))
    low = pos[:, 1].min(); seat.at((0, 27.2-low, 8.2)); parts.append(seat)
    for side in (-.5, .5):
        ring = np.nonzero((np.abs(flat[:, 1]-side) < 1e-4) & (np.maximum(np.abs(flat[:, 0]), np.abs(flat[:, 2])) > .4999))[0]
        ring = ring[np.argsort(np.arctan2(flat[ring, 2]*size[2], flat[ring, 0]*size[0]))]; parts.append(cord(seat.pos[ring]+seat.nor[ring]*.1, .5, 'weave', trim, True, step=1.2))
    for x in (-1, 1):
        for z in (-1, 1): parts.append(lathe((0, 0, 0), [(0, 0), (1.5, 0), (1.75, .5), (2.7, 12), (2.7, 14.5), (0, 14.5)], 'wood', 'a26d40', .3+x*.1+z*.2, 24).at((x*21.5+x*1.2, 0, z*18+z*1.2), turn(x=-z*.09, z=x*.09)))
    # The throw is dropped over one arm and falls as it likes.
    rows, cols, long, wide = 46, 24, 66.0, 33.0
    a, b = np.meshgrid(np.linspace(-long/2, long/2, rows), np.linspace(-wide/2, wide/2, cols), indexing='ij'); uv = np.column_stack([a.ravel()+long/2, b.ravel()+wide/2])
    start = np.column_stack([28.5+a.ravel()*math.cos(.10)-b.ravel()*math.sin(.10), 58.5+.5*np.sin(b.ravel()*.45+a.ravel()*.06), 3+a.ravel()*math.sin(.10)+b.ravel()*math.cos(.10)])
    i, j = np.meshgrid(np.arange(rows-1), np.arange(cols-1), indexing='ij'); q = i*cols+j; quads = np.stack([q, q+cols, q+cols+1, q+1], -1).reshape(-1, 4)
    fallen = relax(cloth(start, quads, 75, gravity=1, bend=1.2, stiff=12, solid=[sculpt(frame, (-38, 10, -36), (38, 90, 30), 1.9, 'weave', cover), seat], mass=.5, thick=.45), quads, 1, .4)
    parts += sheet(fallen, rows, cols, uv, .75, 'throw', CREAM)
    grid = fallen.reshape(rows, cols, 3)
    for end, inner in ((0, 2), (-1, -3)):
        for k in np.linspace(.4, cols-1.4, 22):
            i = int(k); t = k-i; p = grid[end, i]*(1-t)+grid[end, i+1]*t; d = unit(p-(grid[inner, i]*(1-t)+grid[inner, i+1]*t)); fall = np.array([0, -.35 if end else -.02, 0])
            wob = np.array([.3*math.sin(k*5), 0, .3*math.cos(k*7)]); c = cord([p, p+d*1.3+fall*.4, p+d*2.7+fall+wob], .34, 'throw', CREAM, sides=5, step=.8); c.uv[:] = (0, 0); c.uv2[:, 1] = 1; parts.append(c)
    puff, seam = pillow((26, 26), 2.2, .03, 'cushion', CREAM); edge = cord(seam, .42, 'weave', '2f6f7f', True, step=1.0)
    parts += place([puff, edge], (-8.2, 47.6, -2.0), turn(x=-.36, y=.34, z=.10))
    return parts

# ---------------------------------------------------------------- dresser
def book(size, color, at, R=None):
    w, h, d = size
    out = [rbox((-w/2+.18, 0, 0), (.36, h, d), .16, 'satin', color), rbox((w/2-.18, 0, 0), (.36, h, d), .16, 'satin', color), rbox((0, 0, d/2-.2), (w, h, .42), .2, 'satin', color), rbox((0, 0, -.25), (w-.6, h-.7, d-.6), .1, 'paper', 'f2e8d2')]
    for y in (-h*.34, h*.34): out.append(rbox((0, y, d/2), (w+.03, .5, .12), .05, 'satin', GOLD))
    return place(out, at, R)

def dresser():
    front, parts, W, D = 'f0e7d6', [], 78.0, 34.0
    for s in (-1, 1):
        parts.append(rbox((s*(W/2-1.4), 35, 0), (2.8, 50, D), .9, 'wood', OAK, .2+s*.13, 1))
        for z in (-1, 1): parts.append(lathe((0, 0, 0), [(0, 0), (1.5, 0), (1.8, .5), (2.9, 9.6), (2.9, 10.8), (0, 10.8)], 'wood', OAK, .5+s*.2+z*.1, 24).at((s*(W/2-5)+s*.9, 0, z*(D/2-4.5)+z*.9), turn(x=-z*.10, z=s*.10)))
    parts += [rbox((0, 11.3, 0), (W-4, 2.6, D-.4), .7, 'wood', OAK, .62), rbox((0, 61.3, .7), (W+4.5, 2.8, D+4), 1.25, 'wood', OAK, .81), rbox((0, 35, -D/2+1), (W-4, 49, 1.4), .3, 'wood', OAK, .4), rbox((0, 36, -4), (W-6, 46, D-12), .3, 'satin', '4a3627')]
    rows = [(16.4+3.2, 14.6, 1), (36.0, 14.6, 1), (52.6, 14.2, 2)]
    rows = [(20.7, 15.4, 1), (37.3, 15.4, 1), (52.6, 13.0, 2)]
    for y in (29.0, 45.6): parts.append(rbox((0, y, D/2-3), (W-5, 1.3, 5), .4, 'wood', OAK, .9-y*.01))
    parts.append(rbox((0, 52.6, D/2-3), (1.6, 14, 5), .4, 'wood', OAK, .37, 1))
    for r, (y, h, split) in enumerate(rows):
        for k in range(split):
            w = (W-6.6)/split-(.9 if split > 1 else 0); x = 0 if split == 1 else (-1 if k == 0 else 1)*(w/2+.95); out = 9.5 if r == 1 else 0.0; z = D/2-.6+out; seed = .13+r*.21+k*.4
            parts.append(rbox((x, y, z-.3), (w, h, 1.7), .5, 'painted', front, seed))
            for s in (-1, 1): parts += [rbox((x+s*(w/2-1.7), y, z+.75), (3.4, h, 1.2), .5, 'painted', front, seed+.3, 1), rbox((x, y+s*(h/2-1.6), z+.75), (w-5.6, 3.2, 1.2), .5, 'painted', front, seed+.5)]
            for kx in ((-w*.27, w*.27) if split == 1 else (0,)): parts.append(lathe((x+kx, y, z+.4), [(1.15, 0), (.8, .8), (.75, 1.7), (1.9, 2.5), (2.05, 3.3), (1.5, 4.1), (0, 4.3)], 'satin', 'cf9d4c', segs=22, soft=2, R=turn(x=math.pi/2)))
            if out:
                for s in (-1, 1): parts.append(rbox((s*(w/2-2.2), y+.2, z-9), (1.2, h-3.4, 17), .4, 'wood', BEECH, .5+s*.2, 2))
                parts.append(rbox((0, y-h/2+2, z-9), (w-4, .8, 17), .2, 'wood', BEECH, .7))
                # Folded clothes, and one that did not want to go back in.
                for i, (cx, cw, c) in enumerate(((-24, 14, '7fa3b5'), (-9.5, 13, 'e4b45c'), (5.5, 14, 'd98b78'), (24, 15, 'b9c6a4'))): parts += [rbox((cx, y+j*2.3-1.2, z-7.6), (cw-.5*j, 2.5, 11.5), 1.2, 'knit', c, step=4, R=turn(y=.03*(i-1))) for j in range(3)]
                lip = rbox((3, y, z+.2), (30, h, 2.6), .7, 'painted', front); shelf = rbox((3, y-3, z-8), (30, 8, 12), .8, 'painted', front)
                R, C, long, wide = 30, 17, 27.0, 13.5; a, b = np.meshgrid(np.linspace(-long*.42, long*.58, R), np.linspace(-wide/2, wide/2, C), indexing='ij')
                pos = np.column_stack([3+b.ravel()+a.ravel()*.12, np.full(a.size, y+h/2+2.2)+.35*np.sin(b.ravel()*.9), z+a.ravel()])
                i, j = np.meshgrid(np.arange(R-1), np.arange(C-1), indexing='ij'); q = i*C+j; quads = np.stack([q, q+C, q+C+1, q+1], -1).reshape(-1, 4)
                fallen = relax(cloth(pos, quads, 60, gravity=1, bend=.8, stiff=12, solid=[lip, shelf], thick=.4), quads, 1, .4)
                parts += sheet(fallen, R, C, np.column_stack([a.ravel()+20, b.ravel()+20]), .6, 'stripes', 'f4efe2')
    top = 62.7
    parts += [lathe((25, top, -3), [(0, 0), (6.4, 0), (6.8, .7), (3.4, 1.9), (2.3, 4.5), (2.2, 11), (3.2, 13.4), (0, 13.6)], 'satin', CREAM), lathe((25, top, -3), [(0, 12.6), (9.8, 12.2), (10.9, 12.7), (10.9, 14.6), (9.3, 19.4), (5.4, 22.8), (0, 24)], 'glow', 'ffdf9c', segs=44)]
    x = -33.0
    for w, h, d, c in ((2.4, 17, 13, RED), (1.8, 15, 12, BLUE), (3.0, 18, 13.5, GOLD), (2.2, 15.6, 12.5, LEAF), (2.0, 16.6, 12, 'a86a86')):
        parts += book((w, h, d), c, (x+w/2, top+h/2, -2.5), None); x += w+.08
    parts += book((2.2, 16.4, 12.5), '3f6f86', (x+3.3, top+7.95, -2.3), turn(z=.27))
    parts += [lathe((4, top, 0), [(0, 0), (3.4, 0), (4.0, .5), (5.0, 7), (5.4, 7.2), (5.4, 8.3), (4.6, 8.3), (4.4, 7.2), (0, 7)], 'satin', 'd98063'), lathe((4, top+7, 0), [(4.4, 0), (3, .5), (0, .7)], 'satin', '5b4232')]
    for ring, (n, tilt, size) in enumerate(((9, 1.12, 8.5), (7, .78, 8.5), (5, .40, 7.5), (1, 0, 6))):
        for k in range(n):
            leaf = lathe((0, 0, 0), [(0, 0), (.6, .1), (1.35, size*.45), (1.0, size*.75), (0, size)], 'satin', ['6f9a62', '7fab6c', '90b978', '9cc282'][ring], segs=12); leaf.pos[:, 2] *= .45; leaf.nor = unit(leaf.nor*[1, 1, 2.2])
            parts.append(leaf.at((4, top+7.4, 0), turn(y=k*6.283/n+ring*.4)@turn(x=tilt)))
    return parts

# ---------------------------------------------------------------- teddy
def teddy():
    fur, pale, thread = 'b98350', 'e5c79a', '3b2a22'
    H = turn(z=.09, y=.10); neck = np.array([0, 16.5, .5])
    to_head = lambda P: (P-neck)@H
    from_head = lambda p: np.array(p, float)@H.T+neck
    feet = {s: np.array([s*8.0, 4.2, 14.2]) for s in (-1, 1)}; F = {s: turn(x=-.10, y=s*.25) for s in (-1, 1)}
    def pile(P): return .05*noise(P, 6.0, 3)+.012*noise(P, 1.5, 4)
    def head(P):
        q = to_head(P); d = f_ball(q, (0, 6.4, .4), (7.7, 6.9, 6.9))
        for s in (-1, 1): d = melt(d, melt(f_ball(q, (s*5.9, 12.3, -.2), (3.3, 3.3, 1.8)), 9+0*d, 1)+dent(q, (s*5.9, 12.2, 1.9), 1.0, 1.3), .7)
        return d
    def body(P):
        d = f_ball(P, (0, 9.2, 0), (7.5, 9.4, 6.7))
        for s in (-1, 1):
            hand = np.array([s*9.4, 6.2, 6.2]); d = melt(d, melt(f_rod(P, (s*6.4, 14.4, .4), hand, 2.5, 2.7), f_ball(P, hand, (3.0, 3.1, 3.1)), 1.5), .45)
            # The leg swells gently into a foot that is flat underneath.
            sole = -melt(-f_ball(P, feet[s]-F[s][:, 2]*1.6, (3.7, 4.45, 4.6), F[s]), -((P-feet[s])@F[s][:, 2]-1.7), 1.5)
            d = melt(d, melt(f_rod(P, (s*4.6, 3.8, 1.5), (s*7.0, 3.6, 10.2), 3.8, 3.4), sole, 4.5), .45)
        return d
    whole = lambda P: melt(head(P), body(P), .8)-pile(P)
    parts = [sculpt(whole, (-15, -1, -10), (15, 34, 20), .52, 'plush', fur)]
    def patch(at, R, size):
        """A pad of paler cloth sewn flat onto the fur."""
        t, a = np.meshgrid(np.linspace(0, 1, 7), np.linspace(0, 2*math.pi, 33), indexing='ij'); t, a = t.ravel(), a.ravel()
        flat = np.column_stack([t*np.cos(a)*size[0], t*np.sin(a)*size[1], 0*t])@R.T+at; p = settle(whole, flat); n = unit(slope(whole, p))
        pad = Part(p+n*np.where(t < .99, .10, -.03)[:, None], n, grid_tris(7, 33), 'plush', pale)
        rim = t > .99; return [pad, cord((p+n*.03)[rim][:-1], .13, 'canvas', 'a5753f', True, smooth=False, sides=6)]
    snout = lambda P: f_ball(to_head(P), (0, 4.4, 6.0), (4.1, 3.2, 3.5))-.5*pile(P)
    parts.append(sculpt(snout, (-8, 14, 0), (8, 28, 14), .42, 'plush', pale))
    for s in (-1, 1):
        parts += patch(feet[s]+F[s]@np.array([0, .1, 1.8]), F[s], (2.55, 3.15)) + patch(from_head((s*5.9, 12.2, 1.2)), H, (1.75, 1.75))
        eye = settle(head, from_head((s*2.9, 7.4, 8))[None], .15)[0]; parts += [ball(eye, (1.0, 1.1, .75), 'gloss', INK, 18, H), ball(eye+H@np.array([.32, .42, .66]), .24, 'gloss', 'ffffff', 10)]
        smile = [from_head(p) for p in ((0, 3.4, 10), (s*.8, 2.5, 10), (s*1.7, 2.4, 9.4), (s*2.6, 3.2, 8.6))]; parts.append(cord(settle(snout, np.array(smile), .05), .17, 'canvas', thread, sides=6, step=.4))
    parts.append(sculpt(lambda P: melt(f_ball(to_head(P), (0, 6.6, 9.0), (1.75, .95, .95)), f_ball(to_head(P), (0, 5.9, 9.2), (.8, .9, .8)), 1.0), (-4, 18, 5), (4, 27, 13), .22, 'gloss', thread))
    parts.append(cord(settle(snout, np.array([from_head(p) for p in ((0, 5.4, 10), (0, 4.4, 10), (0, 3.4, 10))]), .05), .17, 'canvas', thread, sides=6, step=.4))
    def bow(P):
        q = P-np.array([0, 15.2, 6.9]); d = f_ball(q, (0, 0, .5), (1.15, 1.3, 1.1))
        for s in (-1, 1):
            loop = f_ball(q, (s*2.9, .3, .1), (2.7, 2.0, 1.15), turn(z=s*.18, y=s*.25))+.5*np.exp(-((q[..., 1]-.2)/.45)**2)*np.clip(1-np.abs(q[..., 0])/3.4, 0, 1)
            d = melt(melt(d, loop, .35), f_box(q, (s*1.7, -2.6, -.05), (1.0, 2.4, .32), .3, turn(z=s*.42, x=.12)), .3)
        return d
    parts.append(sculpt(bow, (-8, 8, 4), (8, 20, 11), .34, 'canvas', RED))
    return parts

# ---------------------------------------------------------------- sneakers
def welt(a): return np.stack([np.cos(a)*13.7+.2, np.full_like(a, 2.5), np.sin(a)*(5.15+.85*np.cos(a)-.5*np.cos(a)**2)], -1)
def upper(a, v):
    front, heel = np.maximum(0, np.cos(a))**1.5, np.maximum(0, -np.cos(a))**2; low = welt(a)*[.97, 1, .97]; v = v[:, None]
    high = np.stack([-5+np.cos(a)*7.2, 8.7+1.9*heel+.5*front, np.sin(a)*3.35], -1)
    swell = low+np.stack([np.cos(a)*.3, 3+front*.6, np.sin(a)*.55], -1); over = high+np.stack([front*5.6-heel*.9, -1-front-heel*1.4, np.sin(a)*1.5], -1)
    # Soft creases where the toes bend.
    p = low*(1-v)**3+swell*3*v*(1-v)**2+over*3*v*v*(1-v)+high*v**3
    return p
def upper_out(a, v):
    e = .02; d1 = upper(a+e, v)-upper(a-e, v); d2 = upper(a, np.minimum(1, v+e))-upper(a, np.maximum(0, v-e)); return unit(np.cross(d2, d1))

def sneaker(color, mirror):
    parts, a = [], np.linspace(0, 2*math.pi, 73); lift = lambda p: np.maximum(0, (p-6)/8)**2*.9
    def layered(rows, mat, c):
        def fn(u, i):
            i = i.astype(int); p = welt(u); s = np.array([r[1] for r in rows])[i]; h = np.array([r[0] for r in rows])[i]; return np.stack([p[:, 0]*s, h+lift(p[:, 0]), p[:, 2]*s], -1)
        return outward(surf(fn, a, np.arange(len(rows)), mat, c), (0, 1.5, 0))
    parts += [layered([(.0, .0), (.0, .9), (.15, .97), (.5, 1.035), (1.2, 1.055), (2.3, 1.055), (2.72, 1.035), (2.88, .99), (2.7, .93)], 'satin', 'efe6d3'), layered([(1.2, 1.05), (1.36, 1.07), (1.86, 1.07), (2.02, 1.05)], 'satin', RED)]
    bend = lambda u, v: upper(u, v)-upper_out(u, v)*(.28*np.exp(-((v-.62)/.05)**2)+.24*np.exp(-((v-.50)/.04)**2))[:, None]*np.exp(-(np.abs((u+math.pi) % (2*math.pi)-math.pi)/.75)**4)[:, None]
    parts.append(outward(surf(bend, a, np.linspace(0, 1, 22), 'canvas', color), (0, 4, 0)))
    rings = [(1.0, 0.0), (1.035, .30), (1.0, .56), (.93, .62), (.85, .42), (.80, -.4), (.84, -3), (.9, -5.6), (0, -5.7)]
    def lining(u, i):
        i = i.astype(int); top = upper(u, np.ones_like(u)); s = np.array([r[0] for r in rings])[i]; h = np.array([r[1] for r in rings])[i]
        return np.stack([-5+(top[:, 0]+5)*s, np.where(h > -2, top[:, 1]+h, 8.7+h), top[:, 2]*s], -1)
    inside = surf(lining, a, np.arange(len(rings)), 'canvas', 'd9c7a4'); inside.nor = -outward(inside, (-5, 9.4, 0)).nor; inside.tri = inside.tri[:, ::-1]
    k = 0  # The rolled lip faces outward, the well faces in.
    parts.append(inside)
    lip = upper(a[:-1], np.ones(72))+[0, .25, 0]; parts.append(cord(lip, .52, 'canvas', color, True, smooth=False, sides=8))
    def patch(lo, hi, bottom, top, rise, mat, c, n):
        us, vs = np.linspace(lo, hi, n[0]), np.linspace(0, 1, n[1])
        def fn(u, t):
            v = bottom+(top(u)-bottom)*t; e = np.minimum(np.minimum((u-lo), (hi-u))/(us[1]-us[0]), np.minimum(t*(n[1]-1) if bottom > .01 else 9, (1-t)*(n[1]-1))); return upper(u, v)+upper_out(u, v)*(np.clip(e, 0, 1)*(rise+.12)-.12)[:, None]
        return outward(surf(fn, us, vs, mat, c), (0, 4, 0))
    parts.append(patch(-1.02, 1.02, 0, lambda u: .40-.22*(np.abs(u)/1.02)**3, .18, 'satin', 'efe6d3', (31, 9)))
    parts.append(patch(math.pi-.42, math.pi+.42, 0, lambda u: .93-.25*np.abs(u-math.pi), .18, 'canvas', RED, (11, 13)))
    for s in (-1, 1):
        for n in range(2): m = s*(1.72+n*.3); parts.append(patch(m-.07, m+.07, .05, lambda u: .8+0*u, .12, 'satin', CREAM, (5, 15)))
        for off in (.33, .39):
            v = np.linspace(.42, .95, 26); parts.append(cord(upper(np.full(26, s*(1.02+off-.33)), v)+upper_out(np.full(26, s*1.02), v)*.05, .07, 'canvas', CREAM, sides=5, step=.5))
    def tongue(p):
        x0 = np.array([[4.6, 7.2, 0], [2.4, 9.2, 0], [.9, 10.8, 0], [-.6, 13.2, 0]]); t = p[..., 1]
        d = 1e9*np.ones(p.shape[:-1]); line = spline(x0, .5)
        for i in range(len(line)-1):
            w = 2.0+1.2*i/len(line); q = p-line[i]; way = unit(line[i+1]-line[i]); up = np.array([-way[1], way[0], 0]); along, thick, side = q@way, q@up, p[..., 2]
            d = np.minimum(d, np.linalg.norm(np.maximum(np.stack([np.abs(along)-.5, np.abs(thick+side**2*.05)-.18, np.abs(side)-w+.3], -1), 0), axis=-1)-.3)
        return d
    parts.append(sculpt(tongue, (-3.5, 5.5, -4.5), (6.5, 15, 4.5), .42, 'canvas', color))
    holes = []
    for n in range(5):
        pair = []
        for s in (-1, 1):
            u, v = np.array([s*(.52+.34*n/4)]), np.array([.60+.33*n/4]); out = upper_out(u, v)[0]; spot = upper(u, v)[0]+out*.12
            w = np.linspace(0, 2*math.pi, 12, endpoint=False); parts.append(cord((np.column_stack([np.cos(w), 0*w, np.sin(w)])*.34)@align(out).T+spot, .11, 'gloss', 'c9ced0', True, smooth=False, sides=5)); pair.append(spot+out*.2)
        holes.append(pair)
    lace = lambda pts, r=.27: parts.append(cord(pts, r, 'canvas', 'fbf5e8', sides=7, step=.55, flat=.7)); UP = np.array([0, 1., 0])
    for n in range(4):
        for s in range(2): p, q = holes[n][s], holes[n+1][1-s]; lace([p, p*.75+q*.25+UP*.75, (p+q)/2+UP*(1+s*.24)+[.1, 0, 0], p*.25+q*.75+UP*.75, q])
    knot = (holes[4][0]+holes[4][1])/2+[.5, 1.6, 0]
    for s in range(2): lace([holes[4][s], (holes[4][s]+knot)/2+UP*.3, knot])
    parts.append(ball(knot, (.6, .5, .62), 'canvas', 'fbf5e8', 14))
    for s in (-1, 1):
        lace([knot, knot+[1.0, .9, s*1.6], knot+[1.8, .0, s*4.0], knot+[2.6, -.7, s*3.4], knot+[1.3, .1, s*1.2], knot]); lace([knot, knot+[1.5, .2, s*1.0], knot+[3.0, -1.2, s*(2.4+mirror*.4)], knot+[3.9, -2.9, s*(4.1+mirror*.5)]], .24)
    return parts

# ---------------------------------------------------------------- pull train
def waggon(i):
    paint = [RED, BLUE, GOLD][i]; parts = [rbox((0, 5.7, 0), (20.5, 3.2, 10.6), 1.2, 'wood', BEECH, .2+i*.31, 0)]
    for x in (-6.2, 6.2):
        parts.append(cord([(x, 3.3, -6.6), (x, 3.3, 6.6)], .55, 'wood', 'e2c493', smooth=False))
        for s in (-1, 1):
            R = turn(x=s*math.pi/2); parts.append(lathe((x, 3.3, s*5.6), [(0, 0), (3.0, 0), (3.35, .3), (3.35, 1.5), (3.0, 1.8), (2.6, 1.8), (2.45, 1.45), (1.15, 1.45), (1.05, 1.9), (0, 2.0)], 'satin', paint, segs=36, R=R))
            parts.append(ball((x, 3.3, s*7.75), (.62, .62, .45), 'satin', CREAM, 14))
            for k in range(5): w = k*1.2566+x; parts.append(ball((x+1.8*math.cos(w), 3.3+1.8*math.sin(w), s*7.05), (.42, .42, .12), 'satin', CREAM, 12))
    for s in (-1, 1): parts.append(cord([(s*10.1, 5.7, 0), (s*10.9, 5.7, 0), (s*11.3, 5.7, .5), (s*11.0, 5.7, 1.0), (s*10.6, 5.7, .8)], .2, 'gloss', 'd2b25c', sides=6, step=.3))
    if i == 0:
        F = turn(z=-math.pi/2)
        parts += [lathe((-2.4, 11.2, 0), [(0, 0), (3.9, 0), (4.0, .4), (4.0, 10.6), (3.8, 11.2), (2.6, 11.7), (0, 11.9)], 'satin', BLUE, segs=44, R=F), ball((9.7, 11.2, 0), (.5, 1.3, 1.3), 'satin', GOLD, 20), rbox((3.2, 7.8, 0), (13, 1.6, 6.4), .6, 'wood', BEECH, .5, 0)]
        for x in (.4, 5.4): parts.append(lathe((x, 11.2, 0), [(3.9, 0), (4.25, .1), (4.3, .5), (4.25, .9), (3.9, 1.0)], 'satin', GOLD, segs=44, R=F))
        # An open cab: four posts, low walls and a rounded roof.
        for x in (-9.0, -3.4):
            for z in (-4, 4): parts.append(rbox((x, 13.2, z), (1.3, 9.6, 1.3), .45, 'satin', RED))
        for z in (-4.1, 4.1): parts.append(rbox((-6.2, 9.9, z), (6.4, 4.4, 1.0), .45, 'satin', RED))
        parts += [rbox((-3.3, 12.4, 0), (1.0, 8.8, 8.0), .4, 'satin', RED), rbox((-9.1, 9.9, 0), (1.0, 4.4, 7.4), .4, 'satin', RED)]
        roof = rbox((0, 0, 0), (10.4, 1.7, 12.4), .8, 'satin', GOLD, step=2); roof.pos[:, 1] -= .022*roof.pos[:, 2]**2; roof.nor = smooth_normals(roof); parts.append(roof.at((-6.1, 18.9, 0)))
        parts += [lathe((6.2, 14.6, 0), [(0, 0), (1.5, 0), (1.35, 1), (1.35, 3.2), (2.5, 5.4), (2.5, 6.1), (1.9, 6.2), (1.5, 5.2), (0, 5.0)], 'satin', RED, segs=30), lathe((1.6, 14.8, 0), [(1.2, 0), (1.3, 1.0), (.9, 1.9), (0, 2.2)], 'satin', GOLD, segs=26)]
        parts += peg((-6.2, 7.4, 0), '3f6f86', '5a3a26', True)
    else:
        for s in (-1, 1): parts += [rbox((0, 9.3, s*4.7), (19.6, 4.0, 1.15), .5, 'satin', paint), rbox((s*9.3, 9.3, 0), (1.15, 4.0, 8.4), .5, 'satin', paint)]
        if i == 1:
            for x, z, c, h in ((-5.6, -1.9, RED, 'e8c06a'), (-5.0, 2.2, GOLD, '4a3024'), (.1, .1, LEAF, '9a4f2c'), (5.2, -1.8, 'f0e2c4', '2f2524'), (5.6, 2.1, 'a86a86', 'c98a4a')): parts += peg((x, 7.3, z), c, h)
        else:
            for x, y, z, r, c in ((-5.4, 9.8, -.4, .12, RED), (.2, 9.8, .6, -.16, LEAF), (5.7, 9.8, -.2, .22, BLUE), (-2.5, 14.5, .1, .5, GOLD)): parts.append(rbox((x, y, z), (4.8, 4.8, 4.8), .65, 'satin', c, R=turn(y=r)))
            parts.append(ball((3.4, 14.4, .4), 2.5, 'satin', CREAM, 24))
    return parts

def peg(at, coat, hair, cap=False):
    skin = 'eec59a'; parts = [lathe(at, [(0, 0), (1.65, 0), (1.8, .4), (1.55, 3.6), (1.0, 4.9), (0, 5.1)], 'satin', coat, segs=24), ball(np.array(at)+[0, 6.3, 0], 1.62, 'satin', skin, 22)]
    top = ball(np.array(at)+[-.12, 6.5, 0], 1.72, 'satin', hair, 24); keep = (top.pos[:, 1] > at[1]+6.75-.55*(top.pos[:, 0]-at[0])); top.tri = top.tri[keep[top.tri].all(1)]; parts.append(top)
    if cap: parts += [lathe(np.array(at)+[0, 7.1, 0], [(1.75, 0), (1.85, .5), (1.6, 1.2), (0, 1.5)], 'satin', '2f5566', segs=24)]
    for s in (-1, 1): parts.append(ball(np.array(at)+[1.5, 6.35, s*.55], .19, 'gloss', INK, 8))
    return parts

# ---------------------------------------------------------------- basket and paper
def crumpled(r, seed):
    """A ball of paper: flat facets between creases that run in and out."""
    g = (1+5**.5)/2; v = [unit(np.array(p, float)) for p in ((-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1))]
    f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for _ in range(2):
        mid, new = {}, []
        def half(a, b):
            k = (min(a, b), max(a, b))
            if k not in mid: mid[k] = len(v); v.append(unit(v[a]+v[b]))
            return mid[k]
        for a, b, c in f: x, y, z = half(a, b), half(b, c), half(c, a); new += [(a, x, z), (b, y, x), (c, z, y), (x, y, z)]
        f = new
    rng = np.random.default_rng(seed); p = unit(np.array(v)+rng.normal(0, .10, (len(v), 3)))*(r*rng.choice([.80, .93, 1.05], (len(v), 1), p=[.3, .4, .3])+rng.normal(0, .02*r, (len(v), 1)))
    tri = np.array(f); corner = p[tri]; n = unit(np.cross(corner[:, 1]-corner[:, 0], corner[:, 2]-corner[:, 0]))
    return Part(corner.reshape(-1, 3), np.repeat(n, 3, 0), np.arange(len(tri)*3).reshape(-1, 3), 'paper', ['f6eedd', 'f6eedd', 'd3e2e6', 'f3dcae'][seed % 4])

def basket():
    rows, pitch = 14, 1.95; h = np.linspace(0, rows*pitch, rows*4+1); base = lambda y: 9.4+y*.105-.0008*(y-14)**2
    def weave(A, y):
        k = np.floor(np.minimum(y, rows*pitch-1e-6)/pitch); t = y/pitch-k; return .55*np.sqrt(np.clip(1-(2*t-1)**2, 0, 1))+.42*np.cos(A*13+math.pi*k)*np.sin(math.pi*np.clip(t, 0, 1))
    out = lathe((0, .4, 0), np.column_stack([base(h), h]), 'wicker', 'd2a363', segs=104, soft=0, wave=weave); out.paint(lambda p: p[:, 1] < 6*pitch+.4, 'f2ead9')
    inner = lathe((0, .4, 0), np.column_stack([base(h)-.5, h])[::4], 'wicker', 'a97f49', segs=48, soft=0); inner.nor *= -1; inner.tri = inner.tri[:, ::-1]
    parts = [out, inner, lathe((0, .5, 0), [(0, 0), (9.2, 0)], 'wicker', '8a6538', segs=40, soft=0), lathe((0, 0, 0), [(8.6, .9), (9.9, .7), (10.0, .2), (9.4, 0), (0, 0)], 'wicker', 'f2ead9', segs=48)]
    a = np.linspace(0, 2*math.pi, 190, endpoint=False); R = base(rows*pitch)-.1; Y = rows*pitch+.8
    for s in (0, math.pi): parts.append(cord(np.column_stack([(R+.55*np.cos(a*19+s))*np.cos(a), Y+.55*np.sin(a*19+s), (R+.55*np.cos(a*19+s))*np.sin(a)]), .62, 'wicker', 'd2a363', True, smooth=False, sides=7))
    for s in (-1, 1):
        for d in (0, .75): t = np.linspace(0, math.pi, 14); parts.append(cord(np.column_stack([np.full(14, s*(R+.3+d*.5))+s*.8*np.sin(t), Y-1.5+(5.4-d)*np.sin(t), (4.6-d)*np.cos(t)]), .5, 'wicker', 'c4935a', sides=7, step=.9))
    for i, (p, r) in enumerate((((-4.0, 21, -2.4), 4.9), ((3.9, 21.5, -3.5), 4.6), ((.4, 25.4, 3.3), 5.0), ((4, 17.5, 3), 4.6), ((-3.6, 17.5, 3.6), 4.6))): parts.append(crumpled(r, i).at(p, turn(i, i*2.1, i*.7)))
    return parts

# ---------------------------------------------------------------- drawing things
def crayon(color):
    parts = [lathe((0, 0, 0), [(0, 0), (.95, 0), (1.0, .15), (1.0, 8.3), (.88, 8.5), (.40, 10.2), (.2, 10.4), (0, 10.4)], 'satin', color, segs=20, soft=1), lathe((0, 1.3, 0), [(1.0, 0), (1.07, .04), (1.07, 5.9), (1.0, 5.95)], 'paper', np.clip(linear(color)*.55+.45, 0, 1), segs=20, soft=0)]
    for y in (1.9, 6.6): parts.append(lathe((0, y, 0), [(1.07, 0), (1.09, .02), (1.09, .28), (1.07, .3)], 'satin', color, segs=20, soft=0))
    return place(parts, (0, -5, 0))

def drawing():
    n = (26, 20); W, D = 27.0, 20.0
    def fn(a, b): return np.column_stack([a*W, .16+1.5*np.maximum(0, (a-b)-.62)**1.6*3+1.1*np.maximum(0, (-a+b)-.70)**1.6*3, b*D])
    page = surf(fn, np.linspace(-.5, .5, n[0]), np.linspace(-.5, .5, n[1]), 'drawing', 'ffffff'); a, b = np.meshgrid(np.linspace(0, 1, n[0]), np.linspace(0, 1, n[1]), indexing='ij'); page.uv = np.column_stack([a.ravel(), b.ravel()])
    if page.nor[:, 1].sum() < 0: page.nor *= -1; page.tri = page.tri[:, ::-1]
    return [page]

def crayon_box():
    parts = []; W, H, D = 11.5, 13.5, 4.2
    for s in (-1, 1): parts += [rbox((s*W/2, 0, 0), (.4, H, D), .15, 'paper', 'e6b43f'), rbox((0, 0, s*D/2), (W, H, .4), .15, 'paper', 'e6b43f')]
    parts += [rbox((0, -H/2, 0), (W, .4, D), .15, 'paper', 'e6b43f'), rbox((0, -1, D/2+.12), (W-1.6, 5.2, .2), .1, 'paper', '4d8a63'), *[rbox((-2.7+k*2.7, -1, D/2+.2), (1.5, 3.4, .16), .08, 'paper', c) for k, c in enumerate((RED, CREAM, BLUE))], rbox((0, H/2+1.6, -D/2-.5), (W, 3.6, .35), .15, 'paper', 'e6b43f', R=turn(x=-.35))]
    for i, c in enumerate((RED, BLUE, LEAF, 'a86a86', 'e07f3c')): parts += place(crayon(c), (-4.3+i*2.15, 3.2+.8*math.sin(i*2.3), .5*(-1)**i))
    return parts

def scribble(path):
    """What a child draws after an afternoon on this mat."""
    from PIL import Image, ImageDraw
    rng = np.random.default_rng(5); S = 4; W, H = 768, 568; page = Image.new('RGB', (W, H), (250, 246, 236)); tooth = np.clip(rng.normal(.62, .30, (H, W)), 0, 1)
    def stroke(points, color, wide, fill=0.0):
        nonlocal page
        m = Image.new('L', (W, H), 0); d = ImageDraw.Draw(m); p = spline([(*q, 0) for q in points], 5)[:, :2]; p = p+rng.normal(0, .9, p.shape); d.line([tuple(q) for q in p], fill=255, width=int(wide), joint='curve')
        for q in p[::2]: r = wide/2+rng.uniform(-.8, .6); d.ellipse([q[0]-r, q[1]-r, q[0]+r, q[1]+r], fill=255)
        a = (np.array(m)/255*np.clip(tooth*1.5, 0, 1)*.92)[..., None]; page = Image.fromarray(np.uint8(np.array(page)*(1-a)+np.array(color)*a))
    def scrub(x0, y0, x1, y1, color, wide=11, gap=10):
        pts, y, k = [], y0, 0
        while y < y1: pts += [(x0+rng.uniform(-5, 5), y), (x1+rng.uniform(-5, 5), y+gap*.5)][::1 if k % 2 == 0 else -1]; y += gap; k += 1
        stroke(pts, color, wide)
    red, blue, gold, green, black, orange = (206, 62, 48), (62, 122, 168), (236, 178, 48), (96, 158, 84), (52, 48, 56), (232, 126, 52)
    scrub(60, 478, 710, 520, green, 13, 13); scrub(210, 270, 520, 408, red, 13, 11); scrub(520, 306, 610, 408, red, 13, 11)
    stroke([(205, 262), (520, 258), (524, 300), (612, 304), (618, 414), (204, 416), (205, 262)], red, 12)
    stroke([(532, 318), (596, 320), (598, 360), (534, 360), (532, 318)], blue, 10); scrub(540, 326, 590, 354, (150, 200, 224), 9, 9)
    stroke([(196, 236), (560, 176)], black, 9); stroke([(202, 206), (556, 150)], black, 9)
    for t in np.linspace(.05, .95, 8): stroke([(196+364*t, 236-60*t), (202+354*t, 206-56*t)], black, 7)
    for x in (292, 540):
        a = np.linspace(0, 6.6, 14); stroke([(x+36*math.cos(t), 432+36*math.sin(t)) for t in a], black, 13); stroke([(x+13*math.cos(t), 432+13*math.sin(t)) for t in a], black, 10)
    a = np.linspace(0, 19, 60); stroke([(108+t*2.4*math.cos(t), 104+t*2.4*math.sin(t)) for t in a], gold, 11)
    for t in np.arange(0, 6.2, .7): stroke([(108+62*math.cos(t), 104+62*math.sin(t)), (108+92*math.cos(t+.05), 104+92*math.sin(t+.05))], gold, 10)
    stroke([(618, 262), (650, 214), (690, 196), (716, 210)], blue, 9); stroke([(622, 274), (664, 238), (704, 232)], blue, 9)
    for x, c in ((74, orange), (128, (190, 96, 150)), (668, orange)): stroke([(x, 486), (x+3, 440)], green, 8); a = np.linspace(0, 6.5, 12); stroke([(x+3+12*math.cos(t), 428+12*math.sin(t)) for t in a], c, 11)
    page.save(path, optimize=True)

# ---------------------------------------------------------------- the room
def main():
    np.random.seed(4); items = {}
    def put(name, parts, at, yaw=0.0, R=None):
        items[name] = (at, place(parts, at, turn(y=yaw) if R is None else R)); print(name, sum(len(p.pos) for p in parts), 'points', flush=True)
    put('Dresser', dresser(), (-84, 0, -114.5))
    put('ReadingChair', armchair(), (105, 0, -101.5), -.32)
    pile = book((3.0, 21, 16), BLUE, (0, 1.5, 0), turn(y=.1)@turn(z=math.pi/2))+book((2.4, 19, 14.5), GOLD, (.6, 4.2, .3), turn(y=-.25)@turn(z=math.pi/2))+book((2.0, 16, 12.5), RED, (-.4, 6.4, 0), turn(y=.42)@turn(z=math.pi/2))
    put('BookPile', pile, (57, 0, -108), .5)
    put('Teddy', teddy(), (110.5, 0, -28), -.62)
    b = ball((0, 0, 0), 12.0, 'basketball', 'ffffff', 64); put('Basketball', [b], (105, 12.0, 61))
    put('Sneaker1', sneaker('6f98a3', 0), (28, 0, 105), .42)
    # The other one was kicked off and lies on its side.
    tip = turn(y=-1.05)@turn(x=math.pi/2-.10); put('Sneaker2', sneaker('6f98a3', 1), (64, 6.35, 110), R=tip)
    s = items['Sneaker2'][1]; low = min(p.pos[:, 1].min() for p in s); place(s, (0, -low, 0)); items['Sneaker2'] = ((64, 6.35-low, 110), s)
    put('OpenWastepaperBasket', basket(), (-117, 0, 51), .5)
    put('MissedPaper', [crumpled(4.3, 9)], (-101, 3.6, 66))
    for i, (x, z, yaw) in enumerate(((-105, -40, 2.05), (-110.5, -17.5, 1.62), (-107.5, 5.5, 1.36))): put('WoodenPullTrain%d' % (i+1), waggon(i), (x, 0, z), yaw)
    links = []
    for i in range(2):
        a = [items['WoodenPullTrain%d' % (k+1)] for k in (i, i+1)]; f = lambda k, s: np.array(a[k][0], float)+turn(y=(2.05, 1.62, 1.36)[i+k])@np.array([s*11.0, 5.7, 0]); p, q = f(0, -1), f(1, 1); links.append(cord([p, (p+q)/2-[0, .7, 0], q], .28, 'canvas', CREAM, sides=6))
    nose = np.array([-105, 0, -40.])+turn(y=2.05)@np.array([11.0, 5.7, 0]); links.append(cord([nose, nose+[-1.6, -2.6, -1.4], (-114.5, .35, -51), (-120.5, .3, -47), (-122, .3, -39), (-117, .3, -34), (-119, .3, -27), (-124, .3, -25)], .32, 'canvas', CREAM, sides=7, step=.9)); links.append(ball((-124.6, 1.3, -24.2), 1.35, 'satin', RED, 20))
    put('PullString', links, (0, 0, 0))
    put('Drawing', drawing(), (-38, 0, 105), .34)
    c = []
    for color, x, z, yaw in ((RED, -19.5, 101, .7), (GOLD, -40, 117.6, 1.9), (LEAF, -56.5, 99.5, 2.6)): c += place(crayon(color), (x, 1.03, z), turn(y=yaw)@turn(z=math.pi/2))
    put('Crayons', c, (0, 0, 0)); put('CrayonBox', crayon_box(), (-15, 2.35, 114), R=turn(y=.95)@turn(x=-math.pi/2)@turn(z=.0))
    # Everything sees everything else, the floor and the two walls.
    everything = [p for _, ps in items.values() for p in ps]
    slab = lambda at, size: rbox(at, size, .05, 'x', 'ffffff', step=80)
    shade(everything, extra=[slab((0, -1, 0), (320, 2, 320)), slab((0, 60, -139), (320, 120, 2)), slab((-139, 60, 0), (2, 120, 320))])
    # Soft contact shade on the boards.
    cell = 2.2; grid = np.arange(-137, 137, cell); x, z = np.meshgrid(grid, grid, indexing='ij'); spot = np.column_stack([x.ravel(), np.full(x.size, .07), z.ravel()]); near = np.zeros(len(spot), bool)
    for _, ps in items.values():
        P = np.concatenate([p.pos for p in ps]); lo, hi = P.min(0)-15, P.max(0)+15; near |= (spot[:, 0] > lo[0]) & (spot[:, 0] < hi[0]) & (spot[:, 2] > lo[2]) & (spot[:, 2] < hi[2])
    near &= ~((np.abs(spot[:, 0]) < 85) & (np.abs(spot[:, 2]) < 85))
    index = np.full(len(spot), -1); index[near] = np.arange(near.sum()); t = grid_tris(*x.shape); t = t[near[t].all(1)]
    floor = Part(spot[near], np.tile([0, 1., 0], (near.sum(), 1)), index[t], 'contact', '2b1a10'); shade([floor], reach=26, extra=everything)
    dark = 1-floor.ao; edge = np.bincount(floor.tri.ravel(), minlength=len(dark)) < 6; dark[edge] = 0; dark = np.clip(dark-.03, 0, 1)*.62
    keep = dark[floor.tri].max(1) > .004; floor.tri = floor.tri[keep]; used = np.unique(floor.tri); back = np.full(len(dark), -1); back[used] = np.arange(len(used))
    floor.pos, floor.nor, floor.col, floor.uv, floor.uv2, floor.ao, floor.tri = floor.pos[used], floor.nor[used], floor.col[used], floor.uv[used], floor.uv2[used], dark[used], back[floor.tri]
    items['FloorShade'] = ((0, 0, 0), [floor])
    total = save(ROOT/'assets/models/playroom_set.glb', items); print('total', total, 'points', os.path.getsize(ROOT/'assets/models/playroom_set.glb')//1024, 'KB')
    (ROOT/'assets/textures').mkdir(exist_ok=True); scribble(ROOT/'assets/textures/kid_drawing.png')

if __name__ == '__main__': main()
