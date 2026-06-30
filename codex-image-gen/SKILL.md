---
name: codex-image-gen
description: Generate image assets (icons, illustrations, mascots, textures, UI art) by driving the Codex CLI's built-in image_gen tool, then optionally turn the result into a real transparent cutout. Use whenever the user wants to create, generate, draw, render, or produce any image / picture / icon / illustration via Codex — even when phrased loosely like "make an app icon", "生一張圖", or "draw me a logo". Knows how to locate a working codex binary and that image_gen can't produce real alpha (so it uses a chroma-key workflow for transparency).
---

# codex-image-gen

Generate an image with the Codex CLI's `image_gen` tool and, when you need
transparency, turn it into a real cutout. The pipeline is:
**compose prompt → generate → verify → (optional) de-background**.

Scripts live in `scripts/` next to this file. Run them with bash (they're
`chmod +x`). Substitute this skill's own directory for `<skill>` below.

## Two things worth knowing

1. **Locating codex.** `gen.sh` finds and calls a real `codex` binary directly.
   Some setups shim `codex` behind a wrapper that injects flags an older codex
   rejects (e.g. forcing `--enable hooks`, which fails with
   `Unknown feature flag: hooks` on builds where it's still `codex_hooks`).
   `gen.sh` skips known wrapper dirs and uses a real binary; you can also force
   one with `CODEX_BIN=/path/to/codex`. In the common case where `codex` already
   works, it just finds and uses it.
2. **image_gen has no real alpha.** Asking for a "transparent" background makes
   it bake in a fake checkerboard (opaque, `hasAlpha: no`). So when you want
   transparency, ask for a **solid flat chroma-key** background and remove it
   afterwards with `debg.sh`. Default to **green `#00ff00`**, because subjects
   often contain white (highlights, glints, text) and white-keying eats those —
   pick a key colour that never appears in the subject (use magenta `#ff00ff`
   for a green subject). Also: image_gen ignores exact pixel sizes (you'll often
   get ~1254² regardless of asking for 1024) — that's usually fine; downscale if
   you need an exact size.

## Workflow

### 1. Compose the prompt
Describe the subject plainly. If you want a transparent cutout later, add the
output rules: **"perfectly flat solid `#00ff00` background, one uniform colour,
no shadows, gradients, texture, reflections, or floor plane; do not use that
colour anywhere in the subject; subject centered on a square canvas with generous
padding."** For an opaque image (e.g. a full scene), skip the chroma-key rules.

### 2. Generate
```bash
bash <skill>/scripts/gen.sh "<full prompt>" ["<reference.png>" ...]
```
It prints `GENERATED_PATH: /Users/.../.codex/generated_images/<uuid>/ig_....png`.
Capture that path. (Ignore any unrelated MCP/auth noise in codex's stderr.)

**Optional — reference images for consistency:** pass one or more existing image
paths after the prompt. `gen.sh` tells codex to `view_image` them and match their
subject/style, changing only what the prompt describes. Useful for keeping a new
image on-style with an existing one.

### 3. Verify it's right
**Look at it** (Read the PNG) and sanity-check it:
```bash
sips -g pixelWidth -g pixelHeight -g hasAlpha -g format "<GENERATED_PATH>"   # macOS
# or: identify "<GENERATED_PATH>"                                            # ImageMagick
```
If it's wrong, refine the prompt and regenerate before going further — don't
de-background a reject.

### 4. (Optional) De-background to a real cutout
```bash
bash <skill>/scripts/debg.sh "<GENERATED_PATH>" /tmp/<name>.png "#00ff00"
```
Confirms `hasAlpha: yes`. Read the result and check the edges. If part of the
subject got eaten, you keyed on a colour that's in the subject — regenerate on a
colour absent from it. If a coloured fringe remains, it's spill; the helper
despills, but you can re-run the ImageMagick fallback with a higher fuzz. Pass
`auto` as the key to sample the background colour from the image border instead
of naming it.

## Notes
- `gen.sh` picks the newest non-wrapper codex automatically, so it keeps working
  across codex updates. `CODEX_BIN` overrides the choice.
- `debg.sh` prefers Codex's own bundled `remove_chroma_key.py` (soft matte +
  despill) and falls back to ImageMagick (`brew install imagemagick`).
- One image per run. For a set, loop the workflow.
