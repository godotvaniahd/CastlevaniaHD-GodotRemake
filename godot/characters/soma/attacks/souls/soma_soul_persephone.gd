# Soma's Persephone guardian soul (RB toggle, soulset local 0x29, class 9; dispatcher case 0x29 -> 0x8252c978, vtable 0x821ef458, sprite p_gs17;
# docs/attacks/soul/persephone.md, build item SO-E6). CONFIRMED values (0x8252cc90 update, 0x8252d0d8 regions, 0x8252d9b0 place):
# - placed at Soma's feet point (body-box centre x, feet y) -/+ 8 by the facing (flip 0 at x - 8 when facing left, else flip 2 at x + 8) every frame;
# - state 0 fade-in: alpha = clamp(2.5 t) x 255, 0.4 s, then state 1 and the looped SE 0x49; state 1: anim `tier` looped (tier 0 for Persephone's cap 3); a release ->
#   anim tier + 1 once, state 2; at its end state 3: alpha 255 -> 0 over 0.4 s, state 4: SE stopped, removed;
# - regions = the shown frame's boxes: a 1-box frame registers box 0 as the attack region; a 2-box frame box 0 with flags 0x80000018 (no damage) and box 1 as the attack region;
#   a player suction point at the middle of the attack box (SuctionPoints, the point EnemyPersephone's vt+0x6c reads at (x, y - 32));
# - power = Brauner's soul row at type = tier (5 + the INT term), flags 0x80000042, re-hit 30 f. Heal (SO-G12): every enemy hit adds the tier scale 1.0 to heal_acc, healed by int() each frame.
# Same interface as the other guardian objects (SomaGuardian drives it): step(dt), release(), dead, power, hit_rects().
class_name SomaSoulPersephone extends Node2D
const DIR := "res://assets/fx/skill/gs/gs17"
const OFFSET_X := 8.0            # 0x821f8980
const FADE_IN := 0.4             # 0x821c06c4
const FADE_RATE := 2.5           # 0x821d4ac4
const FADE_OUT := 0.4
const SE_LOOP := 0x49
const FLAGS := 0x80000042
const NO_DAMAGE_FLAGS := 0x80000018

var tier := 0
var power := 0.0
var flags := FLAGS
var facing := 1
var feet_point := Callable()     # () -> Soma's feet point
var owner_facing := Callable()   # () -> Soma's facing sign (re-read every frame: slot 0x60 flips the part and restarts the anim)
var owner_gone := Callable()     # () -> true when Soma was removed
var enemy_shots := Callable()    # () -> the live enemy shot list (stage.bones): SO-P7-8, the 0x80000018 box is a guard region for them
var heal_owner := Callable()     # (int) -> heals Soma through the shared player heal (SO-G12)
var heal_acc := 0.0              # +0x17c: the contact slot 0x8252cf98 adds the tier record scale (1.0 at tier 0) per enemy hit; slot 0x64 heals int(acc) and clears it
var dead := false
var state := 0                   # +0x170
var t := 0.0
var alpha := 0.0
var released := false
var anim := 0
var anim_t := 0.0                # native OPD ticks
var anim_done := false
var data: Dictionary = {}
var spr := Sprite2D.new()
var loop_se: AudioStreamPlayer2D = null
var se_started := false

const POWER_LOCAL := 5          # Brauner's soulset record (compiled: 0x82533878(0, 5, owner, tier))

func setup_vacuum(p_tier: int, p_facing: int, dmg: float) -> void:
	tier = p_tier
	facing = -1 if p_facing < 0 else 1
	power = dmg
	set_meta("hit_flags", flags)   # SO-P5-5: 0x80000042 (persephone.md); the 0x80000018 box stays non-damage
	set_meta("knock_speed", 0.0)
	anim = tier
	var d = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")) if FileAccess.file_exists(DIR + "/object.json") else null
	data = d if d != null else {}

func _ready() -> void:
	z_index = DrawOrder.WEAPON
	spr.centered = false
	if not data.is_empty():
		spr.material = OpdLoader.make_material(DIR)
	add_child(spr)
	_place()
	_show()

func release() -> void:          # vt+0x5c: +0x16d
	released = true

func _flip() -> bool:            # flip 2 (mirrored) when Soma faces right: the art faces left
	return facing > 0

func _place() -> void:
	if not feet_point.is_valid():
		return
	var fp: Vector2 = feet_point.call()
	position = fp + Vector2(OFFSET_X * float(facing), 0.0)

func _steps() -> Array:
	if data.is_empty() or anim >= data.anims.size():
		return []
	return data.anims[anim].steps

func _frame_index() -> int:
	var steps := _steps()
	if steps.is_empty():
		return -1
	var total := 0.0
	for s in steps:
		total += float(s.dur)
	var tt := anim_t
	var loop := state <= 1
	if loop:
		tt = fposmod(tt, total - 1.0) if total > 1.0 else 0.0
	elif tt >= maxf(total - 1.0, 0.0):
		anim_done = true
		tt = maxf(total - 1.0, 0.0)
	var acc := 0.0
	for s in steps:
		acc += float(s.dur)
		if tt < acc:
			return int(s.frame)
	return int(steps[-1].frame)

func _frame_boxes() -> Array:
	var fi := _frame_index()
	if fi < 0 or fi >= data.frames.size():
		return []
	return data.frames[fi].get("boxes", [])

func _show() -> void:
	var fi := _frame_index()
	if fi < 0 or fi >= data.frames.size():
		return
	var f = data.frames[fi]
	if f.png == null:
		spr.texture = null
		return
	spr.texture = load(DIR + "/" + f.png)
	var w := float(f.w)
	spr.flip_h = _flip()
	spr.offset = Vector2(-(float(f.ox) + w) if _flip() else float(f.ox), float(f.oy))
	spr.modulate.a = alpha / 255.0

func _box_rect(b: Dictionary) -> Rect2:
	var x := float(b.x)
	if _flip():
		x = -(x + float(b.w))
	return Rect2(position + Vector2(x, float(b.y)), Vector2(float(b.w), float(b.h)))

## The attack region: box 0 of a 1-box frame, box 1 of a 2-box frame (box 0 then carries flags 0x80000018 and no damage).
func attack_box() -> Variant:
	var bs := _frame_boxes()
	if bs.is_empty():
		return null
	return _box_rect(bs[1] if bs.size() >= 2 else bs[0])

func hit_rects() -> Array:
	if dead or state >= 4:
		return []
	var r = attack_box()
	return [] if r == null else [r]

func _se(on: bool) -> void:
	if not on:
		if loop_se != null and is_instance_valid(loop_se):
			Player.attack_loop_stop(loop_se)
		loop_se = null
		return
	se_t = 0.0
	loop_se = Player.attack_loop(self, SE_LOOP, position)

var se_t := 0.0   # +0x184

func _se_follow(dt: float) -> void:   # 0x8252cc90: once a second while the sound is held
	if loop_se == null:
		return
	se_t += dt
	if se_t >= 1.0:
		se_t -= 1.0
		SePlayer.move_loop(loop_se, SePlayer.cue(SE_LOOP), position)

func step(dt: float) -> void:
	if dead:
		return
	if owner_gone.is_valid() and owner_gone.call():
		_finish()
		return
	if owner_facing.is_valid():
		var nf := -1 if int(owner_facing.call()) < 0 else 1
		if nf != facing:
			facing = nf
			if state <= 1:
				anim_t = 0.0
	_place()
	_se_follow(dt)
	if heal_acc > 0.0:   # slot 0x64 0x8252cc00
		var amt := int(heal_acc)
		if amt >= 1 and heal_owner.is_valid():
			heal_owner.call(amt)
		heal_acc = 0.0
	anim_t += dt * OpdLoader.TICK_RATE
	match state:
		0:
			t += dt
			alpha = clampf(FADE_RATE * t, 0.0, 1.0) * 255.0
			if t >= FADE_IN:
				alpha = 255.0
				state = 1
				se_started = true
				_se(true)
		1:
			if released:
				anim = tier + 1
				anim_t = 0.0
				state = 2
		2:
			_frame_index()
			if anim_done:
				state = 3
				t = 0.0
		3:
			t += dt
			alpha = maxf(255.0 - 255.0 * t / FADE_OUT, 0.0)
			if t >= FADE_OUT:
				alpha = 0.0
				state = 4
		_:
			_finish()
			return
	_guard_shots()
	var r = attack_box()
	if r != null:
		SuctionPoints.add(true, (r as Rect2).get_center())   # the player suction point at the attack box middle (0x823c3668)
	_show()

## SO-P7-8 (persephone.md "The 0x80000018 box"): box 0 of a 2-box frame is a guard region (bit 0x10) for enemy shots: every update a harmful, live shot touching it runs its guard reaction
## (the hook of the shield guard, PlayerDamage._guard_query); shots without one fly on. Not a player guard: enemy bodies are not blocked and no damage is cancelled.
func _guard_shots() -> void:
	if state >= 4 or not enemy_shots.is_valid():
		return
	var bs := _frame_boxes()
	if bs.size() < 2:
		return
	var g := _box_rect(bs[0])
	for b in enemy_shots.call():
		if not is_instance_valid(b) or not b.harmful or b.dead or not b.has_method("on_guarded"):
			continue
		var touched := false
		if b.has_method("hits_rect"):
			touched = bool(b.hits_rect(g))
		else:
			touched = HitCheck.first(b.hit_rects(), g) != null
		if not touched:
			continue
		if Callable(b, "on_guarded").get_argument_count() >= 1:
			b.on_guarded(0.0)
		else:
			b.on_guarded()

func _finish() -> void:
	_se(false)
	dead = true
	visible = false
	queue_free()

func _exit_tree() -> void:
	_se(false)
