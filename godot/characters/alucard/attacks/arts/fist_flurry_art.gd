## Weapon arts row 11 Kaiser Knuckle and row 23 Rapier: the punch / thrust flurry (docs/attacks/art/weapon-art-alucard.md rows 11 / 23, ctors 0x82572080 / 0x82570978, update 0x82572570 / 0x82570e38,
## boxes 0x82572aa0 / 0x825713e0). Position = cast + (8 f, -15) (Rapier: y + 19; its x lane is untraced: 8 f used), follows the owner. Every period (min(re-hit, cap): Kaiser cap 0.1 s -> 0.0667 s, Rapier cap 0.05 s; WA-AL11c) one record
## {x = rand(-4, 4), y = rand(-8, 8), speed 320 f, age 0} (Kaiser: SE 0x1d); speed += -3200 f x dt, x += speed dt; records die at 0.1 s. Box 0 of the sprite frame per live record
## (Kaiser p_aru_00 anim 0x4b, Rapier P_ARSW10 anim 0x14). The object ends at once when the host removes it (state 0x27 ended / slot timer, WA-G4) or when freed.
class_name FistFlurryArt extends AlucardCastObject

const REC_LIFE := 0.1
const ACCEL := -3200.0
var rapier := false
var period := 0.1
var _acc := 0.0
var recs: Array = []   # {x, y, speed, age, part (Rapier) / spr (Kaiser copy of the shared part's frame)}
var shared: WeaponArtPart = null   # Kaiser (WA-AL11b c): ONE p_aru_00 anim 0x4b part, every record drawn with its current frame

func setup_art(facing: int, point: Callable, cast_point: Vector2, p_rapier: bool, rehit := INF) -> void:
	rapier = p_rapier
	# WA-AL11c: period = min(object re-hit +0x114 (set by the shot base ctor before the start slot), cap); cap Kaiser 0.1 s, Rapier 0.05 s
	# (start slots 0x825723e8 / 0x82570cd0, CONFIRMED). Kaiser o26 4 f -> 0.0667 s.
	var cap := 0.05 if rapier else 0.1
	period = minf(rehit, cap) if rehit > 0.0 else cap
	setup_cast(facing, point, cast_point + (Vector2(0.0, 19.0) if rapier else Vector2(8.0 * (-1 if facing < 0 else 1), -15.0)))   # WA-AL23b: Rapier = cast + (0, +19)
	_acc = 0.0   # WA-AL11b (a): the spawn clock starts at 0, the first record after one full period

## Host slot removal (object vt+0x5c, `0x825729ac`): all fists vanish at once, no linger (WA-G4; the `+0x178` linger flag has no writer in the exe).
func host_remove() -> void:
	finish()

func stop() -> void:
	host_remove()

func _make_rec() -> void:
	var r := {"x": randf_range(-4.0, 4.0), "y": randf_range(-8.0, 8.0), "speed": 320.0 * dir, "age": 0.0, "part": null, "spr": null}
	if rapier:
		var pt := WeaponArtPart.new()
		pt.use_pivot = true   # frame offsets are image-space: the frame pivot (px, py) is the part origin (step 12 render: without it the blade hung 29 px below the feet)
		pt.play_frame(self, WeaponArtPart.AR, "arsw10", 0x14, dir)   # static frame part (WA-AL23b)
		r.part = pt
		Player.attack_se(self, 0x1e, position + Vector2(r.x, r.y))
	else:
		if shared == null:
			shared = WeaponArtPart.new()
			shared.play(self, WeaponArtPart.PL, "aru_00", 0x4b, dir, true)
			shared.pivot.visible = false   # only its current frame is read; each record shows a copy
		var sp := Sprite2D.new()
		sp.centered = false
		sp.material = shared.sprite.material
		sp.z_index = DrawOrder.FRONT   # layer 5
		add_child(sp)
		r.spr = sp
		Player.attack_se(self, 0x1d, position)
	recs.append(r)

func _update(dt: float) -> void:
	_follow()
	if not owner_point.is_valid():   # the owner was removed: a flurry must not outlive its world (step 12 free test)
		finish()
		return
	_acc += dt   # the exe spawn loop ignores the linger flag +0x178 (WA-AL11b b): records keep coming during the 1.0 s
	while _acc > period:
		_acc -= period
		_make_rec()
	if shared != null:
		for _r in recs:   # AL-P3-4 (d): the shared part is drawn once per live record (0x825729d0), so it advances once per record
			shared.advance(dt)
	for r in recs:
		r.age += dt
		r.speed += ACCEL * dir * dt
		r.x += r.speed * dt
		if rapier:
			var pt: WeaponArtPart = r.part
			pt.play_frame(self, WeaponArtPart.AR, "arsw10", 0x14 + mini(3, int(r.age / 0.025)), dir)
			if pt.pivot != null:
				pt.pivot.position = Vector2(r.x, r.y)
		elif shared != null and shared.sprite != null:
			var sp: Sprite2D = r.spr
			sp.texture = shared.sprite.texture
			sp.flip_h = shared.sprite.flip_h
			sp.position = Vector2(r.x, r.y) + shared.sprite.position
	var keep := []
	for r in recs:
		if r.age >= REC_LIFE:
			_free_rec(r)
		else:
			keep.append(r)
	recs = keep

func _free_rec(r: Dictionary) -> void:
	if r.part != null:
		r.part.free_part()
	if r.spr != null and is_instance_valid(r.spr):
		r.spr.queue_free()

func hit_rects() -> Array:
	if dead:
		return []
	var out := []
	for r in recs:
		var pt: WeaponArtPart = r.part if rapier else shared
		if pt == null or pt.boxes.is_empty():
			continue
		var b: Rect2 = pt.box   # box 0 of the record's current frame (Kaiser: the shared part's frame)
		if dir < 0:
			b = Rect2(-(b.position.x + b.size.x), b.position.y, b.size.x, b.size.y)
		out.append(Rect2(position + Vector2(r.x, r.y) + b.position, b.size))
	return out

func finish() -> void:
	for r in recs:
		_free_rec(r)
	recs.clear()
	if shared != null:
		shared.free_part()
		shared = null
	super.finish()
