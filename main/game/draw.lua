-- Draws a frame: the HUD, the 3D board and its effects, the tray, the bin and the overlay.
-- Reads game state only; nothing here changes it.

local R = require("main.render2d")
local B3 = require("main.board3d")
local V = require("main.view3d")
local board = require("main.board")
local S = require("main.game.state")
local audio = require("main.game.audio")
local bin_view = require("main.game.bin")
local effects3d = require("main.game.effects3d")
local layout = require("main.game.layout")
local overlay_view = require("main.game.overlay")
local motion = require("assets.3d.defold.motion")

local W, H, N = layout.W, layout.H, layout.N
local SIZE, FULL, FX, FY = layout.SIZE, layout.FULL, layout.FX, layout.FY
local C = layout.C
local BLOCK_Y = effects3d.BLOCK_Y
local REST_DZ = effects3d.REST_DZ
local palette = effects3d.palette
local ground = effects3d.ground

local M = {}

local IDENTITY = vmath.quat()
local BONUS_ANIM = { dot = "field_block", bomb = "field_bomb", shuffle = "field_replace" }
local SHADOW_Y = 0.012 -- shadows float this far above what they fall on

-- ------------------------------------------------------------------ helpers
local contour_cache = {}

local function quad_type(top, left, top_left)
	if top and left then
		return "rounded"
	elseif top then
		return "horizontal"
	elseif left then
		return "vertical"
	elseif top_left then
		return "inverse"
	end
	return "full"
end

--- The four quadrant sprites of every block in a contour (ShapeContourBlock): each picks
--- its shape by which neighbours are empty.
local function contour_quads(bits)
	if contour_cache[bits] then
		return contour_cache[bits]
	end
	local function empty(i, j)
		return not (bits[i] and bits[i][j] and bits[i][j] ~= 0)
	end
	local out = {}
	board.each_bit(bits, function(i0, j0)
		local i, j = i0 + 1, j0 + 1
		local l, r = empty(i - 1, j), empty(i + 1, j)
		local t, b = empty(i, j - 1), empty(i, j + 1)
		local types = {
			quad_type(t, l, empty(i - 1, j - 1)),
			quad_type(r, t, empty(i + 1, j - 1)),
			quad_type(b, r, empty(i + 1, j + 1)),
			quad_type(l, b, empty(i - 1, j + 1)),
		}
		for k, type in ipairs(types) do
			out[#out + 1] = {
				x = i0 * FULL + FULL / 2, y = j0 * FULL + FULL / 2, anim = "contour_" .. type, rot = (k - 1) * math.pi / 2,
			}
		end
	end)
	contour_cache[bits] = out
	return out
end

--- Turn about the board's up axis for a clockwise-on-screen angle.
local function screen_rot(rot)
	return vmath.quat_rotation_y(-rot)
end

--- A block centred on a stage point, resting on the board plane (bin debris).
local function draw_stage_block(color, sx, sy, o)
	local x, z = V.stage_to_board(sx, sy)
	B3.draw("block", palette(color), vmath.vector3(x, BLOCK_Y, z), screen_rot(o.rot or 0), o)
end

-- ------------------------------------------------------------------ HUD
local function draw_buttons(text_alpha)
	local PU = S.PU
	for _, b in ipairs(S.buttons) do
		local count = PU[b.type]
		local a = count > 0 and not S.G.finishing and 1 or 0.45
		local s = b.scale
		local x = b.x + b.dx
		R.sprite(PU.selected == b.type and "btn_bg_selected" or "btn_bg", x, b.y, { w = 84 * s, h = 84 * s, alpha = a })
		R.sprite(b.icon, x, b.y - 4 * s, { w = 72 * s, h = 72 * s, alpha = a })
		if count > 0 then
			local label = tostring(count)
			local bs = b.badge * s
			local w = math.max(30, #label * 11 + 16)
			local bx, by = x + 30 * s, b.y + 28 * s
			R.sprite("badge", bx, by, { w = w * bs, h = 30 * bs })
			R.text(label, bx, by - 1 * bs, { size = 18 * bs, alpha = text_alpha })
		end
	end
end

local function draw_hud(text_alpha)
	local G = S.G
	R.sprite("cup_gold", FX + 18, 50, { w = 36, h = 36 })
	local best = math.max(G.best, G.best_beaten and G.score or 0)
	R.text(tostring(best), FX + 44, 52, { size = 26, color = C.gold, left = true, alpha = text_alpha })
	local score = tostring(math.floor(G.shown_score + 0.5))
	R.text(score, W / 2, 52, { size = 46, color = G.best_beaten and C.gold or C.white, alpha = text_alpha })

	draw_buttons(text_alpha)

	local mute = layout.MUTE
	R.sprite("circle", mute.x, mute.y, { w = 46, h = 46, tint = C.mute, alpha = 0.85 })
	R.sprite(audio.is_muted() and "sound_off" or "sound_on", mute.x, mute.y, { w = 25, h = 25 })
end

-- ------------------------------------------------------------------ board
local function draw_contour(fa)
	local contour = S.contour
	if not contour then
		return
	end
	local pulse = contour.hint and (0.55 + 0.45 * math.sin(S.time * 5)) or 1
	local alpha = fa * contour.alpha * pulse
	local cx, cy = contour.pos.x, contour.pos.y
	for _, q in ipairs(contour_quads(contour.bits)) do
		local x, z = layout.px_to_board(cx + q.x, cy + q.y)
		R.board_sprite(q.anim, x, z, { w = 1, h = 1, rot = q.rot, alpha = alpha })
	end
end

local cell_opts = { grey = 0 }

local function draw_cells(fa)
	local o = cell_opts
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			local c, b = S.cells[x][y], S.bonuses[x][y]
			local covered = false
			if c then
				local r = c.shaking and c.shake_a * math.sin((S.time - c.shake_t) * math.pi / 0.1) or c.rot
				o.scale, o.alpha, o.grey = c.scale, fa, c.grey
				B3.draw("block", palette(c.color), vmath.vector3(x - 4, BLOCK_Y, y - 4 + REST_DZ), screen_rot(r), o)
				covered = fa >= 1 and c.scale >= 1 and (r or 0) == 0
			end
			B3.set_slot_covered(x, y, covered)
			if b then
				local s = 40 / FULL * b.scale * (c and c.scale or 1)
				R.board_sprite(BONUS_ANIM[b.type], x - 4, y - 4, { w = s, h = s, y = BLOCK_Y * 2 + 0.01, alpha = fa })
			end
		end
	end
end

local function draw_bodies()
	local flash_time = motion.clear.flash_time
	for _, l in ipairs(effects3d.launching) do
		local flash = l.t > l.delay and 0.85 * (1 - (l.t - l.delay) / flash_time) or 0
		B3.draw("block", palette(l.color), vmath.vector3(l.x, BLOCK_Y, l.z + REST_DZ), nil, { flash = flash })
	end

	for _, b in ipairs(effects3d.world.bodies) do
		B3.draw(b.kind, palette(b.color), b.pos, b.rot, { scale = b.scale, alpha = b.alpha, grey = b.grey })
		if b.kind == "block" and math.abs(b.pos.x) < 4.7 and math.abs(b.pos.z) < 4.7 then
			local h = math.max(0, b.pos.y - BLOCK_Y)
			local a = 0.35 * math.max(0, 1 - h / 3) * b.alpha
			local sx, sz = b.pos.x + h * 0.12, b.pos.z + h * 0.22
			local s = 1.3 * b.scale
			R.board_sprite("shadow_blob", sx, sz, { w = s, h = s, y = ground(sx, sz) + SHADOW_Y, alpha = a })
		end
	end
end

--- The bomb's blast square: four pulsing lines around the 3x3 cells.
local function draw_bomb_mark(fa)
	local mark = S.bomb_mark
	if not mark then
		return
	end
	local x0, y0 = math.max(0, mark.x - 1), math.max(0, mark.y - 1)
	local x1, y1 = math.min(N, mark.x + 2), math.min(N, mark.y + 2)
	local a = fa * (0.6 + 0.4 * math.sin(S.time * 12))
	local l, t, r, bt = x0 - 4.5, y0 - 4.5, x1 - 4.5, y1 - 4.5
	local th = 3 / FULL
	local lo = { tint = C.explode, alpha = a, y = BLOCK_Y * 2 + 0.02 }
	local function line(x, z, w, h)
		lo.w, lo.h = w, h
		R.board_sprite("white", x, z, lo)
	end
	line((l + r) / 2, t, r - l + th, th)
	line((l + r) / 2, bt, r - l + th, th)
	line(l, (t + bt) / 2, th, bt - t + th)
	line(r, (t + bt) / 2, th, bt - t + th)
end

local function draw_board()
	local pos, rot = effects3d.board_transform()
	go.set_position(pos, "field")
	go.set_rotation(rot, "field")
	local fa = S.field_tf.alpha
	B3.set_board_alpha(fa)
	draw_contour(fa)
	draw_cells(fa)
	draw_bodies()
	draw_bomb_mark(fa)
end

-- ------------------------------------------------------------------ shapes, bin, overlay
--- A tray or dragged shape as 3D blocks. Logic keeps working in stage pixels: the shape's
--- top-left is (v.x, v.y - v.lift) on screen. While dragged it also rises above the board
--- (drawn where it appears on screen), grows slightly, leans into the motion and casts a shadow.
local function draw_shape_view(v)
	local D = motion.drag
	local s = v.scale
	local bits = v.shape.bits
	local alpha = v.alpha * v.en
	local bw, bh = layout.shape_size(bits)
	local cx, cy = v.x + bw * FULL / 2 * s, v.y - v.lift + bh * FULL / 2 * s
	local hf = 0
	if v.state == "drag" then
		hf = math.min(1, v.lift / S.touch_lift)
	elseif v.state == "fly" then
		hf = v.fly_hf or 0
	end
	local h = D.lift * hf
	local scale = s * v.pop * (1 + (D.lift_scale - 1) * hf)
	local scx, scz = V.stage_to_board(cx, cy)
	local lx, lz = V.lifted(scx, scz, h)
	local centre = vmath.vector3(lx, BLOCK_Y + h, lz)
	local lean = v.lean or IDENTITY
	local o = { scale = scale, alpha = alpha }
	local color = palette(v.shape.color)
	board.each_bit(bits, function(i, j)
		-- block centre relative to the shape centre, in units at full size
		local dx = ((i * FULL + SIZE / 2) - bw * FULL / 2) / FULL
		local dz = ((j * FULL + SIZE / 2) - bh * FULL / 2) / FULL
		local off = vmath.vector3(dx * scale, 0, dz * scale)
		B3.draw("block", color, centre + vmath.rotate(lean, off), lean, o)
		if h > 0.01 then
			local px = scx + dx * s * v.pop + h * D.shadow_offset.x
			local pz = scz + dz * s * v.pop + h * D.shadow_offset.z
			local ss = 1.25 * scale
			R.board_sprite("shadow_blob", px, pz,
				{ w = ss, h = ss, y = ground(px, pz) + SHADOW_Y, alpha = D.shadow_alpha * hf * alpha })
		end
	end)
end

local function draw_bin()
	local bin = S.bin
	if bin.alpha <= 0.01 then
		return
	end
	local s = bin.scale
	local bx, by = layout.BIN_X, layout.BIN_BOTTOM - bin.lift + bin.dy
	local bw, bh = bin_view.W, bin_view.H
	R.sprite("bin", bx, by - bh / 2 * s, { w = bw * s, h = bh * s, alpha = bin.alpha })
	-- the cap turns about its left end (translate(-56, -113.4), rotate(cap))
	local cs, sn = math.cos(bin.cap), math.sin(bin.cap)
	local lx, ly = 56, -12
	local rx, ry = lx * cs - ly * sn, lx * sn + ly * cs
	local cap = { w = 112 * s, h = 24 * s, rot = bin.cap, alpha = bin.alpha }
	R.sprite("bin_cap", bx + (-56 + rx) * s, by + (-bh + ry) * s, cap)
end

--- What to do in the finish-up, where the tray was.
local function draw_finish_hint(text_alpha)
	local a = S.finish.alpha * text_alpha
	if a <= 0.003 then
		return
	end
	local y = layout.TRAY_Y + layout.TRAY_H / 2
	R.text("NO MORE MOVES", W / 2, y - 22, { size = 31, color = C.lilac, alpha = a })
	R.text("Tap touching blocks of one color", W / 2, y + 20, { size = 23, color = C.text2, alpha = a })
end

local function draw_overlay()
	local overlay = S.overlay
	local a = overlay.alpha
	if a <= 0.003 or not overlay.kind then
		return
	end
	R.sprite("white", W / 2, H / 2, { w = W, h = H, tint = C.screen, alpha = 0.86 * a })
	if overlay.kind == "start" then
		R.sprite("logo", W / 2, 330, { w = 187, h = 187, alpha = a })
		R.text("Nine Blocks", W / 2, 490, { size = 55, alpha = a })
		R.text("Drag shapes onto the board.", W / 2, 566, { size = 23, color = C.text2, alpha = a })
		R.text("Fill a row, a column or a", W / 2, 598, { size = 23, color = C.text2, alpha = a })
		R.text("3x3 square to clear it.", W / 2, 630, { size = 23, color = C.text2, alpha = a })
	else
		R.text("NO MORE MOVES", W / 2, 360, { size = 31, color = C.lilac, alpha = a })
		R.text(tostring(overlay.score), W / 2, 450, { size = 94, alpha = a })
		if overlay.new_best then
			R.text("NEW BEST!", W / 2, 530, { size = 26, color = C.yellow, alpha = a })
		end
		local best = tostring(overlay.best)
		local tw = #best * 15
		R.sprite("cup_gold", W / 2 - tw / 2 - 6, 585, { w = 31, h = 31, alpha = a })
		R.text(best, W / 2 - tw / 2 + 16, 587, { size = 26, color = C.yellow, left = true, alpha = a })
	end
	local btn = overlay_view.button()
	R.panel("button", btn.x, btn.y, btn.w, btn.h, { alpha = a, scale = overlay.btn })
	R.text(btn.text, btn.x, btn.y - 4 * overlay.btn, { size = 29 * overlay.btn, alpha = a })
end

local function draw_effects(text_alpha)
	for _, d in ipairs(S.debris) do
		local c, group = d.c, d.group
		local a = math.max(0, group.alpha * c.alpha)
		local sx, sy = FX + c.x + SIZE / 2, FY + c.y + group.dy + SIZE / 2
		draw_stage_block(c.color, sx, sy, { scale = c.scale, rot = c.rot, alpha = a })
	end

	local drag = S.drag
	if drag and drag.kind == "shape" then
		draw_shape_view(drag.v)
	end

	for _, f in ipairs(S.flyers) do
		local s = f.size * f.scale
		R.sprite(f.img, f.x, f.y, { w = s, h = s, alpha = f.alpha })
	end

	for _, p in ipairs(S.popups) do
		local a = math.max(0, p.alpha) * text_alpha
		R.text(p.text, p.x, p.y, { size = 42 * p.scale, alpha = a, outline = 0.35 })
		if p.sub then
			local dy = (46 + (p.sub_scale - 1) * 20) * p.scale
			local size = 42 * p.scale * p.sub_scale
			R.text(p.sub, p.x, p.y + dy, { size = size, color = p.sub_color, alpha = a, outline = 0.35 })
		end
	end

	for _, c in ipairs(S.confetti) do
		R.sprite("white", c.x, c.y, { w = c.w, h = c.h, rot = c.rot, tint = c.color, alpha = math.min(1, c.life) })
	end
end

--- Draws the whole frame in painter's order.
function M.frame()
	R.begin()
	B3.begin()
	local text_alpha = 1 - (S.overlay.kind and 0.86 * S.overlay.alpha or 0)
	draw_hud(text_alpha)
	draw_board()
	for _, v in ipairs(S.tray_views) do
		if v.state == "tray" or v.state == "fly" then
			draw_shape_view(v)
		end
	end
	draw_bin()
	draw_finish_hint(text_alpha)
	draw_effects(text_alpha)
	draw_overlay()
	R.finish()
	B3.finish()
end

return M
