# Headless test: godot --headless --path godot --script res://tests/characters/player_ailments_test.gd
# Player ailments (docs/PLAYER_AILMENTS.md): poison / curse / stone apply, tick, resist roll, immunity, Skull Ring, items, stone state, status text.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var a: PlayerAilments
var dmg: PlayerDamage

func _init() -> void:
	SePlayer.enabled = false
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	root.add_child(p)
	dmg = PlayerDamage.new()
	dmg.player = p   # not in the tree (no stage): take_hit / invincible only
	p.damage = dmg
	await physics_frame
	await physics_frame
	a = p.ailments
	_constants()
	_apply_and_resist()
	_poison_tick()
	_curse_tick()
	_skull_ring()
	_items()
	_status_text_and_swap()
	await _hit_path()
	await _stone_state()
	await _at_p1_4()
	await _alucard_looks()
	th.finish()

func _fresh() -> void:
	a.reset()
	a.resist_bonus = [0, 0, 0]
	a.pending_roll = -1
	p.equip_stat = {}
	p.hp = 300.0; p.max_hp = 300.0; p.mp = 100.0; p.max_mp = 100.0
	p.hurt_t = 0.0; p.knock = false; p.dead = false; p.down = false
	p.fx = 480.0; p.fy = FLOOR; p.position = Vector2(480, FLOOR); p.on_ground = true; p.vel = Vector2.ZERO; p.gravity = Player.GRAVITY
	dmg.post_inv = 0.0; dmg.rehit_list.clear()
	dmg.hit_type = 0

func _constants() -> void:
	th.check_near("poison 30 s", a.DURATION[0], 30.0, 0.0)
	th.check_near("curse 10 s", a.DURATION[1], 10.0, 0.0)
	th.check_near("poison period 1 s", a.PERIOD[0], 1.0, 0.0)
	th.check_near("hit flags poison 0x4000 curse 0x2000 stone 0x8000", float(a.HIT_FLAG[0] + a.HIT_FLAG[1] + a.HIT_FLAG[2]), float(0xe000), 0.0)

func _apply_and_resist() -> void:
	_fresh()
	th.check_near("no resist: poison lands", 1.0 if a.on_hit(0x4000) or a.has[0] else 0.0, 1.0, 0.0)
	th.check_near("poison timer 30", a.timer[0], 30.0, 0.0)
	th.check_near("look id poison = 1", float(a._status_look_id()) if a.has_method("_status_look_id") else float(a.status), 1.0, 0.0)
	_fresh()
	a.on_hit(0x2000)
	th.check_near("curse lands, timer 10", a.timer[1], 10.0, 0.0)
	th.check_near("curse is not poison", 1.0 if not a.has[0] and a.has[1] else 0.0, 1.0, 0.0)
	_fresh()
	a.on_hit(0x2000 | 0x4000)
	th.check_near("two flags apply both", 1.0 if a.has[0] and a.has[1] else 0.0, 1.0, 0.0)
	_fresh()
	a.resist_bonus = [100, 100, 100]
	a.on_hit(0xe000)
	th.check_near("resist 100 never lands", 1.0 if not a.any() else 0.0, 1.0, 0.0)
	_fresh()
	a.resist_bonus = [25, 25, 25]
	a.pending_roll = 74
	a.on_hit(0x4000)
	th.check_near("resist 25, roll 74 lands", 1.0 if a.has[0] else 0.0, 1.0, 0.0)
	_fresh()
	a.resist_bonus = [25, 25, 25]
	a.pending_roll = 75
	a.on_hit(0x4000)
	th.check_near("resist 25, roll 75 lands (signed <=, AIL-2)", 1.0 if a.has[0] else 0.0, 1.0, 0.0)
	_fresh()
	a.resist_bonus = [25, 25, 25]
	a.pending_roll = 76
	a.on_hit(0x4000)
	th.check_near("resist 25, roll 76 does not land", 1.0 if not a.has[0] else 0.0, 1.0, 0.0)
	_fresh()
	a.resist_bonus = [-10, 0, 0]
	a.pending_roll = 99
	a.on_hit(0x4000)
	th.check_near("negative resist always lands", 1.0 if a.has[0] else 0.0, 1.0, 0.0)
	_fresh()
	p.equip_stat = {0x27: 1}
	a.on_hit(0x2000)
	th.check_near("immunity stat 0x27 blocks curse", 1.0 if not a.has[1] else 0.0, 1.0, 0.0)
	a.on_hit(0x4000)
	th.check_near("immunity stat 0x27 leaves poison", 1.0 if a.has[0] else 0.0, 1.0, 0.0)
	_fresh()
	a.apply(0)
	th.check_near("first apply plays SE_PL_POISON", 1.0 if SePlayer.played.slice(-3).has("SE_PL_POISON") else 0.0, 1.0, 0.0)
	SePlayer.played.clear()
	a.apply(0)
	th.check_near("second apply: no SE", 1.0 if not SePlayer.played.slice(-3).has("SE_PL_POISON") else 0.0, 1.0, 0.0)
	_fresh()
	a.apply(0)
	for i in 600:
		a.tick(1.0 / 60.0)
	a.apply(0)
	th.check_near("re-apply re-arms the timer", a.timer[0], 30.0, 0.0)

func _poison_tick() -> void:
	_fresh()
	a.apply(0)
	for i in 59:
		a.tick(1.0 / 60.0)
	th.check_near("no damage before 1 s", p.hp, 300.0, 0.0)
	a.tick(1.0 / 60.0)
	a.tick(1.0 / 60.0)
	th.check_near("first tick 3 HP", p.hp, 297.0, 0.0)
	for i in 60:
		a.tick(1.0 / 60.0)
	th.check_near("second tick 3 HP", p.hp, 294.0, 0.0)
	p.hp = 2.0
	for i in 60:
		a.tick(1.0 / 60.0)
	th.check_near("poison leaves 1 HP", p.hp, 1.0, 0.0)
	for i in 120:
		a.tick(1.0 / 60.0)
	th.check_near("poison never kills", p.hp, 1.0, 0.0)
	_fresh()
	a.apply(0)
	p.hurt_t = 5.0
	for i in 70:
		a.tick(1.0 / 60.0)
	th.check_near("no tick while untouchable", p.hp, 300.0, 0.0)
	_fresh()
	a.apply(0)
	for i in 1802:
		a.tick(1.0 / 60.0)
	th.check_near("poison ends after 30 s", 1.0 if not a.has[0] else 0.0, 1.0, 0.0)

func _curse_tick() -> void:
	_fresh()
	a.apply(1)
	a.tick(1.0 / 60.0)
	th.check_near("curse drains max MP x dt per update", p.mp, 100.0 - 100.0 / 60.0, 0.001)
	_fresh()
	p.max_mp = 50.0; p.mp = 50.0
	a.apply(1)
	a.tick(1.0 / 60.0)
	th.check_near("int(max MP x dt) = 0: no drain (MP 50)", p.mp, 50.0, 0.0)
	_fresh()
	a.apply(1)
	for i in 120:
		a.tick(1.0 / 60.0)
	th.check_near("MP empty after 2 s of curse", p.mp, 0.0, 0.0)
	_fresh()
	a.apply(1)
	for i in 602:
		a.tick(1.0 / 60.0)
	th.check_near("curse ends after 10 s", 1.0 if not a.has[1] else 0.0, 1.0, 0.0)

func _skull_ring() -> void:
	_fresh()
	p.equip_stat = {0x15: -10}
	a.tick(1.0 / 60.0)
	th.check_near("Skull Ring curses at once", 1.0 if a.has[1] else 0.0, 1.0, 0.0)
	for i in 1200:
		a.tick(1.0 / 60.0)
	th.check_near("Skull Ring re-arms the 10 s timer", 1.0 if a.has[1] else 0.0, 1.0, 0.0)
	p.equip_stat = {}
	for i in 602:
		a.tick(1.0 / 60.0)
	th.check_near("curse ends 10 s after taking the ring off", 1.0 if not a.has[1] else 0.0, 1.0, 0.0)

func _items() -> void:
	_fresh()
	a.apply(0)
	a.apply(1)
	th.check_near("cure 0x200 clears curse only", 1.0 if a.item(0x200, true) and not a.has[1] and a.has[0] else 0.0, 1.0, 0.0)
	th.check_near("cure 0x400 clears poison", 1.0 if a.item(0x400, true) and not a.has[0] else 0.0, 1.0, 0.0)
	th.check_near("cure with nothing to cure changes nothing", 1.0 if not a.item(0x600, true) else 0.0, 1.0, 0.0)
	th.check_near("apply item poisons", 1.0 if a.item(0x400, false) and a.has[0] else 0.0, 1.0, 0.0)
	th.check_near("apply item: already on = nothing", 1.0 if not a.item(0x400, false) else 0.0, 1.0, 0.0)
	_fresh()
	a.apply(0)
	a.apply(1)
	a.item(0x600, true)
	th.check_near("Remedy 0x600 cures both", 1.0 if not a.any() else 0.0, 1.0, 0.0)

func _status_text_and_swap() -> void:
	_fresh()
	th.check_near("status GOOD", 1.0 if PlayerAilments.status_text(a) == "GOOD" else 0.0, 1.0, 0.0)
	a.apply(0)
	th.check_near("status POISONED", 1.0 if PlayerAilments.status_text(a) == "POISONED" else 0.0, 1.0, 0.0)
	a.apply(1)
	th.check_near("curse before poison: CURSED", 1.0 if PlayerAilments.status_text(a) == "CURSED" else 0.0, 1.0, 0.0)
	a.tick(1.0 / 60.0)
	var first := a.status
	for i in 121:
		a.tick(1.0 / 60.0)
	th.check_near("both: look swaps after 2 s", 1.0 if a.status != first else 0.0, 1.0, 0.0)

func _hit_path() -> void:
	_fresh()
	dmg.take_hit(10.0, p.position.x + 20.0, false, 0x40002009, true)
	th.check_near("hit with 0x2000 curses", 1.0 if a.has[1] else 0.0, 1.0, 0.0)
	th.check_near("curse hit still flinches", 1.0 if p.hurt_t > 0.0 else 0.0, 1.0, 0.0)
	_fresh()
	dmg.take_hit(10.0, p.position.x + 20.0, false, 0x40004001, false)
	th.check_near("hit with 0x4000 poisons", 1.0 if a.has[0] else 0.0, 1.0, 0.0)
	_fresh()
	dmg.take_hit(10.0, p.position.x + 20.0, false, 0x40008001, false)
	th.check_near("hit with 0x8000 petrifies", 1.0 if a.has[2] and p.stone else 0.0, 1.0, 0.0)
	th.check_near("stone replaces the flinch", p.hurt_t, 0.0, 0.0)
	th.check_near("the hit still did damage", p.hp, 290.0, 0.0)
	_fresh()
	p.hp = 5.0
	dmg.take_hit(10.0, p.position.x + 20.0, false, 0x40004001, false)
	th.check_near("lethal hit applies nothing", 1.0 if not a.any() else 0.0, 1.0, 0.0)

func _stone_state() -> void:
	_fresh()
	a.apply(2)
	th.check_near("stone on", 1.0 if p.stone else 0.0, 1.0, 0.0)
	var x0 := p.position.x
	p.script_in = Vector3(1, 1, 0)
	for i in 10:
		await physics_frame
	th.check_near("stone: no walking", p.position.x, x0, 0.0)
	th.check_near("stone: on the floor", 1.0 if p.on_ground else 0.0, 1.0, 0.0)
	th.check_near("stone anim 0x41 = OPD 93", 1.0 if p.cur_anim == "#a093" else 0.0, 1.0, 0.0)
	th.check_near("stone: no attack accepted", 1.0 if p.attack == null or not p.attack.state_accepts() else 0.0, 1.0, 0.0)
	for i in 9:
		a.press()
	th.check_near("nine presses: still stone", 1.0 if p.stone else 0.0, 1.0, 0.0)
	th.check_near("shake timer 0.1 s", a.shake_t, 0.1, 0.0)
	SePlayer.played.clear()
	a.press()
	th.check_near("tenth press frees", 1.0 if not p.stone else 0.0, 1.0, 0.0)
	th.check_near("break plays SE_PL_STONE_RECOVER", 1.0 if SePlayer.played.slice(-3).has("SE_PL_STONE_RECOVER") else 0.0, 1.0, 0.0)
	p.script_in = Vector3.ZERO
	for i in 3:
		await physics_frame
	_fresh()
	a.apply(2)
	a.item(0x800, true)
	th.check_near("cure item 0x800 clears stone", 1.0 if not p.stone else 0.0, 1.0, 0.0)
	_fresh()
	p.equip_stat = {0x28: 1}
	a.apply(2)
	th.check_near("immunity 0x28 blocks stone", 1.0 if not p.stone else 0.0, 1.0, 0.0)
	_fresh()
	a.apply(2)
	a.apply(2)
	th.check_near("stone twice: still one stone", 1.0 if p.stone else 0.0, 1.0, 0.0)
	a.reset()
	# airborne: the fall goes on straight down
	_fresh()
	p.on_ground = false; p.fy = FLOOR - 60.0; p.vel = Vector2(100, -50)
	p._air(Player.Air.RISE)
	p.script_in = Vector3(1, 0, 0)
	a.apply(2)
	var xa := p.position.x
	for i in 90:
		await physics_frame
	th.check_near("airborne stone falls straight", p.position.x, xa, 0.0)
	th.check_near("airborne stone lands", 1.0 if p.on_ground else 0.0, 1.0, 0.0)
	a.reset()


func _count(cls) -> int:
	var n := 0
	for c in root.get_children():
		if is_instance_valid(c) and is_instance_of(c, cls) and not c.is_queued_for_deletion():
			n += 1
	return n

func _clear_fx() -> void:
	for c in root.get_children():
		if c is GuardText or c is StoneDust or c is FxSprite:
			c.free()

# AT-P1-4: status text frame per ailment and re-arm, stone dust per press / break (0x44 doubling), stone anim frozen between presses, dust freed.
func _at_p1_4() -> void:
	_fresh()
	_clear_fx()
	th.check_near("GuardText frames: guard 532 resist 538 poison 544 curse 550 stone 556", float(GuardText.frame_of(0) + GuardText.frame_of(1) + GuardText.frame_of(2) + GuardText.frame_of(3) + GuardText.frame_of(4)), float(532 + 538 + 544 + 550 + 556), 0.0)
	a.apply(0)
	var t0 := root.get_children().filter(func(c): return c is GuardText)
	th.check_near("poison apply: one text, frame 544", 1.0 if t0.size() == 1 and t0[0].frame_no == 544 else 0.0, 1.0, 0.0)
	a.apply(0)
	th.check_near("poison re-arm: a second text", float(_count(GuardText)), 2.0, 0.0)
	a.apply(1)
	var cu := root.get_children().filter(func(c): return c is GuardText and c.frame_no == 550)
	th.check_near("curse apply: frame 550", float(cu.size()), 1.0, 0.0)
	_clear_fx()
	a.reset()
	a.apply(2)
	var st := root.get_children().filter(func(c): return c is GuardText and c.frame_no == 556)
	th.check_near("stone apply: frame 556 at the body-rect middle", 1.0 if st.size() == 1 and st[0].base.is_equal_approx(p.body_rect().get_center()) else 0.0, 1.0, 0.0)
	# anim frozen between presses
	await physics_frame
	await physics_frame
	th.check_near("stone anim frozen (speed 0) before a press", p.spr.speed_scale, 0.0, 0.0)
	_clear_fx()
	a.press()
	var d1 := root.get_children().filter(func(c): return c is StoneDust)
	th.check_near("one press: one chip emitter (n 1, r 7) + one puff", 1.0 if d1.size() == 1 and d1[0].count == 1 and d1[0].radius == 7.0 and d1[0].chips.size() == 1 and _count(FxSprite) == 1 else 0.0, 1.0, 0.0)
	th.check_near("chip: p_com00 frame 102..106", 1.0 if d1[0].chips[0].frame >= 102 and d1[0].chips[0].frame <= 106 else 0.0, 1.0, 0.0)
	th.check_near("chip spawns at body middle + (0, -10)", 1.0 if d1[0].position.is_equal_approx(p.body_rect().get_center() + Vector2(0, -10)) else 0.0, 1.0, 0.0)
	await physics_frame
	await physics_frame
	th.check_near("stone anim plays (speed 1) within the 0.1 s after a press", p.spr.speed_scale, 1.0, 0.0)
	for i in 8:
		await physics_frame
	th.check_near("stone anim frozen again after 0.1 s", p.spr.speed_scale, 0.0, 0.0)
	# the break: n 5 over 0.1 s, a puff, anim released
	_clear_fx()
	for i in 8:
		a.press()
	_clear_fx()
	a.press()
	var d2 := root.get_children().filter(func(c): return c is StoneDust)
	th.check_near("break: chip emitter n 5, r 7 (first chip at once) + one puff", 1.0 if d2.size() == 1 and d2[0].count == 5 and d2[0].chips.size() == 1 and _count(FxSprite) == 1 else 0.0, 1.0, 0.0)
	for i in 8:
		await physics_frame
	th.check_near("break: all 5 chips emitted within 0.1 s", float(d2[0].emitted), 5.0, 0.0)
	# 0x44 look doubles radius and counts
	p.stone_anim = 0x45
	_clear_fx()
	var big := StoneDust.burst(p, true)
	var small := StoneDust.burst(p, false)
	th.check_near("0x44 look: r 14, n 10 at the break, n 2 per press", 1.0 if big.radius == 14.0 and big.count == 10 and small.count == 2 and small.radius == 14.0 else 0.0, 1.0, 0.0)
	p.stone_anim = 0x41
	# freed with the owner: nothing left 2 s after the break
	_clear_fx()
	_fresh()
	a.apply(2)
	for i in 3:
		a.press()
	var host := Node2D.new()
	root.add_child(host)
	var pq := p.get_parent()
	for i in 130:
		await physics_frame
	th.check_near("dust + puffs freed 2 s after the last press", float(_count(StoneDust) + _count(FxSprite)), 0.0, 0.0)
	host.queue_free()
	a.clear(2)
	_clear_fx()
	_fresh()

func _alucard_looks() -> void:   # dllAlucard state 0x1e picks the look: 1/64 0x45, else 50/50 0x43 / 0x41
	var q := Player.new()
	q.def = load("res://characters/alucard/alucard.tres") as CharacterDef
	q.hit = p.hit
	q.use_script = true
	q.fx = 300.0; q.fy = FLOOR; q.on_ground = true
	root.add_child(q)
	await physics_frame
	var seen := {}
	for i in 640:
		q.ailments.reset()
		q.ailments.apply(2)
		seen[q.stone_anim] = int(seen.get(q.stone_anim, 0)) + 1
	th.check_near("Alucard looks: only 0x41 / 0x43 / 0x45", 1.0 if seen.size() == 3 and seen.has(0x41) and seen.has(0x43) and seen.has(0x45) else 0.0, 1.0, 0.0)
	th.check_near("Alucard 0x45 is rare", 1.0 if int(seen.get(0x45, 0)) < 40 else 0.0, 1.0, 0.0)
	th.check_near("Alucard 0x41 about half of the rest", 1.0 if abs(int(seen.get(0x41, 0)) - 310) < 60 else 0.0, 1.0, 0.0)
	var sm := Player.new()
	sm.hit = p.hit
	sm.use_script = true
	sm.fx = 200.0; sm.fy = FLOOR; sm.on_ground = true
	root.add_child(sm)
	await physics_frame
	sm.ailments.apply(2)
	th.check_near("Soma has the one look 0x41", float(sm.stone_anim), 65.0, 0.0)

