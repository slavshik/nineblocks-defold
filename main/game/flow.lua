-- Game flow (GameModel): shapes on offer, drops, scoring, bonuses, the bin, the finish-up and game over.

local T = require("main.tween")
local board = require("main.board")
local S = require("main.game.state")
local audio = require("main.game.audio")
local bin = require("main.game.bin")
local drag = require("main.game.drag")
local effects2d = require("main.game.effects2d")
local effects3d = require("main.game.effects3d")
local finish = require("main.game.finish")
local highlight = require("main.game.highlight")
local layout = require("main.game.layout")
local overlay = require("main.game.overlay")
local store = require("main.game.store")
local tray = require("main.game.tray")
local util = require("main.game.util")

local E = T.ease
local FULL = layout.FULL
local G, field = S.G, S.field

local M = {}

local BONUS_CHANCE = 0.05
local MOVES_PER_REMOVAL = 10
local NO_MOVES_PAUSE = 0.35 -- after the last drop, before the tray goes away
local TRAY_FADE = 0.5
local END_PAUSE = 0.6 -- before the blocks left on the board fall
local BREAK_SOUNDS = { "shape_breaks_1", "shape_breaks_2", "shape_breaks_3" }
local COMBO_SOUNDS = { "combo_1", "combo_2", "combo_3" }

--- Three new shapes, at least one of which fits (up to nine tries).
local function generate_shapes()
	for _ = 1, 9 do
		G.shapes = { board.random_shape(), board.random_shape(), board.random_shape() }
		for _, s in ipairs(G.shapes) do
			if field:place_for(s) then
				return
			end
		end
	end
end

--- Works out which shapes fit; when only one spot is left for the only fitting shape, hints it.
function M.update_available()
	G.available = util.filter(G.shapes, function(s)
		return field:place_for(s) ~= nil
	end)
	if #G.available == 1 then
		local spots = field:positions_for(G.available[1])
		if #spots == 1 then
			highlight.show_contour(G.available[1].bits, spots[1], true)
		end
	end
end

local function update_shapes()
	if #G.shapes == 0 then
		generate_shapes()
	end
	M.update_available()
	tray.refill()
end

local function check_game_over()
	if #G.available == 0 and not G.over and not G.finishing then
		M.no_moves()
	end
end

local function add_score(value)
	G.score = G.score + value
	if not G.best_beaten and G.best > 0 and G.score > G.best then
		G.best_beaten = true
		effects2d.burst_confetti()
	end
end

--- Puts a bonus on cell `at` (or a random free cell); returns false when there is no room.
function M.random_bonus(at, type)
	local pos = at or util.pick(field:positions_with_mask(1))
	if not pos then
		return false
	end
	type = type or util.pick({ "bomb", "shuffle", "dot" })
	field.bits[pos.x][pos.y] = type
	local b = { type = type, scale = 0 }
	S.bonuses[pos.x][pos.y] = b
	T.to(b, { scale = 1 }, { d = 0.4, ease = E.back_out })
	audio.play("bonus_appeared")
	return true
end

--- View side of a drop: place the blocks, clear lines, pop the score, play a sound.
local function show_drop(info)
	highlight.clear()
	for _, p in ipairs(info.remaining) do
		-- placed blocks appear at full size, without the demo's pop-in
		S.cells[p.x][p.y] = S.new_cell(p, info.shape.color)
	end
	local cleared = #info.erased > 0
	if cleared then
		effects3d.animate_match(info)
	end
	if info.score and info.score > 0 then
		local b = info.bounds
		local center = { x = FULL / 2 + (b.minx + b.maxx) * FULL / 2, y = FULL / 2 + (b.miny + b.maxy) * FULL / 2 }
		effects2d.popup_score(center, info)
	end

	if not cleared then
		audio.play("shape_place")
	elseif not info.bomb then
		local combo = effects2d.combo(info)
		if combo > 1 then
			audio.play(COMBO_SOUNDS[math.min(combo, 4) - 1])
		else
			audio.play(util.pick(BREAK_SOUNDS))
		end
	end
end

--- Scores a drop (from field:drop or field:bomb) and moves the game on. False when nothing dropped.
function M.proceed(info)
	if not info then
		return false
	end
	local has_match = #info.erased > 0 or info.bomb
	if has_match then
		G.matches = G.matches + 1
		G.in_row = G.in_row + 1
	else
		G.in_row = 0
	end
	if ((has_match and G.matches % 3 == 0) or G.in_row > 1) and util.chance(BONUS_CHANCE) then
		M.random_bonus(nil, util.pick({ "bomb", "dot" }))
	end
	info.matches_in_row = G.in_row
	local in_row = G.in_row > 0 and G.in_row or 1
	local multiplier = (info.bomb and 2 or 1) + (info.squares + info.lines) * in_row
	info.score = multiplier * (#info.erased + #info.remaining)
	add_score(info.score)
	show_drop(info)

	local idx = info.shape and util.index_of(G.shapes, info.shape)
	if idx then
		table.remove(G.shapes, idx)
		G.moves = G.moves + 1
	end
	if G.moves % MOVES_PER_REMOVAL == 0 then
		G.remove_count = 1
	end
	bin.refresh()
	update_shapes()
	check_game_over()
	return true
end

function M.put_shape(shape)
	return M.proceed(field:drop(shape))
end

--- Throws `shape` away (the bin), using up the removal.
function M.remove_shape(shape)
	if not util.index_of(G.shapes, shape) then
		return false
	end
	util.remove_value(G.shapes, shape)
	G.remove_count = math.max(0, G.remove_count - 1)
	tray.remove_shape(shape)
	bin.refresh()
	update_shapes()
	check_game_over()
	return true
end

--- The shape a bin tap throws away: one that fits nowhere, else the last one left.
local function shape_for_removal()
	if #G.available < #G.shapes then
		for _, s in ipairs(G.shapes) do
			if not util.index_of(G.available, s) then
				return s
			end
		end
	end
	if #G.shapes > 1 and #G.available == 1 then
		return G.available[1]
	end
	if #G.shapes == 1 then
		return G.shapes[1]
	end
end

--- A tap on the bin throws away a shape, or hops when there is none to throw.
function M.bin_click()
	local shape = shape_for_removal()
	local v = shape and tray.resting_view(shape)
	if not v then
		bin.nudge()
		return
	end
	G.busy = true
	bin.open()
	v.state = "fly"
	T.wait(0.25, function()
		local t = bin.target()
		T.to(v, { x = t.x - 20, y = t.y - 40 }, { d = 0.3, ease = E.sine_out, done = function()
			audio.play("bin_disposes_shape")
			tray.dispose(v, bin.target())
			T.wait(0.35, function()
				bin.close()
				M.remove_shape(shape)
				G.busy = false
			end)
		end })
	end)
end

--- Three fresh shapes (the shuffle power-up).
function M.renew_shapes()
	highlight.drop_hint()
	generate_shapes()
	M.update_available()
	tray.refill()
	check_game_over()
end

function M.new_game()
	S.reset_round()
	effects3d.reset()
	local tf = S.field_tf
	T.kill(tf)
	T.to(tf, { alpha = 1, dy = 0 }, { d = 0.5, ease = E.back_out, from = { alpha = 0, dy = -40 } })
	bin.reset()
	G.playing = true
	bin.refresh()
	G.shapes = { board.random_shape(), board.random_shape(), board.random_shape() }
	M.update_available()
	tray.refill()
end

local function show_result()
	local is_best = G.score > G.best
	if is_best then
		G.best = G.score
		store.write({ best = G.best })
	end
	local o = S.overlay
	o.score, o.best, o.new_best = G.score, G.best, is_best and G.score > 0
	overlay.show("gameover")
end

--- The blocks left on the board fall off, then the result shows.
local function game_over()
	G.over = true
	T.wait(END_PAUSE, function()
		audio.play("end_game")
		effects3d.drop_all(show_result)
	end)
end

--- No shape fits: the tray and the bin go away, and the finish-up starts if there is
--- a colour group to clear.
function M.no_moves()
	G.finishing = true
	S.PU.selected = nil
	drag.cancel()
	highlight.clear()
	T.wait(NO_MOVES_PAUSE, function()
		audio.play("no_moves_shaking")
		for _, v in ipairs(S.tray_views) do
			T.to(v, { alpha = 0 }, { d = 0.5 })
		end
		T.to(S.bin, { alpha = 0 }, { d = 0.4 })
		if finish.find_group() then
			T.wait(TRAY_FADE, function()
				finish.start({ score = add_score, done = game_over })
			end)
		else
			game_over()
		end
	end)
end

--- The score counter catches up with the score.
function M.update(dt)
	G.shown_score = G.shown_score + (G.score - G.shown_score) * math.min(1, dt * 10)
	if math.abs(G.score - G.shown_score) < 0.5 then
		G.shown_score = G.score
	end
end

return M
