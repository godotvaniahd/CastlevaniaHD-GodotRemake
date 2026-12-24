# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/characters/jonathan_throw_voice_test.gd
# TV-1 (docs/characters/jonathan.md "Fix list 2026-12-24"): vt+0x45c(2, row) 0x83131740: five of Jonathan's subweapons have their own shout, played with every accepted throw.
extends SceneTree
var th := TestHarness.new(self)
const VOICES := {6: "VX_JON_WAZA12", 7: "VX_JON_WAZA13", 8: "VX_JON_WAZA13", 9: "VX_JON_WAZA15", 10: "VX_JON_WAZA14"}

func _player(id: int) -> Player:
	var h := StageHit.new()
	h.w = 100
	h.h = 60
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.set_type(tx, 30, 3)
	var kit := CharacterRegistry.kit(id)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = h
	p.use_script = true
	p.fx = 800
	p.fy = 480
	p.position = Vector2(800, 480)
	p.on_ground = true
	root.add_child(p)
	kit.build(p, null, SaveData.new())
	p.set_physics_process(false)
	var world := Node2D.new()
	root.add_child(world)
	p.soul.world = world
	return p

func _throw(p: Player, id: int, mp := 100.0) -> Array:   # voices heard
	p.soul.cancel()
	p.max_mp = 100.0
	p.mp = mp
	p.soul.subweapons = [id, 0, 0, 0]
	p.soul.spells = [id, 0, 0, 0]
	SePlayer.played.clear()
	p.soul._request(0)
	return SePlayer.played.filter(func(c: String) -> bool: return c.begins_with("VX_"))

func _init() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	var p := _player(3)
	await physics_frame
	for ground in [true, false]:
		p.on_ground = ground
		var got := {}
		for row in 12:
			var v := _throw(p, 1551 + row)
			if not v.is_empty():
				got[row] = v[0] if v.size() == 1 else v
		var want := VOICES.duplicate()
		if not ground:
			want.erase(10)   # a held throw is refused in the air
		th.check_eq("throw voices, %s" % ("ground" if ground else "air"), got, want)
	p.on_ground = true
	th.check_eq("no MP, no throw, no voice", _throw(p, 1557, 0.0), [])
	var j := _player(4)
	await physics_frame
	th.check_eq("Julius throws the Boomerang silently", _throw(j, 1557), [])
	th.finish()
