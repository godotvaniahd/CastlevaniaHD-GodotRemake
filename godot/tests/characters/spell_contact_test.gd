## Shot constructors select the damage record independently of the cast cost.
extends SceneTree

func _init() -> void:
	var th: TestHarness = TestHarness.new(self)
	for sample: Array in [[MariaDoves.new(), 0x80000022, 50.0], [MariaQingLong.new(), 0x80020222, 150.0],
			[MariaZhuQue.new(), 0x80020022, 300.0], [MariaBaiHu.new(), 0x80000422, 100.0],
			[MariaHymnNote.new(), 0x80000842, 50.0]]:
		var shot: MariaShot = sample[0]
		th.check_eq("Maria %x" % sample[1], [shot.exe_flags, shot.get_meta("knock_speed", 0.0)], sample.slice(1))
		shot.spr.free()
		shot.free()
	for row: int in 3:
		var spirit: YokoShot = YokoShot.new()
		spirit.setup_spirit(row, 1, 1.0, Vector2.ZERO, [1, 4, 2][row])
		th.check_eq("spirit %d" % row, [spirit.get_meta("hit_flags"), spirit.get_meta("knock_speed", 0.0)],
				[[0x80000902, 150.0], [0x80020282, 200.0], [0x80000c02, 100.0]][row])
		spirit.free()
	th.finish()
