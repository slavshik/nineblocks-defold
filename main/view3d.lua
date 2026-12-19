-- The 3D board's camera and the mapping between the 2D stage and board space.
-- Shared by the render script (camera) and the game script (placing 3D things where the 2D
-- layout expects them).
--
-- Board space: the board lies on the XZ plane, Y up toward the camera. Cell (col, row) is centred
-- on x = col - 4, z = row - 4, so one unit is one cell. The camera looks straight down
-- (screen-up = -Z) and is placed so one unit on the board plane is exactly one 55 px cell of the
-- 560x1000 stage, with the board centred where the 2D layout has it (x 280, y 452). An oblique
-- shear in the projection shows each block's south side as the darker band, like the 2D art
-- (see assets/3d/README.md).

local M = {}

M.W, M.H = 560, 1000
M.UNIT = 55 -- stage px per board unit (FULL)
M.OBLIQUE = 0.30 -- band height = OBLIQUE * block height
M.FOV = math.rad(20) -- vertical field of view at 560x1000
M.D = (M.H / M.UNIT / 2) / math.tan(M.FOV / 2) -- camera height above the board plane
M.CZ = (M.H / 2 - 452) / M.UNIT -- camera z: the board centre sits 48 px above the stage centre

--- Board-plane coordinates under a stage point.
function M.stage_to_board(sx, sy)
	return (sx - M.W / 2) / M.UNIT, (sy - M.H / 2) / M.UNIT + M.CZ
end

--- Where to put something `h` above the board so it covers the same screen point as (x, z) on
--- the board plane: undoes the perspective scale and the oblique shift.
function M.lifted(x, z, h)
	local k = (M.D - h) / M.D
	return x * k, M.CZ + (z - M.CZ) * k + M.OBLIQUE * h
end

function M.view()
	return vmath.matrix4_look_at(vmath.vector3(0, M.D, M.CZ), vmath.vector3(0, 0, M.CZ), vmath.vector3(0, 0, -1))
end

--- Perspective with the oblique shear, fitted like the 2D fixed-fit projection: the 560x1000
--- stage is fully visible and centred, so 3D and 2D stay in register at any window size.
function M.projection(ww, wh)
	local s = math.min(ww / M.W, wh / M.H)
	local half = wh / s / 2 / M.UNIT
	local fov = 2 * math.atan(half / M.D)
	local proj = vmath.matrix4_perspective(fov, ww / wh, 1, 400)
	-- view-space shear: y += k * (z + D); the board plane (z = -D) is untouched
	local shear = vmath.matrix4()
	shear.m12 = M.OBLIQUE
	shear.m13 = M.OBLIQUE * M.D
	return proj * shear
end

--- The 2D stage projection (fixed fit, centred).
function M.stage_projection(ww, wh)
	local s = math.min(ww / M.W, wh / M.H)
	local pw, ph = ww / s, wh / s
	local left, bottom = -(pw - M.W) / 2, -(ph - M.H) / 2
	return vmath.matrix4_orthographic(left, left + pw, bottom, bottom + ph, -1, 1)
end

return M
