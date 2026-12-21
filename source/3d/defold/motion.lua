-- Nine Blocks 3D — camera, layout and motion constants (same values as preview.html)
-- World: board on the XZ plane, Y up (toward camera). Cell (row, col) -> x = col - 4, z = row - 4 (row 0 = top of screen).
-- Heights: board_base centre y = -0.09, slot centre y = -0.02 (top ~0), block centre y = 0.15 (top 0.30).
local M = {}

-- No tilt. Camera looks straight down; an oblique shear in the projection shows each block's south side as the
-- darker band, exactly like the 2D art. The board stays a perfect rectangle. See render_snippet.lua.
M.camera = {
	fov_deg = 20,                                   -- vertical, 560x1000
	position = vmath.vector3(0, 52.639, 0.891),     -- board fills 88.5% width, centre at y = 452/1000
	rotation = vmath.quat_rotation_x(-math.pi / 2), -- straight down, screen-up = -Z
	oblique = 0.30,                                 -- band height = oblique * block height ≈ 0.09 cell (as in 2D)
	near = 1, far = 400,
}

M.layout = { cell_pitch = 1.0, block_footprint = 0.98, block_y = 0.15, slot_y = -0.02, base_y = -0.09, tray_scale = 0.74,
	cell_scale = 0.98,              -- blocks and slots drawn at 98%: a slightly wider gap on the same 1.0 pitch
	rest_dz = 0.02 }                -- resting blocks sit this far toward the screen bottom (the bottom
	                                -- bevel), so the south band ends exactly on the cell's bottom edge

M.drag = {
	lift = 0.9, lift_time = 0.14,   -- outBack
	lift_scale = 1.06,              -- extra scale at full lift (perspective alone adds ~2%)
	lean_max_deg = 9,               -- from drag velocity: rot.x = clamp(vz*0.03)*max, rot.z = clamp(-vx*0.03)*max
	shadow_alpha = 0.4,
	shadow_offset = vmath.vector3(0.12, 0, 0.22), -- * height: light from upper-left
}

M.place = { drop_time = 0.08, squash = 0.88, squash_time = 0.14 }  -- + plastic "clack" on land

-- fly.lua (rigid bodies). Units: cells, seconds. Plastic = low-ish bounce, medium friction.
M.physics = {
	gravity = 32, restitution = 0.38, friction = 0.45,
	lin_drag = 0.15, ang_drag = 0.6, substeps = 4,
	impact_min = 0.6,               -- impulse threshold for a sound; gain ~ 0.05 + 0.045 * impulse (cap 0.5)
	sleep_speed = 0.5, sleep_spin = 2, fade_time = 0.3,
}

-- Cleared blocks burst out, then fall down the SCREEN (+z) and off it, like the 2D original.
-- Played at 1.4x the base speed: velocities and spin x1.4, gravity x1.96, times /1.4 (same paths).
M.clear = {
	stagger_per_cell = 0.028,       -- from line centre outward
	flash_time = 0.05,              -- params.z 0.85 -> 0, then launch
	gravity = vmath.vector3(0, -15.7, 58.8), -- per body: mostly toward the screen bottom, a little toward the board
	v_out = { 4.2, 7.7 },           -- away from line centre
	v_up = { 4.2, 7 },              -- toward camera
	v_hop = 5.6,                    -- first up the screen (-z), x0.5..1.5, then gravity takes over
	spin = { 8.4, 16.8 },           -- rad/s around (up x travel dir) + noise -> rolls the way it flies
	life = 1.15,                    -- off the bottom of the screen after ~0.7 s; fades in the last 0.3 s
}

M.shatter = { at = 0.057, radial_speed = 4.9, spin = { 14, 31 }, life = 0.93 }  -- chunk v = parent v + w x offset + radial
M.bomb = { power = 15.4, spin = { 11.2, 22.4 } }  -- v = dir_from(centre, y-0.6) * power / (0.6 + 0.6 * dist), shatter after 0.05 s

-- field reactions (board game object only; camera never moves)
M.shake = { clear = 0.8, bomb = 2.2, freq = 26, damping = 7 }  -- deg; angle = a * e^(-damping t) * sin(freq t), random horizontal axis; + small y dip
-- Game over: the board stays still and keeps its colours; blocks let go row by row (bottom first)
-- and drop gently down the screen.
M.game_over = {
	row_stagger = 0.046,            -- bottom row lets go first
	gravity = vmath.vector3(0, -10.1, 37.2), -- per body: a soft fall toward the screen bottom
	v_up = { 1.04, 2.08 },          -- small lift toward the camera when released
	v_side = 0.52,                  -- sideways drift, +-
	spin = 1.95,                    -- rad/s, gentle tumble
	life = 1.25,                    -- fades in the last 0.3 s
	hold = 1.0,                     -- after the last row lets go, then the game-over screen
}

M.palette = { pink = 0, orange = 1, blue = 2, yellow = 3, green = 4, purple = 5, red = 6, teal = 7,
	debris = 8, board_a = 9, board_b = 10, board_base = 11, white = 12 }

M.block_half = vmath.vector3(0.49, 0.15, 0.49)
M.chunk_offsets = {
	vmath.vector3(0.1883, 0.059, 0.161),
	vmath.vector3(-0.0829, 0.071, -0.007),
	vmath.vector3(0.2665, 0.0128, -0.2119),
	vmath.vector3(-0.1589, 0.0522, -0.2641),
	vmath.vector3(0.1487, -0.0199, 0.2364),
	vmath.vector3(-0.1679, 0.0112, 0.1248),
	vmath.vector3(0.2168, -0.1098, -0.0865),
	vmath.vector3(-0.1757, -0.0403, -0.1974),
}

return M
