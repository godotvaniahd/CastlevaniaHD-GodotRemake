# Stone dust = player effect event 6 (docs/PLAYER_AILMENTS.md section 5, read 2026-11-22, CONFIRMED): every press below the tenth (on) and the break / death (off) makes
# two emitters at the body-rect middle P: chips (emitter 0x8222bb30 at P + (0, -10), radius r, n chips over 0.1 s: the first at once, then every 0.1 / (n - 1) s;
# disc point angle frand(0, 2 pi), distance sqrt(frand(0, r^2)); velocity 60 x frand(0.5, 1) towards frand(-pi, pi) as (cos(a + pi/2), cos a); gravity 200 px/s^2)
# and one smoke puff (ani_smoke02, life 1.0, scale 1 -> 1, no rise, alpha 128) at P + a disc point of radius r, in front of the chips.
# Chip (class 0x8222e358): p_com00 frame 102..106, palette row 0xa4, alpha 255 (-> 0 between 1.4 and 1.5 s), rotation frand(0, pi) + 0.3 pi t (negated while vx > 0), one
# bounce vy = -0.5 vy when it lands in a floor tile while falling, removed at 1.5 s.
# r = 7, n = 1 per press / 5 at the break; Alucard's 1/64 look (data word 0x44, stone3): r = 14, n = 2 / 10.
class_name StoneDust extends Node2D

const DIR := "res://assets/fx/common/com00"
const FIRST_FRAME := 102
const FRAME_KINDS := 5
const ROW := 0xa4
const SPEED := 60.0
const GRAVITY := 200.0
const SPIN := 0.3 * PI
const LIFE := 1.5
const FADE_FROM := 1.4
const EMIT_TIME := 0.1
const OFFSET := Vector2(0, -10)
const Z_CHIPS := 6          # player depth + 65.536 (in front of the player and its weapon)

static var _frames: Array = []
static var _tex := {}

class Chip:
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var frame := FIRST_FRAME
	var rot0 := 0.0
	var t := 0.0
	var bounced := false

var chips: Array = []
var count := 1
var radius := 7.0
var emitted := 0
var emit_t := 0.0
var rng := RandomNumberGenerator.new()
var solid: Callable = Callable()   # Vector2 (world) -> bool, floor tiles
var all_done := false
var puff: Node = null

## One call of the event: chips + puff at the body middle. `big` = the break / death (n 5, x2 for the 0x44 look), else a press (n 1).
static func burst(player, big: bool) -> StoneDust:
	if player == null or not is_instance_valid(player) or player.get_parent() == null:
		return null
	var look44: bool = player.stone_anim == 0x45
	var r := 14.0 if look44 else 7.0
	var n := (10 if look44 else 5) if big else (2 if look44 else 1)
	var mid: Vector2 = player.body_rect().get_center()
	var d := StoneDust.new()
	d.radius = r
	d.count = n
	d.rng.randomize()
	d.position = mid + OFFSET
	d.z_index = Z_CHIPS
	d.material = Dust.shift_material(ROW)
	if player.hit != null:
		d.solid = player.hit.point
	player.get_parent().add_child(d)
	d._emit_due()
	d.puff = FxSprite.smoke(player.get_parent(), mid + d._disc_point(), 1.0, 1.0, 1.0, 0.0, 128)
	if d.puff != null:
		d.puff.z_index = Z_CHIPS + 1
	return d

static func _load() -> bool:
	if not _frames.is_empty():
		return true
	if not FileAccess.file_exists(DIR + "/object.json"):
		return false
	_frames = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json")).frames
	return true

static func frame_texture(n: int) -> Texture2D:
	if not _tex.has(n):
		_tex[n] = load("%s/%s" % [DIR, _frames[n].png]) if _load() and _frames[n].get("png") != null else null
	return _tex[n]

func _disc_point() -> Vector2:
	var a := rng.randf_range(0.0, TAU)
	var r := sqrt(rng.randf_range(0.0, radius * radius))
	return Vector2(cos(a), sin(a)) * r

func _spawn_chip() -> void:
	var c := Chip.new()
	c.pos = _disc_point()
	var a := rng.randf_range(-PI, PI)
	c.vel = Vector2(cos(a), sin(a)) * SPEED * rng.randf_range(0.5, 1.0)
	c.frame = FIRST_FRAME + rng.randi_range(0, FRAME_KINDS - 1)
	c.rot0 = rng.randf_range(0.0, PI)
	chips.append(c)
	emitted += 1

## Chips due after emit_t: the first at once, the rest every 0.1 / (n - 1) s (n = 1: one at once).
func _emit_due() -> void:
	var due := count if (count == 1 or emit_t >= EMIT_TIME) else 1 + int(emit_t / (EMIT_TIME / float(count - 1)))
	while emitted < mini(due, count):
		_spawn_chip()

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	emit_t += dt
	_emit_due()
	for c in chips:
		c.t += dt
		c.pos += c.vel * dt
		c.vel.y += GRAVITY * dt
		if not c.bounced and c.vel.y > 0.0 and solid.is_valid() and solid.call(position + c.pos):
			c.bounced = true
			c.vel.y = -0.5 * c.vel.y
	chips = chips.filter(func(c): return c.t < LIFE)
	queue_redraw()
	if emitted >= count and chips.is_empty():
		all_done = true
		queue_free()

func chip_alpha(t: float) -> float:
	return 1.0 if t < FADE_FROM else clampf((LIFE - t) / (LIFE - FADE_FROM), 0.0, 1.0)

func _draw() -> void:
	if not _load():
		return
	for c in chips:
		var tex := frame_texture(c.frame)
		if tex == null:
			continue
		var f: Dictionary = _frames[c.frame]
		var rot: float = c.rot0 + SPIN * c.t
		if c.vel.x > 0.0:
			rot = -rot
		draw_set_transform(c.pos, rot, Vector2.ONE)
		draw_texture(tex, Vector2(f.ox, f.oy), Color(1, 1, 1, chip_alpha(c.t)))
