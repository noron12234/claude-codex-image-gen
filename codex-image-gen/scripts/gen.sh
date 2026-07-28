#!/usr/bin/env bash
#
# Generate an image with the Codex CLI's internal `image_gen` tool.
#
# Locates a usable `codex` binary robustly and calls it directly. Some setups
# shim `codex` behind a wrapper that injects flags an older codex doesn't
# understand (e.g. a wrapper that forces `--enable hooks`, which fails on codex
# builds where that feature is still named `codex_hooks` -- "Unknown feature flag:
# hooks"). To avoid that class of problem we skip known wrapper directories and
# call a real binary. You can force a specific binary with `CODEX_BIN=/path/codex`.
# In the common case where plain `codex` already works, this just finds and uses
# it -- nothing special required.
#
# Usage:  gen.sh "<full image prompt>" ["<reference.png>" ...]
# Prints: GENERATED_PATH: <absolute path to the newly created PNG>
#
# REFERENCE IMAGES (optional, for visual consistency): pass one or more existing
# image paths after the prompt and codex is told to view_image them and match
# their subject/style, changing only what the prompt describes. Useful when you
# want a new image to stay on-style with an existing one.
#
# Detection is robust: we don't trust codex to report the path (its shell calls
# run sandboxed). We drop a marker file, run codex, then find the newest PNG in
# ~/.codex/generated_images created after the marker.
set -euo pipefail

PROMPT="${1:-}"
[ -n "$PROMPT" ] || { echo "usage: gen.sh '<image prompt>' ['<reference.png>' ...]" >&2; exit 2; }
shift || true
REFS=("$@")   # optional reference image paths (subject/style to match)

if [ "${#REFS[@]}" -gt 0 ]; then
  REF_LIST="${REFS[*]}"
  PROMPT="First, use the view_image tool to open the reference image(s) at: ${REF_LIST}. Match their subject and visual style as closely as possible -- keep the same proportions, palette, and rendering style -- and change ONLY what the following instruction describes. Do not redesign or restyle anything not mentioned. ${PROMPT}"
fi

# Resolve a codex binary. Precedence:
#   1. $CODEX_BIN if set and executable.
#   2. The NEWEST `codex` found in PATH, skipping known wrapper-shim dirs.
is_wrapper_dir() { case "$1" in *.superset/bin|*.superset-*/bin) return 0 ;; *) return 1 ;; esac; }

pick_codex() {
  local best="" best_rank=-1 dir bin ver major minor rank
  local IFS=:
  for dir in $PATH; do
    [ -n "$dir" ] || continue
    is_wrapper_dir "$dir" && continue
    bin="$dir/codex"
    [ -x "$bin" ] && [ ! -d "$bin" ] || continue
    ver="$("$bin" --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)" || true
    [ -n "$ver" ] || continue
    major="${ver%%.*}"; minor="${ver#*.}"; minor="${minor%%.*}"
    rank=$(( major * 1000 + minor ))
    if [ "$rank" -gt "$best_rank" ]; then best_rank=$rank; best="$bin"; fi
  done
  printf '%s' "$best"
}

if [ -n "${CODEX_BIN:-}" ] && [ -x "$CODEX_BIN" ]; then
  CODEX="$CODEX_BIN"
else
  CODEX="$(pick_codex)"
fi
[ -n "$CODEX" ] || { echo "ERROR: no usable codex found (set CODEX_BIN=/path/to/codex)" >&2; exit 1; }
echo ">> codex: $CODEX ($("$CODEX" --version 2>/dev/null))" >&2

if ! "$CODEX" login status >/dev/null 2>&1; then
  echo ">> warning: 'codex login status' not OK; if generation fails run: $CODEX login" >&2
fi

GEN_DIR="${CODEX_HOME:-$HOME/.codex}/generated_images"
mkdir -p "$GEN_DIR"

# Only pass flags the chosen codex actually supports.
EXEC_FLAGS=()
"$CODEX" exec --help 2>/dev/null | grep -q -- '--skip-git-repo-check' && EXEC_FLAGS+=(--skip-git-repo-check)
# `${arr[@]+"${arr[@]}"}` instead of plain `"${arr[@]}"`: bash 3.2 (the /bin/bash
# shipped with macOS) treats an empty array as unset, so `set -u` aborts here
# whenever the chosen codex has no --skip-git-repo-check.

MARKER="$(mktemp "${TMPDIR:-/tmp}/codex-imggen.XXXXXX")"
trap 'rm -f "$MARKER"' EXIT

echo ">> generating (this usually takes 30-90s)..." >&2
"$CODEX" exec ${EXEC_FLAGS[@]+"${EXEC_FLAGS[@]}"} "$PROMPT" >&2 || { echo "ERROR: codex exec failed" >&2; exit 1; }

# Portable mtime (BSD/macOS `stat -f` vs GNU/Linux `stat -c`).
file_mtime() { stat -f '%m' "$1" 2>/dev/null || stat -c '%Y' "$1" 2>/dev/null; }

LATEST="$(find "$GEN_DIR" -type f -name '*.png' -newer "$MARKER" 2>/dev/null \
  | while IFS= read -r f; do printf '%s %s\n' "$(file_mtime "$f")" "$f"; done \
  | sort -nr | head -1 | cut -d' ' -f2-)"

[ -n "$LATEST" ] || { echo "ERROR: no new PNG appeared under $GEN_DIR" >&2; exit 1; }
echo "GENERATED_PATH: $LATEST"
