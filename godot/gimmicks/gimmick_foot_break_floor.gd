# footBreakFloor (class 13, create 0x82391970, vtable 0x821e6350, init 0x82391ad0, update 0x82391d58, draw 0x82392080), no doc yet:
# docs/gimmicks/footBreakFloor.md. A 32x16 block (data/gimmick/bbrock/p_hd_bbrock0<p0>, anim 0 = 5 steps x 6 ticks, last frame "break").
# set.dat: x, y = top-left corner (INFERRED: the draw origin is x + half width, y + half height, 0x82392190; all stage 00_07 values are
# multiples of 16), p0 = sprite 0..2 (>= 3 keeps the default, init 0x82391ad0; table of names 0x821d6b74). Solid while standing.
# Message 0x204 (a body standing on it, as footSwitch) adds 1 to a per-frame counter +0x100, cleared every frame; while it is non-zero the break
# anim runs at min(counter, 4) * 0.25 speed (`0x82103a2c`), so it only advances while someone stands on it (CONFIRMED code; INFERRED: one 0x204
# per standing player). Each frame change plays SE 0xfd (SE_GM_KUZUREYUKA_START); when the anim ends: SE 0xfe, collision removed, the pieces
# effect `0x82378fa0` (the last anim frame's cells burst straight up, RockPieces.burst_parts; landing smoke 0x82392350) and the object dies.
# p0 >= 3 (never placed): no sprite and no collider (state 0 never ends, 0x82391d58). Draw: layer 3, depth 5065.536 (0x82392190). Online: the break is the 0x20f packet (net_send) + the kind-6 receive (net_recv); the exe packet layout is M5/30 (ours: INFERRED).
class_name GimmickFootBreakFloor extends StageMover
signal broke(floor)
const DIR := "res://assets/gimmicks/bbrock/p_hd_bbrock0%d"
const SE_STEP := 0xfd
const SE_BREAK := 0xfe
const SPEED_PER_CONTACT := 0.25   # 0x82103a2c
const PIECE_LO := 80.0            # shared emitter defaults (Rock overrides them to 120..400)
const PIECE_HI := 200.0
const UP := Vector2(0, -1)        # zero burst vector -> default direction (0, 1) in y-up = straight up (0x825c1030 / 0x821f8ab0)
var variant := 0                  # +0xfc sprite index, -1 = p0 >= 3: no sprite, no collider
var broken := false
var sent := false                 # +0x104: the 0x20f packet went out (the break waits for its broadcast)
var contacts := 0                 # +0x100 as set by the last update
var spr: AnimatedSprite2D
var steps := 5
var tick := 0.0                   # anim time in ticks
var shown := 0                    # step index shown
const STEP_TICKS := 6.0

static func add_to(so: Node, o: Dictionary) -> GimmickFootBreakFloor:
	var f := GimmickFootBreakFloor.new()
	var p: Array = o.params
	var v := int(p[0]) if p.size() > 0 else 0
	if v >= 3 or v < 0:
		v = -1   # Init 0x82391ad0: stored only when p0 < 3, otherwise -1
	f.position = Vector2(int(o.x), int(o.y))
	f.solid = true
	f.z_index = DrawOrder.layer_depth(3, 5065.536)   # 0x82392190
	f.build(v)
	so.add_child(f)
	if so.hit:
		so.hit.movers.append(f)
	so.movers.append(f)
	return f

func build(v: int) -> void:
	variant = v
	w = 32.0
	h = 16.0
	if v < 0:
		enabled = false   # state 0 never ends: invisible, not solid
		return
	var dir := DIR % v
	if FileAccess.file_exists(dir + "/object.json"):
		var sf := OpdLoader.load_object(dir)
		spr = StepSprite.new()
		spr.sprite_frames = sf
		spr.material = OpdLoader.make_material(dir)
		spr.centered = false
		spr.animation = &"a000"
		spr.speed_scale = 0.0
		add_child(spr)
		steps = sf.get_frame_count(&"a000")
		_show()

func rect() -> Rect2:
	return Rect2(position, Vector2(w, h))

func active() -> bool:
	return not broken and variant >= 0

func _show() -> void:
	if spr == null:
		return
	spr.frame = shown
	spr.position = Vector2(16, 8) + spr.sprite_frames.get_meta("offsets")[spr.animation][shown]

func update(dt: float, players: Array) -> void:
	if broken or variant < 0:
		return
	contacts = players.filter(_riding).size()
	advance(dt, contacts)

func advance(dt: float, n: int) -> void:
	if broken or n <= 0:
		return
	tick += dt * 60.0 * minf(n, 4) * SPEED_PER_CONTACT
	var idx := int(tick / STEP_TICKS)
	if tick >= steps * STEP_TICKS - 1.0 - 1e-4:   # the shared clock 0x823d3330 reports the end one tick before the last step is over
		_break_or_send()
		return
	if idx != shown:
		shown = idx
		_show()
		SePlayer.play(SE_STEP, position + Vector2(16, 8))

func _break_or_send() -> void:   # 0x20f on the break (net type 6): online the host orders it and every console's copy (this one too) breaks from the broadcast
	var so := get_parent() as StageObjects
	if so == null or not so.online():
		_break()
	elif not sent:
		sent = true
		so.net_send(self, 1)

func _break() -> void:
	broken = true
	visible = false
	SePlayer.play(SE_BREAK, position + Vector2(16, 8))
	_pieces()
	broke.emit(self)

## Online break message (kind 6, 0x82392168): the copy breaks as if its own anim had ended. An echo or a second sender finds it broken and does nothing.
func net_recv(_word: int, _slot: int) -> void:
	if not broken and variant >= 0:
		_break()

# Pieces (0x82378fa0): one piece per part of the last anim frame ("break"), at the centre with the zero burst vector (straight up) +- 30 deg, speed 80..200,
# gravity 250, fade 3.0 s + 0.5 s, removed on a solid tile (RockPieces); a piece landing calls 0x82392350: p_com00 smoke life 0.5, scale 0.5 -> 1.5 (fix 6),
# colour word 0xff8000f0 (read RGBA: orange, alpha 0xf0), rise 4.0 (mode 5 not modelled). The pieces free themselves.
func _pieces() -> void:
	var parent := get_parent()
	if parent == null or spr == null:
		return
	var sf: SpriteFrames = spr.sprite_frames
	var st: Array = sf.get_meta("steps")["a000"]   # OPD frame index per anim step: the last one is "break"
	var h: StageHit = parent.get("hit") if "hit" in parent else null
	RockPieces.burst_parts(parent, sf, DIR % variant, int(st[st.size() - 1]), spr.material, position + Vector2(16, 8), UP, h, PIECE_LO, PIECE_HI, false,
		func(p: Vector2):
			var sm := FxSprite.smoke(parent, p, 0.5, 0.5, 1.5, 4.0, 0xf0)
			if sm != null:
				sm.modulate = Color(1.0, 128.0 / 255.0, 0.0, sm.alpha)
				sm.z_index = DrawOrder.FRONT)   # effect layer 5 (vt+0x38(5)): in front of the layer-3 objects
