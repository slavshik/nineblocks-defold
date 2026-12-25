-- Pointer input: taps and drags on buttons, tray shapes, power-ups, the bin and the overlay.
-- One gesture at a time lives in S.drag, with a kind:
--   overlay  the overlay's button is held
--   button   a power-up button is held (dragging off it picks up a dot or bomb)
--   power    a selected power-up is pressed on the board (a tap uses it, a drag picks it up)
--   bomb     a bomb is dragged over the board
--   shape    a shape (or a dot) is dragged
--   group    a colour group is pressed in the finish-up (a tap clears it)

local T = require("main.tween")
local board = require("main.board")
local S = require("main.game.state")
local audio = require("main.game.audio")
local bin = require("main.game.bin")
local drag = require("main.game.drag")
local finish = require("main.game.finish")
local flow = require("main.game.flow")
local highlight = require("main.game.highlight")
local layout = require("main.game.layout")
local overlay = require("main.game.overlay")
local powerups = require("main.game.powerups")
local tray = require("main.game.tray")
local util = require("main.game.util")

local E = T.ease
local W, H = layout.W, layout.H
local G, PU = S.G, S.PU
local hypot = util.hypot

local M = {}

local H_TOUCH = hash("touch")
local BUTTON_RADIUS = 46
local BUTTON_RELEASE_RADIUS = 60
local DRAG_THRESHOLD = 12

--- Window pixels to stage coordinates under the fixed-fit projection (centred, letterboxed).
local function to_stage(action)
	local ww, wh = window.get_size()
	local s = math.min(ww / W, wh / H)
	local ox, oy = (ww - W * s) / 2, (wh - H * s) / 2
	return { x = (action.screen_x - ox) / s, y = H - (action.screen_y - oy) / s }
end

--- Touch screens lift a dragged shape higher, so the finger does not hide it.
function M.init()
	local system = sys.get_sys_info().system_name
	local touch = system == "Android" or system == "iPhone OS"
	if system == "HTML5" and html5 then
		touch = html5.run("'ontouchstart' in window") == "true"
	end
	if touch then
		S.touch_lift = layout.SIZE * 2
	end
end

local function in_tray_slot(v, p)
	local x0 = layout.SLOT_X0 + v.slot * layout.SLOT_W
	return p.x >= x0 and p.x < x0 + layout.SLOT_W and p.y >= layout.TRAY_Y - 10 and p.y < layout.TRAY_Y + layout.TRAY_H
end

local function press_button(b, p)
	S.drag = { kind = "button", btn = b, start = p }
	T.kill(b)
	T.to(b, { scale = 0.9 }, { d = 0.1 })
end

function M.pointer_down(p)
	audio.unlock()
	local mute = layout.MUTE
	if hypot(p.x - mute.x, p.y - mute.y) < mute.r + 6 then
		audio.toggle()
		return
	end
	if S.overlay.kind then
		if S.overlay.alpha > 0.9 and layout.in_rect(p, overlay.button()) then
			S.drag = { kind = "overlay" }
			overlay.press()
		end
		return
	end
	if not G.playing or G.over or G.busy or S.drag then
		return
	end
	if G.finishing then
		finish.press(p)
		return
	end

	for _, b in ipairs(S.buttons) do
		if hypot(p.x - b.x, p.y - b.y) < BUTTON_RADIUS then
			press_button(b, p)
			return
		end
	end
	for _, v in ipairs(S.tray_views) do
		if v.state == "tray" and in_tray_slot(v, p) then
			PU.selected = nil
			drag.start_shape(v, p)
			return
		end
	end
	if S.bin.alpha > 0.5 and bin.over(p) and not PU.selected then
		flow.bin_click()
		return
	end
	if PU.selected and layout.inside_field(p) then
		S.drag = { kind = "power", type = PU.selected, start = p, moved = false }
		return
	end
	PU.selected = nil
end

--- A power-up picked up from the board or its button: a dot becomes a held shape, a bomb an icon.
local function pick_up_power(d, p)
	if d.type == "dot" then
		local v = tray.new_view(board.new_shape(board.TEMPLATES.DOT), p.x, p.y, { scale = 0.6, state = "drag" })
		drag.start_shape(v, p, true)
		return
	end
	d.kind = "bomb"
	d.icon = { img = "bomb", x = p.x, y = p.y, size = 80, scale = 1, alpha = 0 }
	S.flyers[#S.flyers + 1] = d.icon
	T.to(d.icon, { alpha = 1 }, { d = 0.2 })
end

function M.pointer_move(p)
	local d = S.drag
	if not d then
		return
	end
	if d.kind == "button" then
		local btn = d.btn
		local can_drag = (btn.type == "bomb" or btn.type == "dot") and PU[btn.type] > 0
		if not (can_drag and hypot(p.x - d.start.x, p.y - d.start.y) > DRAG_THRESHOLD) then
			return
		end
		T.to(btn, { scale = 1 }, { d = 0.15 })
		PU.selected = btn.type
		d = { kind = "power", type = btn.type, start = d.start, moved = false }
		S.drag = d
	end
	if d.kind == "power" then
		if not d.moved and hypot(p.x - d.start.x, p.y - d.start.y) < DRAG_THRESHOLD then
			return
		end
		d.moved = true
		pick_up_power(d, p)
		if d.type == "dot" then
			return
		end
	end
	if d.kind == "bomb" then
		d.icon.x = p.x
		d.icon.y = p.y - layout.BOMB_OFFSET_Y
		d.p = p
	elseif d.kind == "shape" then
		drag.move_shape(p)
	end
end

local function release_shape(d, p)
	local v = d.v
	if d.dot then
		highlight.hide()
		v.state = "gone"
		powerups.dot_at(v.shape.position)
		return
	end
	if bin.over(p) then
		bin.close()
		audio.play("bin_disposes_shape")
		tray.dispose(v, p)
		highlight.hide()
		flow.remove_shape(v.shape)
		return
	end
	bin.close()
	if flow.put_shape(v.shape) then
		v.state = "gone"
		tray.remove_view(v)
	else
		highlight.hide()
		tray.fly_back(v)
	end
end

function M.pointer_up(p)
	if not S.drag then
		return
	end
	drag.update()
	local d = S.drag
	S.drag = nil
	audio.stop_shake()
	S.last_highlight = ""
	if d.kind == "overlay" then
		overlay.release()
		if layout.in_rect(p, overlay.button()) then
			overlay.hide()
			flow.new_game()
		end
	elseif d.kind == "button" then
		T.to(d.btn, { scale = 1 }, { d = 0.15, ease = E.back_out })
		if hypot(p.x - d.btn.x, p.y - d.btn.y) < BUTTON_RELEASE_RADIUS then
			powerups.select(d.btn.type)
		end
	elseif d.kind == "power" then
		-- a tap on the board with a power-up selected
		if d.type == "bomb" then
			powerups.bomb_at(layout.grid_at(p))
		else
			powerups.dot_at(layout.grid_at(p))
		end
	elseif d.kind == "bomb" then
		util.remove_value(S.flyers, d.icon)
		highlight.hide()
		local pos = layout.grid_at(p, layout.BOMB_OFFSET_Y)
		if S.field:inside(pos) then
			powerups.bomb_at(pos)
		else
			PU.selected = nil
		end
	elseif d.kind == "shape" then
		release_shape(d, p)
	elseif d.kind == "group" then
		finish.release(d.group, p)
	end
end

function M.on_input(action_id, action)
	if action_id ~= nil and action_id ~= H_TOUCH then
		return
	end
	if action.screen_x == nil then
		return
	end
	local p = to_stage(action)
	if action_id == H_TOUCH and action.pressed then
		M.pointer_down(p)
	elseif action_id == H_TOUCH and action.released then
		M.pointer_move(p)
		M.pointer_up(p)
	else
		M.pointer_move(p)
	end
end

return M
