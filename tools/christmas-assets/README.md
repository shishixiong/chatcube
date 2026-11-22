# Christmas Village asset pipeline

Offline build pipeline for `christmas_english` (3D 圣诞村英语探索). Assets come
from Polyfork's **Christmas Village** kit (`christmas-village-fbc27a`), CC BY 4.0.

## Steps

```bash
cd <repo root>

# 1. Fetch the kit asset list into manifest.json
python3 tools/christmas-assets/gen_manifest.py

# 2. Download every preview GLB (sequential; the CDN rate-limits concurrency)
python3 tools/christmas-assets/download.py

# 3. Resample animations to 15 fps and drop Run clips
python3 tools/christmas-assets/optimize_anim.py

# 4. Verify the optimized GLBs still parse, and durations/skins match raw
node tools/christmas-assets/verify_glb.mjs

# 5. Base64-pack into rawfile/christmas3d/assets/models + manifest + credits
python3 tools/christmas-assets/pack.py

# 6. Ensure word catalog / native ids / packed manifest agree
node tools/christmas-assets/verify_data.mjs
```

`verify_glb.mjs` needs `three@0.128.0` in `node_modules` (`package.json` pins it).
`raw/`, `optimized/` and `node_modules/` are git-ignored scratch directories.

## Files

| File | Role |
|---|---|
| `word-models.json` | 33 words → polyfork asset id + scale |
| `gen_manifest.py` | kit API → `manifest.json` (adds the terrain with an empty wordId) |
| `download.py` | sequential `preview_glb` downloader with retries |
| `optimize_anim.py` | time-based 15 fps resampler; drops `Run`; rebuilds GLB BIN |
| `verify_glb.mjs` | three r128 parse + clip duration / skin / vertex comparison |
| `pack.py` | base64 JS models + `models-manifest.js` + `credits.txt` + vendor copy |
| `verify_data.mjs` | catalog ↔ native ids ↔ packed manifest consistency |

## License

All 3D meshes are Polyfork Christmas Village kit assets, **CC BY 4.0**. Keep
`entry/src/main/resources/rawfile/christmas3d/credits.txt` and
`docs/christmas-3d-credits.md` in the app/repo; they carry the required
attribution and note the offline repacking, 15 fps resampling and flat shading.
