-- Stage layout in the demo's coordinates: y-down from the top-left of the 560x1000 stage.
-- Values match nineblocks/demo/game.js so they can be checked against it.

local R = require("main.render2d")
local board = require("main.board")

local M = {}

M.W, M.H = 560, 1000
M.N = board.N
M.SIZE, M.SPACE = 54, 1
M.FULL = M.SIZE + M.SPACE
M.FIELD_W = M.N * M.FULL - M.SPACE
M.FX = (M.W - M.FIELD_W) / 2
M.FY = 205

M.TRAY_SCALE = 0.75
M.TRAY_Y = M.FY + M.FIELD_W + 14
M.TRAY_H = 180
M.SLOT_W = M.SIZE * 9 / 3
M.SLOT_X0 = (M.W - M.SIZE * 9) / 2

M.PU_Y = 138
M.BIN_X = M.W / 2
M.BIN_BOTTOM = M.H - 18
M.BIN_SCALE = 0.45
M.MUTE = { x = M.W - 14 - 23, y = 14 + 23, r = 23 }

--- A dragged bomb sits this far above the finger.
M.BOMB_OFFSET_Y = 56

M.C = {
	bg1 = R.rgb("#424c79"), bg2 = R.rgb("#32385a"), screen = R.rgb("#1e2038"), explode = R.rgb("#f5cb5c"),
	white = R.rgb("#ffffff"), gold = R.rgb("#f9e15f"), yellow = R.rgb("#fde23d"), combo = R.rgb("#f8e71c"),
	lilac = R.rgb("#8195ff"), text2 = R.rgb("#c7cbe8"), mute = R.rgb("#333957"),
}

M.CONFETTI = {}
for i, c in ipairs({ "#f555bb", "#ffa338", "#1d9ffe", "#fde23d", "#00cf48", "#a954f3", "#db4850", "#17d5b9" }) do
	M.CONFETTI[i] = R.rgb(c)
end

--- Columns and rows of a shape's bits.
function M.shape_size(bits)
	return #bits, #bits[1]
end

function M.inside_field(p)
	return p.x >= M.FX and p.y >= M.FY and p.x < M.FX + M.FIELD_W and p.y < M.FY + M.FIELD_W
end

--- The board cell under a stage point, `offset_y` pixels lower.
function M.grid_at(p, offset_y)
	return { x = math.floor((p.x - M.FX) / M.FULL), y = math.floor((p.y - (offset_y or 0) - M.FY) / M.FULL) }
end

--- Stage centre of a board cell.
function M.cell_center(p)
	return M.FX + p.x * M.FULL + M.SIZE / 2, M.FY + p.y * M.FULL + M.SIZE / 2
end

--- Top-left of a shape resting in tray slot `slot` (0..2).
function M.slot_pos(shape, slot)
	local bw, bh = M.shape_size(shape.bits)
	local w = (bw * M.FULL - M.SPACE) * M.TRAY_SCALE
	local h = (bh * M.FULL - M.SPACE) * M.TRAY_SCALE
	return { x = M.SLOT_X0 + slot * M.SLOT_W + (M.SLOT_W - w) / 2, y = M.TRAY_Y + (M.TRAY_H - h) / 2 }
end

--- Board-space centre of a point given in board pixels (from the board's top-left corner).
function M.px_to_board(px, py)
	return (px + M.SPACE / 2) / M.FULL - M.N / 2, (py + M.SPACE / 2) / M.FULL - M.N / 2
end

function M.in_rect(p, r)
	return math.abs(p.x - r.x) < r.w / 2 and math.abs(p.y - r.y) < r.h / 2
end

return M
