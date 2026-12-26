# Knock-back of the weapon arts (docs/attacks/art/README.md "Power"): a weapon hit object in art mode 2 (0x82450fa8) carries flag 0x20000 whenever the row's o08 is not
# 0 and its value only when it is positive; an art object (0x82533088 category 4) the flag only when o08 < 0 and |o08|. The same for X and Y, and the next plain
# swing has the weapon's own numbers again. Real button commands on a flat floor.
# godot --headless --fixed-fps 60 --path godot --script res://tests/characters/weapon_art_knock_test.gd
extends SceneTree
const X := BelmontCommands.X
const Y := BelmontCommands.Y
const D := BelmontCommands.DOWN
const R := BelmontCommands.RIGHT
var th := TestHarness.new(self)

class Target extends Node2D:
	var hp := 1.0e9
	var removed := false
	var log: Array = []
	var hit_knock := 0.0
	var hit_from := Vector2.ZERO
	var hit_vec := Vector2.ZERO
	func target_point() -> Vector2: return position + Vector2(0, -24)
	func hurt_boxes() -> Array: return [Rect2(position + Vector2(-10, -90), Vector2(20, 90))]
	func receive_hit(power: float, flags := 0, _h := [], _m := []) -> float:
		log.append([flags & 0x20000, int(hit_knock)])
		return power

func _hits(ch: int, item: int, hand: int) -> Array:   # [the art's distinct (flag, knock), the next plain swing's]
	var w := Node2D.new()
	root.add_child(w)
	var kit := CharacterRegistry.kit(ch)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = TestHarness.flat_floor(480)
	p.use_script = true
	p.position = Vector2(300, 480)
	var foes := []
	for i in range(-6, 12):
		if i == 0: continue
		var t := Target.new()
		t.position = Vector2(300 + 24 * i, 480)
		w.add_child(t)
		foes.append(t)
	w.add_child(p)
	kit.build(p, null, SaveData.new())
	p.attack.enemies = foes
	p.fx = 300.0; p.fy = 480.0; p.position = Vector2(300, 480)
	p.facing = 1
	var d := ItemDef.of(item)
	p.attack.set_hands(d, d)
	for i in 20: await physics_frame
	var arts: WeaponArts = p.skill
	for k in [D, D | R, R, R | (X if hand == 0 else Y)]:
		arts.script_keys = k
		await physics_frame
	arts.script_keys = 0
	var out := []
	for t in foes: t.log.clear()
	for i in 200: await physics_frame
	var seen := {}
	for t in foes:
		for h in t.log: seen[h] = true
	out.append(seen.keys())
	for t in foes: t.log.clear()
	p.attack.request(0)
	for i in 100: await physics_frame
	seen = {}
	for t in foes:
		for h in t.log: seen[h] = true
	out.append(seen.keys())
	w.queue_free()
	await process_frame
	return out

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	# [character, item, art row, what the targets see: flag, knock]
	for c in [[1, 131, 3, 0x20000, 0], [1, 52, 4, 0x20000, 0], [2, 115, 16, 0x20000, 0], [2, 133, 17, 0x20000, 150], [2, 114, 21, 0x20000, 200],
			[1, 62, 5, 0x20000, 200], [1, 58, 0x12, 0, 150], [1, 129, 0, 0x20000, 350], [2, 58, 0x12, 0, 150]]:
		var d := ItemDef.of(c[1])
		var kb := d.weapon_knockback()
		for hand in 2:
			var r := await _hits(c[0], c[1], hand)
			var name_ := "%s art %d %s" % [d.item_name, c[2], "XY"[hand]]
			th.check_eq("row of " + name_, WeaponArts.row_of(d), c[2])
			th.check_eq(name_ + ": flag, knock", r[0], [[c[3], c[4]]])
			th.check_eq(name_ + ": the next plain swing", r[1], [[0x20000 if kb != 0 else 0, maxi(kb, 0)]])
	th.finish()
