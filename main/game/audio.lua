-- Sound effects, music and the looping shake sound.

local T = require("main.tween")
local store = require("main.game.store")

local M = {}

local H_MASTER = hash("master")
local SHAKE_URL = "/sounds#light_hint_shaking"
local TICK_GAP = 0.05

local muted = store.get("muted") == true
local music = false
local shake = nil -- the playing shake loop: { gain }
local fading = nil -- the loop whose gain update() applies (also while it fades out)
local tick_ts = 0

local function apply_mute()
	sound.set_group_gain(H_MASTER, muted and 0 or 1)
end

function M.init()
	apply_mute()
end

function M.is_muted()
	return muted
end

function M.play(name)
	if not muted then
		sound.play("/sounds#" .. name)
	end
end

--- Starts the music on the first touch (browsers allow audio only after one).
function M.unlock()
	if not music then
		music = true
		sound.play("/sounds#music")
	end
end

function M.toggle()
	muted = not muted
	store.write({ muted = muted })
	apply_mute()
	if not muted then
		M.unlock()
	end
end

function M.stop_shake()
	local s = shake
	if not s then
		return
	end
	shake = nil
	T.kill(s)
	T.to(s, { gain = 0 }, { d = 0.3, done = function()
		sound.stop(SHAKE_URL)
	end })
	s.stopping = true
end

function M.start_shake()
	if shake or muted then
		return
	end
	local s = { gain = 0 }
	shake = s
	local function loop()
		if shake == s then
			sound.play(SHAKE_URL, { gain = s.gain }, loop)
		end
	end
	sound.stop(SHAKE_URL)
	loop()
	T.to(s, { gain = 1 }, { d = 0.5 })
	fading = s
end

--- A short tick when the highlight moves; it also ends the shake sound.
function M.tick()
	local now = socket and socket.gettime() or os.clock()
	if now - tick_ts < TICK_GAP then
		return
	end
	tick_ts = now
	M.stop_shake()
	M.play("light_tick")
end

function M.update()
	local s = fading
	if s then
		sound.set_gain(SHAKE_URL, s.gain)
		if s.stopping and s.gain <= 0 then
			fading = nil
		end
	end
end

return M
