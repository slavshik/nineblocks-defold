-- Power-ups: the dot (a one-block shape), the bomb (clears a 3x3 square) and the shuffle.

local T = require("main.tween")
local board = require("main.board")
local S = require("main.game.state")
local audio = require("main.game.audio")
local flow = require("main.game.flow")
local highlight = require("main.game.highlight")
local layout = require("main.game.layout")
local util = require("main.game.util")

local E = T.ease
local G, PU = S.G, S.PU

local M = {}

local DOT_BONUS_CHANCE = 0.5

local function use(type)
	PU[type] = PU[type] - 1
	S.save_powerups()
end

--- Drops a dot on cell `pos`; a dot that clears nothing may leave a bonus behind.
function M.dot_at(pos)
	local shape = board.new_shape(board.TEMPLATES.DOT, pos)
	local info = S.field:drop(shape)
	PU.selected = nil
	if not flow.proceed(info) then
		return false
	end
	use("dot")
	audio.play("magic_square")
	if #info.erased == 0 and util.chance(DOT_BONUS_CHANCE) then
		flow.random_bonus(shape.position)
	end
	return true
end

--- Blows up the 3x3 square around cell `pos`.
function M.bomb_at(pos)
	PU.selected = nil
	if not S.field:inside(pos) then
		return
	end
	G.busy = true
	use("bomb")
	S.bomb_mark = pos
	highlight.set_shaking(highlight.bomb_cells(pos))
	audio.play("bomb_explosion")
	local x, y = layout.cell_center(pos)
	local icon = { img = "bomb", x = x, y = y, size = 90, scale = 1.5, alpha = 1 }
	S.flyers[#S.flyers + 1] = icon
	T.to(icon, { scale = 1 }, { d = 0.45, ease = E.elastic_out(0.3), done = function()
		util.remove_value(S.flyers, icon)
		S.bomb_mark = nil
		flow.proceed(S.field:bomb(pos))
		G.busy = false
	end })
end

--- A tap on a power-up button: shuffle acts at once, dot and bomb toggle selection.
function M.select(type)
	local btn = S.button_of(type)
	if PU[type] < 1 then
		T.kill(btn)
		T.to(btn, { dx = 8 }, { d = 0.05, done = function()
			T.to(btn, { dx = 0 }, { d = 0.4, ease = E.elastic_out(0.2) })
		end })
		return
	end
	if type == "shuffle" then
		PU.selected = nil
		use("shuffle")
		audio.play("shuffle_shapes")
		flow.renew_shapes()
		return
	end
	PU.selected = PU.selected ~= type and type or nil
	if PU.selected == "bomb" then
		audio.play("bomb_click")
	end
end

return M
