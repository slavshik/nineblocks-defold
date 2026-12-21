-- Stage effects: score popups, bonus icons flying to their buttons, confetti.

local T = require("main.tween")
local S = require("main.game.state")
local audio = require("main.game.audio")
local layout = require("main.game.layout")
local util = require("main.game.util")

local E = T.ease
local C = layout.C
local rnd = math.random

local M = {}

local CONFETTI_COUNT = 90
local CONFETTI_GRAVITY = 1400
local CONFETTI_DRAG = 1.5

--- Combo size of a drop: cleared lines and squares times the streak.
function M.combo(info)
	return (info.lines + info.squares) * math.max(1, info.matches_in_row or 0)
end

--- Score popup rising from `center` (in board pixels).
function M.popup_score(center, info)
	local combo = M.combo(info)
	local in_row = info.matches_in_row or 0
	local pop = { x = layout.FX + center.x, y = layout.FY + center.y, text = tostring(info.score), scale = 0, alpha = 1 }
	if combo > 1 or info.bomb then
		pop.sub = info.bomb and "BOOM" or ("COMBO x" .. combo)
		pop.sub_color = in_row > 1 and C.combo or C.white
		pop.sub_scale = info.bomb and 2 or (in_row > 1 and 1.5 or 1)
	end
	S.popups[#S.popups + 1] = pop
	local s = util.clamp(info.score / 99, 1, 3)
	T.to(pop, { scale = s }, { d = 0.5, ease = E.back_out })
	T.to(pop, { y = pop.y - 100 }, { d = 0.5 })
	T.to(pop, { alpha = 0 }, { d = 0.5, delay = 0.5, done = function()
		util.remove_value(S.popups, pop)
	end })
end

function M.pop_badge(btn)
	T.kill(btn)
	T.to(btn, { badge = 1 }, { d = 0.3, ease = E.sine_in, from = { badge = 1.4 } })
end

--- A bonus cleared at cell `p` flies to its power-up button and adds one.
function M.collect_bonus(p, type)
	local btn = S.button_of(type)
	local x, y = layout.cell_center(p)
	local f = { img = btn.icon, x = x, y = y, size = 44, scale = 1, alpha = 1 }
	S.flyers[#S.flyers + 1] = f
	audio.play("bonus_collected")
	T.to(f, { scale = 2 }, { d = 0.25, ease = E.sine_out })
	T.to(f, { scale = 1.4 }, { d = 0.25, delay = 0.25, ease = E.sine_in })
	T.to(f, { y = f.y - 100 }, { d = 0.05 })
	T.to(f, { x = btn.x, y = btn.y - 4 }, { d = 0.45, delay = 0.05, done = function()
		util.remove_value(S.flyers, f)
		S.PU[type] = S.PU[type] + 1
		S.save_powerups()
		M.pop_badge(btn)
	end })
end

function M.burst_confetti()
	for _ = 1, CONFETTI_COUNT do
		S.confetti[#S.confetti + 1] = {
			x = layout.W / 2 + (rnd() - 0.5) * 120, y = layout.FY - 20,
			vx = (rnd() - 0.5) * 900, vy = -300 - rnd() * 700,
			rot = rnd() * math.pi, vr = (rnd() - 0.5) * 12,
			w = 8 + rnd() * 8, h = 5 + rnd() * 5,
			color = util.pick(layout.CONFETTI), life = 2.6 + rnd(),
		}
	end
end

function M.update(dt)
	local confetti = S.confetti
	for i = #confetti, 1, -1 do
		local c = confetti[i]
		c.vy = c.vy + CONFETTI_GRAVITY * dt
		c.vx = c.vx * (1 - CONFETTI_DRAG * dt)
		c.x = c.x + c.vx * dt
		c.y = c.y + c.vy * dt
		c.rot = c.rot + c.vr * dt
		c.life = c.life - dt
		if c.life <= 0 or c.y > layout.H + 40 then
			table.remove(confetti, i)
		end
	end
end

return M
