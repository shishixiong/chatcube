#!/usr/bin/env bash
# Headless screenshot of a local page (dev helper for the construction3d scene).
# Usage: tools/construction-assets/shot.sh <url> <out.png> [width] [height] [virtual-time-budget-ms]
# Optional env: EXTRA_FLAGS (extra chrome flags), DUMP=1 to print the DOM title/selftest text instead.
set -u
CHROME="/Users/mac/Library/Caches/ms-playwright/chromium-1255/chrome-mac-x64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing"
URL="$1"; OUT="$2"; W="${3:-1280}"; H="${4:-800}"; BUDGET="${5:-20000}"
if [ ! -x "$CHROME" ]; then echo "chrome not found: $CHROME" >&2; exit 2; fi
if [ "${DUMP:-0}" = "1" ]; then
  "$CHROME" --headless=new --enable-unsafe-swiftshader --use-angle=swiftshader \
    --window-size="$W,$H" --virtual-time-budget="$BUDGET" ${EXTRA_FLAGS:-} --dump-dom "$URL" 2>/dev/null
else
  "$CHROME" --headless=new --enable-unsafe-swiftshader --use-angle=swiftshader \
    --window-size="$W,$H" --virtual-time-budget="$BUDGET" ${EXTRA_FLAGS:-} --screenshot="$OUT" "$URL" 2>/dev/null
  ls -la "$OUT" 2>&1 | awk '{print "shot", $5, "bytes", $9}'
fi
