# Shared rumble queue (input/rumble.gd; docs/menus/controller-settings.md "Rumble queue"): envelopes, the reader's sum / clamp / removal, the Vibration
# gate, the player hit table, the elevator's event table and Gergoth's distance falloff.
extends SceneTree
const Rumble := preload("res://input/rumble.gd")
var th := TestHarness.new(self)


class Errors extends Logger:   # counts engine / script errors (a no-op path must raise none)
	var n := 0
	func _log_error(_f: String, _file: String, _l: int, _c: String, _r: String, _en: bool, _t: int, _bt: Array[ScriptBacktrace]) -> void:
		n += 1
	func _log_message(_m: String, _e: bool) -> void:
		pass


func _init() -> void:
	# no scene tree yet (Engine.get_main_loop() is null in _init): no queue, push / clear / hit are no-ops that make no node and raise no error (M10/01 audit b)
	var errs := Errors.new()
	OS.add_logger(errs)
	var on := SaveData.new()
	Controls.set_vibration(on, true)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var no_tree := Rumble.queue() == null
	for i in 20:
		Rumble.push(1.0, 0.25, Rumble.RIGHT, Rumble.CONSTANT, on)
	Rumble.clear()
	OS.remove_logger(errs)
	var made := Performance.get_monitor(Performance.OBJECT_COUNT) - objects
	await process_frame   # the main loop exists from the first frame on
	th.check_eq("no tree: queue() is null", no_tree, true)
	th.check_eq("no tree: 20 pushes + clear make no object and raise no error", [made, errs.n], [0.0, 0])
	th.check_eq("the tree is up: the shared queue starts empty", Rumble.queue().entries.size(), 0)
	var q := Rumble.Queue.new()
	th.check_eq("envelopes at u = 0.25 of amp 1: constant, fade out, fade in, triangle",
		[q.envelope(0, 1.0, 0.25), q.envelope(1, 1.0, 0.25), q.envelope(2, 1.0, 0.25), q.envelope(3, 1.0, 0.25)], [1.0, 0.75, 0.25, 0.5])
	th.check("half sine peaks mid-way, unknown shape silent", is_equal_approx(q.envelope(4, 0.5, 0.5), 0.5) and q.envelope(5, 1.0, 0.5) == 0.0)
	q.entries = [{"motor": 1, "shape": 0, "amp": 0.75, "duration": 0.25, "elapsed": 0.0}, {"motor": 1, "shape": 0, "amp": 0.5, "duration": 0.125, "elapsed": 0.0},
		{"motor": 0, "shape": 1, "amp": 0.5, "duration": 1.0, "elapsed": 0.0}]
	th.check_eq("entries add per motor and clamp to 1 (x = left, y = right)", q.step(0.125), Vector2(0.5, 1.0))
	th.check_eq("an entry at elapsed == duration is kept", q.entries.size(), 3)
	q.step(0.125)
	th.check_eq("duration < elapsed is removed", q.entries.size(), 2)
	q.free()

	var s := SaveData.new()
	s.block[SaveData.O_VIBRATION] = 0
	Rumble.push(1.0, 0.25, Rumble.RIGHT, Rumble.CONSTANT, s)
	th.check_eq("Vibration off: push ignored", Rumble.queue().entries.size(), 0)
	Controls.set_vibration(s, true)
	var e: Dictionary = Rumble.queue().entries[0]
	th.check_eq("test rumble = right motor 1.0 constant 0.25 s", [e.motor, e.shape, e.amp, e.duration], [1, 0, 1.0, 0.25])

	th.check_eq("hit strength by hit type 0..13", range(14).map(func(t): return Rumble.hit_strength(t)), [-1, 0, 0, 0, 0, 1, 1, 0, 0, 1, 1, -1, -1, 0])
	th.check_eq("hit table: strength 0 / 1 / 2", Rumble.HIT, [[1, 0.2, 0.3], [1, 0.6, 0.4], [0, 0.4, 0.15]])
	th.check_eq("elevator events: tick, sparks, arrival", GimmickElevator.RUMBLE,
		[[[1, 0, 0.2, 0.2]], [[0, 3, 0.2, 0.2], [1, 0, 0.2, 0.2]], [[0, 3, 1.0, 0.5], [1, 4, 0.5, 0.5]]])
	th.finish()
