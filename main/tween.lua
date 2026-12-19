-- Property tweens on plain Lua tables (port of the demo's tween helper). Pure Lua.
--
--   tween.to(obj, {x = 10}, {d = 0.3, delay = 0, ease = tween.ease.quad_out,
--             from = {x = 0}, on_start = fn, done = fn})
--
-- `done` runs when the tween finishes or is killed, like the demo's promises resolving.

local M = {}

local list = {}

local function back_out(t)
	return 1 + 2.70158 * (t - 1) ^ 3 + 1.70158 * (t - 1) ^ 2
end

M.ease = {
	linear = function(t) return t end,
	quad_out = function(t) return 1 - (1 - t) * (1 - t) end,
	sine_in = function(t) return 1 - math.cos(t * math.pi / 2) end,
	sine_out = function(t) return math.sin(t * math.pi / 2) end,
	back_out = back_out,
	back_in = function(t) return 2.70158 * t * t * t - 1.70158 * t * t end,
	in_out_cubic = function(t)
		if t < 0.5 then
			return 4 * t * t * t
		end
		return 1 - (-2 * t + 2) ^ 3 / 2
	end,
	elastic_out = function(p)
		p = p or 0.3
		return function(t)
			if t == 0 or t == 1 then
				return t
			end
			return 2 ^ (-10 * t) * math.sin((t - p / 4) * 2 * math.pi / p) + 1
		end
	end,
}

function M.to(obj, to, o)
	o = o or {}
	local t = { obj = obj, to = to, o = o, d = o.d or 0.3, delay = o.delay or 0, ease = o.ease or M.ease.quad_out, el = 0 }
	list[#list + 1] = t
	return t
end

--- Calls fn after `sec` seconds.
function M.wait(sec, fn)
	return M.to({}, {}, { d = sec, done = fn })
end

local function finish(t)
	t.dead = true
	if t.o.done then
		t.o.done()
	end
end

--- Stops every tween on obj (their `done` callbacks run).
function M.kill(obj)
	for _, t in ipairs(list) do
		if t.obj == obj and not t.dead then
			finish(t)
		end
	end
end

function M.clear()
	list = {}
end

function M.step(dt)
	local n = #list
	for i = 1, n do
		local t = list[i]
		if not t.dead then
			t.el = t.el + dt
			if t.el >= t.delay then
				if not t.from then
					if t.o.from then
						for k, v in pairs(t.o.from) do
							t.obj[k] = v
						end
					end
					t.from = {}
					for k in pairs(t.to) do
						t.from[k] = t.obj[k]
					end
					if t.o.on_start then
						t.o.on_start()
					end
				end
				local p = t.d > 0 and math.min(1, (t.el - t.delay) / t.d) or 1
				local e = t.ease(p)
				for k, v in pairs(t.to) do
					t.obj[k] = t.from[k] + (v - t.from[k]) * e
				end
				if p >= 1 then
					finish(t)
				end
			end
		end
	end
	local j = 0
	local out = {}
	for _, t in ipairs(list) do
		if not t.dead then
			j = j + 1
			out[j] = t
		end
	end
	list = out
end

return M
