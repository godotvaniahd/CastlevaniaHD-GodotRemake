## Charlotte's Nightmare (learningset local 0, global 1861), CHARLOTTE.md 3c. CONFIRMED from the exe (Ghidra 2026-10-29): factory case 0 builds the generic moving
## weapon class 0x824c85c0(8, 0) (vtable 0x821ebc18, the class of weapon type 15, YOKO.md 2), damage (8, 0) = its row, at cast point + (32 x dir, 0) (0x821bf808);
## sprite data/opd/enemy/evil/p_evil.opd static frame 44 (0x824c8838; the Evil / "Nightmare" face). Update 0x824c89c8:
## - state 0: scale += 2 / s (0x821d8f38), no hit; at scale 1: state 1, vx = 80 x dir (0x821d64d0), hit on;
## - state 1: speed += 40 / s (0x821d8f34) up to 160 (0x821be488); after 2 s (+0x190 = 0x821d8f38): state 3, hit off;
## - state 3: speed -= 200 / s (0x821d7aa4), alpha -= 1.5 / s (0x821c67c8), scale += 0.3 / s (0x821c1240); state 2 (after a tile contact, or 20 s in slot 5
##   0x824c8970): stopped, alpha -= 1 / s, scale += 0.3 / s; removed at alpha 0;
## - cue 0x94 every 0.2 s in states 0 and 1; the sprite turns at -dir x pi / 2 rad/s (static init 0x82836538); an after-image every 0.02 s while state < 2
##   (0x824c9110, NM-A1 built: spinning p_evil anim 9 wisps, nightmare.md "Exe read 2026-11-19");
## - contacts: enemy hurt boxes are stubs (it pierces); the tile callback 0x824c9070 stops it in state 1 (hit off, state 2) unless the contact kind has bit 0x10 / 0x20.
## Frame 44 is placed by its OPD pivot (78, 71): image (-31, -31) 64 x 64 and box (-21, -22) 45 x 45 from the object point, mirrored for a left cast (TR-2, CONFIRMED 2026-11-27).
## INFERRED: every tile contact counts (the contact kinds are not decoded).
class_name CharlotteNightmare extends CharlotteSpellObj

const SPR := "res://assets/enemies/evil"
const FRAME := 44
const OFFSET := 32.0               # 0x821bf808
const PROBE := 20.0                # tile probe +0x34 / +0x38 = (20 dir, 20) (0x824c8838)
const GROW := 2.0                  # 0x821d8f38
const V0 := 80.0                   # 0x821d64d0
const ACC := 40.0                  # 0x821d8f34
const VMAX := 160.0                # 0x821be488
const FLY := 2.0
const BRAKE := 200.0               # 0x821d7aa4
const FADE3 := 1.5                 # 0x821c67c8
const GROW_OUT := 0.3              # 0x821c1240
const LIFE := 20.0                 # 0x820f8cdc
const SPIN := PI / 2.0             # 0x828ff834
const BOX := Vector2(45, 45)       # frame 44 box
const CUE := 0x94
const CUE_EVERY := 0.2             # 0x82103d38
const WISP_GAP := 0.02             # 0x821c2cb4

var state := 0
var speed := V0
var scale_v := 0.0
var alpha := 1.0
var fly := FLY
var cue_t := 0.0
var spr: Sprite2D = null
var is_solid := Callable()
var pre_hit: StageHit = null       # SO-P6-2: ctor 0x824c85c0 sets shell +0x15e = 1 (set by the Soma soul host; Charlotte's own cast is the same exe object, her list is M2/22)
var launch_room := -1
var emit_t := 0.0                  # NM-A1: 0.02 s countdown (+0x188)
var wisps_made := 0                # NM-A1 (tests)

static func make(facing: int, dmg: float, cast_point: Vector2) -> CharlotteNightmare:
	var n := CharlotteNightmare.new()
	n.dir = -1 if facing < 0 else 1
	n.power = dmg
	n.harmful = false
	n.position = cast_point + Vector2(OFFSET * n.dir, 0.0)
	n.z_index = DrawOrder.SHOT   # shot base 0x82481d60: layer 3, depth 24934.464
	return n

func _ready() -> void:
	var p := make_part(SPR, 0)
	p.steps = [{"frame": FRAME, "dur": 1}]
	p.cur = -1
	_show(p, 0.0)
	spr = p.spr
	# TR-2: frame 44 at its OPD pivot, image (-31, -31) from the object point (rotation and scale about it)
	spr.flip_h = dir < 0
	if p.frames.size() > FRAME:
		var f: Dictionary = p.frames[FRAME]
		var o := Vector2(float(f.ox) - float(f.px), float(f.oy) - float(f.py))
		if dir < 0:
			o.x = -(o.x + float(f.w))
		spr.offset = o
	spr.scale = Vector2.ZERO

func hit_rects() -> Array:
	if dead or not harmful:
		return []
	return [Rect2(position + Vector2(-24.0 if dir < 0 else -21.0, -22.0), BOX)]   # NM-B1 / TR-2: the frame box as is, never scaled, mirrored

## NM-G1: slot +0x90 (PS3 OnShieldHitCallback, Xenon 0x824c90d0): a guard region stops the ball in state 1 (hit off, velocity 0, state 2).
func _on_solid() -> void:
	if state == 1:
		harmful = false
		speed = 0.0
		state = 2

func _precheck(at: Vector2) -> bool:
	if pre_hit == null:
		return true
	return ShotTilePrecheck.passes(pre_hit, at, Vector2(dir * speed, 0.0), launch_room)

func step(dt: float) -> void:
	age += dt
	if pre_hit != null and launch_room < 0:
		launch_room = pre_hit.room_px(position)
	if state < 2:
		emit_t -= dt
		if emit_t <= 0.0:
			emit_t = WISP_GAP
			_wisp()
		cue_t -= dt
		if cue_t < 0.0:
			cue_t = CUE_EVERY
			Player.attack_se(self, CUE, position)
	match state:
		0:
			scale_v += GROW * dt
			if scale_v >= 1.0:
				scale_v = 1.0
				state = 1
				harmful = true
				cue_t = 0.0
		1:
			position.x += dir * speed * dt   # base 0x824823a0 moves first, the update accelerates after it
			if speed < VMAX:
				speed += ACC * dt
			fly -= dt
			if fly < 0.0:
				state = 3
				harmful = false
			else:
				var tip := position + Vector2(PROBE * dir, PROBE)
				var tile := ShotTileHit.touch(is_solid, tip)
				if tile != 0 and _precheck(tip):
					ShotTileHit.once(self, tip)
					if tile & 0x30 == 0:   # the slot lets slope cells with half-cell bits pass
						state = 2   # 0x824c9070
						harmful = false
		2:
			alpha -= dt
			scale_v += GROW_OUT * dt
		3:
			position.x += dir * speed * dt
			speed = maxf(speed - BRAKE * dt, 0.0)
			alpha -= FADE3 * dt
			scale_v += GROW_OUT * dt
	if state < 2 and age > LIFE:
		state = 2
		harmful = false
	if alpha < 0.0:
		dead = true
		return
	spr.rotation -= dir * SPIN * dt
	spr.scale = Vector2(scale_v, scale_v)
	spr.modulate.a = alpha

## NM-A1 (0x824c9110, CONFIRMED 2026-11-19): a spinning p_evil wisp (anim 9 one-shot, frames 45..57, additive) peels off the ball: random angle a, x scale S - S t, y scale 3 S t,
## orbit offset 24 S at angle 2 pi - a turning 2 pi rad/s for 0.2 s (sign by the facing: INFERRED +1 for a left cast), drifting with the ball's velocity at its spawn plus
## (-20 cos a, 20 sin a) px/s (both stop once the ball leaves state 1 / is gone); freed when anim 9 ends.
func _wisp() -> void:
	if get_parent() == null:
		return
	wisps_made += 1
	var w := Wisp.new()
	w.owner_ball = self
	w.dir = dir
	w.s = scale_v
	w.a = randf_range(0.0, TAU)
	w.vel = Vector2(dir * speed if state == 1 else 0.0, 0.0)
	w.drift = Vector2(-20.0 * cos(w.a), 20.0 * sin(w.a))
	w.position = position
	w.z_index = DrawOrder.ENEMY   # its own part: layer 3, depth 10000 (the part default 0x8223f810; nobody sets another)
	get_parent().add_child(w)

class Wisp extends CharlotteSpellObj:
	var owner_ball: CharlotteNightmare
	var s := 1.0
	var a := 0.0
	var vel := Vector2.ZERO
	var drift := Vector2.ZERO
	var part: Dictionary = {}
	var base := Vector2.ZERO
	var t := 0.0

	func _ready() -> void:
		harmful = false
		part = make_part(SPR, 9, false)
		part.spr.flip_h = dir < 0
		_mirror(part)
		part.spr.material = OpdLoader.make_material(SPR, OpdLoader.BLEND_ADD)
		base = position

	func _show(p: Dictionary, tt: float) -> void:
		super._show(p, tt)
		_mirror(p)

	## TR-2: each frame at its own OPD offset (pivot 0 for frames 45..57), mirrored about the object point for a left cast.
	func _mirror(p: Dictionary) -> void:
		var s: Sprite2D = p.spr
		if p.cur < 0 or p.cur >= p.frames.size():
			return
		var f: Dictionary = p.frames[p.cur]
		var o := Vector2(f.ox, f.oy)
		if s.flip_h and s.texture != null:
			o.x = -(o.x + float(s.texture.get_width()))
		s.offset = o

	func step(dt: float) -> void:
		t += dt
		if not is_instance_valid(owner_ball) or owner_ball.state >= 2:
			vel = Vector2.ZERO
			drift = Vector2.ZERO
		var turn := 1.0 if dir < 0 else -1.0
		if t <= 0.2:
			a += TAU * dt * turn
		base += (vel + drift) * dt
		var o := Vector2(cos(TAU - a), sin(TAU - a)) * 24.0 * s
		position = base + o
		var sp: Sprite2D = part.spr
		sp.rotation = -a
		sp.scale = Vector2(s - s * t, 3.0 * s * t)
		tick_part(part, dt)
		var total := 0.0
		for st in part.steps:
			total += float(st.dur)
		if part.t >= maxf(total - 1.0, 0.0):
			dead = true
