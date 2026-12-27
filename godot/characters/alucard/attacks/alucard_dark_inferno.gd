# Dark Inferno: the Hellfire cast with B still held at state time 1/3 s (roadmap M2/06, CHARACTERS.md "Alucard spells").
# Path (CONFIRMED, default.xex title update + dllAlucard): the stand state 0x17 Update 0x83011ec0, Hellfire (category 4 id 2), pushes at obj+0x238 >= 1/3 s (0x830021f8):
# B seen released -> tap = the three flames; B held -> DLL category 3, id 3 -> host factory 0 id 3 = 0x8248c500 = the DRACULA SOUL object ctor 0x824beaf0 (vtable 0x821eb540,
# sprite data/opd/skill/es/p_es05.opd), the same object Soma's Dracula soul fires (soulset row 3, desc "Launch a torrent of magical power" = learningset "Dark Inferno").
# - Spawn (0x8248c500): cast point + (+-25, 0) (0x821bd494; sign = facing); facing flag +0x170 = 2 right / 0 left -> direction sign +0x178 = +1 / -1. Damage category 0 id 3
#   (0x824bec78: soul formula d = o22 + (o24 - o22) x 0.125 x type x mastery, then + (d/64 + 0.25) x INT; type = Hellfire level - 1: the host level query
#   0x823ca6d8 remaps Alucard's soul 3 to dark magic 2), re-hit o2e 20 / 59.94 = 0.334 s, hit effect 0x758. MP: only the Hellfire 10 paid by the B request
#   (the push path 0x8244ca98 takes no MP: CONFIRMED).
# - Update 0x824bee18: state 0: position = spawn, anim 0 ("start", one pass) visible, sound 0x161 (SE_BS_DRA_DARK), room id stored. State 1: waits for the anim end, then the loop
#   anim 1 ("dark") shows; speed +0x180 = 40 (0x821d8f34), accel +0x17c = 10 (0x82103b00). State 2 (3.0 s, 0x821be748): accel += 5 per tick (0x821d8700), speed += accel x dt up to 160
#   (0x821be488); velocity = (sign x speed, 0); ten emitter slots each wait rand[0.1, 1] s and then spawn a "bom" puff (anim 2, object 0x82233840) at a polar offset
#   radius rand[8, 16] (0x821c0328 / 0x821bdd38), angle rand[-pi, pi], moving with the object's velocity of that moment.
#   State 3 (after 3 s or a blocked front): accel -= 5 per tick, speed -= accel x dt, 1 s fade (+0x188), then state 4 -> removed.
# - Block test 0x824bf918: a collision byte (0x823c2230 = the dynamic overlay byte only) at the position, or a different room id 40 px ahead (0x821f8910) -> state 3 and velocity 0.
# INFERRED / GAP: the glow object created in state 1 (0x4c bytes, class 0x821eb500), hit boxes taken from the frame boxes of the
# shown anim (24 x 24 in "dark"), blend.
class_name AlucardDarkInferno extends Node2D
const SPRITE := "res://assets/fx/skill/es/es05"
const ANIM_START := "a000"
const ANIM_DARK := "a001"
const ANIM_BOM := "a002"
const OFFSET_X := 25.0
const SPEED0 := 40.0
const ACCEL0 := 10.0
const ACCEL_STEP := 5.0
const SPEED_MAX := 160.0
const MOVE_TIME := 3.0
const FADE_TIME := 1.0
const SLOTS := 10
const AHEAD := 40.0
const PUFF_R0 := 8.0        # 0x821c0328
const PUFF_R1 := 16.0       # 0x821bdd38

var dir := 1.0
var power := 0.0
var dead := false
var state := 0
var speed := SPEED0
var accel := ACCEL0
var t := 0.0
var fade := FADE_TIME
var vel := Vector2.ZERO
var is_solid := Callable()          # StageHit.point: the base tile contact
var overlay_at := Callable()        # 0x823c2230 overlay byte test (StageHit.overlay_point); set by _add_shot (AL-I-2)
var room_of := Callable()   # StageHit.room_px (set by _add_shot)
var room0 := -1
var spr := StepSprite.new()
var slot_t := PackedFloat32Array()
var started := false

func setup_spell(facing: int, dmg: float, cast_point: Vector2) -> void:
	dir = -1.0 if facing < 0 else 1.0
	position = cast_point + Vector2(OFFSET_X * dir, 0.0)
	power = dmg

func _ready() -> void:
	z_index = DrawOrder.FRONT   # layer 5, depth 25000 (0x824bed38)
	if FileAccess.file_exists(SPRITE + "/object.json"):
		spr.sprite_frames = OpdLoader.load_object(SPRITE, true, Vector2.ZERO)
		spr.material = OpdLoader.make_material(SPRITE)
		spr.centered = false
		add_child(spr)
		spr.frame_changed.connect(_place)
		spr.play(ANIM_START)
		spr.sprite_frames.set_animation_loop(ANIM_START, false)
		spr.sprite_frames.set_animation_loop(ANIM_BOM, true)   # DI-P1: loop byte +0x68 = 1 (restarts while it fades)
		_place()
	for i in SLOTS:
		slot_t.append(randf_range(0.1, 1.0))
	Player.attack_se(self, 0x161, position)

func _place() -> void:
	if spr.sprite_frames == null or not spr.sprite_frames.has_animation(spr.animation):
		return
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[spr.animation][spr.frame]
	SpriteFlip.place(spr, o, dir < 0.0)

func _physics_process(delta: float) -> void:
	if dead:
		return
	var dt := minf(delta, Player.DT_MAX)
	var k := dt * 60.0
	if state == 0:
		state = 1
		if room_of.is_valid():
			room0 = room_of.call(position)   # room id at the start
		return
	if state == 1:
		if spr.sprite_frames == null:   # AL-I-16: no sprite (no _ready / no assets)
			state = 2
			t = 0.0
			return
		if not spr.is_playing():
			spr.play(ANIM_DARK)
			spr.sprite_frames.set_animation_loop(ANIM_DARK, true)
			_make_glow()
			state = 2
			t = 0.0
		return
	if state == 2:
		t += dt
		if t > MOVE_TIME:
			state = 3
		accel += ACCEL_STEP * k
		speed = minf(speed + accel * dt, SPEED_MAX)
		_puffs(dt)
	elif state == 3:
		accel -= ACCEL_STEP * k
		speed = maxf(speed - accel * dt, 0.0)   # fnmsubs 0x824bee8c: it brakes, about 0.2 s after the full 3 s
		fade -= dt
		if fade <= 0.0:
			state = 4
			spr.visible = false
			dead = true
			queue_free()
			return
	vel = Vector2(dir * speed, sin(20.0 * t) * 10.0)   # DI-V1: exe + PS3 wobble sin(20 t) x 10 (t frozen in state 3)
	position += vel * dt
	var other_room: bool = room_of.is_valid() and room0 >= 0 and room_of.call(position + Vector2(AHEAD * dir, 0.0)) != room0
	if state < 3 and _wall() and ((overlay_at.is_valid() and overlay_at.call(position)) or other_room):
		state = 3   # 0x824bf918: a collision byte, or another room 40 px ahead -> state 3
		vel = Vector2.ZERO   # only this update's velocity (0x824bfa70); state 3 brakes from the speed it has

## The base tile contact that runs the slot 0x824bf918; the wall effect shows once.
func _wall() -> bool:
	if ShotTileHit.touch(is_solid, position) != 0:
		ShotTileHit.once(self, position)
		return true
	return false

func _puffs(dt: float) -> void:
	for i in slot_t.size():   # AL-I-16: empty before _ready
		slot_t[i] -= dt
		if slot_t[i] < 0.0:
			slot_t[i] = randf_range(0.1, 1.0)
			_puff()

func _puff() -> void:   # "bom" puff at a polar offset rand[8, 16], drifting with the object's velocity of this moment
	if spr.sprite_frames == null or get_parent() == null:
		return
	var p := DarkPuff.new()
	p.sprite_frames = spr.sprite_frames
	p.material = spr.material
	p.centered = false
	p.z_index = z_index
	var a := randf_range(-PI, PI)
	var r := randf_range(PUFF_R0, PUFF_R1)
	var o: Vector2 = spr.sprite_frames.get_meta("offsets")[ANIM_BOM][0]
	p.position = position + o + Vector2(cos(a), sin(a)) * r
	p.acc = Vector2(vel.x, -100.0)   # DI-P1: velocity 0, acceleration (orb vx, -100) (0x821d8780)
	get_parent().add_child(p)
	p.play(ANIM_BOM)

class DarkPuff extends StepSprite:
	const LIFE := 0.7   # 0x822338e0(0.7, fx, 1): alpha (0.7 - t) / 0.7, removed at t >= 0.7
	var v := Vector2.ZERO
	var acc := Vector2.ZERO
	var age := 0.0
	func _physics_process(delta: float) -> void:
		super(delta)
		var dt := minf(delta, Player.DT_MAX)
		position += v * dt   # 0x822285a8: pos += vel dt, then vel += accel dt
		v += acc * dt
		age += dt
		modulate.a = maxf(LIFE - age, 0.0) / LIFE
		if age >= LIFE:
			queue_free()

func hit_rects() -> Array:
	if dead or (state == 3 and fade < 0.8) or spr.sprite_frames == null or not spr.sprite_frames.has_animation(spr.animation):   # DI-B1: boxes in state 0 too, none after 0.2 s of the fade (alpha < 0.8)
		return []
	var out := []
	for b in HitCheck.frame_boxes(spr.sprite_frames, spr.animation, spr.frame):
		out.append(SpriteFlip.box(b, position, dir < 0.0))
	return out

## DI-G1: the glow, a second copy of the orb sprite (same anim and frame) at scale 1.5 behind the orb, created when the loop anim starts and freed with the orb
## (blend as the orb's until the copy fields are traced).
var glow_holder: Node2D = null
var glow: AnimatedSprite2D = null
var glow_mat: ShaderMaterial = null

func _make_glow() -> void:
	if spr.sprite_frames == null or glow_holder != null:
		return
	glow_holder = Node2D.new()
	glow_holder.scale = Vector2(1.5, 1.5)
	glow_holder.z_index = -1
	glow = StepSprite.new()
	glow.sprite_frames = spr.sprite_frames
	glow_mat = Optcam.material(spr.material, 1.0, 0.05, OpdLoader.BLEND_NORMAL)   # DI-G2: shader index 5, amount 1.0, power 0.05, normal blend (0x824bee18)
	glow.material = glow_mat
	glow.centered = false
	glow_holder.add_child(glow)
	add_child(glow_holder)
	glow.play(ANIM_DARK)
	glow.frame_changed.connect(_place_glow)
	_place_glow()

func _place_glow() -> void:
	if glow == null or not glow.sprite_frames.has_animation(glow.animation):
		return
	var o: Vector2 = glow.sprite_frames.get_meta("offsets")[glow.animation][glow.frame]
	SpriteFlip.place(glow, o, dir < 0.0)

func _process(_dt: float) -> void:   # the glow copy keeps the orb's frame
	if glow != null:
		Optcam.update_quad(glow, glow_mat)
		glow_holder.scale = Vector2.ONE * maxf(1.5 - (FADE_TIME - fade if state == 3 else 0.0), 0.0)   # DI-G2: +0x18c -= dt in the fade, no alpha fade
	if glow != null and spr.animation == ANIM_DARK and glow.frame != spr.frame:
		glow.frame = spr.frame
