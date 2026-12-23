"""Paint the child's room that the toys reflect, as a panoramic light image.

Writes assets/light/playroom.hdr. The room is plain geometry seen from the
middle of the play mat, so there is no photograph or outside licence involved.
"""
from pathlib import Path
import numpy as np

W, H, FINE = 1024, 512, 2
# The flat cream that glossy toys reflected before; the room averages the same.
LEVEL = np.array([0.811, 0.773, 0.701])

u = (np.arange(W * FINE) + 0.5) / (W * FINE)
v = (np.arange(H * FINE) + 0.5) / (H * FINE)
U, V = np.meshgrid(u, v)
turn, tilt = (U - 0.5) * 2 * np.pi, V * np.pi
way = np.stack([np.sin(turn) * np.sin(tilt), np.cos(tilt), -np.cos(turn) * np.sin(tilt)], -1)

# Room half-sizes in metres; the viewer kneels, so the ceiling is far above.
low, high = np.array([-2.6, -0.45, -2.3]), np.array([2.6, 2.05, 2.3])
with np.errstate(divide="ignore", invalid="ignore"):
    reach = np.where(way > 0, high / way, low / way)
wall = reach.argmin(-1)
spot = way * reach.min(-1)[..., None]
x, y, z = spot[..., 0], spot[..., 1], spot[..., 2]
side = np.take_along_axis(way, wall[..., None], -1)[..., 0] > 0
floor, ceiling = (wall == 1) & ~side, (wall == 1) & side

paint = np.empty(spot.shape)
paint[:] = [0.80, 0.74, 0.64]
paint[ceiling] = [0.90, 0.89, 0.86]
plank = np.floor(z / 0.16)
tone = 0.90 + 0.20 * np.modf(np.abs(np.sin(plank * 12.9898) * 43758.5453))[0]
paint[floor] = (np.array([0.56, 0.38, 0.23]) * tone[..., None])[floor]
upright = ~(floor | ceiling)
paint[upright & (y < low[1] + 0.14)] = [0.90, 0.89, 0.86]

panes = []


def window(axis, positive, a0, a1, y0, y1, glow, across=2, down=3):
    """A bright sash window with pale bars, and curtains at both sides."""
    along = z if axis == 0 else x
    on = (wall == axis) & (side == positive)
    fx, fy = (along - a0) / (a1 - a0), (y - y0) / (y1 - y0)
    level = on & (fy > -0.12) & (fy < 1.06)
    fold = 0.82 + 0.18 * np.sin(along * 60)
    for edge in (fx > -0.24) & (fx < 0.02), (fx > 0.98) & (fx < 1.24):
        hung = level & edge
        paint[hung] = (np.array([0.62, 0.74, 0.76]) * fold[..., None])[hung]
    inside = on & (fx > 0) & (fx < 1) & (fy > 0) & (fy < 1)
    bar = (np.abs((fx * across) % 1 - 0.5) > 0.465) | (np.abs((fy * down) % 1 - 0.5) > 0.468)
    paint[inside & bar] = [0.92, 0.91, 0.88]
    middle = np.array([0.0, (y0 + y1) / 2, 0.0])
    middle[axis] = high[axis] if positive else low[axis]
    middle[2 - axis] = (a0 + a1) / 2
    panes.append((middle, (a1 - a0) * (y1 - y0), axis))
    return inside & ~bar, np.array(glow) * (0.75 + 0.5 * np.clip(fy, 0, 1))[..., None]


# The sun shines in from the front left, so that is where the big windows are.
bright = [
    window(2, True, -2.05, -1.05, 0.25, 1.75, [19.0, 20.0, 21.5]),
    window(2, True, -0.55, 0.45, 0.25, 1.75, [19.0, 20.0, 21.5]),
    window(0, False, -0.30, 0.80, 0.25, 1.70, [14.0, 14.8, 15.8]),
]

# Toy shelves on the right-hand wall and a painted door behind.
shelf = (wall == 0) & side & (np.abs(z + 0.2) < 1.3) & (y < 0.95)
row, slot = np.floor((y + 0.45) / 0.35), np.floor((z + 5) / 0.13)
pick = (np.abs(np.sin(row * 7.1 + slot * 3.7) * 9973) % 6).astype(int)
books = np.array([[.72, .25, .20], [.88, .67, .27], [.25, .50, .62], [.36, .58, .44], [.90, .86, .78], [.80, .48, .30]])
paint[shelf] = books[pick][shelf]
gap = shelf & (((y + 0.45) % 0.35 < 0.035) | ((y + 0.45) % 0.35 > 0.29) | (np.abs(np.abs(z + 0.2) - 1.3) < 0.04))
paint[gap] = [0.86, 0.80, 0.70]
door = (wall == 2) & ~side & (np.abs(x - 1.3) < 0.45) & (y < 1.55)
paint[door] = [0.60, 0.72, 0.70]

# Daylight spreads from the panes over every surface, with a soft even fill.
light = np.full(spot.shape[:2], 0.46)
facing = np.zeros(spot.shape)
np.put_along_axis(facing, wall[..., None], np.where(side, -1.0, 1.0)[..., None], -1)
for middle, area, axis in panes:
    gone = middle - spot
    far = np.maximum((gone ** 2).sum(-1), 0.25)
    toward = gone / np.sqrt(far)[..., None]
    light += 1.5 * area * np.clip((toward * facing).sum(-1), 0, 1) * np.clip(np.abs(toward[..., axis]), 0, 1) / far
room = paint * light[..., None]
for where, glow in bright:
    room[where] = glow[where]

room = room.reshape(H, FINE, W, FINE, 3).mean((1, 3))
tilt = (np.arange(H) + 0.5) / H * np.pi
share = np.clip(np.cos(tilt), 0, None) * np.sin(tilt)
overhead = (room.mean(1) * share[:, None]).sum(0) / share.sum()
room *= LEVEL / overhead

# Radiance picture format: one shared exponent for the three colours.
top = room.max(-1)
part, power = np.frexp(top)
packed = np.zeros((H, W, 4), np.uint8)
packed[..., :3] = np.clip(room * (part * 256 / top)[..., None], 0, 255)
packed[..., 3] = power + 128
out = Path(__file__).resolve().parent.parent / "assets/light/playroom.hdr"
out.parent.mkdir(exist_ok=True)
out.write_bytes(b"#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y %d +X %d\n" % (H, W) + packed.tobytes())
print("overhead before levelling", overhead.round(3), "brightest", room.max().round(2))
