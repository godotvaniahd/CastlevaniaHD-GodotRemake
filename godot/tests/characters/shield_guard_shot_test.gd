# Headless test: godot --headless --path godot --script res://tests/characters/shield_guard_shot_test.gd
# Shot guard reaction (docs/attacks/weapon-type/shield.md "Shot guard reaction", SH-G2..SH-G5) and Ice Fang's guard state (IF-G1).
extends SceneTree
var th := TestHarness.new(self)

class GuardContact extends Node2D:
	func native_contact_region(_rect: Rect2, _point: Vector2, _hit: StageHit, _guard: bool) -> Dictionary:
		return {"flags": 0x40000009}

class FakeShot extends Node2D:   # a class whose exe guard slot is empty: no on_guarded
	var harmful := true
	var dead := false
	var atk := 50.0
	var flags := 0x40000009
	var rect := Rect2()
	var reacted := 0
	var hit_hurt := 0
	func hit_rects() -> Array:
		return [rect]
	func on_player_hit() -> void:
		hit_hurt += 1

func _player(world: Node2D) -> Player:
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	var h := StageHit.new()
	h.w = 60
	h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((480 >> 4) * h.w + tx) * 2 + 1] = 3
	p.hit = h
	p.use_script = true
	p.fx = 200.0
	p.fy = 480.0
	p.on_ground = true
	p.position = Vector2(200, 480)
	world.add_child(p)
	return p

# AL-I-11: Brauner ink reaches a shield only through its own query
func _ink(world: Node2D, at: Vector2, anim: int) -> BraunerInk:
	var k := BraunerInk.new()
	k.position = at
	world.add_child(k)
	k.set_physics_process(false)
	k.position = at
	k.vel = Vector2(40, -60)
	k._part.set_anim(anim, true)
	return k

func _inks(world: Node2D, p: Player, dmg: PlayerDamage, st: StageObjects, g: Rect2) -> void:
	var at := Vector2(g.end.x + 1.0, g.get_center().y)
	var keep := p.knock_field
	p.knock_field = 300.0
	var k := _ink(world, at, 0x1b)
	st.bones = [k]
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("AL-I-11 ink over the guard: state 2, hit off", [k.state, k.hit_on], [2, false])
	th.check_eq("AL-I-11 velocity (+300, 0) " + str(k.vel), k.vel.distance_to(Vector2(300, 0)) <= 1.0, true)
	var v := k.vel
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("AL-I-11 no second reaction", [k.vel, k.hurt_rect()], [v, Rect2()])
	var k0 := _ink(world, at, 0x1a)
	st.bones = [k0]
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("AL-I-11 anim 0x1a has no boxes: nothing", [k0.state, k0.vel, k0.hit_on], [1, Vector2(40, -60), true])
	p.knock_field = 0.0
	var k1 := _ink(world, at, 0x1b)
	st.bones = [k1]
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("AL-I-11 knock field 0: state 2, v 0", [k1.state, k1.vel], [2, Vector2.ZERO])
	p.knock_field = 300.0
	var hurt := p.hurt_t
	p.hurt_t = 1.0
	var k2 := _ink(world, at, 0x1b)
	st.bones = [k2]
	th.check_eq("AL-I-11 the player is invincible", dmg.invincible(), true)
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("AL-I-11 the ink reacts to an invincible player's shield", [k2.state, k2.hit_on], [2, false])
	p.hurt_t = hurt
	p.knock_field = keep
	for n in [k, k0, k1, k2]:
		n.queue_free()
	st.bones = []

func _guard_pair() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world)
	var kit := CharacterRegistry.kit(2)
	kit.build(p, null, SaveData.new())
	await physics_frame
	var atk := p.attack as AlucardAttack
	var sh: AlucardShield = p.guard_shield
	var item: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			item = d
			break
	atk.set_hands(item, null)
	p.facing = 1
	sh.script_hold = 0
	for i in 3:
		await physics_frame
	var g := sh.guard_rect()
	var dmg := PlayerDamage.new()
	var st := StageObjects.new()
	dmg.setup(p, st)
	p.max_hp = 300.0
	p.hp = 300.0
	_inks(world, p, dmg, st, g)
	var body := p.body_rect()
	# SH-G2: an empty-slot shot (no on_guarded) passes the shield: no reaction, no on_player_hit fallback, no damage from the guard pair, then it hurts at the body
	var shot := FakeShot.new()
	shot.rect = Rect2(g.get_center() - Vector2(1, 1), Vector2(2, 2))
	th.check_eq("SH-G2 geometry: shot only over the guard box", body.intersects(shot.rect), false)
	st.bones = [shot]
	th.check_eq("SH-G2 guard query consumes the pair", dmg._guard_query(), true)
	th.check_eq("SH-G2 no on_player_hit fallback", shot.hit_hurt, 0)
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("SH-G2 an empty-slot shot over the guard only deals nothing", p.hp, 300.0)
	shot.rect = body
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("SH-G2 the same shot damages at the body", p.hp < 300.0, true)
	th.check_eq("SH-G2 and its own player-hit reaction runs on the body hit", shot.hit_hurt, 1)
	# a Merman shot (guard slot removes it) over the guard only: removed, no damage
	p.hp = 300.0
	p.hurt_t = 0.0
	p.knock = false
	dmg.post_inv = 0.0; dmg.rehit_list.clear()
	var m := EnemyMermanShot.new()
	world.add_child(m)
	m.position = g.get_center()
	st.bones = [m]
	dmg._physics_process(1.0 / 60.0)
	th.check_eq("SH-G3 Merman shot over the guard is removed", m.dead, true)
	th.check_eq("SH-G3 and deals nothing", p.hp, 300.0)
	# SH-G6: EnemyBone and the Yorick skull keep their hit byte: the guard reaction runs twice in the frame
	p.hp = 300.0
	var bo := EnemyBone.new()
	world.add_child(bo)
	bo.position = g.get_center()
	bo.set_physics_process(false)
	bo.vel = Vector2(-200, -50)
	st.bones = [bo]
	th.check_eq("SH-G6 bone over the guard: taken", dmg._guard_query(), true)
	th.check_eq("SH-G6 bone: two guard steps (n = 2), v x 0.09 in the original direction", [bo.bounces, snappedf(bo.vel.x, 0.01), snappedf(bo.vel.y, 0.01)], [2, -18.0, -4.5])
	var ys := EnemyYorickSkull.new()
	world.add_child(ys)
	ys.set_physics_process(false)
	ys.position = g.get_center()
	ys.state = 1
	ys.harmful = true
	ys.vel = Vector2(-120, 0)
	ys.mode = 1
	st.bones = [ys]
	th.check_eq("SH-G6 skull over the guard: taken", dmg._guard_query(), true)
	th.check_eq("shield selects the skull before movement", ys.vel.x, 60.0)
	ys.step(1.0 / 60.0)
	th.check_eq("skull moves between callbacks", [ys.position.x - g.get_center().x, ys.vel.x], [1.0, -30.0])
	_check_skull_routes(world, st, dmg, ys, g)
	world.queue_free()
	await physics_frame

## The shield takes one attacker. A live skull still makes its own query
## when another shot or a body was first in the guard search.
func _check_skull_routes(world: Node2D, st: StageObjects, dmg: PlayerDamage, skull: EnemyYorickSkull, g: Rect2) -> void:
	var first: GuardContact = GuardContact.new()
	world.add_child(first)
	st.static_enemies = [first]
	skull.position = g.get_center()
	skull.vel = Vector2(-120, -37)
	skull.spin = 0.125
	skull.bounces = 3
	dmg._guard_query()
	th.check_eq("body first leaves velocity intact until motion", skull.vel, Vector2(-120, -37))
	th.check_eq("guard preserves spin, count and HP", [skull.spin, skull.bounces, skull.hp], [0.125, 3, EnemyYorickSkull.HP_MAX])
	skull.step(1.0 / 60.0)
	th.check_eq("body first rebounds after movement", [skull.position.x - g.get_center().x, skull.vel.x], [-2.0, 60.0])
	st.static_enemies.clear()
	var other: FakeShot = FakeShot.new()
	other.rect = g
	world.add_child(other)
	st.bones = [other, skull]
	skull.vel = Vector2(-80, 31)
	dmg._guard_query()
	skull.step(0.0)
	th.check_eq("shot first leaves one skull rebound", skull.vel, Vector2(40, 31))
	st.bones = [skull]
	for inactive: int in [0, 2]:
		skull.state = inactive
		dmg._guard_query()
		th.check_eq("inactive skull state %d ignores both calls" % inactive, skull.vel, Vector2(40, 31))
	skull.state = 1
	dmg._guard_query()
	skull.step(0.0)
	th.check_eq("live skull takes both calls without changing y", skull.vel, Vector2(10, 31))
	skull.dead = true
	skull.on_guarded()
	skull.on_guarded_second()
	th.check_eq("dead skull ignores guard", skull.vel, Vector2(10, 31))

func _slots() -> void:
	var world := Node2D.new()
	root.add_child(world)
	# --- new on_guarded classes
	var b := EnemyBone.new()
	world.add_child(b)
	b.vel = Vector2(30, -50)
	b.on_guarded()
	th.check_eq("SH-G3 Bone: both axes reversed, bounces 1", [b.vel.x < 0.0, b.vel.y > 0.0, b.bounces], [true, true, 1])
	var ax := EnemyAxe.new()
	world.add_child(ax)
	ax.vel = Vector2(100, 50)
	ax.on_guarded()
	th.check_eq("SH-G3 Axe: velocity reversed, gravity, harmless", [ax.vel, ax.grav, ax.harmful], [Vector2(-100, -50), true, false])
	var sp := EnemySpray.SprayParticle.new()
	sp.sc = 1.0
	th.check_eq("SH-G3 Spray: hit box before", sp.hit_rects().size(), 1)
	sp.on_guarded()
	th.check_eq("SH-G3 Spray: no region after", sp.hit_rects().size(), 0)
	var ef := EnemyEnergyFlow.new()
	ef.on_guarded()
	th.check_eq("SH-G3 Energy Flow: freed", [ef.dead, ef.harmful], [true, false])
	var gc := EnemyGhostChaser.new()
	gc.on_guarded()
	th.check_eq("SH-G3 Ghost Chaser: dissolve (state 6)", gc.state, 6)
	var mm := EnemyMermanShot.new()
	mm.on_guarded()
	th.check_eq("SH-G3 Merman shot: freed", mm.dead, true)
	var ms := MalachiShot.launch(Vector2.ZERO, false, 10.0)
	ms.state = 1
	ms.speed = 120.0
	ms.harmful = true
	ms.on_guarded()
	th.check_eq("SH-G3 Malachi shot: 0x824c90d0 hit off, velocity 0, state 2", [ms.state, ms.speed, ms.harmful], [2, 0.0, false])
	var bi := BraunerInk.new()
	bi.vel = Vector2(40, 40)
	bi.on_guarded()
	th.check_eq("SH-G3 Brauner ink: state 2, velocity 0", [bi.state, bi.vel], [2, Vector2.ZERO])
	var yo := EnemyYorickSkull.new()
	yo.state = 1
	yo.vel = Vector2(100, 0)
	yo.on_guarded()
	th.check_eq("SH-G3 Yorick skull: vx x -0.5", yo.vel.x, -50.0)
	# --- existing reactions
	var mo := EnemyMazeOrb.new()
	mo.state = 1
	mo.on_guarded()
	th.check_eq("SH-G3 Maze orb: state 2 (existing reaction)", mo.state, 2)
	var ar := EnemyArrow.new()
	ar.on_guarded()
	th.check_eq("SH-G3 Arrow: knocked (existing take_player_hit)", ar.knocked, true)
	var fb := EnemyFireball.new()
	fb.on_guarded()
	th.check_eq("SH-G3 Fireball: broken", fb.broken, true)
	# --- empty slots: no on_guarded
	for o in [EnemyCreatureBolt.new(), BraunerStone.new(), DraculaWeb.new()]:
		th.check_eq("SH-G3 empty slot: " + o.get_class() + " has no on_guarded", o.has_method("on_guarded"), false)
	# --- DLL
	var da := DllShotAxe.make_player(Vector2.ZERO, 1, 10.0)
	world.add_child(da)
	da.on_guarded()
	th.check_eq("SH-G4 DllShotAxe: guard pop (hit_once)", da.hit_once, true)
	var fd := DllShotFcDraFire.new()
	th.check_eq("SH-G4 FcDraFire: no guard reaction", fd.has_method("on_guarded"), false)
	th.check_eq("SH-G5 FcDraFire: no player-contact reaction", fd.has_method("on_player_hit"), false)
	var rf := DllShotRegionFire.new()
	th.check_eq("SH-G5 RegionFire: no player-contact reaction", rf.has_method("on_player_hit"), false)
	th.check_eq("SH-G4 RegionFire: guard slot", rf.has_method("on_guarded"), true)
	var fs := DllShotFumaSoul.new()
	th.check_eq("SH-G5 FumaSoul: guard slot only", [fs.has_method("on_guarded"), fs.has_method("on_player_hit")], [true, false])
	world.queue_free()
	await physics_frame

func _ice_fang() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var f := CharlotteIceFang.make(1, 10.0, Vector2(100, 100), 0)
	world.add_child(f)
	f.step(0.016)
	f._on_solid()
	th.check_eq("IF-G1 guard contact in flight: state 4, velocity 0, no hit box", [f.state, f.vel, f.hit_rects().size()], [4, Vector2.ZERO, 0])
	f.step(0.1)
	th.check_eq("IF-G1 still fading at 0.1 s", f.dead, false)
	th.check_eq("IF-G1 alpha 255 - 1000 t at 0.1 s", absf(f.shot.spr.modulate.a - (255.0 - 100.0) / 255.0) < 0.01, true)
	f.step(0.2)
	th.check_eq("IF-G1 freed within 0.255 s", f.dead, true)
	th.check_eq("IF-G1 no spikes", f.spikes.size(), 0)
	var f2 := CharlotteIceFang.make(1, 10.0, Vector2(100, 100), 0)
	world.add_child(f2)
	f2.state = 2
	f2._on_solid()
	th.check_eq("IF-G1 only in flight: state 2 (growth) ignores a guard", f2.state, 2)
	var sd := SeaDemonFang.launch(Vector2(100, 100), Vector2(200, 100), 10.0)
	world.add_child(sd)
	sd.on_guarded()
	th.check_eq("SH-G3 Sea Demon fang: state 4 on the shield", sd.state, 4)
	world.queue_free()
	await physics_frame

func _init() -> void:
	SePlayer.enabled = false
	await _guard_pair()
	await _slots()
	await _ice_fang()
	th.finish()
