## Daybreak summon marker (docs/attacks/art/weapon-art-alucard.md "Row 9" Marker; effect 0x48 B, vtable 0x821f1218, update 0x8255a2f0; sprite effect 0x822334a8 update 0x8255a548; WA-AL09e):
## SE 0x7d at the spot at t = 0; every 0.05 s one P_ARSW08 frame 103 flash at the spot (three: rotations -5, +5, 0 deg x s, mirrored when s < 0, s = -1 when the spot is left of the blade).
## Each flash: 0.1 s y-scale clamp(10 t, 0, 1), then 0.2 s alpha (1 - 5 t), removed; while it lives every 0.02 s one P_ARSW08 frame 102 sparkle (0x822501b0) at x + rand(-10, 10),
## velocity (rand(-50, 50), rand(-150, 0)), life 0.5 s, layer 5. The marker frees itself after its third flash is gone (and with its owner).
class_name DaybreakMarker extends AlucardCastObject

const ROT := [-5.0, 5.0, 0.0]
const PERIOD := 0.05

var s := 1
var flashes: Array = []   # {part, t, spark_t}
var _made := 0
var _next := 0.0

func setup_marker(at: Vector2, side: int, point: Callable) -> void:
	setup_cast(side, point, at)
	s = side
	free_with_owner = point.is_valid()
	z_index = 0   # the flashes bring the front layer themselves: made on layer 3 (0x8255a2f0), on-load slot 0x8255a4d8 sets layer 5, depth 25000.002

func _ready() -> void:
	Player.attack_se(self, 0x7d, position)

func _update(dt: float) -> void:
	if _made < 3 and age >= _next:
		var pt := WeaponArtPart.new()
		if pt.play_frame(self, WeaponArtPart.AR, "arsw08", 103, s):
			pt.pivot.rotation = -deg_to_rad(float(ROT[_made]) * s)
			pt.pivot.scale = Vector2(1.0, 0.0)
		flashes.append({"part": pt, "t": 0.0, "spark_t": 0.0})
		_made += 1
		_next += PERIOD
	for fl in flashes:
		if fl.part == null:
			continue
		fl.t += dt
		var pt: WeaponArtPart = fl.part
		var tt: float = fl.t
		if pt.pivot != null:
			if tt < 0.1:
				pt.pivot.scale = Vector2(1.0, clampf(10.0 * tt, 0.0, 1.0))
			else:
				pt.pivot.scale = Vector2.ONE
				pt.pivot.modulate.a = clampf(1.0 - 5.0 * (tt - 0.1), 0.0, 1.0)
		if tt >= 0.3:
			pt.free_part()
			fl.part = null
			continue
		fl.spark_t += dt
		while fl.spark_t >= 0.02:
			fl.spark_t -= 0.02
			_spark()
	if _made >= 3 and flashes.all(func(f): return f.part == null):
		finish()

func _spark() -> void:
	var sp := ArtSparkle.new()
	sp.setup_cast(1, owner_point if free_with_owner else Callable(), position + Vector2(randf_range(-10.0, 10.0), 0.0))
	sp.free_with_owner = free_with_owner
	sp.src_base = WeaponArtPart.AR
	sp.src_part = "arsw08"
	sp.frame = 102
	sp.vel0 = Vector2(randf_range(-50.0, 50.0), randf_range(-150.0, 0.0))
	sp.life = 0.5
	sp.z_index = 0   # its part brings layer 5 (0x8255a6f8)
	(get_parent() if get_parent() != null else self).add_child(sp)

func finish() -> void:
	for fl in flashes:
		if fl.part != null:
			fl.part.free_part()
	super.finish()
