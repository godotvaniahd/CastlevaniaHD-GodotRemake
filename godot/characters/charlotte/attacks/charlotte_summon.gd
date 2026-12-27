## Charlotte's Summon Gunman (learningset local 1, global 1862) and Summon Skeleton (local 3, global 1864), CHARLOTTE.md 3c. CONFIRMED from the exe (Ghidra 2026-10-29):
## - factory cases 1 / 3: summon 0x82577348 variant 0 / 1 at the cast point (the class of Soma's Sniper, SOULS.md); 0x82577520 makes n = 1 / 2 / 3 members for
##   type < 4 / < 8 / else; member i = 1..n (Gunman vtable 0x821f2c50, sprite data/opd/skill/mg/p_mg15.opd; Skeleton vtable 0x821f2d78, p_mg14.opd):
##   state 0 (0x8257cb58 / 0x8257e638): x = cast x + s (32 - 12 i), y = the first floor found from cast y + 32 - 64 down to + 63 (0x823c2d80) minus 16 (Gunman) /
##   20 (Skeleton) (none: - 16 / 20 - 6); waits 0.1 i s (0x821037d8);
##   state 1 (0x8257cf10 / 0x8257e988): fade in, a += 0.125 per frame, alpha 255 a, x scale a, y scale (1 - a) x 8 + 1, draw offset (0, -16) in the waits / fades and (0, 0)
##   while the shoot anim plays (SU-F1, CONFIRMED 2026-11-19);
##   state 2: anim 0 A_GUN_0 / anim 1 A_SKEL_1, the shot at the first frame (0x8257c9e0 / 0x8257e400): Gunman cue 0x6d and a bullet at + (10 s, 0) (0x82103b00),
##   the muzzle flash part (anim 5) until its anim ends; Skeleton cue 0xc8 and a bone at + (0, -22) (0x821f92f0) with v = (50 s, -160) (0x821c4524, 0x821f97e0);
##   state 3 at the anim end: fade out (a -= 0.125 per frame), removed. The members have no hit region (0x8257cf00): only the shots hurt.
## - The member's damage call (soul ids 0x18 / 0x17) is not what hits: the bullet (vtable 0x821ec258) reads (8, 1) and the bone (vtable 0x821f2988) (8, 3),
##   the learningset rows of these two spells (CharlotteSummonShot).
## The sprite offset switch (vt+0xa0 (0, -16) outside state 2) is the part draw offset (SU-F1).
class_name CharlotteSummon extends CharlotteSpellObj

const GUN_SPR := "res://assets/fx/skill/mg/mg15"
const SKEL_SPR := "res://assets/fx/skill/mg/mg14"
const STAGGER := 0.1                # 0x821037d8
const FADE := 0.125                 # 0x821dc450 per frame
const SE_GUN := 0x6d
const SE_SKEL := 0xc8
const FADE_OFFSET := Vector2(0.0, -16.0)   # SU-F1: part draw offset in states 0 / 1 and the fade out

static func count_for(type: int) -> int:   # 0x82577520 +0x179
	if type < 4:
		return 1
	return 2 if type <= 7 else 3

var skeleton := false
var idx := 1
var state := 0
var t := 0.0
var a := 0.0
var fired := false
var body: Dictionary = {}
var flash: Dictionary = {}
var on_shot: Callable = Callable()
var is_solid := Callable()
var cast := Vector2.ZERO

static func make_cast(skel: bool, facing: int, dmg: float, cast_point: Vector2, type: int, shot_cb: Callable) -> Array:
	var out := []
	for i in count_for(type):
		var m := CharlotteSummon.new()
		m.skeleton = skel
		m.dir = -1 if facing < 0 else 1
		m.power = dmg
		m.harmful = false
		m.idx = i + 1
		m.cast = cast_point
		m.on_shot = shot_cb
		m.position = cast_point + Vector2(m.dir * (32.0 - 12.0 * m.idx), 32.0)
		m.z_index = DrawOrder.FRONT   # layer 5 (0x8257c858)
		out.append(m)
	return out

func _ready() -> void:
	var spr_dir := SKEL_SPR if skeleton else GUN_SPR
	body = make_part(spr_dir, 0, false)
	flip_part(body, dir > 0)
	body.spr.modulate.a = 0.0
	body.spr.position = FADE_OFFSET
	if not skeleton:
		flash = make_part(spr_dir, 5, false)
		flash.spr.material = OpdLoader.make_material(spr_dir, OpdLoader.BLEND_ADD)   # 0x8257c858: the second part additive
		flip_part(flash, dir > 0)   # draw 0x8257c858: flip word +0x174, 2 = right; the art faces left
		flash.spr.visible = false
	_place()

func _show(p: Dictionary, tt: float) -> void:
	super._show(p, tt)
	if p.cur >= 0 and p.cur < p.frames.size():
		var fr = p.frames[p.cur]
		var o := Vector2(fr.ox - fr.get("px", 0), fr.oy - fr.get("py", 0))
		if p.spr.flip_h:
			o.x = -o.x - float(fr.w)
		p.spr.offset = o

## State 0 placement: the floor below cast y + 32 (0x823c2d80 scan -64 .. +63).
func _place() -> void:
	var foot := 20.0 if skeleton else 16.0
	var base_y := cast.y + 32.0
	var y := base_y - foot - 6.0
	if is_solid.is_valid():
		for k in range(-64, 64):
			if is_solid.call(Vector2(position.x, base_y + k)):
				y = base_y + k - foot
				break
	position.y = y

func _anim_ticks(p: Dictionary) -> float:
	var n := 0.0
	for st in p.steps:
		n += float(st.dur)
	return n

func step(dt: float) -> void:
	match state:
		0:
			t += dt
			if t >= STAGGER * idx:
				state = 1
		1:
			a = minf(a + FADE, 1.0)
			body.spr.modulate.a = a
			body.spr.scale = Vector2(a, (1.0 - a) * 8.0 + 1.0)   # SU-F1: x scale a, y scale (1 - a) 8 + 1
			if a >= 1.0:
				body.spr.scale = Vector2.ONE
				state = 2
				if skeleton:
					var spr_dir := SKEL_SPR
					body.spr.queue_free()
					body = make_part(spr_dir, 1, false)
					flip_part(body, dir > 0)
				else:
					flash.spr.visible = true
				body.spr.position = Vector2.ZERO   # draw offset (0, 0) while the shoot anim plays
				_fire()
		2:
			tick_part(body, dt)
			if not flash.is_empty() and flash.spr.visible:
				tick_part(flash, dt)
				if flash.t >= maxf(_anim_ticks(flash) - 1.0, 0.0):
					flash.spr.visible = false
			if body.t >= maxf(_anim_ticks(body) - 1.0, 0.0):
				state = 3
				body.spr.position = FADE_OFFSET   # the hand-over to the fade out restores (0, -16)
		3:
			a -= FADE
			body.spr.modulate.a = maxf(a, 0.0)
			body.spr.scale = Vector2(maxf(a, 0.0), (1.0 - a) * 8.0 + 1.0)
			if a <= 0.0:
				dead = true

func _fire() -> void:
	if fired:
		return
	fired = true
	var s: CharlotteSummonShot
	if skeleton:
		Player.attack_se(self, SE_SKEL, position)
		s = CharlotteSummonShot.make_bone(dir, power, position + Vector2(0.0, -22.0))
	else:
		Player.attack_se(self, SE_GUN, position)
		s = CharlotteSummonShot.make_bullet(dir, power, position + Vector2(10.0 * dir, 0.0))
	if on_shot.is_valid():
		on_shot.call(s)
