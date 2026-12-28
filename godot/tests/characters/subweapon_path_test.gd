extends SceneTree
# Paths of thrown subweapons against the exe's own update routines, run frame by frame in an emulator at 1 / 59.94 s (tools/ghidra/xemu.py; docs/attacks/shared/subweapon-shot.md
# "Paths compared by running the original"). Each row: frame -> [x, y] relative to the start, thrown to the right.
var th := TestHarness.new(self)

func _path(s: BelmontShot, row: int, level: int, frames: int) -> Array:
	s.setup(row, level, 1, 10.0, Vector2.ZERO)
	s._start()
	var out := [Vector2.ZERO]
	for i in frames:
		s.step(1.0 / 59.94)
		if s.dead:
			break
		out.append(s.position)
	return out

func _check(name: String, got: Array, want: Dictionary) -> void:
	var bad := []
	for f in want:
		var w := Vector2(want[f][0], want[f][1])
		if f >= got.size() or (got[f] as Vector2).distance_to(w) > 0.02:
			bad.append([f, got[f] if f < got.size() else null, w])
	th.check(name, bad.is_empty(), str(bad))

func _init() -> void:
	SePlayer.enabled = false
	# Cross 0x8251c518: the 120 px tests read +0x190, the position before the move; the way back keeps the turn's last speed
	var p := _path(BelmontCross.new(), 1554, 1, 200)
	_check("Cross: out, turn and back as the exe", p, {10: [50.05, 0.0], 25: [125.125, 0.0], 26: [130.13, 0.0], 30: [149.334, 0.0], 50: [182.283, 0.0], 60: [175.037, 0.0], 76: [122.169, 0.0], 90: [52.117, 0.0], 127: [-133.019, 0.0], 155: [-273.122, 0.0]})
	th.check_eq("Cross: gone on frame 156", p.size(), 156)
	# Boomerang init 0x82516090: vx = -400 cos(2 pi / 3), read from a double at 0x821dfdf0 (once misread as the float 2.0118)
	p = _path(BelmontBoomerang.new(), 1557, 1, 200)
	_check("Boomerang: launch, arc and return as the exe", p, {1: [3.337, 1.651], 2: [6.972, 3.890], 10: [45.429, 18.479], 30: [172.842, 19.762], 60: [223.626, -49.407], 100: [-18.756, -51.350], 150: [-386.519, 76.432], 199: [-814.437, 225.115]})
	# Kunai ctor 0x8252bdf0: the first starts 12 px along its own direction from the throw point, every extra 12 px along its own direction from the first
	var starts := {1: [Vector2(10.963, -4.881), Vector2(22.897, -6.135), Vector2(22.7, -2.386)], 5: [Vector2(10.064, -6.536), Vector2(21.437, -10.363), Vector2(21.985, -5.156), Vector2(21.267, -2.235)], 9: [Vector2(8.918, -8.03), Vector2(19.88, -12.91), Vector2(20.852, -9.284), Vector2(20.656, -5.535), Vector2(19.31, -2.03)]}
	for lv in starts:
		var bad := []
		var at: Array = BelmontKnife.kunai_points(Vector2.ZERO, 1, lv)
		for i in starts[lv].size():
			if i >= at.size() or (at[i] as Vector2).distance_to(starts[lv][i]) > 0.01:
				bad.append([i, at[i] if i < at.size() else null, starts[lv][i]])
		th.check("Kunai start points, level %d" % lv, bad.is_empty() and at.size() == starts[lv].size(), str(bad))
	th.finish()
