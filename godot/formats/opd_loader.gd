# Builds SpriteFrames from tools/opd2godot.mjs output.
#   var sf := OpdLoader.load_object("res://assets/soma")
#   $AnimatedSprite2D.sprite_frames = sf; play("a000")  # anim names are always "a" + 3-digit index
# Frame offsets (bbox top-left relative to object origin) are in meta "offsets"[anim][i]; apply as sprite.offset
# since AnimatedSprite2D is centered=false friendly: set centered=false and position = origin + offset.
#   spr.material = OpdLoader.make_material("res://assets/soma")   # indexed bake: palette shader; set_shader_parameter("palette_offset", N) = variant N
class_name OpdLoader
const SHADER := preload("res://formats/palette_sprite.gdshader")
# The exe's sprite blend mode (sprite +0x8c, frame draw 0x823d1938; docs/EFFECTS.md "Blend modes"; CONFIRMED 2026-11-08):
# 0 normal alpha, 1 additive (src x a + dst), 2 subtractive (dst - src x a), 3 blending off (drawn as normal here: no user found).
enum { BLEND_NORMAL, BLEND_ADD, BLEND_SUB, BLEND_OFF }
const SHADERS := {
	BLEND_ADD: preload("res://formats/palette_sprite_add.gdshader"),
	BLEND_SUB: preload("res://formats/palette_sprite_sub.gdshader"),
}
const TICK_RATE := 60.0   # port clock: one OPD tick per 60 Hz physics step (exe 0x823d3330)

# use_pivot: subtract each frame's pivot (object.json px / py, SPRITES.md "Frame pivot") from offsets and boxes, then add `origin`
# (canvas-origin OPDs such as Alucard's P_ARU_00 / ar weapons; CharacterDef.sprite_origin). Off by default: older users keep their own offsets.
# only: build just these animations ("a000"; a000 always) - for a menu figure, whose character has hundreds of pictures (the player card cost 200 ms per page, 2026-12-28).
#
# A set is built once and kept as a master; every caller gets a copy with its own animations and its own "offsets" / "steps" tables (enemies add frames to theirs), the pictures and the
# read-only "frames" are shared. The masters hold their pictures in memory, so `keep_for` drops them when another stage is built (M6/01: the common effects were built 8 to 20 times
# per stage, 13 to 30 ms each, also in the middle of play).
static var _masters := {}

static var _kept_for := ""

static func keep_for(stage_id: String) -> void:   # a retry of the same stage finds everything ready
	if stage_id != _kept_for:
		_masters.clear()
		_held.clear()
		_kept_for = stage_id

## A picture that stays in memory until another stage is built. A plain load() of a picture nobody holds any more reads the file again (about 0.5 ms each): every cast of Poison Spores took
## 25 ms that way, and every new shot, spark or enemy read its palette again (measured 2026-12-28).
static var _held := {}

static func held(path: String) -> Texture2D:
	if not _held.has(path):
		_held[path] = load(path)
	return _held[path]

static func load_object(dir: String, use_pivot := false, origin := Vector2.ZERO, only: Array = []) -> SpriteFrames:
	if not only.is_empty():
		return _build(dir, use_pivot, origin, only)
	var key := [dir, use_pivot, origin]
	if not _masters.has(key):
		_masters[key] = _build(dir, use_pivot, origin, only)
	var master: SpriteFrames = _masters[key]
	var sf: SpriteFrames = master.duplicate()
	for k in ["offsets", "steps", "names"]:
		sf.set_meta(k, master.get_meta(k).duplicate(true))
	sf.set_meta("frames", master.get_meta("frames"))
	return sf

static func _build(dir: String, use_pivot: bool, origin: Vector2, only: Array) -> SpriteFrames:
	var data: Dictionary = JsonCache.read(dir + "/object.json")   # shared and read-only
	if use_pivot:
		data = data.duplicate(true)
		for f in data.frames:
			var sx: float = origin.x - float(f.get("px", 0))
			var sy: float = origin.y - float(f.get("py", 0))
			f.ox = float(f.ox) + sx
			f.oy = float(f.oy) + sy
			for b in f.boxes:
				b.x = float(b.x) + sx
				b.y = float(b.y) + sy
		JsonCache.lock(data)
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	var offsets := {}
	var steps := {}
	var names := {}
	var idx := 0
	for a in data.anims:
		var name: String = "a%03d" % idx   # always index-named (OPD names are often empty or duplicated)
		names[name] = a.name
		idx += 1
		if not only.is_empty() and name != "a000" and not name in only:
			continue
		sf.add_animation(name)
		sf.set_animation_speed(name, TICK_RATE)  # 1 tick = 1 frame-unit; per-frame duration below
		var offs := []
		var stp := []
		for s in a.steps:
			var f = data.frames[int(s.frame)]
			var tex: Texture2D = null
			if f.png != null:
				tex = load(dir + "/" + f.png)
			sf.add_frame(name, tex, float(s.dur))  # relative duration = ticks
			offs.append(Vector2(f.ox, f.oy))
			stp.append(int(s.frame))
		offsets[name] = offs
		steps[name] = stp
	sf.set_meta("offsets", offsets)
	sf.set_meta("steps", steps)   # "aNNN" -> OPD frame index per step (for boxes)
	sf.set_meta("names", names)   # "aNNN" -> original OPD name (may be empty)
	sf.set_meta("frames", data.frames)  # boxes etc.
	return sf

# Material for an indexed bake (object.json "indexed": frames hold palette-bank entries, palette.png is the .col). Null for --rgb bakes.
# Material for a plain (RGB) texture drawn with exe blend mode `blend` (mesh packets with +0x198 bit 2 and the RB_BLENDCONTROL word at
# +0x170, e.g. candle glow and Specter lantern glow = BLEND_ADD); null for BLEND_NORMAL / BLEND_OFF.
static func blend_material(blend: int) -> CanvasItemMaterial:
	if blend != BLEND_ADD and blend != BLEND_SUB:
		return null
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if blend == BLEND_ADD else CanvasItemMaterial.BLEND_MODE_SUB
	return m

# blend = the exe sprite blend mode (BLEND_*).
static func make_material(dir: String, blend: int = BLEND_NORMAL) -> ShaderMaterial:
	var data: Dictionary = JsonCache.read(dir + "/object.json")
	if not data.get("indexed", false):
		return null
	var m := ShaderMaterial.new()
	m.shader = SHADERS.get(blend, SHADER)
	m.set_shader_parameter("palette", held(dir + "/" + String(data.palette)))
	m.set_shader_parameter("shift_all", not is_player_body(dir))
	m.set_shader_parameter("smooth_taps", dir.begins_with("res://assets/ui/opd_menu/"))   # menu art of the 1080-line pages, drawn at 2/3
	return m

## The palette shift +0x54 moves every pixel's row (0x823d2648 / 0x823d31c8). The player bodies are the exception: their variants are rows 0..7, the other rows stay (V 2026-10-25: Alucard's wolf went black).
static func is_player_body(dir: String) -> bool:
	return dir.begins_with("res://assets/players/") or dir == "res://assets/soma"

# Original sprite clock endpoint / loop period (exe 0x823d3330): total authored
# ticks minus one. Keep authored frame durations intact; this is a clock bound.
static func clock_end_ticks(sf: SpriteFrames, anim: StringName) -> float:
	var total := 0.0
	for i in sf.get_frame_count(anim):
		total += sf.get_frame_duration(anim, i)
	return maxf(total - 1.0, 0.0)

## For a plain AnimatedSprite2D (candles, menu art): the engine plays a loop for its full length, the exe's clock wraps one tick earlier. Takes that tick from the last step of this
## copy; once per animation. Not for StepSprite, whose own clock already ends there.
static func exact_loop(sf: SpriteFrames, anim: StringName) -> void:
	var done: Dictionary = sf.get_meta("exact_loops", {})
	var n := sf.get_frame_count(anim) if sf.has_animation(anim) else 0
	if n < 2 or done.has(anim):
		return
	done = done.duplicate()
	done[anim] = true
	sf.set_meta("exact_loops", done)
	var d := sf.get_frame_duration(anim, n - 1)
	if d > 1.0:
		sf.set_frame(anim, n - 1, sf.get_frame_texture(anim, n - 1), d - 1.0)
	else:
		sf.remove_frame(anim, n - 1)   # a last step of one tick is never shown
