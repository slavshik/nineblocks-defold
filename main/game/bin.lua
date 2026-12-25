-- The bin under the tray: drag a shape onto it (or tap it) to throw a shape away.

local T = require("main.tween")
local S = require("main.game.state")
local audio = require("main.game.audio")
local layout = require("main.game.layout")

local E = T.ease
local BIN_X, BIN_BOTTOM, BIN_SCALE = layout.BIN_X, layout.BIN_BOTTOM, layout.BIN_SCALE
local bin = S.bin

local M = {}

--- Size of the bin image in stage pixels at scale 1.
M.W, M.H = 97.6, 113.4

--- Where thrown-away pieces fly to: the bin's mouth.
function M.target()
	return { x = BIN_X, y = BIN_BOTTOM - M.H * bin.scale * 0.5 - bin.lift }
end

function M.over(p)
	if S.G.remove_count < 1 then
		return false
	end
	local w = M.W * BIN_SCALE * 3
	local h = M.H * BIN_SCALE * 2.6
	local cy = BIN_BOTTOM - M.H * BIN_SCALE * 0.5
	return math.abs(p.x - BIN_X) < w / 2 and math.abs(p.y - cy) < h / 2
end

function M.open()
	if bin.open then
		return
	end
	bin.open = true
	T.kill(bin)
	audio.play("bin_open")
	T.to(bin, { lift = 70, scale = BIN_SCALE * 1.8, cap = -math.pi / 4, alpha = 1 }, { d = 0.3, ease = E.sine_out })
end

function M.close()
	if not bin.open then
		return
	end
	bin.open = false
	T.kill(bin)
	local alpha = S.G.remove_count > 0 and 1 or 0
	T.to(bin, { lift = 0, scale = BIN_SCALE, cap = 0, alpha = alpha }, { d = 0.3, ease = E.sine_out })
end

--- Shows the bin while a removal is left, hides it otherwise.
function M.refresh()
	if bin.open then
		return
	end
	local alpha = (S.G.remove_count > 0 and not S.G.over and not S.G.finishing) and 1 or 0
	if bin.alpha ~= alpha then
		T.to(bin, { alpha = alpha }, { d = 0.3 })
	end
end

--- A hop that says "nothing to throw away".
function M.nudge()
	T.kill(bin)
	T.to(bin, { dy = -15 }, { d = 0.1, ease = E.sine_out, done = function()
		T.to(bin, { dy = 0 }, { d = 0.1, ease = E.sine_in })
	end })
end

function M.reset()
	T.kill(bin)
	bin.lift, bin.scale, bin.cap, bin.open, bin.dy, bin.alpha = 0, BIN_SCALE, 0, false, 0, 0
end

return M
