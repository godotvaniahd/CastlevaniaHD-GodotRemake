# Headless test: godot --headless --path godot --script res://tests/audio/flat_boss_cues_test.gd
# The eleven call sites of 0x82599468 (cue by name WITHOUT a point: no distance curve, no pan) are heard at full level everywhere: Death's laugh and death cry,
# Dracula's meeting and transformation lines, Gergoth's roar and death beam, the Puppet Master's ATK2. All other boss cues go through 0x825993b0 / 0x82599310 with a point.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0

func _init() -> void:
	SePlayer.enabled = false
	_go.call_deferred()

func _pos_of(cue: String) -> Variant:   # the point of the newest play, "none" when it was not played
	for i in range(SePlayer.played.size() - 1, -1, -1):
		if SePlayer.played[i] == cue: return SePlayer.played_pos[i]
	return "none"

func _flat(cue: String) -> void:
	th.check("%s is played without a point" % cue, _pos_of(cue) == null, str(_pos_of(cue)))

func _clear() -> void:
	SePlayer.played.clear()
	SePlayer.played_pos.clear()

func _enemy(e: EnemyBase, dir: String, tg: Node2D) -> EnemyBase:
	e.position = Vector2(900, 500)
	root.add_child(e)
	e.set_physics_process(false)
	e.setup(dir, JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")), tg)
	e._ensure_init()
	return e

func _go() -> void:
	create_timer(30.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	var gs := GDScript.new()
	gs.source_code = "extends Node2D\nvar dead := false\nfunc target_point() -> Vector2: return position\nfunc body_rect() -> Rect2: return Rect2(position, Vector2(8, 39))\n"
	gs.reload()
	var tg: Node2D = gs.new()
	tg.position = Vector2(700, 500)
	root.add_child(tg)
	var d := _enemy(EnemyDeath.new(), "res://assets/enemies/boss_sgami00", tg) as EnemyDeath
	d.sub = 0
	d._s_ghost(DT)
	_flat("VX_DEATH_LAUGH")
	d.sub = 1
	d._s_death(DT)
	_flat("VX_DEATH_OUT")
	d.free()
	_clear()
	var f1 := _enemy(DraculaForm1.new(), "res://assets/enemies/boss_x1dr00", tg) as DraculaForm1
	f1.players = [tg]
	f1.sub = 0
	f1._s_intro(DT)
	f1.sub = 1
	tg.position = f1.position + Vector2(50, 0)
	f1._s_intro(DT)
	_flat("VX_DRA_EVENT1")
	f1.sub = 0
	f1._s_death(DT)
	_flat("VX_DRA_CHANGE1")
	f1.sub = 2
	f1.busy = false
	f1._s_death(DT)
	_flat("VX_DRA_CHANGE5")
	f1.free()
	var f2 := _enemy(DraculaForm2.new(), "res://assets/enemies/boss_x1dr01", tg) as DraculaForm2
	f2.players = [tg]
	f2.sub = 0
	f2._s_death(DT)
	_flat("VX_DRA_CHANGE2")
	f2.voice_t = 0.0
	f2._s_death(DT)
	_flat("VX_DRA_CHANGE4")
	f2.free()
	_clear()
	var g := _enemy(EnemyGergoth.new(), "res://assets/enemies/boss_fafni_00", tg) as EnemyGergoth
	g._sound(EnemyGergoth.SE_CRYOUT)
	th.check("the cry of his death keeps its point (0x82294a98)", _pos_of(SePlayer.cue(EnemyGergoth.SE_CRYOUT)) is Vector2)
	g._enter(EnemyGergoth.S_ROAR)
	g.jp.step = EnemyGergoth.ROAR_CRY_STEP
	g.fx_done = false
	g._think(0.0001)
	_flat(SePlayer.cue(EnemyGergoth.SE_CRYOUT))
	g.free()
	# a loop without a point: no pan either (the 2D player would pan toward the world origin)
	SePlayer.enabled = true
	await process_frame
	SePlayer.play_cue("VX_DEATH_OUT")   # makes the host
	for i in 3: await process_frame
	var h := SePlayer.play_loop_cue("SE_BS_GEGOS_DEATHBEAM")
	th.check("a loop without a point does not pan", h != null and h.panning_strength == 0.0, str(h))
	SePlayer.stop(h)
	SePlayer.enabled = false
	th.check("the death beam's loop has no point", FileAccess.get_file_as_string("res://enemies/gergoth/enemy_gergoth_beam.gd").contains("SePlayer.enemy_loop_cue(self, SE_FIRE, position, true)"))
	th.check("the Puppet Master's ATK2 has no point", FileAccess.get_file_as_string("res://enemies/puppet/puppet_entrance.gd").contains("SePlayer.play_cue(\"VX_PAPET_ATK2\")"))
	th.finish()
