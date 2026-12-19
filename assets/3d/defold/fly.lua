-- fly.lua — tiny rigid-body sim for cleared blocks / chunks (Nine Blocks)
-- Same model as preview.html: box bodies, gravity, linear/angular drag, one contact per substep
-- (deepest corner vs a ground heightfield), restitution + Coulomb friction with proper inertia.
-- Pure Lua + vmath, no Defold physics engine needed. All positions are in BOARD space.
--
-- usage (in the board script):
--   local fly = require "assets.3d.defold.fly"
--   local motion = require "assets.3d.defold.motion"
--   self.world = fly.new(motion.physics, function(x, z) return ground_height(self, x, z) end,
--                        function(b, impulse) sound.play("#plastic_hit", { gain = math.min(1, impulse * 0.1) }) end)
--   local b = fly.add(self.world, { id = go_id, pos = p, rot = q, v = v, w = w, half = vmath.vector3(0.49, 0.15, 0.49), life = 1.6 })
--   -- in update():
--   fly.step(self.world, dt, board_rotation)  -- board_rotation (quat) only matters while the field is tilted
--   for _, b in ipairs(self.world.bodies) do go.set_position(b.pos, b.id); go.set_rotation(b.rot, b.id) end
--   for _, b in ipairs(self.world.dead) do go.delete(b.id) end

local M = {}

local UP = vmath.vector3(0, 1, 0)

function M.new(cfg, ground_fn, impact_fn)
	return { cfg = cfg, ground = ground_fn, on_impact = impact_fn, bodies = {}, dead = {} }
end

-- opts: id, pos, rot, v, w, half (half extents), center (box centre offset in local space, default 0), life,
--       gravity (board-space vector for this body; default: cfg.gravity straight down, turned with the board)
function M.add(world, o)
	local h = o.half
	local sx, sy, sz = 2 * h.x, 2 * h.y, 2 * h.z
	local k = 1 / 12
	local c0 = o.center or vmath.vector3()
	local corners = {}
	for i = 0, 7 do
		local x = (i % 2 == 1) and h.x or -h.x
		local y = (math.floor(i / 2) % 2 == 1) and h.y or -h.y
		local z = (math.floor(i / 4) % 2 == 1) and h.z or -h.z
		corners[#corners + 1] = vmath.vector3(x, y, z) + c0
	end
	local b = {
		id = o.id, pos = o.pos, rot = o.rot or vmath.quat(), v = o.v or vmath.vector3(), w = o.w or vmath.vector3(),
		corners = corners, age = 0, life = o.life or 2, gravity = o.gravity, last_hit = -1, alpha = 1, scale = 1,
		iinv = vmath.vector3(1 / (k * (sy * sy + sz * sz)), 1 / (k * (sx * sx + sz * sz)), 1 / (k * (sx * sx + sy * sy))),
	}
	world.bodies[#world.bodies + 1] = b
	return b
end

-- world-space inverse inertia * vec (unit mass)
local function inv_i(b, vec)
	local l = vmath.rotate(vmath.conj(b.rot), vec)
	l = vmath.vector3(l.x * b.iinv.x, l.y * b.iinv.y, l.z * b.iinv.z)
	return vmath.rotate(b.rot, l)
end

local function apply(b, r, imp)
	b.v = b.v + imp
	b.w = b.w + inv_i(b, vmath.cross(r, imp))
end

local function eff_mass(b, r, n)
	return 1 + vmath.dot(n, vmath.cross(inv_i(b, vmath.cross(r, n)), r))
end

-- tumble axis = up x travel direction (rolls the way it flies) scaled to [smin, smax] rad/s, plus noise
function M.tumble(v, smin, smax)
	local ax = vmath.cross(UP, vmath.vector3(v.x, 0, v.z))
	if vmath.length(ax) < 1e-3 then ax = vmath.vector3(1, 0, 0) end
	ax = vmath.normalize(ax) * (smin + math.random() * (smax - smin))
	return ax + vmath.vector3(math.random() * 4 - 2, math.random() * 6 - 3, math.random() * 4 - 2)
end

function M.step(world, dt, board_rot)
	local P = world.cfg
	local n_sub = P.substeps or 4
	local h = dt / n_sub
	local g = vmath.vector3(0, -P.gravity, 0)
	if board_rot then g = vmath.rotate(vmath.conj(board_rot), g) end
	local level = math.abs(g.x) + math.abs(g.z) < 0.02 * P.gravity -- sleeping only allowed on a level board
	world.dead = {}
	local alive = {}
	for _, b in ipairs(world.bodies) do
		b.age = b.age + dt
		local gb = b.gravity or g
		local level_b = level and not b.gravity
		if b.asleep and not level_b then b.asleep = false end
		local touched = false
		for _ = 1, (b.asleep and 0 or n_sub) do
			b.v = (b.v + gb * h) * (1 - P.lin_drag * h)
			b.w = b.w * (1 - P.ang_drag * h)
			b.pos = b.pos + b.v * h
			local wl = vmath.length(b.w)
			if wl > 1e-6 then b.rot = vmath.normalize(vmath.quat_axis_angle(b.w / wl, wl * h) * b.rot) end
			-- deepest corner below ground
			local best, bc = 0, nil
			for _, c in ipairs(b.corners) do
				local p = b.pos + vmath.rotate(b.rot, c)
				local pen = p.y - world.ground(p.x, p.z)
				if pen < best then best, bc = pen, p end
			end
			if bc then
				touched = true
				b.pos.y = b.pos.y - best
				bc.y = bc.y - best
				local r = bc - b.pos
				local vrel = b.v + vmath.cross(b.w, r)
				local vn = vmath.dot(vrel, UP)
				if vn < 0 then
					local j = -(1 + P.restitution) * vn / eff_mass(b, r, UP)
					apply(b, r, UP * j)
					local vt = vrel - UP * vn
					local vtl = vmath.length(vt)
					if vtl > 1e-5 then
						local t = vt / vtl
						local jt = -math.min(vtl / eff_mass(b, r, t), P.friction * j)
						apply(b, r, t * jt)
					end
					if j > P.impact_min and b.age - b.last_hit > 0.06 then
						b.last_hit = b.age
						if world.on_impact then world.on_impact(b, j) end
					end
				end
			end
		end
		-- sleep: resting on a level board, slow for a moment -> freeze (kills single-contact rocking)
		if touched and level_b and vmath.length(b.v) < (P.sleep_speed or 0.5) and vmath.length(b.w) < (P.sleep_spin or 2) then
			b.rest_t = (b.rest_t or 0) + dt
			if b.rest_t > 0.12 then b.asleep, b.v, b.w = true, vmath.vector3(), vmath.vector3() end
		else
			b.rest_t = 0
		end
		local left = b.life - b.age
		local f = P.fade_time or 0.3
		if left < f then
			local k = math.max(0, left / f)
			b.alpha, b.scale = k, 0.6 + 0.4 * k
		end
		if left <= 0 or b.pos.y < -14 or b.pos.z > 14 then world.dead[#world.dead + 1] = b else alive[#alive + 1] = b end
	end
	world.bodies = alive
end

return M
