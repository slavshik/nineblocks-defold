-- Debug sequence for checking the 3D effects without input: a drag, a line clear, a double
-- clear (combo: shatter), a bomb, the finish-up and game over. Started by `--config=nineblocks.demo=1`.

local T = require("main.tween")
local board = require("main.board")
local S = require("main.game.state")
local drag = require("main.game.drag")
local finish = require("main.game.finish")
local flow = require("main.game.flow")
local input = require("main.game.input")
local layout = require("main.game.layout")
local overlay = require("main.game.overlay")
local tray = require("main.game.tray")

local M = {}

local function put(x, y, color)
	S.field.bits[x][y] = 1
	S.cells[x][y] = S.new_cell({ x = x, y = y }, color)
end

local function setup_board()
	overlay.hide()
	flow.new_game()
	for x = 0, 7 do
		put(x, 6, x % 8)
	end
	for y = 0, 8 do
		if y ~= 6 then
			put(8, y, 2)
		end
	end
	for x = 1, 3 do
		for y = 1, 3 do
			put(x, y, 5)
		end
	end
	put(5, 2, 1)
	put(6, 2, 1)
	put(4, 4, 3)
	flow.update_available()
	tray.refill()
end

local function drag_a_shape()
	local v = S.tray_views[1]
	local x0, y0 = v.x + 5, v.y + 5
	drag.start_shape(v, { x = x0, y = y0 })
	for i = 1, 20 do
		T.wait(i * 0.05, function()
			if S.drag then
				input.pointer_move({ x = x0 + i * 6, y = y0 - i * 18 })
			end
		end)
	end
end

--- Taps colour groups until none is left.
local function tap_groups()
	local pos = finish.find_group()
	if not pos then
		return
	end
	local x, y = layout.cell_center(pos)
	input.pointer_down({ x = x, y = y })
	T.wait(0.2, function()
		input.pointer_up({ x = x, y = y })
		T.wait(0.4, tap_groups)
	end)
end

local function fill_and_finish()
	for x = 0, 8 do
		for y = 0, 8 do
			if not S.cells[x][y] and (x + y) % 3 ~= 0 then
				put(x, y, math.floor(x / 2) + math.floor(y / 3))
			end
		end
	end
	flow.no_moves()
end

local STEPS = {
	{ 0.3, setup_board },
	{ 1.2, drag_a_shape },
	{ 3.0, drag.cancel },
	{ 3.6, function()
		flow.put_shape(board.new_shape(board.TEMPLATES.DOT, { x = 8, y = 6 }))
	end },
	{ 6.0, function()
		flow.proceed(S.field:bomb({ x = 2, y = 2 }))
	end },
	{ 8.5, fill_and_finish },
	{ 10.5, tap_groups },
}

function M.run()
	for _, step in ipairs(STEPS) do
		T.wait(step[1], function()
			print(string.format("DEMO %.1f", step[1]))
			step[2]()
		end)
	end
end

return M
