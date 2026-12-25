# One heart of the Dracula form 3 charm ring (class 0x824c53d8, vtable 0x821eb908, 0x1c0 bytes; see dracula_charm.gd for the whole spec; docs/enemies/DRA3.md "RE pass 4" item C).
# Sprite p_asyu anim 2 (the big heart), layer 5, rotated to its heading. State 1 flies out from C to Q_i (0.25 s, scale 0 -> 1), 2 = hold, 4 = released (240 px/s + 480 px/s^2 along the heading),
# 5 = burst. Rule 9: not breakable.
class_name DraculaHeart extends CharlotteSpellObj

const SPR := "res://assets/enemies/boss_asyu"
const ANIM := 2
const GRAB_BOX := Rect2(-5.0, -4.0, 9.0, 10.0)   # (x - 5, y - 4) .. (x + 4, y + 6)
const SE_BURST := 0x16
const FLY_OUT := 0.5
const RELEASE_A := 480.0

var boss: Node = null
var ring: Node = null
var atk := 0.0
var flags := 0x40000022
var heading := Vector2.RIGHT
var centre := Vector2.ZERO
var target_pt := Vector2.ZERO
var state := 1
var ht := 0.0
var vel := Vector2.ZERO
var own_room := 0
var room_at: Callable = Callable()
var is_solid := Callable()   # StageHit.point
var players: Callable = Callable()
var grab_ok: Callable = Callable()
var part: Dictionary = {}
var first := true

func _ready() -> void:
	part = make_part(SPR, ANIM)
	rotation = heading.angle()   # sprite rotation = the heading's angle from (1, 0)
	scale = Vector2.ZERO
	harmful = atk > 0.0

func grab_rect() -> Rect2:
	return Rect2(position + GRAB_BOX.position, GRAB_BOX.size)

func hit_rects() -> Array:
	if dead or state < 1 or state > 4 or atk <= 0.0:
		return []
	return [grab_rect()]

func release() -> void:   # ring state 2: v = heading x 240
	if state >= 1 and state <= 3:
		state = 4
		vel = heading * 240.0

func _owner_gone() -> bool:
	return boss == null or not is_instance_valid(boss) or boss.get("removed") == true

func _room_exit() -> bool:   # 0x824c6100, on a tile contact only: the room id at position + heading x 40 differs from its own
	if not room_at.is_valid():
		return false
	return ShotTileHit.touch(is_solid, position) != 0 and int(room_at.call(position + heading * 40.0)) != own_room

func burst() -> void:   # state 5 (0x824c6240 end): five p_com00 anim-1 sparks + SE_SW_JEWEL
	if dead:
		return
	dead = true
	harmful = false
	var par := get_parent()
	var sp := vel.length()
	for i in 5:
		var v := Vector2(vel.x + randf_range(-0.3 * sp, 0.3 * sp), vel.y + randf_range(-0.3 * sp, 0.3 * sp)) * 0.5
		var s := FxSprite.spawn(par, 1, position)
		if s == null:
			continue
		s.speed_scale = 0.5
		s.vel = v
		s.accel = -v
		s.z_index = DrawOrder.layer_depth(5, 25000.0 + float(i) * 0.001)
	SePlayer.enemy_play(self, SE_BURST, position)
	queue_free()

func _try_grab() -> void:   # 0x824c5770 -> 0x824c6240: the first player this box touches that DRA3 can charm
	if not players.is_valid():
		return
	var box := grab_rect()
	for p in players.call():
		if not is_instance_valid(p) or not p.has_method("body_rect"):
			continue
		if HitCheck.overlap(box, p.body_rect()) and (not grab_ok.is_valid() or bool(grab_ok.call(p))):
			if ring != null and is_instance_valid(ring):
				ring.grab.emit(p)
			burst()
			return

func step(dt: float) -> void:
	if _owner_gone():
		dead = true
		return
	tick_part(part, dt)
	match state:
		1:
			if first:
				first = false
				scale = Vector2.ZERO
			ht += dt * 2.0   # t += dt twice per update (as written)
			if ht >= FLY_OUT:
				position = target_pt
				scale = Vector2.ONE
				vel = Vector2.ZERO
				state = 2
			else:
				var k := 2.0 * ht
				scale = Vector2.ONE * k
				position = centre.lerp(target_pt, k)
		4:
			var sp: float = vel.length() + RELEASE_A * dt
			vel = heading * sp
			position += vel * dt
	if state == 1 or state == 4:
		if _room_exit():
			burst()
			return
	if state >= 1 and state <= 4:
		_try_grab()

