# One gate for every developer tool (V 2026-11-30: "strip the debug menus in the release version, so it stays on F5 debug only").
# On = a debug build: the editor (F5) and the editor binary running scripts / tests. Off = an export made with a release template
# (web demo, desktop release). Off means the tool's node is not created at all where possible:
#   F3 box overlay, F5 / F6 / click teleport, F7-F9 time control + F12 screenshot (main.gd creates none of them);
#   F4 inventory menu (the DebugInventory node stays: it applies the saved equipment to the player; only its menu and F4 are off);
#   Esc = quit, V = colour variant, Tab = next stage (main.gd keys); the debug boss chest and the debug end chest (StageObjects);
#   the `--stage` / `--selftest` / `--debug` start flags (SceneFlow, main.gd).
# Exception: `--perf` still creates the frame-time readout (PerfReadout, no key) in a release build, so the release web export can be
# measured locally, and with it `--stage` starts a stage there too (args only reach the web build through a hand-edited index.html, never from players).
class_name DebugTools

static var override := -1   # tests: 0 = act as a release build, 1 = act as a debug build, -1 = OS.is_debug_build()

static func enabled() -> bool:
	return OS.is_debug_build() if override < 0 else override == 1

## The `--stage` / `--selftest` start flags count: a debug build, or a release build that is being measured (`--perf`).
static func start_flags() -> bool:
	return enabled() or has_arg("--perf")

static func has_arg(a: String) -> bool:
	return a in OS.get_cmdline_user_args() or a in OS.get_cmdline_args()
