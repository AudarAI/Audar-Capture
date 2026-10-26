#!/usr/bin/env bash
# Regenerates test/fixtures/oracle.json (and scroll_stitch_oracle.json) by running the ORIGINAL Speakly JS
# modules (from an extracted app.asar) under Node's permission model, then
# regenerates the Dart data tables from it.
#
# usage: tool/run_oracle.sh /path/to/extracted/app.asar/dist/src
#
# Extracting the bundle (keep it in its own empty directory, outside the repo):
#   7z x GensparkSpeakly-mac-arm64-1.5.4809.dmg -o/tmp/rea/dmg
#   python3 -I tool/asar_extract.py "/tmp/rea/dmg/Genspark Speakly.app/Contents/Resources/app.asar" /tmp/rea/asar
set -euo pipefail

DIST_SRC="$(cd "${1:?path to app.asar/dist/src}" && pwd)"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/test/fixtures/oracle.json"

# Read access only to the bundle and the oracle script; write access only to
# the fixtures directory; no child processes, workers or native addons.
cd /tmp
node --permission \
  --allow-fs-read="$DIST_SRC" \
  --allow-fs-read="$DIST_SRC/../../node_modules/du-node-utils/lib/WordsSum.js" \
  --allow-fs-read="$ROOT/tool/oracle" \
  --allow-fs-write="$ROOT/test/fixtures" \
  "$ROOT/tool/oracle/oracle.js" "$DIST_SRC" "$OUT" 2>/dev/null

# Scroll-capture stitching: the original engine on synthetic scroll sessions.
node --permission \
  --allow-fs-read="$DIST_SRC" \
  --allow-fs-read="$ROOT/tool/oracle" \
  --allow-fs-write="$ROOT/test/fixtures" \
  "$ROOT/tool/oracle/scroll_stitch_oracle.js" "$DIST_SRC" "$ROOT/test/fixtures/scroll_stitch_oracle.json"

python3 -I "$ROOT/tool/gen_tables.py" "$OUT" "$ROOT/lib/core/data/tables.g.dart"
