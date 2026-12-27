## Hexplosives shot (dllshotFCcurseexpl.dll, FUMA.md 3). The bomb (anim 32, frame 56) rolls at 149.85 px/s along the facing, falls at 119.88 px/s while there is no
## floor under it and follows the floor otherwise; after 1.0 s, or when its ceiling / left / right probe (+-8 px) touches, it bursts into n sparks (3 / 4 / 5 by
## level) at 180 x i / (n - 1) degrees, 149.85 px/s along the angle (anim 33, frame 55, lives 0.4 s, not mirrored by the facing). The bomb is gone after the burst.
class_name FumaHexplosive extends BelmontShot

const SET := "fuma"
const SPEED := 149.85
const FALL := 119.88
const LIFE := 1.0
const SPARK_LIFE := 0.4
const ANIM_BOMB := 32
const ANIM_SPARK := 33
const PROBE := 8.0
const SPAWN := Vector2(0, 4)

## Spark angle in degrees, -1 = this is the bomb.
var angle := -1.0
var burst_done := false
## A probe touched in the last update: the bomb bursts in the next one (state 1, FU-H2).
var probe_hit := false

func _init() -> void:
	dll_shell = true

static func count_for(level: int) -> int:
	return FumaStar.count_for(level)

func setup_bomb(r: int, lvl: int, facing: int, dmg: float, at: Vector2) -> void:
	base_dir = "res://assets/players/"
	setup(r, lvl, facing, dmg, at)
	vel = Vector2(SPEED * dir, FALL)

func setup_spark(deg: float) -> void:
	angle = deg
	var a := deg_to_rad(deg)
	vel = Vector2(SPEED * cos(a), -SPEED * sin(a))

func _start() -> void:
	z_index = DrawOrder.FRONT   # the shot DLL gives part 0 layer 5
	if angle < 0.0:
		# A low cast can already straddle the floor before the first move.
		if stage_hit != null and _support(int(floor(position.x)), int(floor(position.y))):
			vel.y = 0.0
		set_anim(SET, ANIM_BOMB)
		Player.attack_se(self, 0xb4, position)
	else:
		set_anim(SET, ANIM_SPARK)

## The signed floor result ends one pixel above the surface. Align the
## bomb bottom on landing without climbing a wall through its centre.
func _support(px: int, py: int) -> bool:
	var correction: int = stage_hit.floor_ofs(px, py + int(PROBE), false, true)
	if correction == 0:
		return false
	if vel.y > 0.0 and correction >= -int(PROBE):
		position.y = float(py + correction + 1)
	return true

func _update(dt: float) -> void:
	_anim_step(dt, true)
	if angle >= 0.0:
		if age > SPARK_LIFE:
			remove()
		return
	# state 1 (a probe touched in the last update): burst now (FU-H2)
	if probe_hit:
		_burst()
		return
	# the four shell probes (0x82490310) at integer points (FU-H2): floor (0, 8) with one-way floors, ceiling (0, -8), left / right (+-8, 0)
	var px := int(floor(position.x))
	var py := int(floor(position.y))
	var on_floor := false
	var touch := false
	if stage_hit != null:
		on_floor = _support(px, py)
		py = floori(position.y)
		touch = stage_hit.ceil_ofs(px, py - int(PROBE), true) != 0 or stage_hit.edge_l(px - int(PROBE), py, true) != 0 or stage_hit.edge_r(px + int(PROBE), py, true) != 0
	else:
		on_floor = solid_at(position + Vector2(0, PROBE))
		touch = solid_at(position + Vector2(0, -PROBE)) or solid_at(position + Vector2(-PROBE, 0)) or solid_at(position + Vector2(PROBE, 0))
	vel.y = 0.0 if on_floor else FALL
	if age > LIFE:
		_burst()
	elif touch:
		probe_hit = true

func _burst() -> void:
	if burst_done:
		return
	burst_done = true
	var n := count_for(level)
	for i in n:
		var s := FumaHexplosive.new()
		adopt(s)
		s.base_dir = base_dir
		s.position = position
		s.setup_spark(180.0 * float(i) / float(n - 1))
		if add_shot.is_valid():
			add_shot.call(s)
		elif get_parent() != null:
			get_parent().add_child.call_deferred(s)
	Player.attack_se(self, 0x37, position)
	remove()

## V-OBSERVED (Xenia 2026-10-28), CONFIRMED (+0x44 / +0x48 for the bomb only): the bomb explodes on hitting an enemy or a breakable shot (the sparks pierce).
func _on_enemy(_e: Node2D) -> void:
	if angle < 0.0:
		_burst()

## Slot +0x40 (`0x84912030`, FU-H1): a guard region bursts the bomb and ends a spark.
func _on_solid() -> void:
	if angle < 0.0:
		_burst()
	else:
		harmful = false
		remove()
