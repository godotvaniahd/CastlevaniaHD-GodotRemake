# The shared controller rumble queue (exe push 0x82444f20 -> 0x825c4490, per-frame reader 0x825c4a98, output 0x825c46e8; docs/menus/controller-settings.md
# "Rumble queue"). Use through `const Rumble := preload("res://input/rumble.gd")`. An entry is {motor, shape, amplitude, duration s, elapsed}; motor 0 = left
# (low frequency, Godot "strong"), 1 = right (high frequency, Godot "weak"). Every frame each motor is the sum of its entries' envelopes, clamped to 0..1.
# The push is gated by the save's Vibration byte. The pad is the local player's: here every connected joypad.
extends RefCounted

const LEFT := 0
const RIGHT := 1
# envelope shapes (0x825c4c88): u = elapsed / duration
const CONSTANT := 0
const FADE_OUT := 1
const FADE_IN := 2
const TRIANGLE := 3
const HALF_SINE := 4
const SAFETY_S := 0.5   # ours: each frame's output expires by itself if the updates stop
# player hit table 0x821ca748 (0x824541c0): strength -> [shape, amplitude, duration], the same for both motors
const HIT := [[FADE_OUT, 0.2, 0.3], [FADE_OUT, 0.6, 0.4], [CONSTANT, 0.4, 0.15]]
const FALLOFF := 1000.0   # 0x821f8ff0: Gergoth's amplitude x max(0, 1 - distance / 1000) (0x8229c2b0)

class Queue extends Node:
	var entries: Array = []   # {motor, shape, amp, duration, elapsed}
	var on := false           # motors were started and need a stop

	static func envelope(shape: int, amp: float, u: float) -> float:
		match shape:
			CONSTANT: return amp
			FADE_OUT: return (1.0 - u) * amp
			FADE_IN: return u * amp
			TRIANGLE: return (1.0 - absf(2.0 * u - 1.0)) * amp
			HALF_SINE: return amp * sin(PI * u)
		return 0.0

	# one frame of the reader: returns the two motor levels (x = left, y = right), then ages the entries
	func step(dt: float) -> Vector2:
		var m := [0.0, 0.0]
		for i in range(entries.size() - 1, -1, -1):
			var e: Dictionary = entries[i]
			if e.motor == LEFT or e.motor == RIGHT:
				m[e.motor] += envelope(e.shape, e.amp, e.elapsed / e.duration if e.duration > 0.0 else 0.0)
			e.elapsed += dt
			if e.duration < e.elapsed:
				entries.remove_at(i)
		return Vector2(clampf(m[0], 0.0, 1.0), clampf(m[1], 0.0, 1.0))

	func _process(dt: float) -> void:
		if entries.is_empty() and not on:
			return
		var m := step(minf(dt, Player.DT_MAX))
		on = m != Vector2.ZERO
		for d in Input.get_connected_joypads():
			if on:
				Input.start_joy_vibration(d, m.y, m.x, SAFETY_S)
			else:
				Input.stop_joy_vibration(d)

static var _queue: Queue

## The pad's queue, made and added to the tree on first use; null while there is no scene tree yet (a test's _init, tools): push / clear are no-ops then.
static func queue() -> Queue:
	if not is_instance_valid(_queue):
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root == null:
			return null
		_queue = Queue.new()
		_queue.name = "RumbleQueue"
		_queue.process_mode = Node.PROCESS_MODE_ALWAYS   # the exe reader runs every frame
		tree.root.add_child.call_deferred(_queue)
	return _queue

# 0x82444f20(amplitude, duration, motor, shape): ignored while Vibration is off. `save` defaults to the current save.
static func push(amp: float, duration: float, motor: int, shape: int, save: SaveData = null) -> void:
	if not Controls.vibration(save if save != null else SaveData._current):
		return
	var q := queue()
	if q != null:
		q.entries.append({"motor": motor, "shape": shape, "amp": amp, "duration": duration, "elapsed": 0.0})

# 0x825c4928: empties the pad's queue
static func clear() -> void:
	var q := queue()
	if q != null:
		q.entries.clear()

# 0x824541c0(strength): the local player's hit rumble; replaces whatever is queued
static func hit(strength: int) -> void:
	var h: Array = HIT[strength]
	clear()
	for motor in [LEFT, RIGHT]:
		push(h[1], h[2], motor, h[0])

# strength by the resolved hit type (0x8244c650..0x8244c684): 5, 6, 9, 10 -> 1; 0, 11, 12 -> none (-1); else 0
static func hit_strength(hit_type: int) -> int:
	if hit_type in [0, 11, 12]:
		return -1
	return 1 if hit_type in [5, 6, 9, 10] else 0

# the local player of the stage `n` is in, or null
static func local_player_of(n: Node) -> Node2D:
	var p := n.get_parent()
	while p != null and not p is StageObjects:
		p = p.get_parent()
	return (p as StageObjects).local_player() if p != null else null

# 0x8229c2b0: Gergoth's push, weaker the farther the local player is from `at` (shape 1)
static func push_near(n: Node, at: Vector2, amp: float, duration: float, motor: int) -> void:
	var p := local_player_of(n)
	if p != null:
		push(amp * maxf(0.0, 1.0 - p.position.distance_to(at) / FALLOFF), duration, motor, FADE_OUT)
