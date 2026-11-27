# Construction Site asset pipeline

Builds the offline 3D model bundle for `construction_site_english` from polyfork.dev's free
[Construction Site kit](https://polyfork.dev/kit/construction-site-9e40b0).

## One-time

```bash
npm --prefix tools/construction-assets install three@0.128.0
```

## Build

```bash
python3 tools/construction-assets/fetch_meta.py           # kit listing + per-asset records -> raw/
python3 tools/construction-assets/gen_manifest.py         # word-models.json + kit listing -> manifest.json
CONSTRUCTION_FETCH_WORKERS=24 \
  python3 tools/construction-assets/download.py           # manifest -> raw/*-preview.glb
node    tools/construction-assets/verify_glb.mjs          # parse every GLB with three r128, check CC BY
python3 tools/construction-assets/pack.py                 # raw -> construction3d/assets/models/*.js + credits.txt
node    tools/construction-assets/verify_data.mjs         # cross-check every catalog that mirrors the word list
```

`fetch_meta.py` and `download.py` are safe to re-run: complete files are skipped and each
request gets 5 retries. **polyfork's CDN throttles per connection (~1–3 KB/s) and ignores
Range requests**, so throughput comes from fetching many different files at once — keep the
concurrency high (16–24) rather than waiting on a few connections.

`pack.py` refuses to build if any mapped model is missing — remove that word from
`word-models.json`, `construction-data.js` and `CONSTRUCTION_SITE_WORD_IDS` instead of
substituting an unrelated part.

`verify_data.mjs` is the last line of defence: the word list is copied into five places
(web catalog, native id list, tool schema description, card constant, packed models) and
nothing else fails at build time when they drift.

## Licensing

Every preview GLB embeds its own licence line, e.g.
`Tracked Excavator by Polyfork (https://polyfork.dev/asset/tracked-excavator-8ebd3c), CC BY 4.0`.
`verify_glb.mjs` fails if a GLB says otherwise, and `pack.py` writes `credits.txt` with that
exact line for each asset (62 assets).

What is **not** used and must not be committed:

- polyfork's `.mjs` source modules and the HD editions — Polyfork licence only, not CC BY.
- The kit's official composition (the kit zip's `scene.glb` / `LAYOUT.json`, both behind an
  account). The site layout in `construction-scene.js` is our own arrangement of the CC BY
  parts on the kit's public 4 m grid, the same approach as `airport-assets`.

## Kit notes that shape the scene code

- **Pivots.** Vehicles and plant are rigged with named pivot nodes (`boom`, `dipper`,
  `turntable`, `dump-body`, `drum`…). The scene merges sub-meshes *per pivot* so they stay
  animatable — do not collapse a whole model into one mesh.
- **Rest poses are working poses.** The dump truck ships with its bed tipped
  (`dump-body` needs +50° to lie flat); the cherry picker and scissor lift ship raised.
- **Characters carry a skeleton but no animation clips**, so they load in a T-pose.
  `relaxArms()` in the scene lowers the upper arms to an A-pose.
- **Ground tiles** sit on y=0 with their walkable top at 0.06–0.11 m and tile-edge vertices
  at exactly ±2 m; the open trench bay digs *below* y=0, so the site ground is a shape with
  a hole cut for it.

## Files

- `word-models.json` — the only hand-edited data: word id → asset ids (primary first).
- `manifest.json` — generated: asset id, word id, title, preview URL, triangles, credit line.
- `raw/` — downloads and intermediates, git-ignored. Data only; nothing in it is executed.
- `entry/src/main/resources/rawfile/construction3d/assets/models/` — generated base64 JS.

### Dev helpers (not part of the build)

- `preview-grid.html` — model inspector: renders raw GLBs in a grid with +Z / +X markers
  (`?ids=a,b&cols=8&cell=240&yaw=35&pitch=24&pose=node.axis.deg`). Serve the repo root over
  HTTP and run `python3 pack_preview.py` first.
- `inspect_rig.mjs` — print a model's pivot nodes; `POSE=node.axis.a,b,c` reports how a
  pivot's bounding box moves at each angle.
- `describe_assets.py` — print the per-asset descriptions and rig tables.
- `shot.sh` — headless Chromium screenshot / DOM dump of a local page.
