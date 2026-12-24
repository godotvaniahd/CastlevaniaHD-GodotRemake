# Input actions (keyboard + Xbox pad). Original default layout: docs/CONTROLS.md.
class_name GameInput
# Xbox pad reader 0x8260fc50 removes 7849 raw units, then rescales the axis.
# Player poll 0x824495e8 requires the processed value to exceed +/-0.5.
# First accepted raw magnitude is 20309 in either direction (signed 16-bit).
# Godot's action boundary is inclusive, while the native comparison is strict.
# Place it between the last neutral and first active normalized raw counts.
# Account for the signed axis endpoints (-32768, +32767) in both directions.
const LSTICK_DZ := 7849.0 / 32767.0   # Preserve existing menu and non-direction action thresholds.
const GAMEPLAY_DIRECTION_DZ := (20308.0 / 32767.0 + 20309.0 / 32768.0) * 0.5
const ACTION_DZ := LSTICK_DZ   # Triggers are outside the traced gameplay-direction change.
# Local player's menu mode (`player+0x94c`, exe 0x82448160): 0 = play, 1 = input goes to a menu (pause, phrase wheel, book fountain).
# The stage keeps running; every gameplay read goes through held / just / axis, which return nothing while the mode is not 0.
# Closing a menu with B (or any button) must not also fire that button in play (V 2026-10-26: B threw a subweapon on leaving the pause menu /
# Grimoire): at the switch back to 0 every action button already down is ignored until it is released (directions are not, so walking resumes).
const SWALLOW := [&"soul", &"attack", &"attack2", &"guardian", &"jump", &"backdash", &"item", &"interact"]
static var _swallowed := {}
static var stage_lock := false   # `player+0x950` (0x8245cfa0): the stage result is set, so the mode is at least 1 until the stage is left (0x82446ad8)
static var menu_mode := 0:
	get:
		return maxi(menu_mode, 1) if stage_lock else menu_mode
	set(v):
		if v == 0 and menu_mode != 0:
			for a in SWALLOW:
				if InputMap.has_action(a) and Input.is_action_pressed(a):
					_swallowed[a] = true
		menu_mode = v

static func _blocked(a: StringName) -> bool:
	if menu_mode != 0:
		return true
	if _swallowed.has(a):
		if Input.is_action_pressed(a):
			return true
		_swallowed.erase(a)
	return false

# Imp possession (host player +0x93c / +0x940 / +0x944, poll 0x824495e8, docs/enemies/imp.md): while an Imp holds the player the exe poll REPLACES the
# whole input: held mask = the forced bit only (1 = left, 2 = right, from the control object 0x822e9f58), pressed mask 0, every analog value 0.
# The Player sets `forced_active` / `forced_side` each tick; the gameplay actions below read from them, menu actions (pause, phrases) are not part of the mask.
const PLAYER_ACTIONS := [&"left", &"right", &"up", &"down", &"jump", &"attack", &"attack2", &"soul", &"guardian", &"backdash", &"item", &"interact"]
static var forced_active := false
static var forced_side := 0
# Scripted Jump (warpMirror state 5, poll 0x824495e8 bit 0x10 = the Jump action): held / pressed-this-frame while forced_active (the Player copies its `forced_jump`).
static var forced_jump := 0   # 0 none, 1 pressed this tick (and held), 2 held

static func held(a: StringName) -> bool:
	if forced_active and a in PLAYER_ACTIONS:
		if a == &"jump":
			return forced_jump > 0
		return (a == &"left" and forced_side < 0) or (a == &"right" and forced_side > 0)
	return not _blocked(a) and Input.is_action_pressed(a)

static func just(a: StringName) -> bool:
	if forced_active and a in PLAYER_ACTIONS:
		return a == &"jump" and forced_jump == 1
	return not _blocked(a) and Input.is_action_just_pressed(a)

static func axis(neg: StringName, pos: StringName) -> float:
	if forced_active and neg in PLAYER_ACTIONS:
		return float(forced_side) if (neg == &"left" and pos == &"right") else 0.0
	# Directions are digital after the shared action deadzone, just like up/down.
	# A fractional action strength was truncated to zero by Player's integer direction.
	return float(int(Input.is_action_pressed(pos)) - int(Input.is_action_pressed(neg))) if menu_mode == 0 else 0.0

# default keys (ours: the original has no keyboard); Keyboard Settings (Controls, M3/17) replaces them per action and its Defaults restores these
const DEFAULT_KEYS := {"left": [KEY_LEFT, KEY_A], "right": [KEY_RIGHT, KEY_D], "jump": [KEY_UP, KEY_Z, KEY_SPACE], "down": [KEY_DOWN, KEY_S], "up": [KEY_W], "attack": [KEY_X, KEY_J, KEY_CTRL], "attack2": [KEY_P, KEY_K], "soul": [KEY_APOSTROPHE], "guardian": [KEY_Q], "backdash": [KEY_SHIFT], "interact": [KEY_E], "item": [KEY_R], "pause": [KEY_ENTER], "phrases": [KEY_BACKSPACE]}

static func setup() -> void:
	var keys := DEFAULT_KEYS
	var btns := {"left": [JOY_BUTTON_DPAD_LEFT], "right": [JOY_BUTTON_DPAD_RIGHT], "jump": [JOY_BUTTON_A], "down": [JOY_BUTTON_DPAD_DOWN], "up": [JOY_BUTTON_DPAD_UP], "attack": [JOY_BUTTON_X], "attack2": [JOY_BUTTON_Y], "soul": [JOY_BUTTON_B], "guardian": [JOY_BUTTON_RIGHT_SHOULDER], "backdash": [JOY_BUTTON_LEFT_SHOULDER], "interact": [], "item": [], "pause": [JOY_BUTTON_START], "phrases": [JOY_BUTTON_BACK]}
	var axes := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "down": [JOY_AXIS_LEFT_Y, 1.0], "up": [JOY_AXIS_LEFT_Y, -1.0], "interact": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "item": [JOY_AXIS_TRIGGER_LEFT, 1.0]}   # interact = RT contextual action (chests); up/soul: CONTROLS.md, B = soul (keyboard ' per ORIGINAL_OBSERVATIONS)
	for a in keys:
		if InputMap.has_action(a):
			InputMap.erase_action(a)
		InputMap.add_action(a, GAMEPLAY_DIRECTION_DZ if a in ["left", "right", "up", "down"] else ACTION_DZ)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
		for b in btns[a]:
			var j := InputEventJoypadButton.new()
			j.button_index = b
			InputMap.action_add_event(a, j)
		if axes.has(a):
			var m := InputEventJoypadMotion.new()
			m.axis = axes[a][0]
			m.axis_value = axes[a][1]
			InputMap.action_add_event(a, m)
	Controls.apply()   # the player's remap: pad map from the save block, keys from user://controls.cfg (M3/17)
