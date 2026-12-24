# Headless test: godot --headless --path godot --script res://tests/save/save_moments_test.gd
# When the save file is written (docs/SAVE.md, roadmap M3/09): never inside a stage (finding gold and items, killing, dying), only at a save moment such as Results' "Next",
# which then holds what was found, also after a death.
extends SceneTree
var th := TestHarness.new(self)
const TMP := "user://save_moments_test.dat"

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _run() -> void:
	await th.setup()
	SaveData.path = TMP
	for f in [TMP, TMP + ".bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
	SaveData.boot()
	th.check("Press Start with no file writes a new save at once", FileAccess.file_exists(TMP))
	var before := FileAccess.get_file_as_bytes(TMP)
	var gold0: int = SaveData.current().gold()
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, "00_00", [{"char": CharacterRegistry.SOMA, "color": 0}], 0, false)
	var p: Player = l.objs.players[0]
	for i in 30: await physics_frame
	SaveData.current().acquire(2374, 1)
	SaveData.current().add_gold(500)
	for e in l.objs.all_enemies().slice(0, 5):
		if is_instance_valid(e) and not e.removed: e.receive_hit(9999.0)
	for i in 60: await physics_frame
	p.hp = 0.0
	p.die(1)
	for i in 120: await physics_frame
	th.check_eq("a stage run with loot, kills and a death leaves the file alone", FileAccess.get_file_as_bytes(TMP) == before, true)
	host.queue_free()
	await process_frame
	var r := ResultsScreen.new()
	r.values = [0, 0, 0, 0, 0, 0]
	root.add_child(r)
	var out := [0]
	r.next.connect(func() -> void: out[0] += 1)
	r._leave()
	th.check_eq("Next: not written while the gauge runs", FileAccess.get_file_as_bytes(TMP) == before, true)
	await create_timer(1.6).timeout
	var s := SaveData.load_file(TMP)
	th.check_eq("... then written, loot kept, and the page leaves", [s.gold() >= gold0 + 500, s.count(2374), out[0]], [true, 1, 1])
	for f in [TMP, TMP + ".bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
	th.finish()
