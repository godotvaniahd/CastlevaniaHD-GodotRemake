# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/enemies/shot_player_contact_test.gd
# FI-P1 and SHOT-HIT-1 (roadmap M2/08, M4/ENEMY_ROUTINES): an enemy shot that hurts a player runs its own end (0x823c5098 message 2). A hit the player refuses
# (untouchable, or blocked by Impervious Mail) sends it nothing and it flies on.
extends SceneTree
var th := TestHarness.new(self)
var p: Player
var dmg: PlayerDamage
var st: StageObjects
var world: Node2D

func _make(n: String) -> Node2D:
	var at := p.body_rect().get_center()
	var s: Node2D
	match n:
		"fireball":
			s = EnemyFireball.new()
			s.facing = 1
			s.position = at - Vector2(10, 0)
		"arrow":
			s = EnemyArrow.new()
			s.dir = Vector2.RIGHT
			s.on_sound = func(_i: int, _p: Vector2) -> void: pass
			s.position = at - Vector2(10, 0)
		"bubble":
			s = EnemyBubble.new()
			s.scale0 = 0.6
			s.scale1 = 0.6
			s.state = 1
			s.position = at
		"demonseed":
			s = EnemyDemonseed.new()
			s.position = at
		"seed ball":
			s = EnemySeedBall.make(at, 1, 0.0, 20.0)
		"cannonball":
			s = EnemyCreatureBall.launch(at, Vector2.RIGHT, 20.0)
		"scythe":
			s = DeathScythe.make(1, at, Vector2.RIGHT, false, 20.0, world)
		_:
			s = EnemyGlyphShot.new()
			s.setup_glyph({"ignis": ShanoaGlyphShot.ID0, "grando": ShanoaGlyphShot.ID0 + 1}[n], 1, 20.0, at)
	world.add_child(s)
	s.set_physics_process(false)
	if n == "scythe":
		s.state = 2
		s.harmful = true
	elif n in ["ignis", "grando"]:   # in flight, its first box on the player
		s.state = 2
		if n == "ignis":
			s.fx[0].visible = true
		s.position += at - (s.hit_rects()[0] as Rect2).get_center()
	s.atk = 20.0
	return s

func _ended(n: String, s: Variant) -> bool:
	if not is_instance_valid(s) or s.is_queued_for_deletion():
		return true
	match n:
		"fireball":
			return s.broken and not s.harmful
		"arrow":
			return s.knocked and not s.harmful
		"cannonball":
			return s.blasting
		"ignis", "grando":
			return s.state == 3
	return s.dead or s.hit_rects().is_empty()

func _shoot(n: String) -> Array:   # [HP lost, the shot ended]
	p.hp = p.max_hp
	p.hurt_t = 0.0
	p.knock = false
	p.on_ground = true
	dmg.hit_count = 0
	var s := _make(n)
	th.check(n + ": reaches the player", HitCheck.first(s.hit_rects(), p.body_rect()) != null, str(s.hit_rects()))
	st.bones = [s]
	dmg._physics_process(1.0 / 60.0)
	st.bones = []
	var out := [p.hp < p.max_hp, _ended(n, s)]
	if is_instance_valid(s):
		s.queue_free()
	return out

func _init() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	world = Node2D.new()
	root.add_child(world)
	p = Player.new()
	p.hit = StageHit.new()
	p.hit.w = 60
	p.hit.h = 60
	p.hit.data.resize(60 * 60 * 2)
	p.use_script = true
	p.fx = 400
	p.fy = 400
	p.position = Vector2(400, 400)
	world.add_child(p)
	p.set_physics_process(false)
	st = StageObjects.new()
	dmg = PlayerDamage.new()
	dmg.setup(p, st)
	p.damage = dmg
	p.add_child(dmg)
	dmg.set_physics_process(false)
	await physics_frame
	for n in ["fireball", "arrow", "bubble", "demonseed", "seed ball", "cannonball", "scythe", "ignis", "grando"]:
		dmg.post_inv = 0.0; dmg.rehit_list.clear()
		th.check_eq(n + ": hurts the player and ends", _shoot(n), [true, true])
		dmg.post_inv = 1.0
		th.check_eq(n + ": flies on past an untouchable player", _shoot(n), [false, false])
		dmg.post_inv = 0.0; dmg.rehit_list.clear()
		p.apply_equip({"stat": {0x1c: 50}})
		dmg.roll_override = 0
		th.check_eq(n + ": flies on after a block", _shoot(n), [false, false])
		dmg.roll_override = -1
		p.apply_equip({})
	st.free()
	th.finish()
