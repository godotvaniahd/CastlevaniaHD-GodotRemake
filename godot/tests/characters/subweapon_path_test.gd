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

func _steps(o: Node2D, frames: int) -> Array:
	o.set_physics_process(false)
	var p0 := o.position
	var out := [Vector2.ZERO]
	for i in frames:
		o.call("step", 1.0 / 59.94)
		out.append(o.position - p0)
	o.queue_free()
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
	await process_frame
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
	# The shared move 0x824823a0 comes before the update that accelerates: the axe (0x82499240, one launching update first), the rocket (0x82589d48), the Une seed (0x825525f0)
	var axe := EnemyAxe.new()
	root.add_child(axe)
	axe.launch(1, 0)
	_check("Axe lob", _steps(axe, 120), {1: [0.000, 0.000], 2: [1.168, -3.337], 3: [2.336, -6.510], 10: [10.511, -24.138], 30: [33.867, -30.317], 60: [68.902, 83.160], 119: [137.804, 630.270]})
	var rocket := WeaponRocket.new()
	root.add_child(rocket)
	rocket.setup(1, Vector2.ZERO, false)
	_check("Rocket: 400 px/s^2 up to 500", _steps(rocket, 110), {1: [0.000, 0.000], 2: [0.111, 0.000], 3: [0.334, 0.000], 10: [5.010, 0.000], 40: [86.840, 0.000], 75: [308.951, 0.000], 109: [592.568, 0.000]})
	var seed_ := SomaSoulUne.new()
	root.add_child(seed_)
	seed_.setup_soul(1, 1, 10.0)
	_check("Une seed lob", _steps(seed_, 60), {1: [1.668, 1.668], 2: [3.337, 3.500], 3: [5.005, 5.496], 10: [16.683, 24.048], 30: [50.050, 106.350], 59: [98.432, 230.672]})
	# Weapon casts and spells, whole lives with a standing owner: Heaven's Sword 0x825824d8 (out 1066.7 px/s, turn braked with 400 px/s^2, homing), Shotel 0x82574a88, Nightmare 0x824c85c0
	var here := func() -> Vector2: return Vector2.ZERO
	var sword := AlucardHeavensSword.new()
	sword.setup_sword(1, here, Vector2.ZERO, false)
	root.add_child(sword)
	_check("Heaven's Sword: out, turn and home", _steps(sword, 75), {1: [17.796, 0.000], 2: [34.602, 0.000], 17: [167.935, 0.000], 18: [168.906, 0.000], 30: [128.866, -24.684], 42: [88.826, -33.336], 43: [85.490, -33.445], 50: [60.955, -21.550], 61: [10.003, 3.151], 62: [0.000, 8.000], 70: [0.000, 8.000]})
	var shotel := ShotelArt.new()
	shotel.setup_art(1, here, Vector2.ZERO)
	root.add_child(shotel)
	_check("Shotel: out, back and home", _steps(shotel, 70), {1: [8.675, 0.000], 2: [17.061, 0.000], 20: [118.508, 0.000], 30: [134.342, 0.000], 31: [134.333, 0.000], 32: [134.325, 0.000], 45: [108.048, 3.062], 61: [9.002, 14.602], 62: [-3.000, 16.000], 68: [-3.000, 16.000]})
	var night := CharlotteNightmare.make(1, 10.0, Vector2.ZERO)
	root.add_child(night)
	_check("Nightmare: 0.5 s of growing, then faster and faster", _steps(night, 185), {29: [0.000, 0.000], 30: [0.000, 0.000], 31: [1.335, 0.000], 40: [13.848, 0.000], 100: [120.314, 0.000], 149: [236.993, 0.000], 170: [282.489, 0.000], 184: [299.226, 0.000]})
	th.finish()
