#!/bin/sh
# Rebuilds the TrainingLoop Coach icon from make_icon.py.
#   AppIcon.svg                                          — source (1024, teal, slanted C)
#   Coach/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png — 1024, RGB, no alpha
#   site/coach/icon.png                                  — 512 for the site
# Needs macOS (qlmanage renders the SVG) and ffmpeg (strips alpha, scales).
set -eu
cd "$(dirname "$0")"
ROOT=../../..
FFMPEG=${FFMPEG:-$(command -v ffmpeg || echo /opt/homebrew/bin/ffmpeg)}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

python3 make_icon.py C > AppIcon.svg
qlmanage -t -s 1024 -o "$TMP" AppIcon.svg >/dev/null
"$FFMPEG" -loglevel error -y -i "$TMP/AppIcon.svg.png" -pix_fmt rgb24 \
  "$ROOT/Coach/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
"$FFMPEG" -loglevel error -y -i "$TMP/AppIcon.svg.png" -vf scale=512:512:flags=lanczos -pix_fmt rgb24 \
  "$ROOT/site/coach/icon.png"
echo "AppIcon.svg, AppIcon.png (1024) and site/coach/icon.png (512) updated"
