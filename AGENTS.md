# Nine Blocks (Defold)

A port of Nine Blocks, a 9×9 block puzzle, to the Defold engine. Drag shapes onto the board and clear rows, columns and 3×3 squares.

## Reference

The game's spec is the web demo in the sibling repo:

- `../nineblocks/demo/game.js`: rules, layout constants, animations, sound cues. Port behaviour from here.
- `../nineblocks/src/coregame/`: the original TypeScript source (models in `model/`, visuals in `view/`). Use it when the demo leaves something out.

## Toolchain

- Defold **1.14.2** (engine sha `6e41e89fcfe6b560631b4387edbe3740c398f73c`), pinned in `build.sh`. Keep it in step with the installed editor.
- `bob.jar` is downloaded to `.tools/` (git-ignored) and runs on the JDK bundled with `/Applications/Defold.app`. Set `JAVA=` to override.
- Asset tools need node, ffmpeg and ImageMagick (`magick`).

## Commands

```sh
./build.sh build            # compile only: the quickest check after changing code
./build.sh lint             # luacheck main/ (needs Homebrew luacheck); must report 0 warnings
./build.sh assets           # regenerate assets/ from source/ (images | audio to limit)
./build.sh html5            # release bundle -> dist/html5/NineBlocks
./build.sh serve [port]     # serve the html5 bundle (default 8000)
./build.sh deploy           # html5 -> slavshik.me/games/nineblocks-defold (Cloudflare Worker, wrangler.jsonc;
                            # CI does this on every push to main)
./build.sh macos            # universal macOS app -> dist/macos/Nine Blocks.app
./build.sh run [args]       # debug macOS build for this Mac, launched with its log in the terminal
./build.sh ios [release]    # signed iOS app -> dist/ios, installed and launched on a connected iPhone
                            # (needs a *.mobileprovision in the root, git-ignored)
./build.sh clean
```

After any change, run `./build.sh lint` and `./build.sh build` and fix every warning and error before calling the work done. For changes you can see, bundle html5 and check it in a browser.

## Layout

```
game.project          project settings (560x1000 logical, high_dpi, custom render)
main/                 bootstrap collection, scripts, game objects
  board.lua           rules: field, shapes, drops, bombs (pure Lua)
  tween.lua           property tweens on plain tables (pure Lua)
  view3d.lua          3D camera and the stage <-> board-space mapping
  render2d.lua        immediate-mode drawing over pooled sprites/labels (2D stage), plus
                      board_sprite(): flat images lying on the 3D board
  board3d.lua         immediate-mode drawing of pooled 3D models (blocks, shards), static slots
  game.script         engine callbacks only: wires the modules below to init/update/on_input
  game/               the game, split by concern (port of demo/game.js):
    util.lua          table and random helpers (pure Lua)
    layout.lua        stage constants, colours and grid/stage conversions
    store.lua         saved data (sys.save / sys.load) and the demo flag
    audio.lua         sounds, music, mute and the looping shake sound
    state.lua         the shared game and view state (the only stateful module besides audio)
    highlight.lua     placement contour, shaking blocks, bomb blast square
    tray.lua          shapes on offer: refill, fly back, break apart
    bin.lua           the bin
    overlay.lua       start and game-over screens
    drag.lua          a shape held under the finger
    effects2d.lua     score popups, bonus icons, confetti
    effects3d.lua     rigid-body clears, shatter, board shake, game-over fall
    finish.lua        finish-up after the last move: tap colour groups to clear them
    flow.lua          game flow: drops, scoring, bonuses, new game, game over
    powerups.lua      dot, bomb and shuffle
    input.lua         pointer gestures
    draw.lua          draws a frame from the state (reads, never writes)
    demo.lua          --config=nineblocks.demo=1 plays a scripted debug sequence, saving nothing
  render/             render script: 3D board pass, then the 2D stage on top
  web/theme.css       colours of the HTML5 page around the canvas
  proto/              pooled prototypes: sprites, slice-9 panel, labels, models
  text.font           Nunito Black, distance field
input/                input bindings (MOUSE_BUTTON_1 -> "touch", which covers touch too)
assets/               GENERATED: do not edit by hand
  images/*.png        sprites at 2x
  game.atlas          lists every PNG in images/
  sounds/, music/     audio files (Ogg Vorbis)
  fonts/              fonts copied from source/fonts
  3d/                 3D pack from source/3d: models (.glb), textures, block material,
                      motion.lua (all 3D motion constants), fly.lua (rigid bodies)
  sounds.go           one sound component per file: sound.play("/sounds#<name>")
source/               original art (SVG, JPG), audio (MP3), fonts (Nunito, OFL) and
                      the 3D pack (source/3d, made with Claude Design; see its README)
tools/build-assets.mjs   source/ -> assets/ (resvg for SVG, ffmpeg/oggenc for audio)
.tools/, build/, dist/, .internal/   git-ignored build output
```

## Conventions

- **Coordinates:** the demo is y-down from the top-left of a 560×1000 stage, and Defold is y-up. Convert with `y_defold = 1000 - y_demo`. Keep the demo's constants (`SIZE = 54`, `SPACE = 1`, `FY = 205`, …) so values can be checked against `game.js`.
- **Textures are 2x:** sprites from the atlas are drawn at scale `0.5`.
- **3D board:** everything on the board is 3D in board space (x = col - 4, z = row - 4, y up, one unit = one 55 px cell). The camera looks straight down and is fitted so the board lies exactly where the 2D layout has it, so input and game logic stay in stage pixels: convert with `view3d.lua`. Things on the board (models, board sprites) are children of the `field` game object, so its shake carries them. Tune 3D motion in `source/3d/defold/motion.lua`, not in the game script.
- **Assets:**
  - To add or change an image or sound, edit `tools/build-assets.mjs` and rerun `./build.sh assets`. Never hand-edit `assets/`.
  - Generated assets are committed, so the editor works without node.
  - Colours that are fixed are pre-rendered as separate sprites (one per block colour). Use `tint` only for plain white shapes such as `slot` and `white`.
- **Lua:** see Code rules below.
- **Saved data** (best score, power-ups, mute) goes through `sys.save` / `sys.load`.

## Code rules

From the Defold manual on Lua modules and common Lua style guides (lua-users, Olivine Labs):

- **Thin scripts.** A `.script` only holds engine callbacks (`init`, `update`, `on_input`, `on_message`) that call into modules. Game code lives in `main/game/*.lua`.
- **One concern per module**, named after it. Keep a module under about 400 lines and a function under about 60; split before going past.
- **Module shape:** `local M = {}` … `return M`. Requires at the top, sorted: engine-level modules (`main.*`), then `main.game.*`, then `assets.*`. No globals: luacheck rejects them.
- **One-way dependencies, no `require` cycles.** Lower layers (util, layout, store, audio, state) never require higher ones (flow, input, draw). If two modules need each other, move the shared part down or pass a callback.
- **State:** shared mutable state lives in `state.lua` (plus private module state, like audio's). Tables that are never replaced may be cached in locals; fields that get reassigned (`S.drag`, `S.contour`, `S.tray_views`, …) are always read through `S`. Reset per-round state in `state.reset_round` and the module `reset` functions.
- **Pure rules.** Board, shapes and scoring rules use no engine calls, so they can be tested and reused (`board.lua`, `util.lua`).
- **Drawing only reads.** `draw.lua` turns state into sprites and models; it never changes game state.
- **Locals everywhere.** Cache hashes (`local H_TOUCH = hash("touch")`) and hot library functions at module level; avoid allocating tables or hashes per frame in loops where a reused table will do.
- **Name the numbers.** Magic numbers that are tuning (durations, chances, radii) get an UPPER_CASE local with a comment; layout values keep the demo's names so they can be checked against `game.js`.
- **Comments:** a header comment saying what the module is for; `---` doc comments on public functions whose purpose isn't obvious from the name.
- **Format:** tabs, double quotes, lines up to 120 columns, short tables on one line. `./build.sh lint` must report 0 warnings.
- **Refactors keep behaviour.** Check them with the debug demo (`./build.sh run --config=nineblocks.demo=1`) and, for input paths, by playing the html5 build.

## Commits

- After a task passes its checks (`./build.sh build` at least), commit it
  locally before the final reply unless the user asks to leave it uncommitted.
  This is standing authorization; do not ask each time.
- Review the diff and stage only that task's changes. Preserve unrelated edits
  and staged work; do not create empty commits or bypass failing hooks.
- Automatic commits do not authorize pushing or rewriting existing commits.
- Keep each commit focused on one requested change.
- Use Conventional Commits with one gitmoji in the subject:
  `type(scope): <gitmoji> <imperative summary>`. Omit `(scope)` when it adds no
  useful context. Keep the type first and use an actual emoji, not a shortcode.
- Types are lowercase: `feat`, `fix`, `docs`, `refactor`, `perf`, `test`,
  `build`, `ci`, `chore`, `style` or `revert`. Match the gitmoji to the change,
  for example `feat: ✨ add the bomb power-up` or `fix(audio): 🐛 loop the shake`.
  Add `!` before `:` for breaking changes.
- Limit the whole subject to 50 characters, including type, scope and emoji.
  Start the summary with a lowercase imperative verb and omit the final period.
- Use a subject only by default. Add a body only for non-obvious rationale or
  breaking changes: at most three short lines of at most 72 characters.
- No file lists, test transcripts, implementation walkthroughs or
  generated-by footers in commit messages.
- After committing, report the short hash and subject in one sentence.

## Known issues

- **Audio:** encoded with ffmpeg's built-in Vorbis encoder (stereo only, middling quality) unless `oggenc` (Homebrew `vorbis-tools`) is installed, which the asset tool then prefers.
- **3D draw calls:** each model has its own `params` constant, so models don't batch (about 230 draw calls with a full board). Fine on current phones; switch to instancing attributes if needed.
- **Impact sounds:** `fly.lua` reports bounces with their impulse, but there is no plastic-click sound to play yet.
