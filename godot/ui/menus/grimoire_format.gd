# Grimoire fixed-width number / time texts (moved out of grimoire.gd in M10 P4; Grimoire forwards).
extends RefCounted

# Time Left `%2d:%02d.%02d` of the seconds left x 100, clamped to 599 999 (0x823ee6e0)
static func format_left(sec: float) -> String:
	var cs := clampi(int(sec * 100.0), 0, 599999)
	return "--:--.--" if sec < 0.0 else "%2d:%02d.%02d" % [cs / 6000, (cs / 100) % 60, cs % 100]   # exe 0x823ee0e0: dashes below 0 (PS3-grimoire-top-2)

static func fmt8(v: int) -> String:   # Gold / Kills / Damage `% 8d`, 0..99 999 999
	return "%8d" % clampi(v, 0, 99999999)

static func fmt_play(sec: int) -> String:   # Play Time `%3d:%02d:%02d`, clamp 3 599 999 s
	var s := clampi(sec, 0, 3599999)
	return "%3d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]

static func fmt_hpmp(cur: int, mx: int) -> String:   # `% 4d/% 4d`
	return "%4d/%4d" % [cur, mx]
