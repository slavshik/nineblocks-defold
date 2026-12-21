-- Immediate-mode drawing on top of pooled game objects.
--
-- Every frame the game script calls begin(), then sprite() / panel() / text() in painter's
-- order, then finish(). Each call reuses a pooled game object, so the draw order becomes its z.
-- Coordinates are the demo's: y-down from the top-left of the 560x1000 stage, and rotations
-- are clockwise in radians.
--
-- Stage sprites and labels sit in the collection root and are drawn by the 2D pass.
-- board_sprite() draws flat images lying on the 3D board (contour, bonus icons, shadows): they
-- are children of the board game object (the scene-graph idea from blocks-defold), so the
-- board's shake and tilt carry them, and the render script draws them through the 3D camera.

local M = {}

local H = 1000
local Z0, DZ = -0.95, 0.0004

-- Atlas images are rendered at 2x: their pixel sizes, used to scale to logical sizes.
local PX = {
	badge = 60, bin = { 158, 184 }, bin_cap = { 181, 39 }, bomb = 270, btn_bg = 168, btn_bg_selected = 168,
	button = { 128, 112 }, cell_debris = 108, circle = 92, cup_gold = 88, field_block = 80, field_bomb = 80,
	field_replace = 80, logo = 374, powerup_ico_block = 176, powerup_ico_bomb = 176, powerup_ico_replace = 176,
	shadow = 156, shadow_blob = 128, slot = 108, sound_off = 52, sound_on = 52, white = 8,
}
for i = 0, 7 do
	PX["cell_" .. i] = 108
end
for _, q in ipairs({ "rounded", "horizontal", "vertical", "inverse", "full" }) do
	PX["contour_" .. q] = 110
end

local FONT_SIZE = 48 -- size in text.font

local pools = {}
local depth -- z of the next stage element

local function new_pool(factory_url, parent)
	return { factory = factory_url, parent = parent, items = {}, used = 0 }
end

--- factories: { sprite =, board_sprite =, panel =, text_c =, text_l = } factory urls;
--- board: id of the board's game object.
function M.init(factories, board)
	pools.sprite = new_pool(factories.sprite)
	pools.board = new_pool(factories.board_sprite, board)
	pools.panel = new_pool(factories.panel)
	pools.text_c = new_pool(factories.text_c)
	pools.text_l = new_pool(factories.text_l)
end

local function acquire(pool, component)
	pool.used = pool.used + 1
	local e = pool.items[pool.used]
	if not e then
		local id = factory.create(pool.factory)
		e = { id = id, url = msg.url(nil, id, component), visible = true }
		if pool.parent then
			go.set_parent(id, pool.parent, false)
		end
		pool.items[pool.used] = e
	elseif not e.visible then
		e.visible = true
		msg.post(e.id, "enable")
	end
	return e
end

function M.begin()
	depth = Z0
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

local function size_of(anim)
	local s = PX[anim]
	if type(s) == "table" then
		return s[1], s[2]
	end
	return s, s
end

local WHITE = vmath.vector4(1, 1, 1, 1)

local function place(e, x, y, rot)
	depth = depth + DZ
	go.set_position(vmath.vector3(x, H - y, depth), e.id)
	if e.rot ~= rot then
		e.rot = rot
		go.set_rotation(vmath.quat_rotation_z(-rot), e.id)
	end
end

--- Draws an atlas image centred on (x, y).
--- o: w, h (logical size, default the image's), rot, alpha, tint (vector4, alpha ignored).
function M.sprite(anim, x, y, o)
	o = o or {}
	local alpha = o.alpha or 1
	if alpha <= 0.003 then
		return
	end
	local pw, ph = size_of(anim)
	local sx = (o.w or pw / 2) / pw
	local sy = (o.h or ph / 2) / ph
	if sx <= 1e-4 or sy <= 1e-4 then
		return
	end
	local e = acquire(pools.sprite, "sprite")
	if e.anim ~= anim then
		e.anim = anim
		sprite.play_flipbook(e.url, anim)
	end
	place(e, x, y, o.rot or 0)
	go.set_scale(vmath.vector3(sx, sy, 1), e.id)
	local t = o.tint or WHITE
	go.set(e.url, "tint", vmath.vector4(t.x, t.y, t.z, alpha))
end

local FLAT = vmath.quat_rotation_x(-math.pi / 2) -- sprite plane onto the board, facing up

--- Draws an atlas image lying flat on the board, centred on (x, z) in board space (units).
--- o: w, h (size in units), y (height above the board plane), rot (clockwise on screen),
--- alpha, tint.
function M.board_sprite(anim, x, z, o)
	local alpha = o.alpha or 1
	if alpha <= 0.003 then
		return
	end
	local pw, ph = size_of(anim)
	local sx, sy = o.w / pw, o.h / ph
	if sx <= 1e-6 or sy <= 1e-6 then
		return
	end
	local e = acquire(pools.board, "sprite")
	if e.anim ~= anim then
		e.anim = anim
		sprite.play_flipbook(e.url, anim)
	end
	go.set_position(vmath.vector3(x, o.y or 0.013, z), e.id)
	local rot = o.rot or 0
	if e.rot ~= rot then
		e.rot = rot
		go.set_rotation(FLAT * vmath.quat_rotation_z(-rot), e.id)
	end
	go.set_scale(vmath.vector3(sx, sy, 1), e.id)
	local t = o.tint or WHITE
	go.set(e.url, "tint", vmath.vector4(t.x, t.y, t.z, alpha))
end

--- Draws a slice-9 image (the button face) centred on (x, y) at logical size w x h.
function M.panel(anim, x, y, w, h, o)
	o = o or {}
	local alpha = o.alpha or 1
	if alpha <= 0.003 then
		return
	end
	local e = acquire(pools.panel, "sprite")
	if e.anim ~= anim then
		e.anim = anim
		sprite.play_flipbook(e.url, anim)
	end
	local s = o.scale or 1
	if s <= 1e-4 then
		return
	end
	place(e, x, y, 0)
	go.set_scale(vmath.vector3(0.5 * s, 0.5 * s, 1), e.id)
	go.set(e.url, "size", vmath.vector3(w * 2, h * 2, 0))
	go.set(e.url, "tint", vmath.vector4(1, 1, 1, alpha))
end

--- Draws text centred on (x, y) (or left-aligned with o.left).
--- o: size (px), color (vector4, alpha ignored), alpha, outline (alpha of a dark outline).
function M.text(str, x, y, o)
	o = o or {}
	local alpha = o.alpha or 1
	local s = (o.size or FONT_SIZE) / FONT_SIZE
	if alpha <= 0.003 or str == "" or s <= 1e-4 then
		return
	end
	local e = acquire(o.left and pools.text_l or pools.text_c, "label")
	if e.text ~= str then
		e.text = str
		go.set(e.url, "text", str)
	end
	place(e, x, y, 0)
	go.set_scale(vmath.vector3(s, s, 1), e.id)
	local c = o.color or WHITE
	go.set(e.url, "color", vmath.vector4(c.x, c.y, c.z, alpha))
	go.set(e.url, "outline", vmath.vector4(0, 0, 0, (o.outline or 0) * alpha))
end

--- Converts a hex colour "#rrggbb" to a vector4.
function M.rgb(hex, a)
	local r, g, b = hex:match("#?(%x%x)(%x%x)(%x%x)")
	return vmath.vector4(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255, a or 1)
end

return M
