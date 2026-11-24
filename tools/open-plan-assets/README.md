# Open Plan asset pipeline

Builds the offline 3D bundle for `room_english` from the **CC BY 4.0** single-part
models of polyfork.dev's free [Open Plan kit](https://polyfork.dev/kit/open-plan-b2ebd3).

## What it produces

- `raw/glb/` — 55 part GLBs downloaded from `/cdn/{id}.glb` (git-ignored).
- `raw/stripped/` — the same GLBs with animation tracks removed (git-ignored).
- `entry/src/main/resources/rawfile/room3d/assets/models/*.js` — base64 packs.
- `entry/src/main/resources/rawfile/room3d/assets/models-manifest.js` — id/file/triangles.
- `entry/src/main/resources/rawfile/room3d/assets/part-bounds.js` — measured w/h/d (+`at`).

## Build

```bash
python3 tools/open-plan-assets/fetch_parts.py
python3 tools/open-plan-assets/strip_glb.py
python3 tools/open-plan-assets/measure_bounds.py
python3 tools/open-plan-assets/pack.py
node scripts/verify-room3d-assets.mjs
```

No API key is needed: every part `.glb` answers 200 anonymously on `/cdn`.
`fetch_kit.py` is only for manual reference/measurement; its `LAYOUT.json` and
`scene.glb` are **not** inputs to this pipeline.

## Licensing

Every part GLB is CC BY 4.0, so it may be modified, bundled and shipped with
credit. `credits.txt` beside the shipped bundle lists all 55 credit lines and
says what changed.

The kit's `scene.glb` (the official 281-placement composition) is **not CC BY**
(its embedded copyright says “Polyfork licence, not CC BY”), and `LAYOUT.json`,
`PARTS.json` and the `.mjs` modules are Polyfork-licence-only. This pipeline
never reads or redistributes them; the room composition in `room-layout.js` is
our own, derived from the kit's public plan and renders.

## Files

- `word-parts.json` — the only hand-edited data: 55 parts → word id / room / text.
- `measure_bounds.py` — pure-Python GLB bbox measurement; cross-checks against
  `recovered-2floor/assets/part-bounds.js` (max 5 cm drift) and adds the 13
  documented `at` heights for wall-mounted/worktop parts.
