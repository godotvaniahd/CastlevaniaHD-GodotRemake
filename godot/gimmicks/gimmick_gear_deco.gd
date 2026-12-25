# gearobj (background gear animation, class 2, vtable 0x821e64c0), docs/gimmicks/gearobj.md. p0 type 0..26 (table 0x821d6958):
# 0..3 = p_gear00 anims 0..3, 4..25 = p_gear01 anims 0..21; p1 == 1 mirrored. No collider, sound or messages.
# Draw: layer 2 (BG band), depth runtime global [0x829225b4] (p_gear00) / [0x829225b0] (p_gear01): values read 2026-11-16: p_gear00 20131.072, p_gear01 20065.535 (DrawOrder.gear_z: in front of the fg tiles, behind the candles).
class_name GimmickGearDeco extends StepSprite
const DIR := "res://assets/gimmicks/gearobj/"
const NET_VARS := []         # online: decoration, every console runs its own clock (the frame caches of StepSprite are no state)

var anim_name := ""

# Stage start (0x8247c3b0, base flag vt+0x50 false): the anim clock begins (docs gearobj.md Pass 2, fix 9).
func stage_start() -> void:
	if anim_name != "":
		play(anim_name)

static func add_to(so: Node, o: Dictionary) -> Node2D:
	var p: Array = o.params
	var typ := int(p[0]) if p.size() > 0 else 0
	if typ > 25:
		return null   # type 0x1b is never loaded; 26 reads the float at 0x821d6a50 as its path pointer (broken load), 27 is skipped; neither is placed (docs gearobj.md Pass 2)
	var file := "p_gear00" if typ < 4 else "p_gear01"
	var anim := typ if typ < 4 else typ - 4
	var dir := DIR + file
	var g := GimmickGearDeco.new()
	g.position = Vector2(int(o.x), int(o.y))
	so.add_child(g)
	if not FileAccess.file_exists(dir + "/object.json"):
		return g
	g.sprite_frames = OpdLoader.load_object(dir)
	g.material = OpdLoader.make_material(dir)
	g.centered = false
	g.z_index = DrawOrder.gear_z(20131.072 if typ < 4 else 20065.535)   # p_gear00 [0x829225b4] / p_gear01 [0x829225b0]
	var n := "a%03d" % anim
	if g.sprite_frames.has_animation(n):
		g.animation = StringName(n)   # first frame, not playing: Draw passes play = (vt+0x50 == 0), the clock waits for the stage start
		g.frame = 0
		g.anim_name = n
		so.on_stage_start(g.stage_start)
		var flip := p.size() > 1 and int(p[1]) == 1
		g.flip_h = flip
		g._place()
		g.frame_changed.connect(g._place)   # p_gear01 anims 20 / 21: pictures 45 / 46 lie 8 px further left than 44 / 47
	return g

func _place() -> void:   # offset, not position: the node sits at the deco point
	var off: Vector2 = sprite_frames.get_meta("offsets")[animation][frame]
	var tex := sprite_frames.get_frame_texture(animation, frame)
	offset = Vector2(SpriteFlip.mirror_x(off.x, tex.get_width() if tex else 0, flip_h), off.y)
