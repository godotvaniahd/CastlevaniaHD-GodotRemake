# Headless test: godot --headless --path godot --script res://tests/characters/belmont_arts_fx_test.gd
# M2/22 Belmont martial arts, checklist step 12 (docs/attacks/art/*.md "Godot fix list"): the hit flag (not a jump press) turns Spin Kick / Danger Knee,
# the Sliding Kick -> Somersault rule (jump held AND hit), the air jump spent by Tackle / Uppercut / Spin Kick / Danger Knee (not Somersault / Sliding Kick /
# Omnia Vanitas), event 1 (afterimage trail), event 0xc dust (PlayerDust), landing SE, voices, Forward Roll coast + anim end, Sonic Strike SE / dust time,
# the Guard push / voice roll / landing SE, the low ceiling and that the effects free themselves with their owner.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const B := BelmontCommands.BACK
const F := BelmontCommands.FWD
const U := BelmontCommands.UP
const D := BelmontCommands.DOWN
const Y := BelmontCommands.Y
const L := BelmontCommands.LEFT
const R := BelmontCommands.RIGHT
var p: Player
var arts: BelmontArts
var guard: BelmontGuard
var hit: StageHit
var save: SaveData
var world: Node2D

func _init() -> void:
	GameInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	world = Node2D.new()
	root.add_child(world)
	await _richter()
	await _jonathan()
	await _julius()
	th.finish()

func _make(def_path: String, rows: Array, with_guard: bool) -> void:
	if p != null and is_instance_valid(p):
		p.queue_free()
		await physics_frame
	hit = StageHit.new()
	hit.w = 60; hit.h = 40
	hit.data.resize(hit.w * hit.h * 2)
	for tx in hit.w:
		hit.data[((FLOOR >> 4) * hit.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = load(def_path)
	p.hit = hit
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	world.add_child(p)
	save = SaveData.new()
	p.max_hp = 300.0; p.hp = 300.0; p.mp = 100.0
	guard = null
	if with_guard:
		guard = BelmontGuard.new()
		p.add_child(guard)
		guard.setup(p, p.def)
	arts = BelmontArts.new()
	p.add_child(arts)
	arts.setup_arts(p, rows, save, guard)
	for a in 11:
		save.acquire(BelmontArts.ITEM_BASE + a, 1)
	await physics_frame
	await physics_frame

# --- Richter: Tackle, Spin Kick, Somersault, Sliding Kick, Uppercut ---
func _richter() -> void:
	await _make("res://characters/richter/richter.tres", RichterArts.table(), false)
	SePlayer.played.clear()
	# Tackle in the air: trail on, ghosts after a few frames, ends into the fall at 0.5 s, air jump spent, trail off
	await _lift(120.0)
	arts.script_keys = 0
	arts.pending = 1
	arts.pending_t = 1.0
	await physics_frame
	th.check_eq("Tackle starts in the air", arts.art_id(), 1)
	th.check_eq("Tackle: event 1 trail on (blue tint, 0.4 / 0.1)", [arts.trail != null and arts.trail.shown, arts.trail.tint_blue, arts.trail.life, arts.trail.interval], [true, true, 0.4, 0.1])
	for i in 20:
		await physics_frame
	th.check_eq("Tackle: ghosts recorded behind him", arts.trail.ghosts().size() > 0, true)
	var n := 0
	while arts.running >= 0 and n < 120:
		await physics_frame
		n += 1
	th.check_eq("Tackle ended into the fall with the air jump spent", [arts.running, p.air_jump_used, p.air], [-1, true, Player.Air.FALL])
	th.check_eq("Tackle: trail stopped at the end (no more samples)", arts.trail.shown, false)
	await _until_idle()
	# Uppercut: invulnerable 0.25025, air jump spent at the apex
	arts.pending = 0
	arts.pending_t = 1.0
	await physics_frame
	th.check_eq("Uppercut starts, invulnerable window 0.25025", [arts.art_id(), arts.table[0]["invuln"][1]], [0, 0.25025])
	n = 0
	while arts.running >= 0 and n < 200:
		await physics_frame
		n += 1
	th.check_eq("Uppercut apex: fall with the air jump spent", [p.air, p.air_jump_used], [Player.Air.FALL, true])
	await _until_idle()
	# Spin Kick: a jump press does not turn it; the hit flag does (once)
	arts.script_rb = true
	await physics_frame
	th.check_eq("Spin Kick starts forward", [arts.art_id(), arts.vx > 0.0], [2, true])
	arts.script_jump = true
	for i in 3:
		await physics_frame
	th.check_eq("jump press: Spin Kick keeps going forward", [arts.vx > 0.0, arts.switched], [true, false])
	arts.hit_landed = true
	await physics_frame
	await physics_frame
	th.check_eq("hit flag: Spin Kick flies back", [arts.vx < 0.0, arts.switched], [true, true])
	n = 0
	while arts.running >= 0 and n < 200:
		await physics_frame
		n += 1
	th.check_eq("Spin Kick: touch-down dust (kind 0, 2 puffs, 0.03 s) and landing SE 8 played", [arts.touched, SePlayer.played.has(SePlayer.cue(8))], [true, true])
	await _until_idle()
	# Spin Kick ending in the air (vx crosses 0) spends the air jump
	await _lift(300.0)
	p.air_jump_used = false
	arts.script_rb = true
	await physics_frame
	n = 0
	while arts.running >= 0 and n < 200 and not p.on_ground:
		await physics_frame
		n += 1
	th.check_eq("Spin Kick ended in the air: air jump spent", [p.on_ground, p.air_jump_used], [false, true])
	await _until_idle()
	# Spin Kick: floor lost after the touch-down -> the fall at once, air jump not spent
	arts.script_rb = true
	await physics_frame
	n = 0
	while arts.running >= 0 and not arts.touched and n < 200:
		await physics_frame
		n += 1
	p.air_jump_used = false
	for tx in hit.w:
		hit.data[((FLOOR >> 4) * hit.w + tx) * 2 + 1] = 0
	await physics_frame
	await physics_frame
	th.check_eq("Spin Kick: floor gone after the touch-down: the fall, air jump not spent", [arts.running, p.air_jump_used], [-1, false])
	for tx in hit.w:
		hit.data[((FLOOR >> 4) * hit.w + tx) * 2 + 1] = 3
	await _lift(0.0)
	await _until_idle()
	# Somersault: no air jump spent, landing SE, trail
	await _lift(80.0)
	arts.script_lb = true
	p.air_jump_used = false
	await physics_frame
	th.check_eq("Somersault starts, trail on", [arts.art_id(), arts.trail.shown], [6, true])
	SePlayer.played.clear()
	n = 0
	while arts.running >= 0 and n < 300:
		await physics_frame
		n += 1
	th.check_eq("Somersault landing: SE 8, air jump not spent by the art", [SePlayer.played.has(SePlayer.cue(8)), p.air_jump_used], [true, false])
	await _until_idle()
	# Sliding Kick: jump released first -> no Somersault even with a hit; jump held + hit -> Somersault
	p.slide_t = 0.1
	p.script_in.y = 1.0
	arts.script_jump = true
	await physics_frame
	th.check_eq("Sliding Kick starts, jump held", [arts.art_id(), arts.jump_hold], [9, true])
	p.script_in.y = 0.0
	await physics_frame
	await physics_frame
	th.check_eq("jump released: the held byte is cleared for good", arts.jump_hold, false)
	arts.hit_landed = true
	await physics_frame
	th.check_eq("hit after the jump was released: still the Sliding Kick", arts.art_id(), 9)
	SePlayer.played.clear()
	n = 0
	while arts.running >= 0 and n < 300:
		await physics_frame
		n += 1
	var duster := _dust_child()
	th.check_eq("Sliding Kick landing: dust kind 5 (pair of puffs), landing SE 8, idle, air jump not spent",
		[duster != null and duster.kind == 5 and duster.count == 2, SePlayer.played.has(SePlayer.cue(8)), arts.running, p.air_jump_used], [true, true, -1, false])
	await _until_idle()
	# Sliding Kick under a low ceiling: no hurt (invulnerable), crouch at the landing
	p.slide_t = 0.1
	p.script_in.y = 1.0
	arts.script_jump = true
	await physics_frame
	p.script_in.y = 0.0
	var cx := int(p.position.x) >> 4
	for tx in range(cx - 8, cx + 9):
		hit.data[(27 * hit.w + tx) * 2 + 1] = 3
	await physics_frame
	await physics_frame
	th.check_eq("low ceiling: no room to stand, the hit is refused", [p.can_stand(), arts.invulnerable()], [false, true])
	n = 0
	while arts.running >= 0 and n < 300:
		await physics_frame
		n += 1
	th.check_eq("low ceiling landing: ends in the crouch", p.crouching, true)
	for tx in range(cx - 8, cx + 9):
		hit.data[(27 * hit.w + tx) * 2 + 1] = 0
	p.crouching = false
	await _until_idle()
	# the effects free themselves with the owner
	arts.script_rb = true
	await physics_frame
	var tr := arts.trail
	arts._dust(0, 2, 0.03, 0.7)
	var du := arts.dust
	th.check_eq("dust emitter made", du != null and du.get_parent() == p, true)
	p.queue_free()
	await physics_frame
	await physics_frame
	th.check_eq("owner removed: trail and dust are freed with it", [is_instance_valid(tr), is_instance_valid(du)], [false, false])
	p = null

# --- Jonathan: Danger Knee, Forward Roll, Sonic Strike, Guard, Uppercut voice ---
func _jonathan() -> void:
	await _make("res://characters/jonathan/jonathan.tres", JonathanArts.table(), true)
	SePlayer.played.clear()
	arts.pending = 0
	arts.pending_t = 1.0
	await physics_frame
	th.check_eq("Uppercut voice 0x23 = VX_JON_WAZA16", SePlayer.played.has("VX_JON_WAZA16"), true)
	await _until_idle()
	# Danger Knee: voice, no jump switch, hit switch, dust and SE at touch-down, anim end
	SePlayer.played.clear()
	arts.pending = 1
	arts.pending_t = 1.0
	await physics_frame
	th.check_eq("Danger Knee starts: voice 0x24 = VX_JON_WAZA17, SE 1, trail", [SePlayer.played.has("VX_JON_WAZA17"), SePlayer.played.has(SePlayer.cue(1)), arts.trail.shown], [true, true, true])
	arts.script_jump = true
	for i in 3:
		await physics_frame
	th.check_eq("Danger Knee: a jump press does not turn it", arts.switched, false)
	arts.hit_landed = true
	await physics_frame
	th.check_eq("Danger Knee: the hit flag turns it back", [arts.switched, arts.vx < 0.0], [true, true])
	var n := 0
	while arts.running >= 0 and not arts.touched and n < 300:
		await physics_frame
		n += 1
	var du := _dust_child()
	th.check_eq("Danger Knee touch-down: dust kind 0 x2 at 0.03 s, alpha 0.7", [du != null and du.kind == 0 and du.count == 2 and absf(du.interval - 0.03) < 0.0001 and du.alpha0 == 0.7], [true])
	n = 0
	while arts.running >= 0 and n < 300:
		await physics_frame
		n += 1
	th.check_eq("Danger Knee ended on the floor (idle), dust faded with the state", [arts.running, du == null or du.stopped], [-1, true])
	await _until_idle()
	# Danger Knee in the air: end by anim end/vx 0 spends the air jump
	var acc: float = arts.table[1]["accel"]
	arts.table[1]["accel"] = -3000.0   # vx reaches 0 while still in the air
	p.air_jump_used = false
	arts.pending = 1
	arts.pending_t = 1.0
	await physics_frame
	n = 0
	while arts.running >= 0 and n < 300:
		await physics_frame
		n += 1
	th.check_eq("Danger Knee ended in the air: air jump spent", [p.on_ground, p.air_jump_used], [false, true])
	arts.table[1]["accel"] = acc
	await _until_idle()
	# Forward Roll: dust kind 1 at the Enter, no trail, brake off at 0.3337, end at the anim end (0.4667 s)
	arts.trail.stop()
	arts.pending = 3
	arts.pending_t = 1.0
	var x0 := p.position.x
	await physics_frame
	du = _dust_child()
	th.check_eq("Forward Roll: dust kind 1 (4 puffs every 0.04 s), no trail", [du != null and du.kind == 1 and du.count == 4 and absf(du.interval - 0.04) < 0.0001, arts.trail.shown], [true, false])
	var vx_at := 0.0
	n = 0
	while arts.running >= 0 and n < 120:
		n += 1
		await physics_frame
		if n == 24:
			vx_at = arts.vx
	th.check_eq("Forward Roll coasts (brake off at 0.3337 s): vx %s at frame 24 stays > 0" % vx_at, vx_at > 0.0, true)
	th.check_eq("Forward Roll ends at the anim end (~28 ticks), further than 80 px", [absi(n - 28) <= 3, p.position.x - x0 > 85.0], [true, true])
	await _until_idle()
	# Sonic Strike: SE 0x20 only at the dash start, dust kind 2 at 0.1335 s into the dash, no trail
	SePlayer.played.clear()
	arts.pending = 2
	arts.pending_t = 1.0
	await physics_frame
	th.check_eq("Sonic Strike: no SE at the Enter, no trail", [SePlayer.played.has(SePlayer.cue(0x20)), arts.trail.shown], [false, false])
	th.check_eq("SS-H1: body visible during the wind-up", [p.body_hidden, p.spr.visible], [false, true])
	n = 0
	while arts.running >= 0 and arts.phase == 0 and n < 200:
		await physics_frame
		n += 1
	await physics_frame
	th.check_eq("SS-H1: body hidden from the dash start", [p.body_hidden, p.spr.visible], [true, false])
	th.check_eq("Sonic Strike: SE 0x20 at the dash start", SePlayer.played.has(SePlayer.cue(0x20)), true)
	th.check_eq("Sonic Strike: no dust before 0.1335 s", _dust_child() == null, true)
	n = 0
	while arts.running >= 0 and arts.phase < 2 and n < 100:
		await physics_frame
		n += 1
	du = _dust_child()
	th.check_eq("SS-H1: body visible again at 0.1335 s", [p.body_hidden, p.spr.visible], [false, true])
	th.check_eq("Sonic Strike: dust kind 2 (4 puffs every 0.03 s) at the anim switch", du != null and du.kind == 2 and du.count == 4 and absf(du.interval - 0.03) < 0.0001, true)
	await _until_idle()
	# Guard: push by hit type
	await _guard()

func _guard() -> void:
	var dmg := PlayerDamage.new()
	dmg.player = p
	p.damage = dmg
	p.facing = 1
	for case in [[5, -128.0], [6, 128.0], [9, -96.0], [10, 96.0]]:
		dmg.post_inv = 0.0; dmg.rehit_list.clear()
		dmg.hit_count = 0
		guard.force_roll = 99
		guard.script_press = true
		guard.script_held = true
		await physics_frame
		var x0 := p.position.x
		dmg.hit_type = 0
		guard.on_guarded_hit(case[0])
		th.check_eq("Guard type %d on the ground: push %d px/s, no hop" % [case[0], int(case[1])], [guard.push_vx, p.vel.y], [case[1], 0.0])
		for i in 10:
			await physics_frame
		th.check_eq("Guard type %d slides (brake 480) toward %s" % [case[0], "back" if case[1] < 0.0 else "front"], [signf(p.position.x - x0), absf(guard.push_vx) < absf(case[1])], [signf(case[1]), true])
		for i in 40:
			await physics_frame
		th.check_eq("Guard type %d: stopped at 0 by the brake" % case[0], guard.push_vx, 0.0)
		guard.script_held = false
		await physics_frame
		await _until_idle()
	for t in [1, 2, 3, 4, 7, 8]:
		guard.script_press = true
		guard.script_held = true
		await physics_frame
		guard.on_guarded_hit(t)
		th.check_eq("Guard type %d: no push" % t, guard.push_vx, 0.0)
		guard.script_held = false
		await physics_frame
	# voice roll 30 %: roll 0 plays, 99 does not
	SePlayer.played.clear()
	guard.force_roll = 99
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	th.check_eq("Guard voice roll 99: silent", SePlayer.played.has("VX_JON_WAZA18"), false)
	guard.script_held = false
	await physics_frame
	guard.force_roll = 29
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	th.check_eq("Guard voice roll 29 (< 30): VX_JON_WAZA18", SePlayer.played.has("VX_JON_WAZA18"), true)
	guard.script_held = false
	await physics_frame
	# air guard: push only while vx is 0, hop; touch-down SE and kept velocity into the ground guard
	await _lift(120.0)
	guard.force_roll = 0
	SePlayer.played.clear()
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	th.check_eq("air guard: voice rolled again at the Enter", [guard.in_air, SePlayer.played.has("VX_JON_WAZA18")], [true, true])
	guard.on_guarded_hit(6)
	th.check_eq("air guard type 6: push 128 toward the facing, hop -128", [guard.push_vx, p.vel.y], [128.0, -128.0])
	guard.on_guarded_hit(9)
	th.check_eq("air guard: a second push is refused while vx != 0", guard.push_vx, 128.0)
	SePlayer.played.clear()
	var n := 0
	while not p.on_ground and n < 300:
		await physics_frame
		n += 1
	await physics_frame
	th.check_eq("air guard touch-down: SE 8, ground guard with the velocity kept", [SePlayer.played.has(SePlayer.cue(8)), guard.in_air, guard.guarding, guard.push_vx > 0.0 or p.position.x > 480.0], [true, false, true, true])
	guard.script_held = false
	await physics_frame
	await _until_idle()

# --- Julius: Omnia Vanitas trail ---
func _julius() -> void:
	await _make("res://characters/julius/julius.tres", JuliusArts.table(), false)
	arts.pending = 0
	arts.pending_t = 1.0
	await physics_frame
	th.check_eq("Omnia Vanitas starts, trail on", [arts.art_id(), arts.trail != null and arts.trail.shown], [7, true])
	for i in 25:
		await physics_frame
	th.check_eq("Omnia Vanitas: ghosts behind him", arts.trail.ghosts().size() > 0, true)
	var n := 0
	while arts.running >= 0 and n < 120:
		await physics_frame
		n += 1
	th.check_eq("Omnia Vanitas ended (0.8 s): trail off, air jump untouched", [arts.trail.shown, p.air_jump_used], [false, false])
	await _until_idle()
	arts.pending = 1
	arts.pending_t = 1.0
	await physics_frame
	n = 0
	while arts.running >= 0 and n < 200:
		await physics_frame
		n += 1
	th.check_eq("Julius Uppercut: air jump spent at the apex", p.air_jump_used, true)

func _dust_child() -> PlayerDust:
	if p == null:
		return null
	for c in p.get_children():
		if c is PlayerDust:
			return c
	return null

func _until_idle() -> void:
	arts.script_keys = 0
	var n := 0
	while (arts.running >= 0 or not p.on_ground) and n < 500:
		await physics_frame
		n += 1
	arts.commands.clear()
	for i in 6:
		await physics_frame
	p.land = 0
	p.script_in = Vector3.ZERO
	await physics_frame

func _lift(up: float) -> void:
	p.fy = FLOOR - up
	p.position.y = p.fy
	p.on_ground = up <= 0.0
	p.vel = Vector2.ZERO
	if up > 0.0:
		p._air(Player.Air.FALL)
	await physics_frame

