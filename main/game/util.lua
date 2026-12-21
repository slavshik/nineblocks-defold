-- Small table and random helpers (pure Lua).

local M = {}

local rnd = math.random

function M.pick(list)
	return list[rnd(#list)]
end

function M.chance(p)
	return rnd() < p
end

--- -1 or 1 at random.
function M.sign()
	return rnd() < 0.5 and -1 or 1
end

--- A random number in { lo, hi }.
function M.range(r)
	return r[1] + rnd() * (r[2] - r[1])
end

function M.hypot(x, y)
	return math.sqrt(x * x + y * y)
end

function M.clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

--- Copies `values` into `t` and returns `t`.
function M.assign(t, values)
	for k, v in pairs(values) do
		t[k] = v
	end
	return t
end

function M.index_of(list, v)
	for i, x in ipairs(list) do
		if x == v then
			return i
		end
	end
end

function M.remove_value(list, v)
	local i = M.index_of(list, v)
	if i then
		table.remove(list, i)
	end
end

--- A new list of the items for which `fn` is true.
function M.filter(list, fn)
	local out = {}
	for _, v in ipairs(list) do
		if fn(v) then
			out[#out + 1] = v
		end
	end
	return out
end

return M
