# Headless test: godot --headless --fixed-fps 60 --path godot --script res://tests/characters/alucard_attack_fix_test.gd
# Alucard fix list batch 3 (docs/characters/alucard.md): ES-B1 / ES-W1 Estoc lunge + weapon clock cap, SH-G1 shield guard (pose, sprite, guard region, no swing),
# AL-R1 / AL-R2 screen ripple timeline.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

class Dummy extends Node2D:
	var hp := 1000.0
	var removed := false
	var hits := 0
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func receive_hit(power: float, _flags := 0) -> float:
		hits += 1
		return power

func _player(world: Node2D) -> Player:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.def = load("res://characters/alucard/alucard.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	world.add_child(p)
	return p

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	await _estoc()
	await _estoc_air()
	await _shield()
	await _ripple()
	th.finish()

## ES-A1: the air Enter 0x83012740 SETS vx = 200 x facing and the byte +0x20 that switches air control off (fall core: no 0x8301c8e0 while it is up); the update 0x83012c50
## brakes by 400 px/s^2 to 0 (0.5 s, 50 px) and clears the byte at 0.5088 s: held directions and the speed before the swing do not count.
func _estoc_air() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world)
	var atk := AlucardAttack.new()
	p.add_child(atk)
	atk.setup_alucard(p, null, p.def)
	p.attack = atk
	atk.set_hands(ItemDef.of(51 + 0x73), null)
	var way: Array = []
	var after: Array = []
	for held: float in [0.0, 1.0, -1.0]:
		atk.cancel()
		atk.cooldowns = [0.0, 0.0]
		p.on_ground = false
		p.air = Player.Air.FALL
		p.vel = Vector2.ZERO
		p.fx = 320.0; p.fy = 60.0
		p.position = Vector2(320, 60)
		p.facing = 1
		p.air_mvx = 90.0 * held
		p.air_ax = 0.0
		p.script_in = Vector3(held, 0.0, 0.0)
		var x0 := p.fx
		atk.request(0)
		for i in 30: await physics_frame
		way.append(snappedf(p.fx - x0, 0.1))
		for i in 2: await physics_frame
		var x1 := p.fx
		for i in 6: await physics_frame
		after.append([roundi((p.fx - x1) * 10.0), p.facing, p.on_ground])
	p.script_in = Vector3.ZERO
	th.check("ES-A1 air Estoc: about 50 px in 0.5 s with nothing, forward and back held", way.all(func(v: float) -> bool: return absf(v - 50.0) <= 3.5), str(way))
	th.check_eq("ES-A1 then air control is back (px in 6 frames x 10), no turn while the swing runs", after, [[0, 1, false], [90, 1, false], [-90, 1, false]])
	world.queue_free()
	await physics_frame

func _estoc() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world)
	var atk := AlucardAttack.new()
	p.add_child(atk)
	atk.setup_alucard(p, null, p.def)
	p.attack = atk
	await physics_frame
	atk.cooldowns = [0.0, 0.0]
	atk.set_hands(ItemDef.of(51 + 0x73), null)
	th.check_eq("estoc: row 0x73 loaded", atk.weapon_row, 0x73)
	p.facing = 1
	var x0 := p.fx
	th.check_eq("estoc: press accepted", atk.request(0), true)
	th.check_eq("estoc: body anim 0xdf, lunge flag, vx 200", [atk.body_id, atk.lunge, atk.lunge_vx], [0xdf, true, 200.0])
	th.check_eq("estoc: weapon clock starts at 0", atk._wtick, 0.0)
	var held_ok := true
	for i in 12:   # 0.2 s: the weapon anim clock sits at the 0.0834 s thrust frame from tick 5 on
		await physics_frame
	th.check_eq("estoc: weapon clock held at 0.0834 s (5.005 ticks) while the flag is up", snappedf(atk._wtick, 0.01), snappedf(AlucardAttack.ESTOC_HOLD_TICKS, 0.01))
	for i in 30:
		await physics_frame
	th.check_eq("estoc: lunge flag ends at 0.5088 s", atk.lunge, false)
	th.check_eq("estoc: lunge travelled about 50 px (200 px/s braked by 400 px/s^2)", absf(p.fx - x0 - 50.0) < 6.0, true)
	th.check_eq("estoc: braked to a stop", atk.lunge_vx, 0.0)
	await physics_frame
	th.check_eq("estoc: weapon clock runs on after the flag", atk._wtick > AlucardAttack.ESTOC_HOLD_TICKS + 0.5, true)
	# crouch on the ground = the stand lunge
	atk.cancel()
	atk.cooldowns = [0.0, 0.0]
	p.crouching = true
	p.down_input = true
	p.facing = -1
	th.check_eq("estoc crouch: accepted", atk.request(0), true)
	th.check_eq("estoc crouch: stand lunge (crouch cleared), vx -200", [atk.crouch, atk.lunge_vx, atk.body_id], [false, -200.0, 0xdf])
	atk.cancel()
	th.check_eq("estoc: cancel ends the lunge", atk.lunge, false)
	world.queue_free()
	await physics_frame

func _shield() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var p := _player(world)
	var kit := CharacterRegistry.kit(2)
	kit.build(p, null, SaveData.new())
	await physics_frame
	var atk := p.attack as AlucardAttack
	var sh: AlucardShield = null
	for c in p.get_children():
		if c is AlucardShield:
			sh = c
	th.check_eq("shield part exists", sh != null, true)
	var shield_item: ItemDef = null
	for id in range(40, 400):
		var d := ItemDef.of(id)
		if d != null and d.kind == ItemDef.KIND_WEAPON and d.weapon_type() == WeaponTypes.SHIELD:
			shield_item = d
			break
	th.check_eq("a type 0xe item exists", shield_item != null, true)
	atk.cooldowns = [0.0, 0.0]
	atk.set_hands(shield_item, null)
	th.check_eq("press with a shield in hand 0 is no attack", atk.request(0), false)
	p.facing = 1
	sh.script_hold = 0
	for i in 3:
		await physics_frame
	th.check_eq("X held with the shield: raised on hand 0, body anim 6", [sh.is_guarding(), sh.hand, sh.body_id()], [true, 0, 6])
	th.check_eq("shield pose = anim 6 of Alucard", sh.pose(), "a%03d" % p.def.opd_of(6))
	th.check_eq("shield sprite shown on anim 5 (standing start)", [sh.spr.visible, sh.anim_index], [true, 5])
	var r := sh.guard_rect()
	th.check_eq("guard region is the shield frame box, near the body", [r.size != Vector2.ZERO, absf(r.get_center().x - p.position.x) < 60.0], [true, true])
	p.script_in = Vector3(0, 0, 1)
	await physics_frame
	await physics_frame
	await physics_frame
	th.check_eq("crouching after a standing raise: body anim 0xd8, shield anim 7 (AL-I-6: 5 -> 7 on the posture change, 0x82469598)", [sh.body_id(), sh.anim_index], [0xd8, 7])
	p.script_in = Vector3.ZERO
	# SH-B2: the bash (record ATK > 0) hits a target again every o28 byte 0 / 59.94 = 0.5005 s of continuous guard
	var rowd: Dictionary = shield_item.row
	var keep_o1c = rowd.get("o1c", 0)
	var keep_o28 = rowd.get("o28", 0)
	rowd["o1c"] = 5
	rowd["o28"] = (30 << 8) | (int(keep_o28) & 0xff)
	th.check_eq("SH-B2 bash re-hit time 30 / 59.94", snappedf(sh.bash_rehit(), 0.0001), snappedf(30.0 / 59.94, 0.0001))
	rowd["o28"] = (0xff << 8) | (int(keep_o28) & 0xff)
	th.check_eq("SH-B2 byte 0xff = -1", sh.bash_rehit(), -1.0)
	rowd["o28"] = (30 << 8) | (int(keep_o28) & 0xff)
	var tgt := Dummy.new()
	world.add_child(tgt)
	tgt.position = Vector2(sh.guard_rect().get_center().x, p.position.y)
	atk.enemies = [tgt]
	for i in 54:   # 0.9 s
		await physics_frame
	th.check_eq("SH-B2 two bash hits in 0.9 s of continuous guard (at 0 and 0.5005 s), not one", tgt.hits, 2)
	for i in 12:
		await physics_frame
	th.check_eq("SH-B2 third hit at 1.001 s (1.1 s total)", tgt.hits, 3)
	rowd["o1c"] = keep_o1c
	rowd["o28"] = keep_o28
	atk.enemies = []
	tgt.queue_free()
	sh.script_hold = -1
	await physics_frame
	await physics_frame
	th.check_eq("released: no guard, no pose, sprite hidden", [sh.is_guarding(), sh.pose(), sh.spr.visible], [false, "", false])
	sh.script_hold = 1   # Y with nothing in hand 1: nothing
	await physics_frame
	th.check_eq("Y with an empty hand: no guard", sh.is_guarding(), false)
	sh.script_hold = 0
	await physics_frame
	p.hurt_t = 0.3
	await physics_frame
	th.check_eq("blocked while hurt", sh.is_guarding(), false)
	world.queue_free()
	await physics_frame

func _ripple() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var r := AlucardRipple.new()
	r.setup_ripple(Vector2(100, 100), 30.0, 0xffffffff, false, false, 15)
	world.add_child(r)
	th.check_eq("AL-R1: tint white, 15 rings, first ring starts at once", [r.tint, r.rings, r._steps_done[0], r._steps_done[1]], [Color.WHITE, 15, 0, -1])
	r.step(1.0 / 60.0)
	th.check_eq("AL-R1: after one update ring 1 is at table step 1: bump sin(pi/12) x 6", snappedf(r.bumps()[0], 0.001), snappedf(sin(PI / 12.0) * 6.0, 0.001))
	var n := 1
	while not r.dead and n < 120:
		r.step(1.0 / 60.0)
		n += 1
	th.check_eq("AL-R1: removed when every ring ran its table (about 0.4 s)", [r.dead, n >= 20 and n <= 30], [true, true])
	var l := AlucardRipple.new()
	l.setup_ripple(Vector2.ZERO, 96.0, 0x600000ff, true, true, 32)
	world.add_child(l)
	th.check_eq("AL-R2: reverse starts the outermost ring, tint 0x600000ff", [l._steps_done[31], l._steps_done[0], l.tint], [0, -1, Color8(0x60, 0, 0, 0xff)])
	th.check_eq("SP-R1: Summon tint white; both ripples sit behind the players (layer 3, depth 9868.9)", [r.tint, r.z_index == DrawOrder.ENEMY_LOW, l.z_index < DrawOrder.PLAYER], [Color.WHITE, true, true])
	l.step(1.0 / 60.0)
	th.check_eq("AL-R2: reverse bump is negative", l.bumps()[31] < 0.0, true)
	for i in 200:
		l.step(1.0 / 60.0)
	th.check_eq("AL-R2: loops while the owner keeps it", l.dead, false)
	l.stop()
	for i in 200:
		l.step(1.0 / 60.0)
	th.check_eq("AL-R2: ends after the owner lets go", l.dead, true)
	# PS3-summon-1 / PS3-soulsteal-1: the ripple centre is the object position = cast point + (0, -60)
	var cast := Vector2(200, 300)
	var sp := AlucardSpirit.new()
	sp.setup_spell(0, 1, 1.0, cast)
	world.add_child(sp)
	var ss := AlucardSoulSteal.new()
	ss.setup_spell(1.0, cast, null)
	world.add_child(ss)
	await physics_frame
	await physics_frame
	var spr_rip: AlucardRipple = null
	for c in world.get_children():
		if c is AlucardRipple and c != r and c != l:
			spr_rip = c
	var ss_rip: AlucardRipple = null
	for c in ss.get_children():
		if c is AlucardRipple:
			ss_rip = c
	th.check_eq("PS3-summon-1: spirit ripple centre 60 px above the cast point", spr_rip != null and spr_rip.global_position == cast + Vector2(0, -60), true)
	th.check_eq("PS3-soulsteal-1: soul steal ripple centre at cast + (0, -60)", ss_rip != null and ss_rip.global_position == cast + Vector2(0, -60), true)
	world.queue_free()
	await physics_frame
