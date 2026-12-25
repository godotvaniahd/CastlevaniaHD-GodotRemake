# Headless test: godot --headless --path godot --script res://tests/characters/hurt_test.gd
# Hurt states (docs/roadmap/M1/12, COMBAT.md "Hurt states"): knockback hop 0x1c and invincibility (+0x9a0). PASS/FAIL per check.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var dmg: PlayerDamage

func _init() -> void:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3   # solid floor row
	p = Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	root.add_child(p)
	dmg = PlayerDamage.new()
	dmg.player = p
	p.damage = dmg
	dmg.stage = StageObjects.new()
	dmg.stage.hit = h
	root.add_child(dmg.stage)
	await physics_frame
	await physics_frame
	# hop distance = |vx| * airtime; airtime 2*|vy|/580 (Euler adds up to a frame)
	for c: Array in [[5, 1, -1.0, 128.0, 128.0], [6, 1, 1.0, 128.0, 128.0], [7, 1, -1.0, 96.0, 64.0], [8, -1, -1.0, 96.0, 64.0], [9, 1, -1.0, 96.0, 64.0], [10, 1, 1.0, 96.0, 64.0]]:
		p.facing = c[1]
		var x0 := p.position.x
		p.knockback(c[0])
		th.check_near("type %d vx" % c[0], p.knock_vx, c[2] * c[3], 0.0)
		var inv_air: bool = dmg.invincible()
		var frames := 0
		while p.knock and frames < 120:
			await physics_frame; frames += 1
		var t: float = 2.0 * c[4] / Player.GRAVITY
		th.check_near("type %d airtime" % c[0], frames / 60.0, t, 2.5 / 60.0)
		th.check_near("type %d distance" % c[0], (p.position.x - x0) * c[2], c[3] * t, 4.0)
		th.check("type %d protected through landing" % c[0], inv_air and p.on_ground and dmg.listed(0x40000009))
		dmg.rehit_list.clear()
		await physics_frame
	await _check_landing()
	# other types: no hop (state 0x1a / 0x1b / ...)
	p.knockback(1)
	th.check_near("type 1 no hop", 1.0 if p.knock else 0.0, 0.0, 0.0)
	# flinch: invincible and no control while hurt_t > 0 (0.2 s)
	p.hurt_t = PlayerDamage.FLINCH
	var x1 := p.position.x
	p.script_in = Vector3(1, 0, 0)
	var n := 0
	while dmg.invincible() and n < 60:
		await physics_frame
		p.hurt_t = maxf(p.hurt_t - Player.DT, 0.0)   # what player_damage.gd does each frame
		n += 1
	th.check_near("flinch invincible time", n / 60.0, 0.2, 1.5 / 60.0)
	th.check_near("no movement in flinch", p.position.x - x1, 0.0, 1.5)
	# hurt animation (DLL ids 0x36 flinch -> OPD 32, 0x38 hop -> 33, 0x32 type 1 -> 30) must be current after a hit
	await physics_frame
	p.hurt_anim = Player.A_HURT; p.hurt_t = PlayerDamage.FLINCH
	await physics_frame
	th.check_near("flinch anim", 1.0 if p.cur_anim == "a%03d" % Player.A_HURT else 0.0, 1.0, 0.0)
	p.hurt_t = 0.0
	p.knockback(5)
	await physics_frame
	th.check_near("hop anim", 1.0 if p.cur_anim == "a%03d" % Player.A_HURT_HOP else 0.0, 1.0, 0.0)
	# two hits in a row (crowd): second inside the hurt state does nothing, one after it lands
	p.hurt_t = 0.0; p.knock = false; p.hp = 300.0; p.max_hp = 300.0
	dmg.hit_count = 0; dmg.hit_win = 0.0
	p.on_ground = true; p.fy = FLOOR
	th.check_near("hit 1 lands", 1.0 if dmg.take_hit(10.0) else 0.0, 1.0, 0.0)
	th.check_near("hit 2 inside flinch ignored", 1.0 if dmg.take_hit(10.0) else 0.0, 0.0, 0.0)
	th.check_near("hp after 2 hits", p.hp, 290.0, 0.0)
	p.hurt_t = 0.0
	th.check_near("hit 3 after flinch lands", 1.0 if dmg.take_hit(10.0) else 0.0, 1.0, 0.0)
	th.check_near("hp after 3 hits", p.hp, 280.0, 0.0)
	p.hurt_t = 0.0
	dmg.hit_type = 5
	dmg.take_hit(10.0)
	th.check_near("hit during hop ignored", 1.0 if dmg.take_hit(10.0) else 0.0, 0.0, 0.0)
	for i in 20:   # no blink while invincible (COMBAT.md "Invincibility visuals")
		await physics_frame
		if p.spr.modulate.a < 1.0: break
	th.check_near("no alpha blink while invincible", p.spr.modulate.a, 1.0, 0.0)
	dmg.free()
	th.finish()


## An enemy attack touching him: refused while his list holds its channel.
func _touch(d: float) -> bool:
	return not dmg.listed(0x40000009) and dmg.take_hit(d)

## Match StageLoader's parent and child order so landing cannot consume a tick.
func _check_landing() -> void:
	p.add_child(dmg)
	for longer: bool in [false, true]:
		dmg.hit_count = 0
		th.check("strong hit starts hop", dmg.take_hit(5.0, p.position.x + 10.0, true) and p.knock)
		dmg.rehit_list = {0x80000000: 1.0} if longer else {}   # paused while he is in the hop
		for tick: int in 120:
			if not p.knock:
				break
			await physics_frame
		var hp: float = p.hp
		th.check("landed", p.on_ground and not p.knock)
		th.check("fresh hit blocked on landing", not _touch(5.0) and p.hp == hp)
		th.check_near("landing window", float(dmg.rehit_list[0x80000000]), 1.0 if longer else 0.50050056, 0.000001)
		th.check_near("... in all three channels", float(dmg.rehit_list[0x20000000]), 0.50050056, 0.000001)
		for tick: int in 30:
			await physics_frame
		th.check("still protected at half a second", not _touch(5.0) and p.hp == hp)
		await physics_frame
		if longer:
			th.check("longer window survives", not _touch(5.0) and p.hp == hp)
		else:
			th.check("fresh hit after window", _touch(5.0) and p.hp == hp - 5.0)
		dmg.rehit_list.clear()
		p.hurt_t = 0.0
	p.remove_child(dmg)
	dmg.hit_count = 0

