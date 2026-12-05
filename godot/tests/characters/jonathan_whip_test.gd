# Headless test: godot --headless --path godot --script res://tests/characters/jonathan_whip_test.gd
# Roadmap M2/07 J1: Jonathan's Vampire Killer lash (docs/JONATHAN.md 2): body anim per stance, recovery, stroke pick, weapon offset, boxes per tick,
# 28-frame re-hit and ATK from the subweapon levels.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	var got: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func receive_hit(power: float, _flags := 0) -> float:
		got.append(power)
		return power

func _player(world: Node2D) -> Player:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/jonathan/jonathan.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	return p

# One lash from a set posture: stance "stand" / "crouch" / "rise" / "fall", aim = held direction (x, y +1 = down).
func _swing(p: Player, atk: JonathanAttack, stance: String, aim := Vector2.ZERO) -> bool:
	atk.cancel()
	atk.cooldowns = [0.0, 0.0]
	atk.script_aim = aim
	p.on_ground = stance in ["stand", "crouch"]
	p.crouching = stance == "crouch"
	p.down_input = stance == "crouch" or aim.y > 0.0
	p.air = Player.Air.NONE if p.on_ground else (Player.Air.FALL if stance == "fall" else Player.Air.RISE)
	return atk.request(0)

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = ItemCatalog.default_json_dir()
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world)
	var d := Dummy.new()
	d.position = Vector2(340, FLOOR)
	world.add_child(d)
	var save := SaveData.new()
	var atk := JonathanAttack.new()
	p.add_child(atk)
	atk.setup_jonathan(p, null, p.def, save)
	atk.enemies = [d]
	p.attack = atk
	await physics_frame
	# --- data: Vampire Killer from the start gear
	th.check_eq("def: char 3, key Jonathan, weapon char 3", [p.def.char_id, p.def.key, p.def.weapon_char_id], [3, "Jonathan", 3])
	th.check_eq("def: stats 300 / 100, STR 5 INT 3 CON 7 MND 4 LCK 6", [p.def.hp, p.def.mp, p.def.str_stat, p.def.int_stat, p.def.con, p.def.mnd, p.def.lck], [300.0, 100.0, 5.0, 3.0, 7.0, 4.0, 6.0])
	th.check_eq("Vampire Killer: type 0x11, row 123", [atk.item_type, atk.weapon_row], [0x11, 123])
	th.check_eq("weapon sprite wp75", atk.weapon_dir.ends_with("players/wp75"), true)
	th.check_eq("ATK 3 / 60", [atk.atk_min, atk.atk_max], [3.0, 60.0])
	th.check_eq("re-hit 28 frames", is_equal_approx(atk.rehit_time, 28.0 / 59.94), true)
	th.check_eq("anim map: 0xbb 0xbc 0xbd 0xc1 0xbf 0xc0 -> OPD 34 36 38 66 35 37", [p.def.opd_of(0xbb), p.def.opd_of(0xbc), p.def.opd_of(0xbd), p.def.opd_of(0xc1), p.def.opd_of(0xbf), p.def.opd_of(0xc0)], [34, 36, 38, 66, 35, 37])
	th.check_eq("recovery ids stand 35, crouch 37", atk.recovery_ids, [35, 37])
	# --- anim per stance, stroke pick, weapon offset
	var cases := [
		["stand", Vector2.ZERO, "a034", 0, 0.0],
		["stand", Vector2(0, 1), "a034", 0, 0.0],
		["crouch", Vector2(0, 1), "a036", 0, 16.0],
		["rise", Vector2.ZERO, "a038", 0, 0.0],
		["rise", Vector2(0, 1), "a066", 1, 0.0],   # the diagonal stroke uses the falling pose (its hand is where the whip starts, V 2026-10-30)
		["fall", Vector2.ZERO, "a038", 0, 0.0],   # W1: 0xc1 only with down held (0x83131cd0), whatever vy
		["fall", Vector2(0, 1), "a066", 1, 0.0],
	]
	for c in cases:
		var ok := _swing(p, atk, c[0], c[1])
		th.check_eq("%s %s: swing accepted" % [c[0], c[1]], ok, true)
		th.check_eq("%s %s: body %s, stroke %d, offset y %d" % [c[0], c[1], c[2], c[3], c[4]], [atk.body_anim(), atk.stroke, atk.weapon_offset_y()], [c[2], c[3], c[4]])
		th.check_eq("%s %s: weapon 35 ticks" % [c[0], c[1]], int(atk.weapon_ticks()), 35)
	# --- boxes per tick (stand, horizontal; feet origin, facing right)
	_swing(p, atk, "stand")
	p.facing = 1
	atk.tick = 19.0
	var b := atk.boxes()
	th.check_eq("tick 19: crack box -3,-48 76x16 and 2,-55 32x12", b.size() == 2 and b[0] == Rect2(p.position + Vector2(-3, -48), Vector2(76, 16)) and b[1] == Rect2(p.position + Vector2(2, -55), Vector2(32, 12)), true)
	atk.tick = 25.0
	b = atk.boxes()
	th.check_eq("tick 25: extended box 19,-41 64x8", b.size() == 1 and b[0] == Rect2(p.position + Vector2(19, -41), Vector2(64, 8)), true)
	atk.tick = 0.0
	b = atk.boxes()
	th.check_eq("tick 0: -17,-28 32x12", b.size() == 1 and b[0] == Rect2(p.position + Vector2(-17, -28), Vector2(32, 12)), true)
	_swing(p, atk, "stand", Vector2(0, 1))
	atk.tick = 19.0
	b = atk.boxes()
	th.check_eq("stand + down is horizontal (V): tick 19 crack box", b.size() == 2 and b[0] == Rect2(p.position + Vector2(-3, -48), Vector2(76, 16)), true)
	_swing(p, atk, "fall", Vector2(0, 1))
	atk.tick = 19.0
	b = atk.boxes()
	th.check_eq("air + down is diagonal: tick 19: 42,-1 16x16 and 24,-29 20x20", b.size() == 2 and b[0] == Rect2(p.position + Vector2(42, -1), Vector2(16, 16)) and b[1] == Rect2(p.position + Vector2(24, -29), Vector2(20, 20)), true)
	_swing(p, atk, "crouch", Vector2(0, 1))
	atk.tick = 19.0
	b = atk.boxes()
	th.check_eq("crouch lash is horizontal (V): tick 19 boxes shifted +16", b.size() == 2 and b[0] == Rect2(p.position + Vector2(-3, -32), Vector2(76, 16)), true)
	# --- an air lash that lands becomes the stand lash: the body leaves the jump anim (V 2026-10-26)
	_swing(p, atk, "fall", Vector2(0, 1))
	atk.tick = 10.0
	th.check_eq("air lash body is the falling anim before landing", atk.body_anim(), "a066")
	p.on_ground = true
	p.air = Player.Air.NONE
	atk._physics_process(1.0 / 60.0)
	th.check_eq("landed air lash: body is the stand lash anim, still attacking", [atk.body_anim(), atk.attacking, atk.body_change_pending], ["a034", true, true])

	# --- re-hit 28 frames: hits of one lash against a standing target
	atk.cancel()
	atk.rehit.clear()
	d.got.clear()
	_swing(p, atk, "stand")
	var frames: Array = []
	for i in 40:
		var n: int = d.got.size()
		atk._physics_process(1.0 / 60.0)
		if d.got.size() > n:
			frames.append(i)
	th.check_eq("re-hit: second hit 29 steps of 1/60 s later (28 / 59.94 s = 0.467 s)", frames.size() >= 2 and frames[1] - frames[0] == 29, true)
	# --- ATK from the subweapon levels (use-counter levels; the item nibble only says owned)
	var ids := atk.skill_ids()
	th.check_eq("skill list = subweapons 1551..1562", [ids.size(), int(ids[0]), int(ids[-1])], [12, 1551, 1562])
	th.check_eq("no levels: weapon ATK 3", is_equal_approx(atk.power(), 3.0 + (3.0 / 64.0 + 0.25) * 5.0), true)
	for id in ids:
		_level(save, int(id), 9)
	th.check_eq("all level 9: weapon ATK 60", is_equal_approx(atk.power(), 60.0 + (60.0 / 64.0 + 0.25) * 5.0), true)
	for id in ids:
		save.set_count(int(id), 0)
		save.set_subweapon_counter(3, int(id), 0)
	_level(save, 1551, 4)
	_level(save, 1552, 2)
	var w := 3.0 + 57.0 * 6.0 / 108.0
	th.check_eq("levels 4 + 2: ATK 3 + 57 x 6 / 108", is_equal_approx(atk.power(), w + (w / 64.0 + 0.25) * 5.0), true)
	# --- an air lash keeps the facing: steering the other way does not turn him until it ends (V 2026-10-30)
	p.on_ground = false
	p.position.y = FLOOR - 80.0; p.fy = p.position.y
	p.facing = 1
	p.use_script = true
	p.script_in = Vector3(-1, 0, 0)
	_swing(p, atk, "fall")
	for i in 5:
		await physics_frame
	th.check_eq("air lash running: facing stays right with left held", [atk.attacking, p.facing], [true, 1])
	atk.cancel()
	await physics_frame
	th.check_eq("air, no swing: left held turns him", p.facing, -1)
	th.finish()

## Owns subweapon `id` at level `lv` through its use counter (the item nibble is only 'owned').
func _level(save: SaveData, id: int, lv: int) -> void:
	save.set_count(id, 1)
	save.set_subweapon_counter(3, id, 0 if lv <= 1 else int(SaveData.LEVEL_THRESHOLDS[lv - 2]))

