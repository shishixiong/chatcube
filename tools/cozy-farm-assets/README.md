# Cozy Farm asset pipeline

Builds the offline 3D bundle for `cozy_farm_english` from polyfork.dev's free
[Cozy Farm kit](https://polyfork.dev/kit/cozy-farm-cc979f).

## What it produces

- `raw/kit/` — the kit zip contents (60 part GLBs, `scene.glb`, `kit.json`), git-ignored.
- `raw/stripped/` — the same GLBs with animations and `NORMAL` removed, git-ignored.
- `entry/src/main/resources/rawfile/cozyfarm3d/assets/models/*.js` — base64 packs (Task 3).
- `entry/src/main/resources/rawfile/cozyfarm3d/assets/cozy-layout.js` — the official
  617 placements derived from `scene.glb` (Task 2).

## One-time

```bash
npm --prefix tools/cozy-farm-assets install three@0.128.0
```

## Build

```bash
POLYFORK_API_KEY=... python3 tools/cozy-farm-assets/fetch_kit.py
python3 tools/cozy-farm-assets/strip_glb.py
node    tools/cozy-farm-assets/verify_glb.mjs
python3 tools/cozy-farm-assets/build_layout.py
python3 tools/cozy-farm-assets/pack.py
```

`POLYFORK_API_KEY` is a free-account API key supplied out of band; the repo never
stores its value. `fetch_kit.py` fails loudly when the variable is missing rather
than falling back to a partial download.

## Licensing

Every part GLB is CC BY 4.0, and the licence explicitly covers **whole-kit scenes**,
so the 617 placements are read from `scene.glb`. polyfork's `LAYOUT.json` (and the
`/api/kits/{id}/layout` payload) is "text and data published beside the models" and
is **not** covered; this pipeline never reads or ships it. `pack.py` writes
`credits.txt` with one credit line per asset.

Do not commit polyfork's `.mjs` modules or HD editions — they are outside CC BY.

## Files

- `word-parts.json` — the only hand-edited data: word text + part mapping (60 parts,
  55 words; the 5 ground tiles have an empty `wordId`).
- `placement-fixes.json` — optional, documented deltas to individual placements
  (max 20) when a baked GLB variant visibly clips.
- `raw/` — downloads and intermediates, git-ignored.
