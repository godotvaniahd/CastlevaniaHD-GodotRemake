# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/armour_hit_effects_test.gd
# Roadmap M1/73 ITEM-6 and ITEM-4: armour element resistance on contact, shots and Survival hits (0x82452198), the resisted element left out of the hit
# effect (0x8244c3b4), and Astral Brooch / Blood Cloak MP at the end of a hit taken (0x8244c698). Every hit goes through PlayerDamage._physics_process.
extends SceneTree
var th := TestHarness.new(self)
const SLASH := 0x20
const STAB := 0x80
const FIRE := 0x100
var p: Player
var dmg: PlayerDamage
var st: StageObjects
var cues: Array = []

class Toucher extends EnemyBase:
	var fl := 0x40000001
	func contact_shapes() -> Array:
		return [Rect2(position - Vector2(20, 60), Vector2(40, 80))]
	func contact_flags() -> int:
		return fl

class Shot extends Node2D:
	var harmful := true
	var dead := false
	var atk := 100.0
	var flags := 0x40000001
	func hit_rects() -> Array:
		return [Rect2(position - Vector2(20, 60), Vector2(40, 80))]

func _guard(n: String) -> ItemDef:
	var t := ItemCatalog.table(4)
	for i in t.size():
		if str(t[i].get("name", "")) == n:
			return ItemDef.of(551 + i)
	return null

func _ready_for_hit(worn: Array) -> void:
	p.apply_equip(EquipStats.fold(worn.map(_guard), 12))
	p.equip_def = 0.0   # DEF 0 / MND 0: only the resistance is measured
	p.con_bonus = 0.0
	p.mnd_bonus = 0.0
	p.dead = false
	p.down = false
	p.hp = 1000.0
	p.hurt_t = 0.0
	p.knock = false
	p.on_ground = true
	dmg.post_inv = 0.0; dmg.rehit_list.clear()
	dmg.hit_count = 0
	cues.clear()

func _hit(worn: Array, flags: int, by_shot := false) -> float:
	_ready_for_hit(worn)
	var e := Toucher.new()
	var s := Shot.new()
	e.position = p.position
	s.position = p.position
	e.visible = true
	e.hp = 1.0
	e.atk = 100.0
	e.fl = 0x40000001 | flags
	s.flags = 0x40000001 | flags
	root.add_child(e)
	root.add_child(s)
	st.static_enemies = [] if by_shot else [e]
	st.bones = [s] if by_shot else []
	dmg._physics_process(1.0 / 60.0)
	st.static_enemies = []
	st.bones = []
	e.free()
	s.free()
	return 1000.0 - p.hp

func _init() -> void:
	create_timer(25.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	p = Player.new()
	p.hit = StageHit.new()
	p.hit.w = 40
	p.hit.h = 40
	p.hit.data.resize(40 * 40 * 2)
	p.fx = 320
	p.fy = 320
	p.position = Vector2(320, 320)
	p.use_script = true
	root.add_child(p)
	p.set_physics_process(false)
	p.con = 0
	p.mnd = 0
	p.max_hp = 1000.0
	p.sound_made.connect(func(cue: Variant, _at: Vector2) -> void: cues.append(cue))
	st = StageObjects.new()
	dmg = PlayerDamage.new()
	dmg.setup(p, st)
	p.damage = dmg
	p.add_child(dmg)
	dmg.set_physics_process(false)
	await physics_frame
	# --- ITEM-6
	for shot in [false, true]:
		var by := "shot" if shot else "contact"
		th.check_eq(by + ": no armour takes 100 of each element", [SLASH, STAB, FIRE].map(func(f: int) -> float: return _hit([], f, shot)), [100.0, 100.0, 100.0])
		th.check_eq(by + ": Chain Mail Slash 90, Stab 110, both 100, none 100", [SLASH, STAB, SLASH | STAB, 0].map(func(f: int) -> float: return _hit(["Chain Mail"], f, shot)), [90.0, 110.0, 100.0, 100.0])
		th.check_eq(by + ": Flame Necklace Fire 80", _hit(["Flame Necklace"], FIRE, shot), 80.0)
		th.check_eq(by + ": Berserker Mail Slash 150, then its own x1.5", _hit(["Berserker Mail"], SLASH, shot), 225.0)
		th.check_eq(by + ": a percent hit ignores resistance", _hit(["Chain Mail"], SLASH | 0x10000, shot), 1000.0)
	p.enchant_stat = {SomaSouls.RESIST_OFFSET[3]: 30}
	th.check_eq("a Fire resist soul adds to the armour", [_hit([], FIRE), _hit(["Flame Necklace"], FIRE)], [70.0, 50.0])
	p.set_meta("skeleton", true)
	th.check_eq("a skeleton has neither", _hit(["Flame Necklace"], FIRE), 100.0)
	p.set_meta("skeleton", false)
	p.enchant_stat = {}
	StageSession.play_mode = StageSession.MODE_SURVIVAL
	_ready_for_hit(["Chain Mail"])
	Pvp.victim_hit(p, true, 100.0, 0x80000001 | SLASH, p.position.x + 10.0)
	th.check_eq("Survival hit: Chain Mail Slash 90", 1000.0 - p.hp, 90.0)
	StageSession.play_mode = StageSession.MODE_SOLO
	_hit([], SLASH)
	th.check("an unresisted Slash sounds as Slash", cues.has(SePlayer.hit_cue(SLASH)), str(cues))
	_hit(["Chain Mail"], SLASH)
	th.check("a resisted Slash sounds as a plain hit", cues.has(SePlayer.HIT_DEFAULT) and not cues.has(SePlayer.hit_cue(SLASH)), str(cues))
	_hit(["Chain Mail"], STAB)
	th.check("a weakness keeps the element sound", cues.has(SePlayer.hit_cue(STAB)), str(cues))
	# --- ITEM-4
	var gains := []
	for worn in [[], ["Astral Brooch"], ["Blood Cloak"], ["Astral Brooch", "Blood Cloak"]]:
		p.mp = 10.0
		_hit(worn, 0)
		gains.append(p.mp - 10.0)
	th.check_eq("MP per hit taken: none 0, one item 1, both 2", gains, [0.0, 1.0, 1.0, 2.0])
	p.mp = p.max_mp
	_hit(["Astral Brooch", "Blood Cloak"], 0)
	th.check_eq("full MP stays full", p.mp, p.max_mp)
	p.mp = 10.0
	_hit(["Astral Brooch"], 0x10000)   # 100 % of max HP
	th.check("a lethal hit gives nothing", p.dead and p.mp == 10.0, "%s %s" % [p.dead, p.mp])
	p.dead = false
	p.mp = 10.0
	_ready_for_hit(["Astral Brooch"])
	dmg.take_hit(100.0, p.position.x, false, 0x10001)
	th.check_eq("a percent hit counts", p.mp, 11.0)
	p.mp = 10.0
	dmg.take_hit(100.0, p.position.x, false, 0x40000001)
	th.check_eq("a hit ignored during the hurt state gives nothing", p.mp, 10.0)
	_ready_for_hit(["Astral Brooch", "Impervious Mail"])
	dmg.roll_override = 0
	dmg.take_hit(100.0, p.position.x, false, 0x40000001)
	th.check_eq("a blocked hit gives nothing", [p.mp, p.hp], [10.0, 1000.0])
	st.free()
	th.finish()
