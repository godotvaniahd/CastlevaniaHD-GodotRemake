# Headless test: godot --headless --path godot --script res://tests/characters/jonathan_art_damage_test.gd
# Roadmap M2/07 J8: the martial arts hurt (docs/JONATHAN.md 5 "Art damage"): power = int(o1c % of the best hand's weapon attack), element flags from o0c,
# knock-back class from o08, re-hit o26 / 59.94 s per target, the body frame's box 1 (Uppercut), Sonic Strike's body-sized box during its dash.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
const U := BelmontCommands.UP
const D := BelmontCommands.DOWN
const Y := BelmontCommands.Y
const F := BelmontCommands.FWD
const B := BelmontCommands.BACK
var p: Player
var arts: BelmontArts
var atk: JonathanAttack
var frame := 0

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var hit_from: Vector2
	var hit_knock: float = -1.0
	var got: Array = []   # [frame, power, flags]
	var test: Object
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func receive_hit(power: float, flags := 0) -> float:
		got.append([test.frame, power, flags])
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = load("res://characters/jonathan/jonathan.tres")
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	root.add_child(p)
	var save := SaveData.new()
	save.init_character(3, ItemCatalog.START_EQUIPMENT["Jonathan"])
	for a in [0, 4, 5, 8]:
		save.acquire(BelmontArts.ITEM_BASE + a, 1)
	atk = JonathanAttack.new()
	p.add_child(atk)
	atk.setup_jonathan(p, null, p.def, save)
	p.attack = atk
	var guard := BelmontGuard.new()
	p.add_child(guard)
	guard.setup(p, p.def)
	arts = BelmontArts.new()
	p.add_child(arts)
	arts.setup_arts(p, JonathanArts.table(), save, guard)
	p.mp = 100.0; p.max_mp = 100.0
	await physics_frame
	await physics_frame
	# --- the numbers: Vampire Killer ATK 3 + 57/108 (Knife level 1 from the start gear), then 60 (all level 9)
	var w1 := 3.0 + 57.0 / 108.0
	var w0 := w1 + (w1 / 64.0 + 0.25) * 5.0
	th.check_eq("start gear: lash power", is_equal_approx(atk.hand_power(0), w0), true)
	th.check_eq("empty Y hand has no attack", atk.hand_power(1), 0.0)
	th.check_eq("Uppercut 200 % at the start ATK", arts.art_damage(0), float(int(2.0 * w0)))
	for i in 12:
		save.set_count(1551 + i, 1)
		save.set_subweapon_counter(3, 1551 + i, int(SaveData.LEVEL_THRESHOLDS[7]))
	var lash := 60.0 + (60.0 / 64.0 + 0.25) * 5.0
	th.check_eq("all level 9: lash power 66.09", is_equal_approx(atk.power(), lash), true)
	th.check_eq("Uppercut = 2 x lash power", arts.art_damage(0), float(int(2.0 * lash)))
	th.check_eq("Danger Knee 150 %", arts.art_damage(4), float(int(1.5 * lash)))
	th.check_eq("Sonic Strike 150 %", arts.art_damage(5), float(int(1.5 * lash)))
	th.check_eq("Forward Roll 0 %", arts.art_damage(8), 0.0)
	# --- flags, re-hit time
	th.check_eq("Uppercut flags: body 4 | element 1 (0x40) | knock-back 0x20000", arts.art_flags(0), 0x80000004 | 0x40 | 0x20000)
	th.check_eq("Sonic Strike flags: body 4 | element 0 (0x20) | knock-back", arts.art_flags(5), 0x80000004 | 0x20 | 0x20000)
	th.check_eq("Danger Knee flags", arts.art_flags(4), 0x80000004 | 0x40 | 0x20000)
	th.check_near("re-hit 30 frames / 59.94 s", arts.art_rehit(0), 30.0 / 59.94, 0.001)
	# --- Uppercut hits a target above the fist, once per 0.5 s
	th.check_eq("Sliding Kick uses the kick bit", arts.art_flags(9), 0x80120044)
	atk.knock_speed = 150.0
	var d := Dummy.new()
	d.test = self
	d.position = Vector2(495, FLOOR)
	root.add_child(d)
	atk.enemies = [d]
	p.facing = 1
	await _input([D, 0, U, 0, Y])
	arts.script_keys = 0
	for i in 60:
		await _tick()
	th.check_eq("Uppercut starts and hits", d.got.size() >= 1, true)
	th.check_eq("Uppercut suppresses the equipped hand speed", d.hit_knock, 0.0)
	th.check_eq("first hit: power int(2 x lash), art flags", [d.got[0][1], d.got[0][2]], [float(int(2.0 * lash)), 0x80000004 | 0x40 | 0x20000])
	if d.got.size() >= 2:
		th.check_eq("re-hit gap >= 30 frames", d.got[1][0] - d.got[0][0] >= 29, true)
	th.check_eq("hits are spaced by the re-hit time (at most 2 in the 0.5 s rise)", d.got.size() <= 2, true)
	await _land()
	# --- Forward Roll hurts nothing
	d.got.clear()
	d.position = Vector2(500, FLOOR)
	p.mp = 100.0
	await _wait_idle()
	await _input([F, F | D, D, D | B, B, F, F | Y])
	arts.script_keys = 0
	for i in 40:
		await _tick()
	th.check_eq("Forward Roll started and did no damage", [arts.art_id() == 8 or arts.running == -1, d.got.size()], [true, 0])
	# --- Sonic Strike: no box in the wind-up, a body-sized box from the dash start for 0.2669 s
	await _wait_idle()
	d.got.clear()
	p.mp = 100.0
	p.facing = 1
	p.position = Vector2(480, FLOOR); p.fx = 480.0
	d.position = Vector2(1000, FLOOR)   # out of reach: only the boxes are checked
	await _input([U, U | B, B, B | D, D, D | F, F, F | Y])
	arts.script_keys = 0
	th.check_eq("Sonic Strike running, wind-up", [arts.art_id(), arts.phase], [5, 0])
	th.check_eq("no attack box in the wind-up", arts.art_boxes().size(), 0)
	var n := 0
	while arts.phase == 0 and n < 120:
		await _tick()
		n += 1
	th.check_eq("dash started", arts.phase >= 1, true)
	var box_frames := 0
	var covers := true
	n = 0
	while arts.running >= 0 and n < 120:
		var bs := arts.art_boxes()
		if not bs.is_empty():
			box_frames += 1
			covers = covers and bs[0] == Rect2(p.position + Vector2(-4, -43), Vector2(8, 42))   # the host rect +0x980..+0x98c (dllJonathan 0x831307c4 pool: -4, -19 .. 4, 23 about the position 24 px above the feet)
		await _tick()
		n += 1
	th.check_eq("body-sized box for ~0.2669 s (16 frames)", absi(box_frames - 16) <= 2, true)
	th.check_eq("the box is the posture rect (0x8244a450: a box index past the frame's boxes), not the frame's hurt box", covers, true)
	th.finish()

func _tick() -> void:
	await physics_frame
	frame += 1

func _input(words: Array) -> void:
	for w in words:
		arts.script_keys = int(w)
		await _tick()

func _wait_idle() -> void:
	arts.script_keys = 0
	arts.commands.clear()
	var n := 0
	while (arts.running >= 0 or not p.on_ground) and n < 300:
		await _tick()
		n += 1
	p.land = 0
	await _tick()

func _land() -> void:
	arts.script_keys = 0
	var n := 0
	while not p.on_ground and n < 300:
		await _tick()
		n += 1
	p.land = 0

