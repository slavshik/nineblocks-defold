-- A shape held under the finger: it rises, follows the pointer, leans into its motion and
-- shows where it would land.

local T = require("main.tween")
local V = require("main.view3d")
local S = require("main.game.state")
local audio = require("main.game.audio")
local bin = require("main.game.bin")
local highlight = require("main.game.highlight")
local layout = require("main.game.layout")
local tray = require("main.game.tray")
local util = require("main.game.util")
local motion = require("assets.3d.defold.motion")

local E = T.ease
local FULL, SIZE, FX, FY = layout.FULL, layout.SIZE, layout.FX, layout.FY

local M = {}

--- How fast the lean follows the shape's velocity (per second).
local LEAN_SMOOTHING = 12
local LEAN_PER_SPEED = 0.03

--- Starts dragging tray view `v` from point `p`; a dot power-up is held by its corner.
function M.start_shape(v, p, dot_shape)
	v.prev_x, v.vel_x, v.vel_z, v.lean = nil, 0, 0, nil
	highlight.drop_hint()
	S.last_highlight = ""
	T.kill(v)
	v.state = "drag"
	v.pop = 1
	local off = dot_shape and { x = SIZE / 4, y = SIZE / 4 } or { x = p.x - v.x, y = p.y - v.y }
	S.drag = { kind = "shape", v = v, off = off, dot = dot_shape }
	T.to(v, { scale = 1 }, { d = 0.2, ease = E.back_out })
	T.to(v, { lift = S.touch_lift }, { d = 0.3, ease = E.sine_out })
	M.move_shape(p)
	M.update()
end

function M.move_shape(p)
	local drag = S.drag
	local v, off = drag.v, drag.off
	v.x = p.x - off.x
	v.y = p.y - off.y
	drag.p = p
	if not drag.dot then
		if bin.over(p) then
			bin.open()
		else
			bin.close()
		end
	end
end

--- Ends any gesture: a dragged shape flies back to the tray.
function M.cancel()
	local drag = S.drag
	if not drag then
		return
	end
	if drag.kind == "shape" and drag.v.state == "drag" then
		tray.fly_back(drag.v)
	elseif drag.kind == "group" then
		highlight.set_shaking({})
	end
	S.drag = nil
	bin.close()
	audio.stop_shake()
end

--- Recomputes the board position every frame while dragging: the lift animates under a still finger.
function M.update()
	local drag = S.drag
	if not drag then
		return
	end
	if drag.kind == "shape" then
		local v = drag.v
		local pos
		if drag.dot then
			pos = { x = math.floor((v.x + SIZE / 2 - FX) / FULL), y = math.floor((v.y - v.lift + SIZE / 2 - FY) / FULL) }
		else
			pos = { x = math.floor((v.x - FX) / FULL + 0.5), y = math.floor((v.y - v.lift - FY) / FULL + 0.5) }
		end
		v.shape.position = pos
		highlight.shape(v.shape)
	elseif drag.kind == "bomb" and drag.p then
		highlight.bomb(layout.grid_at(drag.p, layout.BOMB_OFFSET_Y))
	end
end

--- A dragged shape leans into its motion like a held object (from its smoothed velocity).
function M.update_lean(dt)
	local drag = S.drag
	if not (drag and drag.kind == "shape") or dt <= 0 then
		return
	end
	local v = drag.v
	local x, z = V.stage_to_board(v.x, v.y)
	if v.prev_x then
		local k = math.min(1, dt * LEAN_SMOOTHING)
		v.vel_x = v.vel_x + ((x - v.prev_x) / dt - v.vel_x) * k
		v.vel_z = v.vel_z + ((z - v.prev_z) / dt - v.vel_z) * k
		local lean = math.rad(motion.drag.lean_max_deg)
		local ax = util.clamp(v.vel_z * LEAN_PER_SPEED, -1, 1) * lean
		local az = util.clamp(-v.vel_x * LEAN_PER_SPEED, -1, 1) * lean
		v.lean = vmath.quat_rotation_x(ax) * vmath.quat_rotation_z(az)
	end
	v.prev_x, v.prev_z = x, z
end

return M
