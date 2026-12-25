# Headless test: godot --headless --path godot --script res://tests/characters/rb_sounds_test.gd
# PSE-1: sounds the player DLLs push themselves for the RB skills. dllShanoa 0x832525a8 (Magnes latch Enter): SE 0x1f2. dllMaria 0x83491c40 (Xuan Wu crouch
# Enter, not from the air hold): SE 0x1e5; 0x83491f50 (air hold lands -> crouch hold): SE 0x1e7. The stand state and the air Enter push none.
extends SceneTree
var th := TestHarness.new(self)

func _player(res: String) -> Player:
	var p := Player.new()
	p.def = load(res)
	p.use_script = true
	p.hit = _grid()
	root.add_child(p)
	p.set_physics_process(false)
	return p

func _init() -> void:
	await physics_frame
	var p := _player("res://characters/shanoa/shanoa.tres")
	var mag := ShanoaMagnes.new()
	mag.player = p
	p.add_child(mag)
	SePlayer.played.clear()
	mag.begin(p.position + Vector2(20, -40))
	th.check_eq("Shanoa: the latch plays SE_PL_MAGNET once", SePlayer.played.count("SE_PL_MAGNET"), 1)
	var m := _player("res://characters/maria/maria.tres")
	var xw := MariaXuanWu.new()
	xw.player = m
	m.add_child(xw)
	xw.script_held = true
	m.on_ground = true
	m.crouching = true
	SePlayer.played.clear()
	xw._enter()
	th.check_eq("Maria crouching: SE_PL_GENBU01", _genbu(), ["SE_PL_GENBU01"])
	xw.active = false
	m.crouching = false
	SePlayer.played.clear()
	xw._enter()
	th.check_eq("Maria standing: no DLL sound", _genbu(), [])
	xw.active = false
	m.on_ground = false
	SePlayer.played.clear()
	xw._enter()
	th.check_eq("Maria in the air: none at the start", _genbu(), [])
	m.on_ground = true
	xw._skill_update(1.0 / 60.0)
	th.check_eq("Maria lands in the hold: SE_PL_GENBU03 only", _genbu(), ["SE_PL_GENBU03"])
	xw._skill_update(1.0 / 60.0)
	th.check_eq("... once", _genbu(), ["SE_PL_GENBU03"])
	th.finish()

func _grid() -> StageHit:
	var h := StageHit.new()
	h.w = 40
	h.h = 40
	h.data.resize(40 * 40 * 2)
	return h

func _genbu() -> Array:
	return SePlayer.played.filter(func(c: String) -> bool: return c.contains("GENBU"))
