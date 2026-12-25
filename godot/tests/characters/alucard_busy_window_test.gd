# Headless test: godot --headless --path godot --script res://tests/characters/alucard_busy_window_test.gd
# Alucard's swing timeline (docs/attacks/weapon-type/sword-alucard.md "Swing length and busy window"):
# - Mace (row 65, SS03 set 37 ticks): body 0x79 = 27 ticks, weapon at its own OPD steps from tick 0 (speed obj+0x1f0 = 1.0, delay obj+0x1e8 / start
#   obj+0x1ec = 0), swing over at the body anim end (vt+0x188 -> 0x17 Exit), so the strike frame 4 (ticks 5..12) is drawn over body frames 212 / 213
#   as in the exe; busy window 11 is never passed before the end.
# - Holy Rod (row 63, byte +0x27 = 11, SS04 17 steps): once the weapon step passes 11 (tick 16, read one frame late) the swing takes idle actions
#   (walk) and a new press. Kaiser Knuckle (row 54, byte 4): step count 4 (0x823d3f90 counts frame changes; Knuckle_TACHI
#   repeats frame 0), the fist body PUNCH_TACHI0 ends with the 6-tick weapon, so it never opens.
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

func _init() -> void:
	GameInput.setup()
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/weaponset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	var pa := _setup()
	var p: Player = pa[0]
	var a: AlucardAttack = pa[1]
	await physics_frame
	await physics_frame
	# Mace
	a.set_hands(ItemDef.of(51 + 65), null)
	p.script_in = Vector3.ZERO
	th.check("mace: swing accepted", a.request(0))
	th.check("mace: body 0x79 = OPD 47, 27 ticks + 7 of the weapon record (WEP-1)", a.body_anim() == "a047" and absf(a.body_ticks - 34.0) < 0.01, "%s %.1f" % [a.body_anim(), a.body_ticks])
	th.check("mace: busy window = weaponset byte +0x27 = 11, weapon anim 13 steps", a.busy_steps == 11 and a._w_steps == 13, "%d %d" % [a.busy_steps, a._w_steps])
	var frames := 0
	var opened := false
	var open_at := -1
	var strike := []
	while a.attacking and frames < 120:
		await physics_frame
		frames += 1
		if open_at < 0 and a.idle_cancel_open():
			open_at = frames
		if a.attacking and a._step() == 4:
			strike.append(int(a.tick))
	th.check("mace: swing ends with the body anim (34 ticks)", frames >= 32 and frames <= 35, str(frames))
	th.check("mace: the busy window opens with the last weapon step (tick 29 of 34)", open_at >= 28 and open_at <= 32, str(open_at))
	th.check("mace: strike frame 4 held ticks 5..12 (exe data, body already in 212 / 213)", strike.size() >= 7 and strike[0] <= 6 and strike[-1] >= 11, str(strike))
	# Holy Rod
	for i in 10:
		await physics_frame
	a.set_hands(ItemDef.of(51 + 63), null)
	th.check("holy rod: swing accepted", a.request(0))
	th.check("holy rod: busy window 11, weapon 17 steps", a.busy_steps == 11 and a._w_steps == 17, "%d %d" % [a.busy_steps, a._w_steps])
	p.script_in = Vector3(1, 0, 0)
	await physics_frame
	await physics_frame
	th.check("holy rod: a held direction does not cut the swing while busy", a.attacking and not a.idle_cancel_open())
	p.script_in = Vector3.ZERO
	frames = 2
	while a.attacking and not a.idle_cancel_open() and frames < 60:
		await physics_frame
		frames += 1
	th.check("holy rod: window opens after step 11 (tick 16), one frame late", a.attacking and frames >= 16 and frames <= 18, str(frames))
	var t0 := a.tick
	th.check("holy rod: a new press restarts the swing", a.request(0) and a.attacking and a.tick < t0)
	while a.attacking and not a.idle_cancel_open():
		await physics_frame
	p.script_in = Vector3(1, 0, 0)
	var x0 := p.fx
	await physics_frame
	await physics_frame
	th.check("holy rod: walking cuts the open swing, no recovery anim", not a.attacking and a.recovery == "" and p.fx > x0, "%.2f -> %.2f" % [x0, p.fx])
	# Kaiser Knuckle
	p.script_in = Vector3.ZERO
	for i in 10:
		await physics_frame
	a.set_hands(ItemDef.of(51 + 54), null)
	th.check("knuckle: swing accepted", a.request(0))
	th.check("knuckle: busy window 4, step count 4 (frame changes)", a.busy_steps == 4 and a._w_steps == 4, "%d %d" % [a.busy_steps, a._w_steps])
	frames = 0
	opened = false
	while a.attacking and frames < 60:
		await physics_frame
		frames += 1
		opened = opened or a.idle_cancel_open()
	th.check("knuckle: swing ends with the 6-tick fist body, never opened", frames >= 5 and frames <= 7 and not opened, str(frames))
	th.finish()
