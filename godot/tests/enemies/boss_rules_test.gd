# Headless: godot --headless --path godot --script res://tests/enemies/boss_rules_test.gd
# suite-timeout: 90
# Boss choices, protected poses and boss music (M8/06 BOS-1..6, SND-1..5): each rule is called on the class itself with the values read from the original.
extends SceneTree
const FCD := "res://assets/enemies_dlc/02/dll_fcdracula/fcdracula"
const STAGES := ["00_00", "00_01", "00_02", "00_03", "00_04", "00_05", "00_07", "00_08", "00_09", "00_10", "00_11"]
var th := TestHarness.new(self)

func _init() -> void:
	call_deferred("_run")

func _share(z: EnemyDllFcDracula, tg: Node2D, dx: float, from: int, want: int) -> float:
	tg.position = z.position + Vector2(dx, 0)
	var n := 0
	for i in 4000:
		z._pick_h._generic2(from) if "_pick_h" in z else z._generic2(from)
		n += int(z.state == want)
	return n / 4000.0

func _run() -> void:
	await th.setup()
	SePlayer.enabled = false
	seed(5)
	var world := Node2D.new()
	root.add_child(world)
	# --- BOS-1, 2: Origins Dracula
	var tg := Node2D.new()
	world.add_child(tg)
	var hit := StageHit.load_bin("res://assets/stage00_10/stage00_10_hit.bin")
	var z := EnemyDllFcDracula.new()
	z.position = Vector2(368, 560)
	z.hit = hit
	z.is_solid = hit.point
	z.room_at = func(_p: Vector2) -> int: return 1
	world.add_child(z)
	z.setup(FCD, {"stats": StageObjects._dlc_stats("DLL_FcDracula")}, tg, false)
	z.set_physics_process(false)
	z.rng.seed = 7
	th.check_near("small hops -> big jump at |dx| 100: 0.36", _share(z, tg, 100.0, EnemyDllFcDracula.S_SPIRAL, EnemyDllFcDracula.S_TURN), 0.356, 0.03)
	th.check_near("... at |dx| 480: 0.95", _share(z, tg, 480.0, EnemyDllFcDracula.S_SPIRAL, EnemyDllFcDracula.S_TURN), 0.95, 0.02)
	th.check_near("never the jump twice: from it the spiral instead (0.95)", _share(z, tg, 480.0, EnemyDllFcDracula.S_TURN, EnemyDllFcDracula.S_SPIRAL), 0.95, 0.02)
	th.check_near("... from the hops the spiral only for repeated hops (0.05)", _share(z, tg, 480.0, EnemyDllFcDracula.S_HOPS, EnemyDllFcDracula.S_SPIRAL), 0.05, 0.02)
	z.cols = 20
	z.left = 100
	z.right = 420
	var bad := 0
	var edge := 0
	for i in 600:
		tg.position = Vector2(110 if i % 2 == 0 else 410, 560)   # left / right of him, before the teleport
		z.position.x = 260.0
		z.latch = false
		z.state = EnemyDllFcDracula.S_CAPE
		z._pick_h._pick1() if "_pick_h" in z else z._pick1()
		if z.col < 4:
			edge += 1
			bad += int(int(z.dir_byte) != 1)
		elif z.col >= 16:
			edge += 1
			bad += int(int(z.dir_byte) != 0)
	th.check("teleport to an edge column: he faces into the arena (%d of %d wrong)" % [bad, edge], edge > 100 and bad == 0)
	# --- BOS-3, SND-1: Brauner
	var b := EnemyBrauner.new()
	b.rng.seed = 3
	var fly := 0
	for i in 3000:
		b.picker = 2
		b.state = EnemyBrauner.S_HOVER
		b._picker()
		fly += int(b.state == EnemyBrauner.S_FLY)
	th.check_near("Brauner flies on every second choice", fly / 3000.0, 0.5, 0.03)
	var heard: Array = []
	if b.has_signal("boss_fight_started"):
		b.connect("boss_fight_started", func(): heard.append("start"))
		b.connect("boss_music_stop", func(): heard.append("stop"))
	var pl := Node2D.new()
	pl.position = EnemyBrauner.ARENA.get_center()
	world.add_child(pl)
	b.players = [pl]
	b.sub = 2
	b._s_wait(1.0 / 60.0)
	th.check_eq("Brauner: the first player in the arena starts the boss music", heard, ["start"])
	b._on_death()
	th.check_eq("... his death stops it", heard, ["start", "stop"])
	b.free()
	var missing: Array = []
	for st in STAGES:
		var so := StageObjects.new()
		so.set_physics_process(false)
		world.add_child(so)
		so.setup(StageHit.load_bin(StageLoader.stage_dir(st) + "_hit.bin"), st, [])
		if so.focus_enemy != null and not (so.focus_enemy.has_signal("boss_fight_started") and so.focus_enemy.has_signal("boss_music_stop")):
			missing.append(st)
		so.free()
	th.check_eq("the boss of every stage has both music signals", missing, [])
	# --- BOS-4: the base fall
	var v := 0.0
	for i in 60:
		v = EnemyBase.fall_step(v, (i + 1) / 60.0, 1.0 / 60.0)
	th.check_near("fall speed after 1 s: 600 + 0.4 x sum(T^2) = 608.2", v, 608.2, 0.3)
	# --- BOS-6: Legion
	var r := EnemyDllRegion.new()
	r.regions_broken = 0xff
	r._end_state()
	th.check_near("Legion with only the core left still waits 3.0 s", r.idle_t, EnemyDllRegion.IDLE_T_SHELL)
	r.regions_broken = 0x1ff
	r._end_state()
	th.check_near("... 2.0 s with all nine broken", r.idle_t, EnemyDllRegion.IDLE_T)
	r.free()
	# --- SND-3: the result jingle
	var old: int = SoundVolume.offset_db(SoundVolume.Group.MUSIC) as int
	var sv := SaveData.new_game()
	SaveData.set_current(sv)
	sv.block[SaveData.O_VOLUMES + SoundVolume.Group.MUSIC] = 50
	var ss := StageSession.new()
	ss.result = 1
	world.add_child(ss)
	ss._start_jingle()
	if ss.jingle != null:
		th.check_near("the jingle at Music 50 is 6 dB lower", ss.jingle.volume_db - StageBgm.gain_db(ss.jingle_cue), SoundVolume.offset_db(SoundVolume.Group.MUSIC), 0.01)
		th.check("... (%.2f dB)" % SoundVolume.offset_db(SoundVolume.Group.MUSIC), SoundVolume.offset_db(SoundVolume.Group.MUSIC) < -5.0)
	ss.free()
	world.free()
	th.finish()
