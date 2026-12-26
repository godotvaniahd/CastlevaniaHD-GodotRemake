# Headless test: godot --headless --path godot --script res://tests/characters/player_ailments_ail_test.gd
# Fix list AIL-1..6 (docs/roadmap/M2/23-Player-Character-Checklist.md, PLAYER_AILMENTS.md 2a / 3): room to stand 0x82455910, landing roll <=, death / revive reset,
# Glasya Labolas bubble poison flags, ghost head curse + strong knock-back, a Co-op partner's weapon swing frees the stone.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

func _tile(h: StageHit, x: int, y: int, t: int) -> void:
	h.data[((y >> 4) * h.w + (x >> 4)) * 2 + 1] = t

func _hit_map() -> StageHit:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		_tile(h, tx * 16, FLOOR, 3)
	return h

func _player(h: StageHit, x: float) -> Player:
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = x; p.fy = FLOOR; p.position = Vector2(x, FLOOR); p.on_ground = true
	root.add_child(p)
	return p

func _initialize() -> void:
	_go()

func _go() -> void:
	SePlayer.enabled = false
	await process_frame
	_ail1()
	_ail2()
	await _ail3()
	await _ail45()
	await _puppet_contact()
	await _ail6()
	th.finish()

func _ail1() -> void:
	var h := _hit_map()
	var p := _player(h, 488.0)
	p.position = Vector2(488, FLOOR)
	th.check("AIL-1 open air: room to stand", p.can_stand())
	_tile(h, 488, FLOOR - 40, 3)   # a solid cell over the head point (488, 440)
	th.check("AIL-1 solid cell at head height: no room", not p.can_stand())
	th.check("AIL-1 stone apply refused when blocked", not p.ailments.apply(2) and not p.stone)
	_tile(h, 488, FLOOR - 40, 0)
	_tile(h, 496, FLOOR - 40, 3)   # the next cell column (x 496..511): 8 px beside the column x = 488, old box test (x +- 4) said blocked at 492..
	th.check("AIL-1 solid cell beside the column: room (column x only)", p.can_stand())
	_tile(h, 496, FLOOR - 40, 0)
	_tile(h, 488, FLOOR - 40, 1)   # one-way floor over the head
	th.check("AIL-1 one-way cell over the head: room", p.can_stand())
	_tile(h, 488, FLOOR - 40, 0)
	p.crouching = true   # low posture: rect top -16, rows y-17 .. y-40
	th.check("AIL-1 crouched, free column: room", p.can_stand())
	_tile(h, 488, FLOOR - 20, 3)   # a solid cell about 20 px over the feet (row 460 = cell 28: y 448..463)
	th.check("AIL-1 crouched under a gap: no room", not p.can_stand())
	p.crouching = false
	th.check("AIL-1 standing: only the head point is tested (the gap cell below it is ignored)", p.can_stand())
	_tile(h, 488, FLOOR - 20, 0)
	p.queue_free()

func _ail2() -> void:
	var rng := RandomNumberGenerator.new()
	var h := _hit_map()
	var p := _player(h, 400.0)
	var a := p.ailments
	a.resist_bonus = [25, 25, 25]   # r = -75
	th.check("AIL-2 r -75: roll 75 lands", a.lands(0, 75))
	th.check("AIL-2 r -75: roll 76 does not", not a.lands(0, 76))
	a.resist_bonus = [99, 99, 99]   # r = -1
	th.check("AIL-2 r -1: rolls 0 and 1 land, 2 does not", a.lands(0, 0) and a.lands(0, 1) and not a.lands(0, 2))
	a.resist_bonus = [100, 100, 100]
	th.check("AIL-2 r 0 never lands", not a.lands(0, 0))
	a.resist_bonus = [0, 0, 0]
	th.check("AIL-2 r -100 always lands", a.lands(0, 99))
	# enemy helper with a seeded rng: count over 10000 draws near the expected 76 %
	rng.seed = 12345
	var n := 0
	for i in 10000:
		if CvDamage.ailment_lands(-75, rng):
			n += 1
	th.check("AIL-2 enemy helper r -75 lands about 76 %", n > 7450 and n < 7750, str(n))
	rng.seed = 7
	var all_ok := true
	for i in 200:
		all_ok = all_ok and CvDamage.ailment_lands(-100, rng) and not CvDamage.ailment_lands(0, rng)
	th.check("AIL-2 enemy helper r -100 always, r 0 never", all_ok)
	p.queue_free()

func _ail3() -> void:
	var h := _hit_map()
	var p := _player(h, 400.0)
	p.damage = PlayerDamage.new()
	p.damage.player = p
	await physics_frame
	var a := p.ailments
	a.apply(0)
	a.apply(2)
	th.check("AIL-3 setup: poisoned and stoned", a.has[0] and p.stone, str([a.has, p.position, p.can_stand(), p.dead]))
	p.die(0)
	th.check("AIL-3 death clears has[0..2] and the stone", not a.has[0] and not a.has[1] and not a.has[2] and not p.stone)
	a.reset()
	a.apply(0)
	th.check("AIL-3 dead player: apply refused", not a.has[0])
	p.dead = false
	var sk := _player(h, 300.0)
	sk.set_meta("skeleton", true)
	th.check("AIL-3 skeleton: apply refused", not sk.ailments.apply(0) and not sk.ailments.apply(1) and not sk.ailments.apply(2))
	sk.set_meta("skeleton", false)
	# respawn / revive reset
	var q := _player(h, 200.0)
	q.ailments.apply(0)
	q.ailments.apply(1)
	q.ailments.tick(0.5)
	q.dead = true
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(h, "00_00", [q, p])
	var cd := CoopDeath.new()
	cd.session = StageSession.new()
	cd.session.players = [q, p]
	cd.objects = so
	q.ailments.has[0] = true   # a stale bit; the respawn resets it
	cd.respawn(0, q, false)
	th.check("AIL-3 CoopDeath.respawn: bits, timers and status reset", not q.ailments.has[0] and q.ailments.timer[0] == 0.0 and q.ailments.timer[1] == 0.0 and q.ailments.status == 4)
	var hp0 := q.hp
	q.ailments.tick(1.5)
	th.check("AIL-3 no poison tick after the respawn", q.hp == hp0)
	# revive of a skeleton
	var rv := _player(h, 150.0)
	rv.set_meta("skeleton", true)
	rv.set_meta("skel_saved", {"max_hp": 300.0, "fold": {}, "attack": null, "soul": null, "frames": rv.spr.sprite_frames, "material": rv.spr.material,
		"remap": {}, "colour_off": {}, "water": false})
	rv.ailments.has[0] = true
	rv.ailments.timer[0] = 20.0
	SkeletonForm.revive(rv)
	th.check("AIL-3 SkeletonForm.revive resets the ailments", not rv.ailments.has[0] and rv.ailments.timer[0] == 0.0)

func _ail45() -> void:
	var h := _hit_map()
	var p := _player(h, 400.0)
	var dmg := PlayerDamage.new()
	dmg.player = p
	p.damage = dmg
	await physics_frame
	var a := p.ailments
	a.pending_roll = 0
	var b := EnemyBubble.new()
	th.check("AIL-4 bubble flags 0x4000404a", b.flags == 0x4000404a)
	b.free()
	var gc := EnemyGhostChaser.launch(Vector2(0, 0), 1, 10.0, Callable())
	th.check("AIL-5 ghost head flags 0x40023002 and strong knock-back", gc.flags == 0x40023002 and gc.knock_strong)
	th.check("AIL-5 ghost head is not breakable", not gc.has_method("take_player_hit"))
	gc.free()
	# the hit path: the bubble poisons, the ghost head curses
	dmg.take_hit(10.0, p.position.x + 20.0, false, 0x4000404a, false)
	th.check("AIL-4 a bubble hit poisons a bare player", a.has[0])
	a.reset()
	p.hurt_t = 0.0; p.knock = false; p.hp = p.max_hp; dmg.post_inv = 0.0; dmg.rehit_list.clear(); dmg.hit_type = 0
	dmg.take_hit(10.0, p.position.x + 20.0, true, 0x40023002, false)
	th.check("AIL-5 a ghost head hit curses a bare player", a.has[1])
	th.check("AIL-5 strong knock-back", p.knock or dmg.hit_type >= 2, "hit_type %d" % dmg.hit_type)
	# the bubble stays breakable
	var bb := EnemyBubble.new()
	th.check("AIL-4 bubble stays breakable", bb.has_method("take_player_hit") and bb.has_method("hurt_rect"))
	bb.free()

## Both doll spawns use the same region. Let the flags alone drive knockback.
func _puppet_contact() -> void:
	for lifetime: float in [PuppetDoll.LIFE, 4.0]:
		var p: Player = _player(_hit_map(), 400.0)
		var dmg: PlayerDamage = PlayerDamage.new()
		dmg.player = p
		p.damage = dmg
		await physics_frame
		p.ailments.pending_roll = 0
		var doll: PuppetDoll = PuppetDoll.make("", p.position + Vector2.RIGHT, p, 10.0, lifetime)
		th.check("doll flags (%s s)" % lifetime, doll.flags == 0x4002210a)
		dmg.take_hit(doll.atk, doll.position.x, false, doll.flags, false)
		th.check("doll contact curses (%s s)" % lifetime, p.ailments.has[1])
		th.check("doll contact knocks back (%s s)" % lifetime, dmg.hit_type in [5, 6, 9, 10])
		doll.spr.free()  # Off-tree fixture, so _ready never parents the sprite.
		doll.free()
		p.queue_free()

func _ail6() -> void:
	var h := _hit_map()
	var p1 := _player(h, 480.0)
	var p2 := _player(h, 500.0)
	await physics_frame
	var so := StageObjects.new()
	root.add_child(so)
	so.setup(h, "00_00", [p1, p2])
	var ca := CharacterAttack.new()
	ca.player = p1
	ca.stage = so
	root.add_child(ca)
	for p in [p1, p2]:
		p.damage = PlayerDamage.new()
		p.damage.player = p
	p2.ailments.apply(2)
	th.check("AIL-6 setup: P2 stoned", p2.stone)
	var box := [Rect2(490, 440, 30, 40)]
	var hp0 := p2.hp
	# a shot-style walk (hit_targets) never frees
	ca.hit_targets(box, {}, 20.0, 0x80000001, {}, 0.5)
	th.check("AIL-6 a non-swing hit walk does not free the stone", p2.stone)
	# power 0 does not free
	ca.free_partner_stone(box, 0.0)
	th.check("AIL-6 power 0 does not free", p2.stone)
	# during the post-hit invincibility it does not free
	p2.damage.post_inv = 1.0
	ca.free_partner_stone(box, 20.0)
	th.check("AIL-6 invincible victim is not freed", p2.stone)
	p2.damage.post_inv = 0.0; p2.damage.rehit_list.clear()
	# a swing away from the body does not free
	ca.free_partner_stone([Rect2(300, 440, 30, 40)], 20.0)
	th.check("AIL-6 swing missing the body does not free", p2.stone)
	SePlayer.played.clear()
	ca.free_partner_stone(box, 20.0)
	th.check("AIL-6 weapon swing frees the stone at the first touch", not p2.stone)
	th.check("AIL-6 break SE 0xba, no HP loss", SePlayer.played.slice(-3).has("SE_PL_STONE_RECOVER") and p2.hp == hp0)
	ca.queue_free()
