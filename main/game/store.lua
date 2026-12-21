-- Saved data (best score, power-ups, mute) through sys.save / sys.load.

local M = {}

local FILE = sys.get_save_file("nineblocks", "save")

--- Debug: `--config=nineblocks.demo=1` plays a scripted sequence (demo.lua) and saves nothing.
M.DEMO = sys.get_config_int("nineblocks.demo", 0) == 1

local data = sys.load(FILE) or {}

--- A saved number, or `default` when missing.
function M.number(key, default)
	local v = data[key]
	return type(v) == "number" and v or default
end

function M.get(key)
	return data[key]
end

--- Merges `values` into the save and writes it.
function M.write(values)
	for k, v in pairs(values) do
		data[k] = v
	end
	if not M.DEMO then
		sys.save(FILE, data)
	end
end

return M
