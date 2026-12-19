# Nine Blocks — 3D asset pack (v2: flat at rest, physical when flying)

At rest the board looks like the 2D original. The camera looks straight down (no tilt). An oblique shear in the projection shows each block's south side as the darker band, the same trick the 2D art uses, and the board stays a perfect rectangle. 3D only shows when things move: cleared blocks are rigid bodies (gravity, plastic bounce, friction, tumbling), the field shakes on clears and tilts on game over.

Drop the folder into the project as `/assets/3d/`.

## models/ (glTF 2.0 .glb, Y-up, centre pivot, validated)
| file | size (x × y × z) | tris |
|---|---|---|
| block.glb | 0.98 × 0.30 × 0.98, corner r 0.085, top bevel 0.03, bottom bevel 0.02 | 448 |
| block_chunk_0..7.glb | convex shards, own pivots; offsets in `motion.lua` | 100–370 |
| slot.glb | 0.98 × 0.04 × 0.98 flat pad, place 81 on a 1.0 pitch | 200 |
| board_base.glb | 9.2 × 0.10 × 9.2, background colour; only there to hide things that fall below the board | 160 |

UVs: u < 0.5 = top face + top bevel, u > 0.5 = sides. glTF material name `default`.

## textures/
- `palette.png` 16×2: the brief's exact hex values (top row = face, bottom row = band). `palette.json` has the index list:
  0–7 colours, 8 debris, 9/10 board tones, 11 background, 12 white.
  Your screenshot looks different only because macOS screenshots are Display P3; the values match.
- `block_mask_ao.png`: R = very light AO, G = top mask.
- `matcap.png`: R = diffuse, exactly neutral (0.5) for the top face and the south band, so a resting block renders the palette 1:1. Light from the left. G = glossy ABS-plastic specular, added as white, so it only shows on bevels and on tumbling blocks.
- `shadow_blob.png`, `ghost_cell.png`, `icon_block/bomb/shuffle.png`.

## defold/
- `block.material`, `block.vp`, `block.fp`, `*.model`: one material for everything.
  Per instance: `go.set("#model", "params", vmath.vector4(palette_index, alpha, flash, debris_blend))`.
- `render_snippet.lua`: the straight-down camera with the oblique shear, plus the model pass state (depth, premultiplied blend).
- `fly.lua`: the rigid-body sim, no Defold physics needed. Box bodies, gravity in board space (so a tilted board makes things slide), one contact per substep against a heightfield you supply, restitution + friction with real inertia, sleep on a level board, life/fade, and an impact callback with the impulse for your plastic sounds. Tested headless with `source/vmath_shim_for_tests.lua`.
- `motion.lua`: every value used in the preview.

Ground heightfield for `fly.lua`: `0.30` over a filled cell, `0` over an empty slot, `-math.huge` outside the board (|x| or |z| > 4.6).
Keep flying blocks as children of the board game object, so shake and tilt carry them and positions stay in board space.

## preview.html
The same shader and physics in three.js. Use the Sound button for plastic clicks driven by the impact impulse.

## Check in Defold
- `vmath.matrix4` fields: the snippet sets `m12`/`m13` as row 1, column 2/3. If the band appears above the blocks instead of below, use the transposed slots (`m21`/`m31`) or set `c2.y`/`c3.y`.
- If palette rows or the light direction come out flipped, swap `mix(0.25, 0.75, top)` in `block.fp`.
- Per-instance `params` prevents batching (~230 draw calls with a full board). That's fine on current phones; if not, use instancing attributes.
