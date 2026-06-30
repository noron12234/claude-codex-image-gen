#!/usr/bin/env bash
#
# De-background a Codex-generated image into a real transparent cutout, then
# verify with sips.
#
# WHY: image_gen has no real alpha. If you ask for a "transparent" background it
# bakes in a fake checkerboard (opaque, hasAlpha: no). The robust recipe -- the
# same one Codex's own bundled imagegen skill uses -- is to generate the subject
# on a FLAT SOLID CHROMA-KEY background and remove that colour afterwards.
#
# Use GREEN #00ff00 by default, NOT white: subjects frequently contain white
# (highlights, glints, text), and white-keying risks eating those. Pick a key
# colour that never appears in the subject. (If the subject itself is green, key
# on magenta #ff00ff instead, and ask image_gen for a magenta background.)
#
# Primary remover: Codex's bundled remove_chroma_key.py (soft matte + despill,
# tuned for anti-aliased edges). Falls back to ImageMagick flood-fill if that
# helper or its Python deps are unavailable.
#
# Usage:  debg.sh <in.png> <out.png> [keycolor=#00ff00] [fuzz%=12]
#   keycolor  the flat background colour you asked image_gen for.
#             pass "auto" to sample it from the image border instead.
#   fuzz%     ImageMagick-fallback colour tolerance only.
set -euo pipefail

IN="${1:?usage: debg.sh <in.png> <out.png> [keycolor|auto] [fuzz%]}"
OUT="${2:?usage: debg.sh <in.png> <out.png> [keycolor|auto] [fuzz%]}"
KEY="${3:-#00ff00}"
FUZZ="${4:-12}"
[ -f "$IN" ] || { echo "ERROR: no such file: $IN" >&2; exit 1; }

HELPER="${CODEX_HOME:-$HOME/.codex}/skills/.system/imagegen/scripts/remove_chroma_key.py"

run_helper() {
  local key_args
  if [ "$KEY" = "auto" ]; then key_args=(--auto-key border); else key_args=(--key-color "$KEY"); fi
  python3 "$HELPER" --input "$IN" --out "$OUT" "${key_args[@]}" \
    --soft-matte --transparent-threshold 12 --opaque-threshold 220 --despill --force
}

run_magick() {
  local m bg
  if command -v magick >/dev/null 2>&1; then m=magick
  elif command -v convert >/dev/null 2>&1; then m=convert
  else return 1; fi
  bg="$KEY"; [ "$bg" = "auto" ] && bg=white
  "$m" "$IN" -alpha set -bordercolor "$bg" -border 1 \
    -fuzz "${FUZZ}%" -fill none -draw "alpha 0,0 floodfill" -shave 1x1 "$OUT"
}

if [ -f "$HELPER" ]; then
  echo ">> remover: Codex chroma helper ($HELPER)" >&2
  if ! run_helper; then
    echo ">> helper failed; falling back to ImageMagick flood-fill" >&2
    run_magick || { echo "ERROR: no working background remover available" >&2; exit 1; }
  fi
else
  echo ">> Codex helper not found; using ImageMagick flood-fill" >&2
  run_magick || { echo "ERROR: ImageMagick (magick/convert) not found -- brew install imagemagick" >&2; exit 1; }
fi

echo ">> wrote $OUT"
# Verify dimensions + that real alpha is present (portable: sips on macOS,
# ImageMagick `identify` elsewhere).
if command -v sips >/dev/null 2>&1; then
  sips -g pixelWidth -g pixelHeight -g hasAlpha -g format "$OUT"
elif command -v identify >/dev/null 2>&1; then
  identify -format 'width: %w\nheight: %h\nalpha: %A\nformat: %m\n' "$OUT"
else
  echo ">> (install sips or ImageMagick to auto-verify dimensions/alpha)" >&2
fi
echo ">> Read the PNG and check edges. Subject partly eaten? you keyed on a colour present in the subject -- regenerate on a colour absent from the subject. Halo left? lower --opaque-threshold or raise fuzz." >&2
