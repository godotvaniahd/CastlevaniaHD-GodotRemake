## Indra's Light (weapon row 0x1d; docs/attacks/cast-object/indras-light.md, ctor 0x82583438, update 0x82583988, box 0x82583d70): a Thunder-Demon arc (the soul's own effect class,
## ThunderDemonArc) from the spawn point to 48 px away at angle 0 or pi/4 (CONFIRMED 0x830118d0: pressed crouching with
## down + left / right held, AlucardAttack.diag_cast), endpoints jittered by rand(-3, 3) and fixed at the first update (it does not
## follow the owner); one 12 x 12 box sweeps start -> end once per 0.2 s (t = clamp(5 x sweep, 0, 1)) for 0.5 s; SE 0x81 at the spawn. The arc's width 16 / life 0.5 are the doc's
## spawner arguments mapped onto ThunderDemonArc.seg / life (the 0.5 "effect timer" is read as the arc life: INFERRED).
class_name AlucardIndrasLight extends AlucardCastObject

const LIFE := 0.5
const SWEEP := 0.2
const REACH := 48.0

var angle := 0.0
var start := Vector2.ZERO
var end := Vector2.ZERO
var sweep_t := 0.0
var _begun := false

func setup_light(facing: int, point: Callable, cast_point: Vector2, crouching: bool, down: bool) -> void:
	var dx := 5.0 if crouching else 15.0
	setup_cast(facing, point, cast_point + Vector2(dx * (-1 if facing < 0 else 1), -15.0))
	angle = PI / 4.0 if down else 0.0
	life = LIFE

func _ready() -> void:
	Player.attack_se(self, 0x81, position)

func hit_rects() -> Array:
	if dead or not _begun:
		return []
	var t := clampf(sweep_t * 5.0, 0.0, 1.0)
	var c := start.lerp(end, t)
	return [Rect2(c - Vector2(6, 6), Vector2(12, 12))]

## The Wp_Indra arc (UpdateParallel 0x82583988, PS3-indras-light-1): seg 16, no drift, no repick / rebuild, active 0.1 s then a 0.5 s fade, core y scale 0.7 -> 0.9. Set per instance
## (ThunderDemonArc's defaults stay the Thunder Demon's) and built once with them; the 0.5 s attack window (LIFE) is the weapon's own clock.
static func make_arc(p_start: Vector2, p_end: Vector2) -> ThunderDemonArc:
	var arc := ThunderDemonArc.make(p_start, p_end, RandomNumberGenerator.new())
	arc.seg = 16.0
	arc.drift = 0.0
	arc.repick = false
	arc.rebuild = false
	arc.life = 0.1
	arc.fade = 0.5
	arc.y78 = 0.7
	arc.y7c = 0.9
	arc.z_index = DrawOrder.EFFECT
	arc._rebuild()   # rebuild once with the final seg / drift (0x823638c8 builds after the spawner's stores)
	arc._angles()
	return arc

func _update(dt: float) -> void:
	if not _begun:
		_begun = true
		var tip := position + Vector2(REACH * cos(angle) * dir, REACH * sin(angle))
		start = position + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		end = tip + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		if get_parent() != null:
			get_parent().add_child(AttackFx.tag(make_arc(start, end)))
	sweep_t += dt
	if sweep_t > SWEEP:
		sweep_t = 0.0
