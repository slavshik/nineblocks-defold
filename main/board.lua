-- Game rules: the 9x9 field and block shapes (port of BlocksField / BlockShape in demo/game.js).
-- Pure Lua, no engine calls.
--
-- Field cells are indexed from 0: bits[x][y], x to the right, y down (demo coordinates).
-- A cell holds 0 when empty, 1 when filled, or a bonus type ("bomb", "dot", "shuffle"),
-- which also counts as filled.
-- Shape bits are 1-based Lua arrays of columns: bits[i][j] is the cell at (x + i - 1, y + j - 1).

local M = {}

M.N = 9
M.COLOR_COUNT = 8

local N = M.N

M.TEMPLATES = {
	DOT = { { 1 } },
	DDOT = { { 1, 1 } },
	CORNER = { { 1, 1 }, { 0, 1 } },
	DIAGONAL_SHORT = { { 1, 0 }, { 0, 1 } },
	SQUARE = { { 1, 1 }, { 1, 1 } },
	L = { { 1, 0 }, { 1, 0 }, { 1, 1 } },
	T = { { 1, 1, 1 }, { 0, 1, 0 } },
	Z = { { 1, 1, 0 }, { 0, 1, 1 } },
	STRAIGHT = { { 1, 1, 1, 1 } },
}
M.SHAPE_POOL = { "DDOT", "CORNER", "DIAGONAL_SHORT", "Z", "T", "L", "SQUARE", "STRAIGHT" }

local function key(x, y)
	return x * N + y
end
M.key = key

local function copy_bits(bits)
	local out = {}
	for i, col in ipairs(bits) do
		out[i] = {}
		for j, v in ipairs(col) do
			out[i][j] = v
		end
	end
	return out
end

--- Rotates a bit matrix 90° clockwise.
function M.rotate_cw(m)
	local out = {}
	local rows = #m
	for i = 1, #m[1] do
		out[i] = {}
		for k = 1, rows do
			out[i][k] = m[rows - k + 1][i]
		end
	end
	return out
end

--- A shape with a random colour (0-based colour index) at `position` (default 0, 0).
function M.new_shape(bits, position, random)
	random = random or math.random
	return {
		bits = copy_bits(bits),
		position = position or { x = 0, y = 0 },
		color = random(M.COLOR_COUNT) - 1,
	}
end

--- A random shape from the pool, rotated a random number of times.
function M.random_shape(random)
	random = random or math.random
	local shape = M.new_shape(M.TEMPLATES[M.SHAPE_POOL[random(#M.SHAPE_POOL)]], nil, random)
	for _ = 1, random(4) - 1 do
		shape.bits = M.rotate_cw(shape.bits)
	end
	return shape
end

--- Calls fn(dx, dy) for every filled bit of a shape (offsets from its position, 0-based).
function M.each_bit(bits, fn)
	for i, col in ipairs(bits) do
		for j, bit in ipairs(col) do
			if bit ~= 0 then
				fn(i - 1, j - 1)
			end
		end
	end
end

-- ------------------------------------------------------------------ colour groups (finish-up)

local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

--- Cells of one colour connected by their sides to `pos`, itself first (empty for an empty cell).
--- `color_at(x, y)` returns the colour of a cell on the board, or nil when it is empty.
function M.color_group(color_at, pos)
	local color = color_at(pos.x, pos.y)
	if color == nil then
		return {}
	end
	local out, seen = { { x = pos.x, y = pos.y } }, { [key(pos.x, pos.y)] = true }
	local i = 1
	while out[i] do
		local p = out[i]
		for _, d in ipairs(SIDES) do
			local x, y = p.x + d[1], p.y + d[2]
			if x >= 0 and y >= 0 and x < N and y < N and not seen[key(x, y)] and color_at(x, y) == color then
				seen[key(x, y)] = true
				out[#out + 1] = { x = x, y = y }
			end
		end
		i = i + 1
	end
	return out
end

--- Points for clearing a colour group: big groups are worth more per block.
function M.group_score(size)
	return size * size
end

-- ------------------------------------------------------------------ field

local Field = {}
Field.__index = Field

function M.new_field()
	local f = setmetatable({ bits = {} }, Field)
	f:reset()
	return f
end

local function filled(v)
	return v ~= 0
end

function Field:reset()
	for x = 0, N - 1 do
		self.bits[x] = {}
		for y = 0, N - 1 do
			self.bits[x][y] = 0
		end
	end
end

function Field:inside(p)
	return p.x >= 0 and p.y >= 0 and p.x < N and p.y < N
end

function Field:can_place(shape, at)
	for i, col in ipairs(shape.bits) do
		for j, bit in ipairs(col) do
			local x, y = at.x + i - 1, at.y + j - 1
			if x < 0 or y < 0 or x >= N or y >= N then
				return false
			end
			if bit ~= 0 and filled(self.bits[x][y]) then
				return false
			end
		end
	end
	return true
end

function Field:positions_for(shape)
	local out = {}
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			if self:can_place(shape, { x = x, y = y }) then
				out[#out + 1] = { x = x, y = y }
			end
		end
	end
	return out
end

function Field:place_for(shape)
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			if self:can_place(shape, { x = x, y = y }) then
				return { x = x, y = y }
			end
		end
	end
end

--- Board cells the shape covers at its position, or nil if it does not fit there.
function Field:shape_cells(shape)
	if not self:can_place(shape, shape.position) then
		return nil
	end
	local out = {}
	M.each_bit(shape.bits, function(dx, dy)
		out[#out + 1] = { x = shape.position.x + dx, y = shape.position.y + dy }
	end)
	return out
end

--- What dropping blocks on `positions` would clear: erased cells, the remaining new cells,
--- and how many lines and 3x3 squares are completed.
function Field:drop_info(positions)
	local grid = {}
	for x = 0, N - 1 do
		grid[x] = {}
		for y = 0, N - 1 do
			grid[x][y] = filled(self.bits[x][y])
		end
	end
	local rows, cols, blocks = {}, {}, {}
	for _, p in ipairs(positions) do
		grid[p.x][p.y] = true
		rows[p.y] = true
		cols[p.x] = true
		blocks[math.floor(p.x / 3) * 3 + math.floor(p.y / 3)] = true
	end

	local erased, order = {}, {}
	local function erase(x, y)
		local k = key(x, y)
		if not erased[k] then
			erased[k] = { x = x, y = y }
			order[#order + 1] = k
		end
	end

	local lines, squares = 0, 0
	for y = 0, N - 1 do
		if rows[y] then
			local full = true
			for x = 0, N - 1 do
				full = full and grid[x][y]
			end
			if full then
				lines = lines + 1
				for x = 0, N - 1 do
					erase(x, y)
				end
			end
		end
	end
	for x = 0, N - 1 do
		if cols[x] then
			local full = true
			for y = 0, N - 1 do
				full = full and grid[x][y]
			end
			if full then
				lines = lines + 1
				for y = 0, N - 1 do
					erase(x, y)
				end
			end
		end
	end
	-- a 3x3 square is checked when the drop touches it (BlocksField.get9BlockMatches)
	for b = 0, 8 do
		if blocks[b] then
			local bx, by = math.floor(b / 3) * 3, (b % 3) * 3
			local full = true
			for x = bx, bx + 2 do
				for y = by, by + 2 do
					full = full and grid[x][y]
				end
			end
			if full then
				squares = squares + 1
				for x = bx, bx + 2 do
					for y = by, by + 2 do
						erase(x, y)
					end
				end
			end
		end
	end

	local erased_list = {}
	for _, k in ipairs(order) do
		erased_list[#erased_list + 1] = erased[k]
	end
	local remaining = {}
	for _, p in ipairs(positions) do
		if not erased[key(p.x, p.y)] then
			remaining[#remaining + 1] = p
		end
	end
	return { erased = erased_list, remaining = remaining, lines = lines, squares = squares }
end

function Field:shape_drop_info(shape)
	local cells = self:shape_cells(shape)
	if not cells then
		return nil
	end
	local info = self:drop_info(cells)
	info.shape = shape
	return info
end

--- Drops a shape at its position, updates the field and returns the drop info
--- (with `bounds` of the change), or nil if it does not fit.
function Field:drop(shape)
	local info = self:shape_drop_info(shape)
	if not info then
		return nil
	end
	local b = { minx = math.huge, miny = math.huge, maxx = 0, maxy = 0 }
	local function grow(p)
		b.minx = math.min(b.minx, p.x)
		b.miny = math.min(b.miny, p.y)
		b.maxx = math.max(b.maxx, p.x)
		b.maxy = math.max(b.maxy, p.y)
	end
	for _, p in ipairs(info.erased) do
		self.bits[p.x][p.y] = 0
		grow(p)
	end
	for _, p in ipairs(info.remaining) do
		self.bits[p.x][p.y] = 1
		if #info.erased == 0 then
			grow(p)
		end
	end
	info.bounds = b
	return info
end

function Field:bomb_positions(pos, power)
	power = power or 3
	local out = {}
	local from, to = math.floor(power / 2), math.ceil(power / 2)
	for x = pos.x - from, pos.x + to - 1 do
		for y = pos.y - from, pos.y + to - 1 do
			if self:inside({ x = x, y = y }) then
				out[#out + 1] = { x = x, y = y }
			end
		end
	end
	return out
end

function Field:bomb(pos)
	if not self:inside(pos) then
		return nil
	end
	local erased = self:bomb_positions(pos)
	for _, p in ipairs(erased) do
		self.bits[p.x][p.y] = 0
	end
	return {
		bounds = { minx = pos.x - 1, miny = pos.y - 1, maxx = pos.x + 1, maxy = pos.y + 1 },
		erased = erased,
		remaining = {},
		squares = 0,
		lines = 0,
		bomb = true,
	}
end

function Field:positions_with_mask(mask)
	local out = {}
	for x = 0, N - 1 do
		for y = 0, N - 1 do
			if self.bits[x][y] == mask then
				out[#out + 1] = { x = x, y = y }
			end
		end
	end
	return out
end

return M
