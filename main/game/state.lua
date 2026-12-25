-- Shared game and view state: the one stateful module the game modules read and write.
-- Tables that are never replaced can be cached in locals (S.G, S.cells, S.bin, ...); fields
-- that are reassigned (S.drag, S.contour, S.tray_views, ...) must be read through S.

local board = require("main.board")
local layout = require("main.game.layout")
local store = require("main.game.store")
local util = require("main.game.util")

local N = layout.N

local M = {}

M.field = board.new_field()

--- Game model: score, streaks and the shapes on offer.
M.G = {
	playing = false, over = false, busy = false, finishing = false,
	score = 0, shown_score = 0, best = store.number("best", 0), best_beaten = false,
	matches = 0, in_row = 0, moves = 0, remove_count = 1,
	shapes = {}, available = {},
}

--- Power-up counts and the selected one.
M.PU = {
	dot = store.number("dot", 3), bomb = store.number("bomb", 3), shuffle = store.number("shuffle", 3),
	selected = nil,
}

-- board views, indexed [col][row] from 0
M.cells, M.bonuses = {}, {}
for x = 0, N - 1 do
	M.cells[x], M.bonuses[x] = {}, {}
end

M.field_tf = { dy = 0, alpha = 1 } -- the board's slide and fade
M.bin = { lift = 0, scale = layout.BIN_SCALE, cap = 0, alpha = 0, open = false, dy = 0 }
M.overlay = { kind = "start", alpha = 1, btn = 1, score = 0, best = 0, new_best = false }

M.buttons = {
	{ type = "dot", icon = "powerup_ico_block", x = layout.W / 2 - 100 },
	{ type = "bomb", icon = "powerup_ico_bomb", x = layout.W / 2 },
	{ type = "shuffle", icon = "powerup_ico_replace", x = layout.W / 2 + 100 },
}
for _, b in ipairs(M.buttons) do
	util.assign(b, { y = layout.PU_Y, scale = 1, badge = 1, dx = 0 })
end

M.finish = { alpha = 0, ready = false } -- the finish-up's hint, and whether it takes taps

M.flyers = {} -- icons flying across the stage
M.confetti = {}
M.debris = {} -- pieces of a shape thrown into the bin
M.popups = {} -- score popups
M.tray_views = {}
M.shaking_cells = {}
M.contour = nil -- placement contour under a dragged shape (or the hint)
M.bomb_mark = nil -- cell a bomb is aimed at
M.drag = nil -- the current pointer gesture
M.last_highlight = "" -- key of the last highlighted drop, so it is computed once per cell
M.time = 0
M.touch_lift = layout.SIZE -- how far a dragged shape rises above the finger

function M.button_of(type)
	for _, b in ipairs(M.buttons) do
		if b.type == type then
			return b
		end
	end
end

function M.save_powerups()
	store.write({ dot = M.PU.dot, bomb = M.PU.bomb, shuffle = M.PU.shuffle })
end

--- Clears the board and per-round views for a new game.
function M.reset_round()
	M.field:reset()
	for x = 0, N - 1 do
		M.cells[x], M.bonuses[x] = {}, {}
	end
	M.debris, M.popups, M.tray_views, M.shaking_cells = {}, {}, {}, {}
	M.contour, M.bomb_mark = nil, nil
	util.assign(M.G, { over = false, busy = false, finishing = false, score = 0, shown_score = 0, best_beaten = false })
	util.assign(M.G, { matches = 0, in_row = 0, moves = 0, remove_count = 1, shapes = {}, available = {} })
	util.assign(M.finish, { alpha = 0, ready = false })
	M.PU.selected = nil
end

--- A placed block's view.
function M.new_cell(p, color)
	return {
		x = p.x * layout.FULL, y = p.y * layout.FULL, color = color,
		scale = 1, rot = 0, alpha = 1, grey = 0, shaking = false,
	}
end

return M
