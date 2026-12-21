-- The start screen and the game-over screen.

local T = require("main.tween")
local S = require("main.game.state")
local layout = require("main.game.layout")

local overlay = S.overlay

local M = {}

local FADE = 0.35

local START_BUTTON = { x = layout.W / 2, y = 720, w = 200, h = 76, text = "Play" }
local AGAIN_BUTTON = { x = layout.W / 2, y = 690, w = 280, h = 76, text = "Play again" }

function M.button()
	return overlay.kind == "start" and START_BUTTON or AGAIN_BUTTON
end

function M.show(kind)
	overlay.kind = kind
	overlay.btn = 1
	T.kill(overlay)
	T.to(overlay, { alpha = 1 }, { d = FADE })
end

function M.hide()
	T.kill(overlay)
	T.to(overlay, { alpha = 0 }, { d = FADE, done = function()
		overlay.kind = nil
	end })
end

function M.press()
	T.kill(overlay)
	T.to(overlay, { btn = 0.95 }, { d = 0.1 })
end

function M.release()
	T.to(overlay, { btn = 1 }, { d = 0.15, ease = T.ease.back_out })
end

return M
