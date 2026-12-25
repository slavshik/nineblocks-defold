-- The finish-up: when no shape fits any more, a tap on a block clears every block of the same
-- colour connected to it. It ends when only lone blocks are left.

local T = require("main.tween")
local board = require("main.board")
local S = require("main.game.state")
local audio = require("main.game.audio")
local effects2d = require("main.game.effects2d")
local effects3d = require("main.game.effects3d")
local highlight = require("main.game.highlight")
local layout = require("main.game.layout")
local util = require("main.game.util")

local E = T.ease
local FULL, N = layout.FULL, layout.N

local M = {}

local MIN_GROUP = 2 -- lone blocks cannot be cleared
local INTRO = 0.4 -- seconds the hint and the greying of lone blocks take
local LONE_GREY = 0.65
local BREAK_SOUNDS = { "shape_breaks_1", "shape_breaks_2", "shape_breaks_3" }

local callbacks -- { score = fn(points), done = fn() } of the running finish-up

local function color_at(x, y)
	local c = S.cells[x][y]
	return c and c.color
end

--- The cells a tap on `pos` would clear, or nil when there are too few.
function M.group_at(pos)
	local group = board.color_group(color_at, pos)
	return #group >= MIN_GROUP and group or nil
end

--- A cell that belongs to a clearable group, or nil when none is left.
function M.find_group()
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			if M.group_at({ x = x, y = y }) then
				return { x = x, y = y }
			end
		end
	end
end

--- Starts the finish-up; `on.score(points)` runs on every clear, `on.done()` after the last one.
function M.start(on)
	callbacks = on
	-- clearing a group never joins or splits others, so the lone blocks are known from the start
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			local c = S.cells[x][y]
			if c and not M.group_at({ x = x, y = y }) then
				T.to(c, { grey = LONE_GREY }, { d = INTRO })
			end
		end
	end
	local f = S.finish
	T.to(f, { alpha = 1 }, { d = INTRO, done = function()
		f.ready = true
	end })
end

local function nudge(c)
	T.kill(c)
	T.to(c, { scale = 0.88 }, { d = 0.07, ease = E.sine_out, done = function()
		T.to(c, { scale = 1 }, { d = 0.12, ease = E.sine_in })
	end })
	audio.play("light_tick")
end

--- A finger down on the board: the group under it shakes, a lone block only flinches.
function M.press(p)
	local pos = layout.grid_at(p)
	if not S.finish.ready or not S.field:inside(pos) or not S.cells[pos.x][pos.y] then
		return
	end
	local group = M.group_at(pos)
	if not group then
		nudge(S.cells[pos.x][pos.y])
		return
	end
	S.drag = { kind = "group", group = group }
	local cells = {}
	for i, g in ipairs(group) do
		cells[i] = S.cells[g.x][g.y]
	end
	highlight.set_shaking(cells)
end

local function clear(group, pos)
	for _, g in ipairs(group) do
		S.field.bits[g.x][g.y] = 0
	end
	local info = {
		erased = group, remaining = {}, lines = 0, squares = 0,
		bounds = { minx = pos.x, miny = pos.y, maxx = pos.x, maxy = pos.y }, -- burst out from the tap
		score = board.group_score(#group),
	}
	effects3d.animate_match(info)
	effects2d.popup_score({ x = (pos.x + 0.5) * FULL, y = (pos.y + 0.5) * FULL }, info)
	audio.play(util.pick(BREAK_SOUNDS))
	callbacks.score(info.score)
	if not M.find_group() then
		S.finish.ready = false
		T.to(S.finish, { alpha = 0 }, { d = INTRO })
		callbacks.done()
	end
end

--- The finger lifts: clears the pressed group, unless it slid off.
function M.release(group, p)
	local pos = layout.grid_at(p)
	for _, g in ipairs(group) do
		if g.x == pos.x and g.y == pos.y then
			clear(group, pos)
			return
		end
	end
	highlight.set_shaking({})
end

return M
