-- Immediate-mode drawing of 3D models on the board (the companion of render2d.lua).
--
-- Every frame: begin(), then block() for each block or shard in board space, then finish().
-- Models are pooled per mesh and are children of the board game object, so the board's shake
-- and tilt carry them. The 81 slots and the base are static and made once by init().
-- All models share assets/3d/defold/block.material:
--   params = (palette index, alpha, white flash 0..1, blend toward the debris colour 0..1)

local M = {}

M.KINDS = { "block", "block_chunk_0", "block_chunk_1", "block_chunk_2", "block_chunk_3",
	"block_chunk_4", "block_chunk_5", "block_chunk_6", "block_chunk_7" }

M.PALETTE = { debris = 8, board_a = 9, board_b = 10, base = 11, white = 12 }

local motion = require("assets.3d.defold.motion")

-- blocks and slots are drawn a little under one cell: the gap between them
local CELL = motion.layout.cell_scale

local pools = {}
local board_id
local statics = {}
local slots = {} -- [col * 9 + row] -> static entry
local static_alpha = 1

local function attach(id)
	go.set_parent(id, board_id, false)
end

--- factories: kind -> factory url for every kind in KINDS, plus slot and board_base.
function M.init(factories, board)
	board_id = board
	for _, kind in ipairs(M.KINDS) do
		pools[kind] = { factory = factories[kind], items = {}, used = 0 }
	end
	local function static(url, pos, palette, scale)
		local id = factory.create(url)
		attach(id)
		go.set_position(pos, id)
		go.set_scale(scale or 1, id)
		local e = { id = id, url = msg.url(nil, id, "model"), palette = palette, visible = true }
		go.set(e.url, "params", vmath.vector4(palette, 1, 0, 0))
		statics[#statics + 1] = e
		return e
	end
	static(factories.board_base, vmath.vector3(0, -0.09, 0), M.PALETTE.base)
	for row = 0, 8 do
		for col = 0, 8 do
			local even = (math.floor(row / 3) + math.floor(col / 3)) % 2 == 0
			slots[col * 9 + row] = static(factories.slot, vmath.vector3(col - 4, -0.02, row - 4),
				even and M.PALETTE.board_a or M.PALETTE.board_b, CELL)
		end
	end
end

--- Hides the slot of a cell while a resting block covers it: the slot's thin south edge
--- would otherwise peek out under the block's bevel (about a pixel).
function M.set_slot_covered(col, row, covered)
	local e = slots[col * 9 + row]
	if e.visible == covered then
		e.visible = not covered
		msg.post(e.id, covered and "disable" or "enable")
	end
end

--- Fades the board itself (slots and base).
function M.set_board_alpha(alpha)
	if alpha == static_alpha then
		return
	end
	static_alpha = alpha
	for _, e in ipairs(statics) do
		go.set(e.url, "params", vmath.vector4(e.palette, alpha, 0, 0))
	end
end

function M.begin()
	for _, pool in pairs(pools) do
		pool.used = 0
	end
end

function M.finish()
	for _, pool in pairs(pools) do
		for i = pool.used + 1, #pool.items do
			local e = pool.items[i]
			if e.visible then
				e.visible = false
				msg.post(e.id, "disable")
			end
		end
	end
end

local IDENTITY = vmath.quat()

--- Draws one model of `kind` at `pos` (board space) with rotation `rot` (quat or nil).
--- o: scale (number or vector3), alpha, flash, grey.
function M.draw(kind, palette, pos, rot, o)
	local alpha = o and o.alpha or 1
	local scale = o and o.scale or 1
	if alpha <= 0.003 then
		return
	end
	if type(scale) == "number" and scale <= 1e-4 then
		return
	end
	local pool = pools[kind]
	pool.used = pool.used + 1
	local e = pool.items[pool.used]
	if not e then
		local id = factory.create(pool.factory)
		attach(id)
		e = { id = id, url = msg.url(nil, id, "model"), visible = true }
		pool.items[pool.used] = e
	elseif not e.visible then
		e.visible = true
		msg.post(e.id, "enable")
	end
	go.set_position(pos, e.id)
	go.set_rotation(rot or IDENTITY, e.id)
	go.set_scale(scale * CELL, e.id)
	go.set(e.url, "params", vmath.vector4(palette, alpha, o and o.flash or 0, o and o.grey or 0))
end

return M
