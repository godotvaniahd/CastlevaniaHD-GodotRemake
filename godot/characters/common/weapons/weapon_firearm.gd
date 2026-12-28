## Soma's firearm rows (type 12: 0x42 Silver Gun, 0x46 Handgun, 0x44 RPG; docs/attacks/weapon-type/firearm.md): the timed shot push of the swing Updates and the hit walk of
## the live shots. The push (0x830ab720(row, mode 1, ...)) happens once per swing (obj+0x28c) when the state time reaches 0.01668 s (guns, 0x830c10b0) / 0.2836 s (RPG,
## 0x830c10ac); a swing ended before that fires nothing. The shots live in the meta "fshots" of the attack node with the weapon snapshot (kind, power, flags, re-hit).
class_name WeaponFirearm

const ROWS := [0x42, 0x46, 0x44]
const GUN_PUSH := 0.01668
const RPG_PUSH := 0.2836

static func is_firearm_row(row: int) -> bool:
	return row in ROWS

## State time (s) of the swing at which the shot is pushed.
static func push_time(row: int) -> float:
	return RPG_PUSH if row == WeaponRocket.ROW else GUN_PUSH

static func live(atk: Node) -> Array:
	return atk.get_meta("fshots", [])

## Registers a shot / burst with the weapon it was fired with (the hand may change while it flies).
static func add(atk: Node, o: Node2D) -> void:
	o.set_meta("snap", {"kind": atk.kind, "power": atk.power(), "flags": atk.flags, "rehit_time": atk.rehit_time})
	var arr := live(atk)
	arr.append(o)
	atk.set_meta("fshots", arr)

static func push(atk: Node) -> void:
	if atk.weapon_row == WeaponRocket.ROW:
		WeaponRocket.fire(atk)
	else:
		WeaponGunShot.fire(atk)

## Hit walk (every frame): the shared target walk of the attack node; the first contact with anything ends a bullet / rocket (a guard region also shows the spark).
static func hits(atk: Node) -> void:
	var arr := live(atk).filter(func(o): return is_instance_valid(o) and not o.dead)
	atk.set_meta("fshots", arr)
	atk.foe_pass.begin()
	for o in arr:
		var rects: Array = o.hit_rects()
		if rects.is_empty():
			continue
		var snap: Dictionary = o.get_meta("snap", {})
		var guard := _guard_contact(atk, rects)
		var touched: bool = atk._apply_boxes(rects, o.done, snap)   # power, flags, re-hit list and time from the weapon snapshot; a recorded shot skips the PvP targets
		if touched and o.has_method("struck"):
			o.struck(guard)
	atk.foe_pass.end()

static func _guard_contact(atk: Node, rects: Array) -> bool:
	var in_pass: bool = atk.foe_pass.ready(atk._targets, atk.replayed or atk.skip_pvp)
	var list: Array = atk.foe_pass.targets if in_pass else atk._targets()
	var span := TargetPass.bounds_of(rects) if in_pass else Rect2()
	for i in list.size():
		if in_pass and not span.intersects(atk.foe_pass.bounds[i], true):
			continue
		var e: Variant = list[i]
		if not is_instance_valid(e) or e.removed or e.hp <= 0.0:
			continue
		var bi := HitCheck.first_hurt(rects, e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes())
		if bi >= 0 and CharacterSpells._is_guard(e, bi):
			return true
	return false
