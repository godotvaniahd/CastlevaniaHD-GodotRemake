# Headless test: godot --headless --path godot --script res://tests/combat/hit_type_test.gd
# Hit type resolution (COMBAT.md "Hit type resolution", host 0x8244c6f8). V-OBSERVED oracles (Xenia 2026-10-18): zombie contact on the
# ground = flinch in place; contact in the air = thrown back; knight projectile = thrown back. 4th hit in 1.6 s = knockback hop.
extends SceneTree
const FLOOR := 480
var p: Player
var dmg: PlayerDamage
var th := TestHarness.new(self)

func _init() -> void:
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
	dmg.player = p
	await physics_frame
	await physics_frame
	p.facing = 1
	var x0 := p.position.x
	dmg.take_hit(10.0, x0 + 20.0)
	th.check_near("ground contact type", dmg.hit_type, 1, 0)
	th.check_near("ground contact no hop", 1.0 if p.knock else 0.0, 0.0, 0.0)
	th.check_near("ground contact flinch", p.hurt_t, PlayerDamage.FLINCH, 0.001)
	th.check_near("ignored while flinching", 1.0 if dmg.take_hit(10.0, x0) else 0.0, 0.0, 0.0)
	for i in 2:
		p.hurt_t = 0.0
		dmg.take_hit(10.0, x0 + 20.0)
		th.check_near("hit %d flinch" % (i + 2), dmg.hit_type, 1, 0)
	p.hurt_t = 0.0
	dmg.take_hit(10.0, x0 + 20.0)
	th.check_near("4th hit type (strong ground, attacker in front)", dmg.hit_type, 5, 0)
	th.check_near("4th hit hop", 1.0 if p.knock else 0.0, 1.0, 0.0)
	th.check_near("counter stays 3 (0x8244c8b4 skipped when strong)", dmg.hit_count, 3, 0)
	await th.wait_for(func(): return not p.knock, 120)
	var moved := p.position.x - x0
	th.check_near("hop moves away from attacker", moved, -128.0 * 2.0 * 128.0 / Player.GRAVITY, 6.0)
	th.check_near("hop clears a 40 px contact box", 1.0 if absf(moved) > 20.0 else 0.0, 1.0, 0.0)
	await physics_frame
	root.add_child(dmg)   # window timer runs in _physics_process (0x82447650)
	dmg.stage = null
	dmg.hit_win = 1.55
	p.hurt_t = 1.0   # keeps _physics_process out of the contact scan (no stage here)
	await physics_frame
	await physics_frame
	await physics_frame
	await physics_frame
	th.check_near("window 1.6 s resets the counter", dmg.hit_count, 0, 0)
	root.remove_child(dmg)
	p.hurt_t = 0.0
	dmg.hit_count = 0
	p.on_ground = false
	dmg.take_hit(10.0, p.position.x - 20.0)
	th.check_near("air contact type (attacker behind)", dmg.hit_type, 8, 0)
	th.check_near("air contact hop", 1.0 if p.knock else 0.0, 1.0, 0.0)
	await th.wait_for(func(): return not p.knock, 200)
	p.on_ground = true
	dmg.hit_count = 0
	dmg.take_hit(10.0, p.position.x + 30.0, true)
	th.check_near("projectile type", dmg.hit_type, 5, 0)
	th.check_near("projectile hop", 1.0 if p.knock else 0.0, 1.0, 0.0)
	# the 4th-hit rule of 0x8244c6f8 has no exception for contact (contact alone never reaches it: hit_protection_test); the hit leaves its 1.0 s entry
	p.knock = false; p.knock_vx = 0.0; p.hurt_t = 0.0; p.on_ground = true
	p.land = 0; p.land_t = 0.0   # the projectile hop above ended in a hard landing (low posture = type 3); this check is a standing player
	dmg.hit_count = 3; dmg.hit_win = 0.0
	dmg.take_hit(10.0, p.position.x + 20.0, false, 0x40000009, true, false, 1.0)
	th.check_near("4th hit inside 1.6 s is the strong type", dmg.hit_type, 5, 0)
	th.check_near("... and hops", 1.0 if p.knock else 0.0, 1.0, 0.0)
	p.hurt_t = 0.0
	th.check_near("listed for 1.0 s", float(dmg.rehit_list.get(0x80000000, 0.0)), 1.0, 0.0)
	th.check("... for every attack with flag bit 0, not for bit 1", dmg.listed(0x40000001) and not dmg.listed(0x40000002))
	dmg.post_inv = 0.0; dmg.rehit_list.clear()
	th.finish()
