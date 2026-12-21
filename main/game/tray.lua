-- The three shapes on offer below the board (ShapeView): refill, fly back, break apart.

local T = require("main.tween")
local board = require("main.board")
local S = require("main.game.state")
local audio = require("main.game.audio")
local layout = require("main.game.layout")
local util = require("main.game.util")

local E = T.ease
local FULL, SIZE, FX, FY = layout.FULL, layout.SIZE, layout.FX, layout.FY

local M = {}

local function has_view(shape)
	for _, v in ipairs(S.tray_views) do
		if v.shape == shape then
			return true
		end
	end
	return false
end

--- A view for a shape that is not in the tray (the dragged dot power-up).
function M.new_view(shape, x, y, o)
	return util.assign({ shape = shape, slot = 1, x = x, y = y, scale = 1, lift = 0, alpha = 1, pop = 1, en = 1 }, o)
end

--- Rebuilds the views when new shapes arrived and dims those that fit nowhere.
function M.refill()
	local fresh = false
	for _, s in ipairs(S.G.shapes) do
		if not has_view(s) then
			fresh = true
		end
	end
	if fresh then
		S.tray_views = {}
		for i, shape in ipairs(S.G.shapes) do
			local slot = i - 1
			local p = layout.slot_pos(shape, slot)
			local v = M.new_view(shape, p.x, p.y, { slot = slot, scale = layout.TRAY_SCALE, pop = 0, state = "tray" })
			T.to(v, { pop = 1 }, { d = 0.35, delay = 0.05 + slot * 0.07, ease = E.back_out })
			S.tray_views[i] = v
		end
	end
	for _, v in ipairs(S.tray_views) do
		local en = util.index_of(S.G.available, v.shape) and 1 or 0.3
		if v.en ~= en then
			T.to(v, { en = en }, { d = 0.2 })
		end
	end
end

function M.remove_view(v)
	S.tray_views = util.filter(S.tray_views, function(t)
		return t ~= v
	end)
end

function M.remove_shape(shape)
	S.tray_views = util.filter(S.tray_views, function(v)
		return v.shape ~= shape
	end)
end

--- The tray view of `shape` while it rests in its slot.
function M.resting_view(shape)
	for _, v in ipairs(S.tray_views) do
		if v.shape == shape and v.state == "tray" then
			return v
		end
	end
end

--- Sends a dropped-off shape back to its slot.
function M.fly_back(v)
	audio.play("shape_fly_back")
	audio.stop_shake()
	v.shape.position = { x = 0, y = 0 }
	v.lean = nil
	local p = layout.slot_pos(v.shape, v.slot)
	-- keep the drag height and lift scale, and lower them on the way, so the shape passes over the
	-- board and shrinks into its slot instead of dropping into the board and sliding through it
	v.fly_hf = v.state == "drag" and math.min(1, v.lift / S.touch_lift) or 0
	T.kill(v)
	v.state = "fly"
	T.to(v, { fly_hf = 0 }, { d = 0.3, ease = E.sine_in })
	T.to(v, { x = p.x, y = p.y, scale = layout.TRAY_SCALE, lift = 0 }, { d = 0.3, ease = E.sine_out, done = function()
		if v.state == "fly" then
			v.state = "tray"
		end
	end })
end

local function remove_group(group)
	S.debris = util.filter(S.debris, function(d)
		return d.group ~= group
	end)
end

--- Breaks a shape into pieces that fly to `target` and vanish (ShapeView.dispose).
function M.dispose(v, target)
	local group = { dy = 0, alpha = 1 }
	board.each_bit(v.shape.bits, function(i, j)
		local c = {
			x = v.x + i * FULL * v.scale - FX, y = v.y + j * FULL * v.scale - v.lift - FY,
			color = v.shape.color, scale = v.scale, rot = 0, alpha = 1,
		}
		local to = {
			x = target.x - FX - SIZE / 2, y = target.y - FY - SIZE / 2, rot = (math.random() - 0.5) * math.pi * 3, scale = 0,
		}
		T.to(c, to, { d = 0.45, delay = math.random() * 0.2 })
		S.debris[#S.debris + 1] = { c = c, group = group }
	end)
	v.state = "gone"
	T.to(group, { alpha = 0 }, { d = 0.3, delay = 0.35, done = function()
		remove_group(group)
	end })
end

return M
