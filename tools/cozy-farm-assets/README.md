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

The pasture animal variants need a second, modern three, because the kit's
parametric `.mjs` modules import `three/addons/...`:

```bash
mkdir -p /tmp/cozy-gen && npm --prefix /tmp/cozy-gen install three@0.180.0
ln -s /tmp/cozy-gen/node_modules tools/cozy-farm-assets/raw/node_modules
```

The symlink is what lets the modules resolve their own bare `three` import from
`raw/kit/`. It lives under `raw/`, so it is git-ignored along with the modules.

## Build

```bash
POLYFORK_API_KEY=... python3 tools/cozy-farm-assets/fetch_kit.py
node    tools/cozy-farm-assets/make_animal_variants.mjs   # re-bake cow/goat/sheep
python3 tools/cozy-farm-assets/strip_glb.py
node    tools/cozy-farm-assets/verify_glb.mjs
python3 tools/cozy-farm-assets/build_layout.py
python3 tools/cozy-farm-assets/pack.py
```

`POLYFORK_API_KEY` is a free-account API key supplied out of band; the repo never
stores its value. `fetch_kit.py` fails loudly when the variable is missing rather
than falling back to a partial download.

`make_animal_variants.mjs` re-bakes the three pasture animals from the kit's
parametric modules with tuned shape knobs, brightened zone palettes, and — for
the goat — a post-bake horn reshape. It keeps the first-run originals in
`raw/kit-orig/` as the reference for its own assertions. Run it before
`strip_glb.py`: it overwrites `raw/kit/<part>.glb`.

Two things about the variants are worth knowing before editing them:

- **`palette` overrides must stay distinct per zone.** `reshape.mjs` selects a
  part by its vertex colour, so giving two zones the same colour makes the
  reshape move both. The script asserts this and fails rather than shipping a
  mangled goat.
- **`head` must stay at or below 1.1 on the cow.** At 1.12 the eye facets cross
  a degeneracy threshold and the module re-triangulates them, adding 8
  triangles.

### Test fixtures

Two tests compare against a snapshot of an earlier pipeline stage, so both must
be refreshed whenever the *input* to `strip_glb.py` changes — which is exactly
what `make_animal_variants.mjs` does:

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
- `make_animal_variants.mjs` — re-bakes cow / goat / sheep from the kit's
  parametric modules. Reads the `.mjs` sources from `raw/kit/`; ships only the
  baked GLB.
- `reshape.mjs` — post-bake local reshaping, used for the goat's horns because
  the module's horn knob clamps at 0.75, which is still long enough to read as
  a wild ibex. Selects a part by its palette colour and shortens it along its
  own arc, keeping the cross-section.
- `make_tile_lod.py` — resamples the 5 ground tiles into a low-poly LOD.
- `raw/` — downloads and intermediates, git-ignored.
