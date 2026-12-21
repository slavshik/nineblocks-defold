-- Feedback while aiming: the placement contour, shaking blocks that a drop would clear,
-- and the bomb's blast square.

local T = require("main.tween")
local S = require("main.game.state")
local audio = require("main.game.audio")
local layout = require("main.game.layout")
local util = require("main.game.util")

local E = T.ease
local FULL = layout.FULL

local M = {}

-- The placement contour fades in, glides from cell to cell and fades out, so it follows the
-- dragged shape without drawing the eye. Position and opacity are tweened separately
-- (contour.pos and contour.alpha), so moving never restarts the fade.
local CONTOUR_FADE_IN = 0.3
local CONTOUR_FADE_OUT = 0.15
local CONTOUR_MOVE = 0.12
local HINT_FADE_IN = 0.5

--- Makes `list` the shaking cells: new ones start, the others calm down.
function M.set_shaking(list)
	local set = {}
	for _, c in ipairs(list) do
		set[c] = true
	end
	for _, c in ipairs(S.shaking_cells) do
		if not set[c] and c.shaking then
			c.shaking = false
			T.kill(c)
			T.to(c, { scale = 1, rot = 0 }, { d = 0.25, ease = E.sine_out })
		end
	end
	for _, c in ipairs(list) do
		if not c.shaking then
			c.shaking = true
			c.shake_a = math.pi / (30 + math.random() * 2) * util.sign()
			c.shake_t = S.time
			T.kill(c)
			T.to(c, { scale = 0.85 }, { d = 0.4, ease = E.sine_in })
		end
	end
	S.shaking_cells = list
end

local function fade_contour_in(c, d)
	c.hiding = false
	T.kill(c)
	T.to(c, { alpha = 1 }, { d = d * (1 - c.alpha), ease = E.sine_out })
end

--- Shows the contour of `bits` at cell `pos`; a hint contour pulses and stays until a drag.
function M.show_contour(bits, pos, is_hint)
	local x, y = pos.x * FULL, pos.y * FULL
	local c = S.contour
	if c and c.bits == bits and not is_hint and not c.hint then
		T.kill(c.pos)
		if c.alpha < 0.05 then
			-- nothing on screen yet: appear in place instead of sliding in from the old spot
			c.pos.x, c.pos.y = x, y
		else
			T.to(c.pos, { x = x, y = y }, { d = CONTOUR_MOVE, ease = E.quad_out })
		end
		if c.hiding or c.alpha < 1 and not c.fading_in then
			c.fading_in = true
			fade_contour_in(c, CONTOUR_FADE_IN)
		end
		return
	end
	if c then
		c.hiding = false
		T.kill(c)
		T.kill(c.pos)
	end
	c = { bits = bits, pos = { x = x, y = y }, alpha = 0, hint = is_hint, fading_in = true }
	S.contour = c
	fade_contour_in(c, is_hint and HINT_FADE_IN or CONTOUR_FADE_IN)
end

--- Fades the contour out (a hint contour too when `all`).
function M.hide_contour(all)
	local c = S.contour
	if not c or c.hiding or (c.hint and not all) then
		return
	end
	c.hiding = true
	c.fading_in = false
	T.kill(c)
	T.to(c, { alpha = 0 }, { d = CONTOUR_FADE_OUT, ease = E.sine_in, done = function()
		if S.contour == c and c.hiding then
			S.contour = nil
		end
	end })
end

--- Removes the hint contour at once.
function M.drop_hint()
	if S.contour and S.contour.hint then
		S.contour = nil
	end
end

function M.hide()
	M.hide_contour()
	S.bomb_mark = nil
	M.set_shaking({})
end

--- Clears every highlight at once (after a drop or on game over).
function M.clear()
	S.last_highlight = ""
	M.hide()
	S.contour = nil
	audio.stop_shake()
end

local function cells_at(positions)
	local list = {}
	for _, p in ipairs(positions) do
		local c = S.cells[p.x][p.y]
		if c then
			list[#list + 1] = c
		end
	end
	return list
end

--- Contour and shaking for a shape held over the board at shape.position.
function M.shape(shape)
	local id = shape.position.x .. ":" .. shape.position.y
	if id == S.last_highlight then
		return
	end
	S.last_highlight = id
	local info = S.field:shape_drop_info(shape)
	if not info then
		M.hide_contour(true)
		M.set_shaking({})
		audio.stop_shake()
		return
	end
	M.show_contour(shape.bits, shape.position)
	local shaking = cells_at(info.erased)
	M.set_shaking(shaking)
	if #shaking > 0 then
		audio.start_shake()
	else
		audio.tick()
	end
end

--- Blast square and shaking for a bomb aimed at cell `pos`.
function M.bomb(pos)
	local id = "b" .. pos.x .. ":" .. pos.y
	if id == S.last_highlight then
		return
	end
	S.last_highlight = id
	if not S.field:inside(pos) then
		S.bomb_mark = nil
		M.set_shaking({})
		return
	end
	S.bomb_mark = pos
	M.set_shaking(cells_at(S.field:bomb_positions(pos)))
	audio.tick()
end

--- The cells a bomb at `pos` blows up, as views.
function M.bomb_cells(pos)
	return cells_at(S.field:bomb_positions(pos))
end

return M
