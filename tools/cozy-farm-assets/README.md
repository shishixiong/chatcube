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
node    tools/cozy-farm-assets/make_animals.mjs   # rebuild cow/goat/sheep as skinned models
python3 tools/cozy-farm-assets/strip_glb.py
node    tools/cozy-farm-assets/verify_glb.mjs
python3 tools/cozy-farm-assets/build_layout.py
python3 tools/cozy-farm-assets/pack.py
```

`POLYFORK_API_KEY` is a free-account API key supplied out of band; the repo never
stores its value. `fetch_kit.py` fails loudly when the variable is missing rather
than falling back to a partial download.

`make_animals.mjs` rebuilds the three pasture animals (cow, farm-goat, sheep) as
rounder procedural meshes skinned to the kit's 26-bone skeleton. The kit's own
variants are far too boxy (their torso cross-sections use a super-ellipse
exponent of 2.15-2.8, which reads as a rounded square, and the knob ranges do
not reach the cross-section); the kit's defaults stay in `raw/kit-orig/` as the
reference for the size assertions. Run it before `strip_glb.py`: it overwrites
`raw/kit/<part>.glb`.

Things worth knowing before editing the animal builder:

- **`make_animals.mjs` output must stay skinned.** `strip_glb.py` keeps the skin
  for `cow` / `farm-goat` / `sheep` (see `KEEP_SKIN_PARTS`); the runtime clones
  these three per placement and drives their bones (`assets/cozy-animals.js`).
  Dropping the skin would freeze them again.
- **Every vertex weight must sum to 1.** `AnimalBuilder.vertex` throws if a
  weight spec resolves to zero bones, which is how a part silently detaches
  from the skeleton. A cap weight function must be called at the cap centre.
- **Torso patches are separate round decal shells**, not per-face paint: a
  coarse torso grid turns a circle into rectangles, and the scene renders flat
  shaded so soft per-vertex edges blur to squares.

### Test fixtures

Two tests compare against a snapshot of an earlier pipeline stage, so both must
be refreshed whenever the *input* to `strip_glb.py` changes — which is exactly
what `make_animals.mjs` does:

```bash
python3 tools/cozy-farm-assets/strip_glb.py --keep-skins   # -> raw/stripped.bak
```

`--keep-skins` writes the pre-deskin intermediate (animations and `NORMAL`
dropped, skin and weights kept) that `deskin-equivalence.test.mjs` needs. It
never touches `raw/stripped/`, which is what `pack.py` ships. Without this
refresh, `strip-render-equivalence.test.mjs` reports the intended reshape as a
weld bug.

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
- `make_animals.mjs` — rebuilds cow / goat / sheep as rounded skinned meshes
  (torso ellipses, swept limbs, decal patches, 26 bones). Ships only the GLBs.
- `animal-kit.mjs` — the geometry/skinning helpers and the GLB writer used by
  `make_animals.mjs`.
- `rawfile/cozyfarm3d/assets/cozy-animals.js` (runtime, not build-time) — the
  behaviour state machine (grazing, walking, browsing, hopping, drinking,
  flocking, reacting to a tap) and the per-bone pose evaluator for those three.
- `make_tile_lod.py` — resamples the 5 ground tiles into a low-poly LOD.
- `raw/` — downloads and intermediates, git-ignored.
