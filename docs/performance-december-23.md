# Smaller download, fewer draws — 23 December 2026

Compared with `4493e16`. The aim was an identical picture; matched screenshots of all three mats, the intro and the 0%, 25% and 100% toy shapes differ only by animation timing.

| | Before | After |
| --- | --- | --- |
| Web game pack | 79.5 MB | 36.6 MB |
| Station draw calls, browser | 1,061–1,065 | 570 |
| Motorway draw calls, browser | 295 | 205 |
| Browser main thread busy, station | 77%, 67% | 64%, 59% |
| Browser main thread busy, Motorway | 60%, 50% | 51%, 46% |

The browser figures are two alternating runs each in Chromium with a desktop GPU on a shared machine, so treat them as headroom, not phone frame rates. Both versions already held about 60 FPS there, and local start-up time did not change measurably.

- **Smooth toy models** keep only the detail levels a screen can show. `tools/trim_blend_models.gd` does this, and `tools/bake_blend_preview.gd` applies it to new bakes.
- **Baked scenery** drops unused vertex data and packs the rest. Each batch is read back and stays unpacked if a normal changed. Baking reports an error if joining toys loses a triangle, and removes batches nothing uses any more.
- **Skinned models must not be packed**: the desktop renderer tears them apart. `tests/packed_models_test.gd` guards this.
- **Mat prints and portraits** use high-quality lossy WebP. Docs and unused source files are no longer exported.
- **Pieces that move together** (truck body, wheels, cars, birds, benches and so on) are welded into one mesh.
- **Breakable props** rest until `PropWatch` sees the truck beside them. Stationary tires reuse their ground height, walkers share one list of people to avoid, distant fires hold their smoke, and the water gauge redraws only when it changes.
