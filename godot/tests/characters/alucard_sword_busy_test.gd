# Headless test: godot --headless --path godot --script res://tests/characters/alucard_sword_busy_test.gd
# Alucard sword busy window leftovers 2026-11-21 (docs/attacks/weapon-type/sword-alucard.md "Busy window leftovers"): SW-B1 crouch swing actions after busy drops,
# SW-B2 busy cap at the last step of the current body anim, SW-B3 idle's stale phase / timer inside an open stand swing (fidget anim 5).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
func _setup() -> Array:
	var world := Node2D.new()
	root.add_child(world)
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
	var a := AlucardAttack.new()
	p.add_child(a)
	a.setup_alucard(p, null, p.def)
	p.attack = a
	return [p, a]

func _crouch_swing(p: Player, a: AlucardAttack) -> bool:   # a crouch Holy Rod swing run until the busy window opened
	a.set_hands(ItemDef.of(51 + 63), null)
	p.script_in = Vector3(0, 0, 1)
	for i in 12:
		await physics_frame
	a.cooldowns = [0.0, 0.0]
	if not a.request(0) or not a.crouch:
		return false
	var n := 0
	while a.attacking and not a.crouch_open() and n < 90:
		await physics_frame
		n += 1
	return a.attacking and a.crouch_open()

func _init() -> void:
	GameInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset_named.json")):
		ItemCatalog.json_dir = ProjectSettings.globalize_path("res://assets/json")
	# --- SW-B1
	var pa := _setup()
	var p: Player = pa[0]
	var a: AlucardAttack = pa[1]
	await physics_frame
	await physics_frame
	var ok: bool = await _crouch_swing(p, a)
	th.check("SW-B1 crouch swing 0x18 opens", ok, "attacking %s crouch %s" % [a.attacking, a.crouch])
	th.check("SW-B1 a new press is allowed in the open crouch swing", a.press_open())
	p.facing = 1
	p.script_in = Vector3(-1, 0, 1)
	await physics_frame
	await physics_frame
	th.check("SW-B1 left held: turns in place, the swing goes on, no walk", a.attacking and p.facing == -1 and absf(p.fx - 320.0) < 0.5, "%d %.2f" % [p.facing, p.fx])
	p.script_in = Vector3(0, 0, 0)   # down released
	await physics_frame
	await physics_frame
	th.check("SW-B1 down released: the swing ends (stand up)", not a.attacking)
	# jump press while crouched in an open crouch swing
	for i in 20:
		await physics_frame
	ok = await _crouch_swing(p, a)
	th.check("SW-B1 second crouch swing opens", ok)
	p.script_in = Vector3(0, 1, 1)   # jump pressed with down held: slide on a normal floor
	await physics_frame
	await physics_frame
	await physics_frame
	th.check("SW-B1 jump press: the swing ends and the slide starts", not a.attacking and p.slide_t >= 0.0, "slide_t %.2f" % p.slide_t)
	# --- SW-B2
	var b := _setup()
	var a2: AlucardAttack = b[1]
	a2.tick = 9999.0   # the weapon anim is over
	a2.busy_steps = 20
	a2._w_steps = 13
	a2._bt_end = 5
	a2._b_cur_steps = 4
	a2._b_prior = 0
	th.check("SW-B2 body unchanged (+0x9bc = 0): limit = busy_steps", a2._busy_limit() == 20, str(a2._busy_limit()))
	a2._b_prior = 2
	th.check("SW-B2 body changed: limit = (w - bt_end) + cur steps + prior - 1 = 13", a2._busy_limit() == 13, str(a2._busy_limit()))
	a2._b_cur_steps = 40
	th.check("SW-B2 never above busy_steps", a2._busy_limit() == 20, str(a2._busy_limit()))
	# --- SW-B3
	var c := _setup()
	var p3: Player = c[0]
	var a3: AlucardAttack = c[1]
	await physics_frame
	await physics_frame
	a3.idle_phase = 1
	a3.idle_timer = 9.95
	th.check("SW-B3 idle Update: phase 1 and timer >= 10 s starts the fidget (phase 2, timer 0)", a3._idle_update(0.1) and a3.idle_phase == 2 and a3.idle_timer == 0.0)
	a3.idle_phase = 4
	a3.recovery = "a000"
	a3.recovery_left = 100.0
	a3.idle_timer = 3.0
	a3._idle_update(1.0)
	th.check("SW-B3 phase 4: the timer does not run", a3.idle_timer == 3.0)
	a3.set_hands(ItemDef.of(51 + 63), null)
	a3.cooldowns = [0.0, 0.0]
	p3.script_in = Vector3.ZERO
	th.check("SW-B3 stand swing accepted", a3.request(0))
	var n := 0
	while a3.attacking and not a3.idle_cancel_open() and n < 90:
		await physics_frame
		n += 1
	th.check("SW-B3 stand swing opens", a3.attacking and a3.idle_cancel_open())
	a3.idle_phase = 1
	a3.idle_timer = 9.99
	await physics_frame
	await physics_frame
	var want := "a%03d" % p3.def.opd_of(5)
	th.check("SW-B3 the fidget anim 5 replaces the open swing's pose", a3.fidget_t > 0.0 and a3.body_anim() == want, "%s %.2f" % [a3.body_anim(), a3.fidget_t])
	# --- SW-B4: idle entry anim after a swing = the recovery id (phase 4), then anim 2 (phase 0), the 10 s timer only after the first anim-2 pass
	var d := _setup()
	var p4: Player = d[0]
	var a4: AlucardAttack = d[1]
	await physics_frame
	await physics_frame
	a4.set_hands(ItemDef.of(51 + 63), null)
	a4.cooldowns = [0.0, 0.0]
	p4.script_in = Vector3.ZERO
	th.check("SW-B4 stand swing accepted", a4.request(0))
	n = 0
	while a4.attacking and n < 200:
		await physics_frame
		n += 1
	await physics_frame
	th.check("SW-B4 the swing ran out: recovery anim shown, idle phase 4, timer frozen", a4.recovery != "" and a4.idle_phase == 4 and a4.idle_timer == 0.0, "rec '%s' phase %d" % [a4.recovery, a4.idle_phase])
	n = 0
	while a4.idle_phase == 4 and n < 200:
		await physics_frame
		n += 1
	th.check("SW-B4 recovery over: anim 2 (phase 0, or already 1: Alucard anim 2 is one tick long), timer < 0.1", a4.idle_phase in [0, 1] and a4.recovery_left <= 0.0 and a4.idle_timer < 0.1, "phase %d" % a4.idle_phase)
	n = 0
	while a4.idle_phase != 1 and n < 200:
		await physics_frame
		n += 1
	th.check("SW-B4 first anim-2 pass over: phase 1, timer 0 (the 10 s fidget timer starts here)", a4.idle_phase == 1 and a4.idle_timer < 0.1, "phase %d timer %.2f" % [a4.idle_phase, a4.idle_timer])
	# fidget end inside an open stand swing: idle with the recovery id
	th.check("SW-B4 second stand swing accepted", a4.request(0))
	n = 0
	while a4.attacking and not a4.idle_cancel_open() and n < 90:
		await physics_frame
		n += 1
	a4.idle_phase = 1
	a4.idle_timer = 9.99
	await physics_frame
	await physics_frame
	th.check("SW-B4 fidget running in the open swing", a4.fidget_t > 0.0 and a4.attacking)
	n = 0
	# DLL anim5 is252 authored ticks. Use that duration rather than
	# a200-update timeout shorter than the fidget itself.
	var fidget_limit := ceili(p4._dll_len(5) * OpdLoader.TICK_RATE) + 3
	while a4.attacking and n < fidget_limit:
		await physics_frame
		n += 1
	await physics_frame
	th.check("SW-B4 fidget end: the swing is left into idle with the recovery id (phase 4)", not a4.attacking and a4.recovery != "" and a4.idle_phase == 4, "rec '%s' phase %d" % [a4.recovery, a4.idle_phase])
	th.finish()
