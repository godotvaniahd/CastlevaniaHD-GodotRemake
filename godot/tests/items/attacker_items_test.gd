# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/attacker_items_test.gd
# Roadmap M1/73 ITEM-3, ITEM-5, ITEM-10: Dragon Helm and Berserker Mail on the wearer's weapon, spell, familiar and Dual Crush hits (0x8245f3c8, 0x8245f478,
# attackers 0x8245f328), Miser Ring attack power (0x8245f188), Spiked Mail before the dive kick (0x8244a450).
extends SceneTree
var th := TestHarness.new(self)
var enemy_json: Dictionary

class Foe extends EnemyBase:
	var rect := Rect2()
	func boxes() -> Array:
		return [rect]
	func contact_boxes() -> Array:
		return []

class Shot extends Node2D:
	var power := 100.0
	var dead := false
	var rect := Rect2()
	func hit_rects() -> Array:
		return [rect]
	func step(_dt: float) -> void:
		pass

func _guard(n: String) -> ItemDef:
	var t := ItemCatalog.table(4)
	for i in t.size():
		if str(t[i].get("name", "")) == n:
			return ItemDef.of(551 + i)
	return null

func _wear(p: Player, worn: Array) -> void:
	p.apply_equip(EquipStats.fold(worn.map(_guard), 12))

func _foe(rect: Rect2, def := 50.0) -> Foe:
	var e := Foe.new()
	e.setup("res://assets/enemies/zombi", enemy_json)
	e.rect = rect
	e.max_hp = 1000.0
	e.hp = 1000.0
	e.def = def
	e.resist.fill(0)
	e.visible = true
	root.add_child(e)
	e.set_physics_process(false)
	return e

func _player(at: Vector2) -> Player:
	var h := StageHit.new()
	h.w = 80
	h.h = 60
	h.data.resize(h.w * h.h * 2)
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = at.x
	p.fy = at.y
	p.position = at
	root.add_child(p)
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup_default(p, null)
	p.attack = a
	return p

func _lost(e: Foe) -> float:
	var d := snappedf(1000.0 - e.hp, 0.01)
	e.free()
	return d

func _init() -> void:
	create_timer(25.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	SaveData.set_current(SaveData.new_game())
	enemy_json = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json"))
	var box := Rect2(300, 300, 20, 20)
	var p := _player(Vector2(310, 320))
	var mate := _player(Vector2(900, 320))
	p.set_physics_process(false)
	mate.set_physics_process(false)
	p.attack.set_physics_process(false)
	mate.attack.set_physics_process(false)
	await physics_frame
	# --- ITEM-3: power 100 against DEF 50
	var want := {"nothing": 60.35, "Dragon Helm": 67.5, "Berserker Mail": 90.53}
	for worn in want:
		_wear(p, [] if worn == "nothing" else [worn])
		var e := _foe(box)
		p.attack.enemies = [e]
		p.attack.hit_targets([box], {}, 100.0, 0, {}, 0.5)
		th.check_near("weapon hit, " + worn, _lost(e), want[worn], 0.011)
		e = _foe(box)
		var spells := CharacterSpells.new()
		spells.player = p
		spells.enemies = [e]
		var s := Shot.new()
		s.rect = box
		root.add_child(s)
		spells.shots = [s]
		spells._physics_process(1.0 / 60.0)
		th.check_near("spell hit, " + worn, _lost(e), want[worn], 0.011)
		e = _foe(box)
		var g := SomaGuardian.new()
		g.player = p
		g.enemies = [e]
		g.bats = [s]
		g._step_bats(1.0 / 60.0)
		th.check_near("familiar hit, " + worn, _lost(e), want[worn], 0.011)
		g.bats = []
		g.free()
		spells.free()
		s.free()
	_wear(p, ["Berserker Mail"])
	_wear(mate, ["Berserker Mail"])
	var both := []
	for partner in [null, mate]:
		var u := UnionObject.new()
		u.setup(p, partner, UnionTable.PHLEGETHON, 0)
		u.power = 100.0
		u.flags = 0
		var e := _foe(box)
		p.attack.enemies = [e]
		u.apply_hits([box])
		both.append(_lost(e))
		u.free()
	th.check("a Dual Crush counts both players' mail", absf(both[0] - 90.53) < 0.011 and absf(both[1] - 135.79) < 0.011, str(both))
	var after := _foe(box)
	p.attack.enemies = [after]
	p.attack.hit_targets([box], {}, 100.0, 0, {}, 0.5)
	th.check_near("the next own swing counts one", _lost(after), 90.53, 0.011)
	_wear(mate, [])
	# --- ITEM-5
	_wear(p, [])
	var plain: float = p.attack.power()
	var plain_x: float = p.attack.hand_power(0)
	var got := []
	for c in [[["Miser Ring"], 1500000], [["Miser Ring"], 10000000], [["Miser Ring", "Miser Ring"], 10000000], [["Miser Ring"], 99999999], [["Miser Ring"], 0]]:
		_wear(p, c[0])
		p.gold = c[1]
		got.append([snappedf(p.attack.power() - plain, 0.001), snappedf(p.attack.hand_power(0) - plain_x, 0.001)])
	th.check_eq("gold bonus: 1.5M +1.5, 10M +10 / two rings +20, cap +10, no gold 0", got, [[1.5, 1.5], [10.0, 10.0], [20.0, 20.0], [10.0, 10.0], [0.0, 0.0]])
	p.gold = 10000000
	p.attack.hand_defs[1] = null
	th.check_eq("an empty Y hand stays 0", p.attack.hand_power(1), 0.0)
	var ring := 551 + ItemCatalog.table(4).find(ItemCatalog.table(4).filter(func(r: Dictionary) -> bool: return str(r.get("name", "")) == "Miser Ring")[0])
	var save := SaveData.current()
	save.set_gold(10000000)
	var axe := save.equip(1, 0)
	th.check_eq("the Grimoire shows it", GrimoireStats.compute(save, 1, {0: axe, 1: 0, 6: ring}).ATK - GrimoireStats.compute(save, 1, {0: axe, 1: 0}).ATK, 10)
	for id in range(1, 12):   # every kit's own power() goes through the shared formula
		var kit := CharacterRegistry.kit(id)
		if kit == null:
			continue
		var q := Player.new()
		q.def = kit.player_def()
		q.hit = p.hit
		q.use_script = true
		q.position = Vector2(700, 320)
		root.add_child(q)
		kit.build(q, null, save)
		q.set_physics_process(false)
		q.gold = 10000000
		_wear(q, [])
		var base: float = q.attack.power()
		_wear(q, ["Miser Ring"])
		th.check_near("kit %d (%s) gets the bonus" % [id, q.def.key if q.def != null else "?"], q.attack.power() - base, 10.0, 0.001)
		q.free()
	p.gold = 0
	# --- ITEM-10: a straight dive kick whose box and whose body reach the enemy in the same frame
	mate.free()
	for worn in [[], ["Spiked Mail"]]:
		var k := _player(Vector2(600, 300))
		k.on_ground = false
		k.air = Player.Air.FALL
		k.air_jump_used = true
		await physics_frame
		k.script_in = Vector3(0, 1, 1)
		await physics_frame
		k.script_in = Vector3.ZERO
		await physics_frame
		_wear(k, worn)
		var hits0: int = k.kick_hits
		var kick: float = k.kick_power()
		var e := _foe(k.body_rect().merge(k.attack_rect()).grow(12.0), 0.0)
		k.attack.enemies = [e]
		await physics_frame
		await physics_frame
		th.check_near("kick and body first touch together, %s" % ("Spiked Mail costs 20" if worn else "the kick's own damage"), 1000.0 - e.hp, 20.0 if worn else kick, 0.011)
		th.check("the kick bounces either way", k.kick_hits == hits0 + 1 and k.vel.y < 0.0, "%s %s" % [k.kick_hits, k.vel.y])
		e.free()
		k.free()
	th.finish()
