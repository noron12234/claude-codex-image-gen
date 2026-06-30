# claude-codex-image-gen

A [Claude Code](https://docs.claude.com/en/docs/claude-code) **skill** that
generates image assets by driving the [Codex CLI](https://github.com/openai/codex)'s
built-in `image_gen` tool — and, when you need transparency, turns the result
into a real cut-out PNG.

It packages two things that are otherwise easy to get wrong:

1. **Reliably finding a working `codex` binary.** Some installs shim `codex`
   behind a wrapper that injects flags an older codex rejects (e.g. forcing
   `--enable hooks`, which fails with `Unknown feature flag: hooks`). The skill
   skips wrapper shims and calls a real binary directly — and you can always
   force one with `CODEX_BIN=/path/to/codex`.
2. **Real transparency.** `image_gen` can't produce real alpha — ask it for a
   "transparent" background and it bakes in a fake opaque checkerboard. The skill
   instead generates on a flat **chroma-key** background and keys it out
   afterwards, giving you a genuine `hasAlpha: yes` cutout.

The pipeline: **compose prompt → generate → verify → (optional) de-background.**

## Requirements

- [Codex CLI](https://github.com/openai/codex), logged in (`codex login`), with
  image generation available. The skill calls `codex exec`.
- `bash` and `python3` (for the bundled chroma-key remover, if present).
- *Optional:* [ImageMagick](https://imagemagick.org) (`brew install imagemagick`)
  — used as the background-removal fallback and for cross-platform verification.
- macOS or Linux. (`sips` is used for verification on macOS; ImageMagick's
  `identify` is the portable fallback.)

## Install

Skills are just folders. Drop `codex-image-gen/` where Claude Code looks for
skills:

```bash
# user-level (available in every project)
git clone https://github.com/leepokai/claude-codex-image-gen.git
cp -r claude-codex-image-gen/codex-image-gen ~/.claude/skills/

# …or project-level (available only in one repo)
cp -r claude-codex-image-gen/codex-image-gen /path/to/your/project/.claude/skills/
```

Claude Code discovers it on the next session. Then just ask in natural language,
e.g. *"generate an app icon of a friendly robot"* — the skill triggers on
image-creation requests.

## Usage (the scripts directly)

```bash
SKILL=~/.claude/skills/codex-image-gen

# 1. Generate. For a cutout later, ask for a flat green background in the prompt.
bash "$SKILL/scripts/gen.sh" \
  "A flat 2D illustration of a friendly robot waving. Perfectly flat solid #00ff00 background, one uniform colour, no shadows or gradients; do not use green in the subject; centered, square canvas, generous padding."
# -> prints  GENERATED_PATH: /Users/you/.codex/generated_images/<uuid>/ig_....png

# 2. (optional) match an existing image's style — pass it as a reference
bash "$SKILL/scripts/gen.sh" "<prompt>" "/path/to/reference.png"

# 3. De-background into a real transparent cutout
bash "$SKILL/scripts/debg.sh" "<GENERATED_PATH>" ./robot.png "#00ff00"
# -> ./robot.png  with  hasAlpha: yes
```

### Scripts

| Script | What it does |
| --- | --- |
| `scripts/gen.sh` | Finds a working `codex`, runs `codex exec` with your prompt, and prints the path of the new PNG. Optional trailing args are reference images to match. Honors `CODEX_BIN`. |
| `scripts/debg.sh` | Removes a flat chroma-key background to produce a real transparent PNG. Prefers Codex's bundled `remove_chroma_key.py` (soft matte + despill), falls back to ImageMagick. |

## Tips

- **Pick a key colour absent from the subject.** Green `#00ff00` is the default;
  use magenta `#ff00ff` if the subject is green. White keys badly (most subjects
  contain some white).
- **Sizes are approximate.** `image_gen` ignores exact pixel dimensions — you'll
  often get ~1254² regardless. Downscale afterward if you need an exact size.
- **Verify before de-backgrounding.** Look at the raw generation first; don't
  spend a chroma-key pass on a reject.
- **Edges eaten?** You keyed on a colour present in the subject — regenerate on a
  colour that isn't. **Coloured halo left?** That's spill; raise the fuzz or lower
  the opaque threshold.

## License

MIT — see [LICENSE](LICENSE).
