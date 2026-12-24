# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/shanoa_custos_test.gd
# CU-B1 / CU-V1 (docs/attacks/glyph/custos.md): Dextro Custos on X and Sinestro Custos on Y send out a wolf's head; the four glyph weapons shout their own voice.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
var p: Player
var atk: ShanoaAttack

class Foe extends EnemyBase:
	var rect := Rect2()
	var flags_seen: Array = []
	func boxes() -> Array:
		return [rect]
	func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
		flags_seen.append(flags)
		return super(power, flags, dragon_helm, berserker)

func _press(hand: int) -> ShanoaCustos:
	atk.cancel()
	atk.cooldowns = atk.cooldowns.map(func(_c): return 0.0)
	for s in atk.weapon_shots:
		if is_instance_valid(s):
			s.free()
	atk.weapon_shots.clear()
	atk.request(hand)
	if atk.weapon_shots.size() != 1:
		return null
	atk.weapon_shots[0].set_physics_process(false)
	return atk.weapon_shots[0]

func _init() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	var h := StageHit.new()
	h.w = 60
	h.h = 60
	h.data.resize(60 * 60 * 2)
	for tx in 60:
		h.set_type(tx, 30, 3)
	var world := Node2D.new()
	root.add_child(world)
	var kit := CharacterRegistry.kit(6)
	p = Player.new()
	p.def = kit.player_def()
	p.hit = h
	p.use_script = true
	p.fx = 400
	p.fy = 480
	p.on_ground = true
	p.position = Vector2(400, 480)
	world.add_child(p)
	kit.build(p, null, SaveData.new())
	atk = p.attack as ShanoaAttack
	p.set_physics_process(false)
	await physics_frame
	atk.set_physics_process(false)
	atk.set_hands(ItemDef.of(188), ItemDef.of(189))
	for hand in [0, 1]:
		var want_at: Vector2 = [Vector2(16, -32), Vector2(8, -24)][hand]
		for f in [1, -1]:
			p.facing = f
			var n: String = "%s facing %d: " % [["Dextro on X", "Sinestro on Y"][hand], f]
			SePlayer.recent.clear()
			var s := _press(hand)
			if s == null:
				th.check(n + "a press sends out the head", false)
				continue
			var feet := p.beam_feet_point()
			s.step(DT)
			th.check(n + "its sound plays once", SePlayer.recent.filter(func(r: Array) -> bool: return r[0] == SePlayer.cue(0x145)).size() == 1)
			var first := (s.position - feet) * Vector2(f, 1)
			th.check(n + "starts at %s from the feet" % want_at, first.distance_to(want_at + Vector2(188.235 * DT, 0)) < 0.01, str(first))
			var foe := Foe.new()
			foe.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")))
			foe.max_hp = 1000.0
			foe.hp = 1000.0
			foe.rect = Rect2(feet + Vector2(60.0 * f - 4.0, -40.0), Vector2(8, 20))
			world.add_child(foe)
			foe.set_physics_process(false)
			atk.enemies = [foe]
			var ticks := 1
			var end := 0.0
			while is_instance_valid(s) and not s.dead and ticks < 120:
				atk.tick_rehit(DT)
				atk._slash_hits()
				s.step(DT)
				ticks += 1
				if s.state == 2 and end == 0.0:
					end = (s.position.x - feet.x) * f
					th.check(n + "no hit box once it has stopped", s.hit_rects().is_empty())
			th.check(n + "punches about 32 px forward and stops", absf(end - want_at.x - 32.0) < 2.0, str(end))
			th.check_eq(n + "one hit per enemy with its own flags", foe.flags_seen, [[0x800201a2, 0x800202a2][hand]])
			th.check(n + "gone after 0.64 s", absf(ticks * DT - 0.64) < 0.07, "%d ticks" % ticks)
			th.check(n + "drawn %s her" % ["behind", "in front of"][hand], (s.z_index < DrawOrder.PLAYER) == (hand == 0) if is_instance_valid(s) else false)
			foe.free()
	# rides on her; crouched 16 px lower; box mirrored; freed with her
	p.facing = 1
	var r := _press(0)
	r.step(DT)
	var a := r.position
	p.position += Vector2(30, 0)
	p.fx += 30
	r.step(0.0)
	th.check("a walking Shanoa carries it", r.position.is_equal_approx(a + Vector2(30, 0)), "%s %s" % [a, r.position])
	th.check_eq("box 62 x 40 at (-24, -22)", r.hit_rects(), [Rect2(r.position + Vector2(-24, -22), Vector2(62, 40))])
	p.crouching = true
	var c := _press(0)
	c.step(DT)
	th.check("a crouching cast sits 16 px lower", is_equal_approx(c.position.y, p.position.y - 16.0), str(c.position))
	p.crouching = false
	# --- CU-V1
	atk.voice_chance = 1.0
	for v in [[184, "VX_SHA_WAZA11"], [185, "VX_SHA_WAZA12"], [188, "VX_SHA_WAZA11"], [189, "VX_SHA_WAZA11"]]:
		atk.set_hands(ItemDef.of(v[0]), null)
		var heard := {}
		for i in 6:
			SePlayer.played.clear()
			atk._attack_voice()
			for q in SePlayer.played:
				heard[q] = true
		th.check_eq("weapon %d shouts" % v[0], heard.keys(), [v[1]])
	atk.set_hands(ItemDef.of(66), null)
	SePlayer.played.clear()
	atk._attack_voice()
	th.check("Confodere keeps the attack voices", SePlayer.played.size() == 1 and String(SePlayer.played[0]).begins_with("VX_SHA_ATK"), str(SePlayer.played))
	atk.voice_chance = 0.0
	atk.set_hands(ItemDef.of(188), null)
	SePlayer.played.clear()
	atk._attack_voice()
	th.check("30 % roll: silent when it fails", SePlayer.played.is_empty(), str(SePlayer.played))
	atk.set_hands(ItemDef.of(188), ItemDef.of(189))
	var last := _press(0)
	last.step(DT)
	p.free()
	last.step(DT)
	th.check("goes with her", last.dead)
	th.finish()
