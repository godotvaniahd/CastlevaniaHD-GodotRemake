# Headless test: godot --headless --path godot --script res://tests/characters/kick_hit_test.gd
# Dive kick hit: the kick's attack box (OPD box 1 of anim 40 / 39) touching an enemy bounces Soma (vy -300, kick again, no double jump); a miss does not.
extends SceneTree
var th := TestHarness.new(self)
class Dummy extends EnemyBase:   # fixed hurt box
	var received_vec := Vector2.ZERO
	var received_knock := -1.0
	var received_flags := 0
	func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
		received_flags = flags
		received_vec = hit_vec
		received_knock = hit_knock
		return super(power, flags, dragon_helm, berserker)
	var rect := Rect2()
	func boxes() -> Array:
		return [rect]

func _mail_overlap(p: Player, a: SomaAttack, ej: Dictionary) -> void:
	var saved := a.enemies
	p.apply_equip(EquipStats.fold([ItemDef.of(551 + 188)]))
	for mail_first in [true, false]:
		var foe := Dummy.new()
		foe.setup("res://assets/enemies/zombi", ej)
		foe.max_hp = 200
		foe.hp = 200
		foe.def = 0
		foe.resist.fill(0)
		foe.rect = p.body_rect().merge(p.attack_rect())
		root.add_child(foe)
		a.enemies = [foe]
		if mail_first:
			a._physics_process(1.0 / 60.0)
			th.check("kick still touches during mail cooldown", p._kick_touches())
			th.check_eq("mail blocks a second body hit", foe.hp, 180.0)
		else:
			p._kick_touches()
			a._physics_process(1.0 / 60.0)
			th.check_eq("kick blocks mail on the same target", foe.hp, 200.0 - p.kick_power())
		foe.queue_free()
	a.enemies = saved
	p.apply_equip({})

func _init() -> void:
	create_timer(60.0, true, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	var h := StageHit.new()
	h.w = 40; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	var wp := ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset.json")
	var wj = JSON.parse_string(FileAccess.get_file_as_string(wp))
	var z := Dummy.new()
	var ej = JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json"))
	z.setup("res://assets/enemies/zombi", ej)
	z.rect = Rect2(-1000, 0, 10, 10)   # far away
	z.visible = true
	root.add_child(z)
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = 300.0; p.on_ground = false
	p.air = Player.Air.FALL; p.air_jump_used = true
	root.add_child(p)
	var a := SomaAttack.new()
	p.add_child(a)
	a.setup(p, SomaAttack.WEAPON_OPD, wj.records[5], 5.0, [z])
	p.attack = a
	await physics_frame
	p.script_in = Vector3(0, 1, 1); await physics_frame   # straight down kick
	p.script_in = Vector3.ZERO
	await physics_frame
	th.check("kick anim 40 (straight)", p.spr.animation == &"a040", str(p.spr.animation))
	var ar = p.attack_rect()
	th.check("kick frame has an attack box", ar != null, str(ar))
	_mail_overlap(p, a, ej)
	for i in 10: await physics_frame
	th.check("no target: still kicking", p.air == Player.Air.KICK)
	# put a target on the kick box
	ar = p.attack_rect()
	z.rect = Rect2(ar.position.x, ar.position.y + 8.0, ar.size.x, ar.size.y)
	a.knock_speed = 211.0
	var hp0 := z.hp
	await physics_frame
	await physics_frame
	th.check("hit -> bounce, rise state", p.air == Player.Air.RISE and p.vel.y < -200.0, str(p.air) + " " + str(p.vel.y))
	th.check("kick hit counted", p.kick_hits == 1, str(p.kick_hits))
	th.check_eq("straight kick ignores weapon blow", [z.received_flags, z.received_knock, z.received_vec, p.knock_field], [0x80020044, 50.0, Vector2.DOWN, 50.0])
	var lost := hp0 - z.hp
	th.check("kick damages the enemy", lost > 0.0, str(lost) + " power " + str(p.kick_power()))
	for i in 3: await physics_frame
	th.check("one hit, not every frame", is_equal_approx(hp0 - z.hp, lost), str(hp0 - z.hp))
	th.check("power = int(0.25 STR + 1)", p.kick_power() == float(int(0.25 * p.attack.strength + 1.0)), str(p.kick_power()))
	z.rect = Rect2(-1000, 0, 10, 10)
	# the Axe Knight's thrown axe is a bounce target too (V 2026-10-25)
	p.position.y -= 80.0; p.vel = Vector2.ZERO; p.air_jump_used = true
	p._air(Player.Air.KICK)
	await physics_frame
	var ax := EnemyAxe.new()
	root.add_child(ax)
	ar = p.attack_rect()
	if ar != null and p.air == Player.Air.KICK:
		ax.position = ar.get_center()
		var st := StageObjects.new()
		st.bones.append(ax)
		p.attack.stage = st
		th.check("kick box on the axe counts as a hit", p._kick_touches())
		ax.position = Vector2(-2000, 0)
		th.check("axe away: no hit", not p._kick_touches())
		# every breakable shot is a bounce target and takes the hit (V 2026-10-30: the Man-eating Plant's seeds)
		var sb := EnemySeedBall.make(ar.get_center(), 1, 0.0, 5.0)
		root.add_child(sb)
		sb.position = ar.get_center()
		st.bones.clear()
		st.bones.append(sb)
		th.check("kick box on a plant seed counts as a hit", p._kick_touches())
		th.check("the seed bursts", sb.dead)
		# the bounce reads the real region flag bit 8 of each shot (SHOT_FLAGS.md): a shot without it is no target
		var ms := EnemyMermanShot.new()
		root.add_child(ms)
		ms.position = ar.get_center()
		st.bones.clear()
		st.bones.append(ms)
		th.check("merman spit (flags %x, no bit 8): kick box on it is no hit" % ms.flags, not p._kick_touches())
		ms.flags = 0x40000009
		th.check("same shot with bit 8: counts as a hit (flag test, no class list)", p._kick_touches())
		ms.queue_free()
		var fb := EnemyFireball.new()
		root.add_child(fb)
		fb.position = ar.get_center() - Vector2(10, 0)
		st.bones.clear()
		st.bones.append(fb)
		th.check("Bone Pillar fireball (bit 8 by the owner rule): kick box on it counts as a hit", p._kick_touches())
		th.check("the fireball is stopped by the hit", fb.broken and not fb.harmful)
		var gb := EnemyGunmanBullet.new()
		root.add_child(gb)
		gb.position = ar.get_center()
		st.bones.clear()
		st.bones.append(gb)
		th.check("gunman bullet (no bit 8): no hit", not p._kick_touches())
		var cb := EnemyCreatureBall.launch(ar.get_center(), Vector2.RIGHT, 5.0)
		root.add_child(cb)
		cb.position = ar.get_center()
		st.bones.clear()
		st.bones.append(cb)
		th.check("Creature cannonball (ctor ORs 0x20108): kick box on it counts as a hit", p._kick_touches())
		th.check("the cannonball detonates", cb.blasting)
		var rn := GimmickRotateNeedle.new()
		var pillar := GimmickFirePillar.new()
		th.check("hazard flags 0x30081 / 0x30101 carry neither 0x8 nor 0x10", (rn.flags & 0x18) == 0 and (pillar.flags & 0x18) == 0)
		rn.free()
		pillar.free()
		p.attack.stage = null
		st.free()
	else:
		th.check("second kick started", false, str(p.air))
	th.finish()
