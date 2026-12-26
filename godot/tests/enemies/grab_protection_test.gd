# Nobody grabs a protected player: 0x82451df8 (untouchable 0x82451e70, or any running entry of the victim's list +0xb34) is asked by every grab: the iron maiden 0x823943b0,
# Astarte 0x82262ee0, Dracula's heart 0x824c6240, the Creature 0x823180e8, the Imp 0x8232a8e8, the Succubus 0x8234adc8. The maiden and the Imp refuse a petrified one too.
# godot --headless --fixed-fps 60 --path godot --script res://tests/enemies/grab_protection_test.gd
extends SceneTree
var th := TestHarness.new(self)
var p: Player
var female: Player

func _player(ch: int) -> Player:
	var kit := CharacterRegistry.kit(ch)
	var q := Player.new()
	q.def = kit.player_def()
	q.hit = TestHarness.flat_floor(480)
	q.use_script = true
	q.position = Vector2(400, 480)
	root.add_child(q)
	kit.build(q, null, SaveData.new())
	q.fx = 400.0; q.fy = 480.0; q.on_ground = true
	var d := PlayerDamage.new()
	d.setup(q, StageObjects.new())
	q.damage = d
	q.add_child(d)
	d.set_physics_process(false)
	q.set_physics_process(false)
	return q

func _enemy(script_class: Variant, dir: String, q: Player) -> EnemyBase:
	var e: EnemyBase = script_class.new()
	e.position = q.position
	root.add_child(e)
	var path := "res://assets/enemies/%s" % dir
	e.setup(path, JSON.parse_string(FileAccess.get_file_as_string(path + "/enemy.json")), q)
	e.set_physics_process(false)
	return e

## `grab` is asked for a free player, after a hit (1.0 s entry), and, with `stone`, for a petrified one.
func _case(name_: String, q: Player, grab: Callable, stone := false) -> void:
	q.damage.rehit_list.clear()
	th.check_eq(name_ + ": a free player is taken", bool(grab.call()), true)
	q.held_by = null
	q.possessed_by = null
	q.damage.arm(0x40000002, 1.0)
	th.check_eq(name_ + ": not while the protection after a shot runs", bool(grab.call()), false)
	q.held_by = null
	q.possessed_by = null
	q.damage.rehit_list.clear()
	if stone:
		q.ailments.has[PlayerAilments.STONE] = true
		th.check_eq(name_ + ": not while petrified", bool(grab.call()), false)
		q.ailments.has[PlayerAilments.STONE] = false
		q.held_by = null
		q.possessed_by = null

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	p = _player(1)
	female = _player(6)
	await physics_frame
	_case("iron maiden", p, func() -> bool: return GimmickIronMaiden.catchable(p, true), true)
	p.on_ground = true
	p.crouching = true
	th.check_eq("iron maiden: a crouching or sliding player is taken (posture 1)", GimmickIronMaiden.catchable(p, true), true)
	p.crouching = false
	p.on_ground = false
	th.check_eq("iron maiden: nobody walks in through the air (posture 2 / 3)", GimmickIronMaiden.catchable(p, true), false)
	th.check_eq("... the Puppet Master's order takes him from there", GimmickIronMaiden.catchable(p, false), true)
	p.on_ground = true
	p.set_meta("skeleton", true)
	th.check_eq("... but no skeleton", GimmickIronMaiden.catchable(p, false), false)
	p.remove_meta("skeleton")
	var asyu := _enemy(EnemyAsyu, "boss_asyu", p) as EnemyAsyu
	_case("Astarte", p, func() -> bool: return asyu.catchable(p))
	var imp := _enemy(EnemyImp, "imp", p) as EnemyImp
	_case("Imp", p, func() -> bool:
		imp.held = null
		imp.state = EnemyImp.S_POSSESS
		imp.sub = 4
		imp.t = 0.0
		imp.position = imp._box_top(p) + Vector2(1, 1)
		imp._possess(1.0 / 60.0)
		return imp.held == p, true)
	var cr := _enemy(EnemyCreature, "frank", p) as EnemyCreature
	var grab := func() -> bool:
		cr.position = p.position
		cr.grabbed = null
		cr._go(EnemyCreature.S_GRAB)
		cr.t = EnemyCreature.GRAB_T[0]
		cr._grab(false)
		return cr.grabbed == p
	_case("Creature", p, grab)
	p.equip_stat[0x1c] = 50   # block chance (Impervious armour): no part of 0x823180e8
	th.check_eq("Creature: a block chance does not stop the grab", bool(grab.call()), true)
	p.equip_stat.erase(0x1c)
	p.held_by = null
	var su := _enemy(EnemySuccubus, "sakyu", p) as EnemySuccubus
	var boxed := false
	for a in su.spr.sprite_frames.get_animation_names():
		for f in su.spr.sprite_frames.get_frame_count(a):
			su.spr.play(a)
			su.spr.frame = f
			if not boxed and su.boxes().size() >= 2:
				boxed = true
				p.position = (su.boxes()[1] as Rect2).get_center() + Vector2(0, 20)
				p.fx = p.position.x; p.fy = p.position.y
				_case("Succubus", p, func() -> bool: return su._touch_player() and su._can_hold())
				p.on_ground = false
				th.check_eq("Succubus: no latch on a player in the air (0x823498b8)", su._touch_player() and su._can_hold(), false)
				p.on_ground = true
	th.check("Succubus: a frame with two boxes was found", boxed)
	var d3 := DraculaForm3.new()
	d3.hp = 100.0
	var aux := DraculaForm3Aux.new(d3)
	_case("Dracula's heart", female, func() -> bool: return aux._can_grab(female))
	female.possessed_by = imp
	th.check_eq("Dracula's heart: not a player somebody else controls (+0x93c)", aux._can_grab(female), false)
	female.possessed_by = null
	d3.free()
	th.finish()
