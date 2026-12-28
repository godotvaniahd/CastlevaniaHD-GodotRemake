# Headless test: godot --headless --path godot/godot --script res://tests/characters/alucard_weapon_behind_test.gd
# Alucard's weapon draws behind his body (item update 0x8246feb0, vt+0x418 = 1): in front while the body shows the first frame of the swing (start 0x8246fc70: depth + 0.1), behind from the
# second frame on (body step +0x58 above 1: depth - 0.1) until the next swing; fist weapons (type 10) stay in front. The other characters' weapons never change. Built 2026-12-28.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

func _player() -> Player:
	var world := Node2D.new()
	root.add_child(world)
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	var a := AlucardAttack.new()
	p.add_child(a)
	a.setup_alucard(p, null, p.def)
	p.attack = a
	return p

## [z minus body z in the frames before the body's second frame, after it]
func _swing(p: Player, id: int, crouch := false, jump := false) -> Array:
	var a: AlucardAttack = p.attack
	a.set_hands(ItemDef.of(id), null)
	p.script_in = Vector3(0, 0, 1 if crouch else 0)
	for i in 14: await physics_frame
	if jump:
		p.on_ground = false; p.vel = Vector2(0, -200)
		await physics_frame
	a.cooldowns = [0.0, 0.0]
	var early := {}; var late := {}
	if not a.request(0): return ["no swing"]
	for i in 60:
		await physics_frame
		if not a.attacking: break
		var d: int = signi(a.spr.z_index - p.spr.z_index)
		if a._b_prior == 0 and a._b_step <= 1: early[d] = true
		else: late[d] = true
	p.script_in = Vector3.ZERO
	for i in 40: await physics_frame
	return [early.keys(), late.keys()]

func _init() -> void:
	create_timer(80.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	GameInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset_named.json")):
		ItemCatalog.json_dir = ProjectSettings.globalize_path("res://assets/json")
	var p := _player()
	for i in 3: await physics_frame
	th.check_eq("Alucard Sword, standing: front, then behind", await _swing(p, 51 + 16), [[1], [-1]])
	th.check_eq("the next swing starts in front again", await _swing(p, 51 + 16), [[1], [-1]])
	th.check_eq("crouching", await _swing(p, 51 + 16, true), [[1], [-1]])
	th.check_eq("in the air", await _swing(p, 51 + 16, false, true), [[1], [-1]])
	var fist := -1
	for r in 0x96:
		var d := ItemDef.of(51 + r)
		if d != null and d.weapon_type() == WeaponTypes.CESTUS if d != null and d.has_method("weapon_type") else false: fist = 51 + r; break
	if fist > 0:
		th.check_eq("a fist weapon (%d) stays in front" % fist, await _swing(p, fist), [[1], [1]])
	th.check("rule: only swing mode 1, not type 10", PlayerSystems.weapon_behind({"swing_mode": 1}, 4) and not PlayerSystems.weapon_behind({"swing_mode": 1}, WeaponTypes.CESTUS) and not PlayerSystems.weapon_behind({"swing_mode": 0}, 4) and not PlayerSystems.weapon_behind({"swing_mode": 2}, 4))
	th.finish()
