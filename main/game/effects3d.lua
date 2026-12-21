-- 3D board effects. Cleared blocks become rigid bodies (fly.lua) that bounce on the board and
-- tumble off; bombs and combos shatter them into shards; the board shakes on clears. On game
-- over the blocks drop off gently. Tune values in source/3d/defold/motion.lua.

local T = require("main.tween")
local B3 = require("main.board3d")
local S = require("main.game.state")
local layout = require("main.game.layout")
local util = require("main.game.util")
local effects2d = require("main.game.effects2d")
local fly = require("assets.3d.defold.fly")
local motion = require("assets.3d.defold.motion")

local N, FULL = layout.N, layout.FULL
local rnd = math.random

local M = {}

M.BLOCK_Y = motion.layout.block_y
M.REST_DZ = motion.layout.rest_dz

--- The fly.lua world; made in init().
M.world = nil
--- Cleared blocks flashing white before they take off.
M.launching = {}

local shake = { a = 0, t0 = -10, ax = vmath.vector3(1, 0, 0) }

-- box of each mesh (half extents and centre, from the .glb bounds) for the rigid bodies
local BOXES = {
	block = { 0.49, 0.15, 0.49, 0, 0, 0 },
	block_chunk_0 = { 0.2894, 0.1468, 0.2747, 0.0123, -0.0559, 0.0542 },
	block_chunk_1 = { 0.2682, 0.0838, 0.2969, -0.1313, -0.0049, 0.1422 },
	block_chunk_2 = { 0.228, 0.15, 0.275, -0.0045, -0.0128, -0.0031 },
	block_chunk_3 = { 0.3372, 0.15, 0.2257, 0.006, -0.0522, -0.0002 },
	block_chunk_4 = { 0.295, 0.15, 0.2643, 0.0463, 0.0199, -0.0107 },
	block_chunk_5 = { 0.2799, 0.15, 0.326, -0.0422, -0.0112, 0.0392 },
	block_chunk_6 = { 0.2152, 0.0662, 0.2351, 0.0523, 0.0259, -0.0886 },
	block_chunk_7 = { 0.3284, 0.1447, 0.2339, 0.0141, 0.035, -0.0588 },
}

--- Palette index of a block colour (0..7 or "debris").
function M.palette(color)
	return color == "debris" and B3.PALETTE.debris or color
end

--- Height of what a falling body lands on: a block top, an empty slot, or nothing off the board.
function M.ground(x, z)
	if math.abs(x) > 4.6 or math.abs(z) > 4.6 then
		return -math.huge
	end
	local col = util.clamp(math.floor(x + 0.5) + 4, 0, N - 1)
	local row = util.clamp(math.floor(z + 0.5) + 4, 0, N - 1)
	return S.cells[col][row] and M.BLOCK_Y * 2 or 0
end

function M.init()
	M.world = fly.new(motion.physics, M.ground, nil)
end

function M.reset()
	M.world.bodies, M.launching = {}, {}
	shake.a = 0
end

--- Starts a board shake of `deg` degrees about a random horizontal axis.
local function kick(deg)
	local ax = vmath.vector3(rnd() * 2 - 1, 0, rnd() * 2 - 1)
	if vmath.length(ax) < 1e-3 then
		ax = vmath.vector3(1, 0, 0)
	end
	shake.a, shake.t0, shake.ax = deg, S.time, vmath.normalize(ax)
end

--- Position and rotation of the board game object: its slide-in and the decaying shake.
function M.board_transform()
	local K = motion.shake
	local el = S.time - shake.t0
	local decay = shake.a * math.exp(-K.damping * el)
	local rot = vmath.quat_axis_angle(shake.ax, math.rad(decay * math.sin(K.freq * el)))
	local y = -0.04 * decay * math.max(0, math.sin(K.freq * el))
	return vmath.vector3(0, y, S.field_tf.dy / FULL), rot
end

local function add_body(kind, color, pos, rot, v, w, life, grey, gravity)
	local b = BOXES[kind]
	local body = fly.add(M.world, {
		pos = pos, rot = rot, v = v, w = w, life = life, gravity = gravity,
		half = vmath.vector3(b[1], b[2], b[3]), center = vmath.vector3(b[4], b[5], b[6]),
	})
	body.kind, body.color, body.grey = kind, color, grey or 0
	return body
end

--- Breaks a flying block into its eight shards.
local function shatter(body)
	local bodies = M.world.bodies
	if not util.index_of(bodies, body) then
		return
	end
	util.remove_value(bodies, body)
	local K = motion.shatter
	for i = 0, 7 do
		local off = vmath.rotate(body.rot, motion.chunk_offsets[i + 1])
		local v = body.v + vmath.cross(body.w, off) + vmath.normalize(off) * K.radial_speed * (0.6 + rnd() * 0.8)
		add_body("block_chunk_" .. i, body.color, body.pos + off, body.rot, v, fly.tumble(v, K.spin[1], K.spin[2]),
			K.life * (0.85 + rnd() * 0.3), body.grey, body.gravity)
	end
end

--- Cleared block: flashes white after its stagger delay, then flies away from the line's centre.
local function launch_clear(color, p, origin, delay, shatter_it)
	M.launching[#M.launching + 1] = {
		color = color, x = p.x - 4, z = p.y - 4, t = 0, delay = delay, origin = origin, shatter = shatter_it,
	}
end

local function take_off(l)
	local K = motion.clear
	local dir = vmath.vector3(l.x - l.origin.x, 0, l.z - l.origin.z)
	if vmath.length(dir) < 1e-2 then
		dir = vmath.vector3(rnd() * 2 - 1, 0, rnd() * 1.2 - 0.2)
	end
	local v = vmath.normalize(dir) * util.range(K.v_out)
	v.y = util.range(K.v_up)
	v.z = v.z - K.v_hop * (0.5 + rnd())
	local body = add_body("block", l.color, vmath.vector3(l.x, M.BLOCK_Y, l.z), nil, v,
		fly.tumble(v, K.spin[1], K.spin[2]), K.life, 0, K.gravity)
	if l.shatter then
		T.wait(motion.shatter.at, function()
			shatter(body)
		end)
	end
end

--- Bomb: blocks blast away from a point under the board and shatter.
local function launch_bomb(color, p, origin)
	local K = motion.bomb
	local pos = vmath.vector3(p.x - 4, M.BLOCK_Y, p.y - 4)
	local dir = pos - origin
	local v = vmath.normalize(dir) * (K.power / (0.6 + vmath.length(dir) * 0.6))
	local body = add_body("block", color, pos, nil, v, fly.tumble(v, K.spin[1], K.spin[2]),
		motion.clear.life, 0, motion.clear.gravity)
	T.wait(0.05, function()
		shatter(body)
	end)
end

--- Clears the erased cells of a drop: collects their bonuses and launches their blocks.
function M.animate_match(info)
	local b = info.bounds
	local combo = effects2d.combo(info)
	local origin = vmath.vector3((b.minx + b.maxx) / 2 - 4, 0, (b.miny + b.maxy) / 2 - 4)
	local bomb_origin = vmath.vector3(origin.x, -0.6, origin.z)
	local gone = {}
	for _, p in ipairs(info.erased) do
		local bonus = S.bonuses[p.x][p.y]
		if bonus then
			S.bonuses[p.x][p.y] = nil
			effects2d.collect_bonus(p, bonus.type)
		end
		local c = S.cells[p.x][p.y]
		if c then
			S.cells[p.x][p.y] = nil
			T.kill(c)
			c.shaking = false
			gone[c] = true
		end
		if info.bomb then
			if c then
				launch_bomb(c.color, p, bomb_origin)
			end
		else
			-- blocks of the dropped shape that cleared at once were never placed: launch them too
			local color = c and c.color or (info.shape and info.shape.color)
			if color then
				local dist = math.sqrt((p.x - 4 - origin.x) ^ 2 + (p.y - 4 - origin.z) ^ 2)
				launch_clear(color, p, origin, dist * motion.clear.stagger_per_cell, combo > 1)
			end
		end
	end
	S.shaking_cells = util.filter(S.shaking_cells, function(c)
		return not gone[c]
	end)
	kick(info.bomb and motion.shake.bomb or motion.shake.clear)
end

--- Game over: the bottom rows let go first; each block drops gently down the screen.
--- Calls `done` once the last row has fallen.
function M.drop_all(done)
	local K = motion.game_over
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			local c = S.cells[x][y]
			if c then
				T.wait((N - 1 - y) * K.row_stagger, function()
					if S.cells[x][y] ~= c then
						return
					end
					S.cells[x][y], S.bonuses[x][y] = nil, nil
					local v = vmath.vector3((rnd() * 2 - 1) * K.v_side, util.range(K.v_up), 0)
					local w = vmath.vector3(rnd() * 2 - 1, rnd() * 2 - 1, rnd() * 2 - 1) * K.spin
					add_body("block", c.color, vmath.vector3(x - 4, M.BLOCK_Y, y - 4), nil, v, w, K.life, 0, K.gravity)
				end)
			end
		end
	end
	T.wait((N - 1) * K.row_stagger + K.hold, done)
end

function M.update(dt)
	local launching = M.launching
	for i = #launching, 1, -1 do
		local l = launching[i]
		l.t = l.t + dt
		if l.t >= l.delay + motion.clear.flash_time then
			table.remove(launching, i)
			take_off(l)
		end
	end
	local _, board_rot = M.board_transform()
	fly.step(M.world, dt, board_rot)
end

return M
