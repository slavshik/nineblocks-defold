-- luacheck config for Defold (run: ./build.sh lint)
std = "luajit"
codes = true
max_line_length = 120
exclude_files = { "assets/", "build/", ".internal/", ".tools/", "dist/", "tools/node_modules/" }

read_globals = {
	"go", "msg", "vmath", "sys", "sound", "hash", "hash_to_hex", "pprint", "gui", "render", "window",
	"html5", "socket", "factory", "collectionfactory", "sprite", "label", "model", "particlefx", "timer",
	"json", "resource", "buffer", "physics", "profiler", "image", "crash", "zlib", "graphics", "camera",
	"bit", "b2d", "tilemap", "liveupdate", "http", "font", "sound",
}

-- engine callbacks are globals that scripts define
files["**/*.script"] = {
	globals = { "init", "final", "update", "fixed_update", "late_update", "on_message", "on_input", "on_reload" },
}
files["**/*.gui_script"] = files["**/*.script"]
files["**/*.render_script"] = files["**/*.script"]

-- self and message are part of the engine callback signatures
ignore = { "212/self", "212/message", "212/sender" }
