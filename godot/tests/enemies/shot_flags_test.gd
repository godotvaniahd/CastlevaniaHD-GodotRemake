## Compare enemy hit regions with the extracted attack rows, including the sign of the knock value.
extends SceneTree

var th: TestHarness = TestHarness.new(self)


func _init() -> void:
	# Souls. The ordinary seed ball is separate from the three Demonseed children.
	_check(EnemyArrow.new(), 6, 9, true)
	_check(EnemyYorickSkull.new(), 6, 20, true)
	_check(EnemyDemonseed.new(), 6, 22, true)
	_check(EnemyBone.new(), 6, 23, true, false)
	_check(EnemyFeatherblade.new(), 6, 32, false)
	_check(EnemyFlameShot.new(), 6, 39, false)
	_check(EnemyIceNeedle.new(), 6, 40, true)
	# Learning rows. The enemy gunman's bullet inherits its flash's row.
	_check(EnemyGunmanBullet.new(), 8, 1, false)
	_check(EnemySpray.new(), 8, 4, false)
	_check(EnemyFireball.new(), 8, 8, true, false)
	_check(EnemyMermanShot.new(), 8, 9, false)
	_check(EnemyEnergyFlow.new(), 8, 20, false)
	for kind: int in range(4):
		var glyph: EnemyGlyphShot = EnemyGlyphShot.new()
		glyph.kind = kind
		_check(glyph, 9, kind, kind == 1)
	# rows found on 2026-12-26 (`0x82534a18` constructors and the load slots that call `0x82533088`)
	_check(EnemyAxe.new(), 5, 1, true)
	_check(EnemyCaveTrollTongue.new(), 6, 28, false)
	_check(DiscArmorDisc.new(), 6, 29, false)
	_check(MumRibbon.new(), 6, 44, false)
	_check(EnemyGhostChaser.new(), 6, 51, false)
	_check(DraculaDarkInferno.new(), 6, 3, false, false)
	_check(MalachiShot.new(), 8, 0, false)
	_check(EnemyBubble.new(), 8, 5, true)
	_check(SeaDemonFang.new(), 8, 12, false)
	_check(ThunderDemonBolt.new(), 8, 13, false)
	_check(EnemyMoldSpore.new(), 8, 15, false)
	_check(EnemySickleMoon.new(), 8, 22, false)
	# no row: the base constructor's word 0x40000002 and what the class adds, 1.0 s
	for c: Array in [[EnemyHarpyKnife.new(), 0x40000002], [EnemyMinoShot.new(), 0x4000000a], [EnemySeedBall.new(), 0x4000000a], [EnemyMazeOrb.new(), 0x40000002],
			[PuppetDoll.new(), 0x4002210a], [EnemyCreatureBall.new(), 0x4002010a], [EnemyCreatureBolt.new(), 0x40020402], [EnemyGroundBlade.new(), 0x40000082]]:
		_eq(c[0], c[1], 1.0)
	_eq(EnemyRicochetShot.new(), 0x40000002, 0.0)   # category -1: no row, time 0
	# DLC shots: the time is the launch record's float +0x2c (host shell 0x8248db90), each read in its enemy's DLL
	for c: Array in [[DllShotFireball.new(), 0.0], [DllShotPsUkobach.new(), 0.0], [DllShotFumaFugubara.new(), 0.0], [DllShotFcDraFire.new(), 0.2], [DllShotFcDraMaku.new(), 0.2],
			[DllShotPsBeelFly.new(), 0.5], [DllShotFumaDokugan.make({"mode": 4, "flags": 0x40001042}), 0.0], [DllShotFumaDokugan.make({"mode": 1, "flags": 0x40001102}), 1.0], [DllShotPsGaibon.new(), 1.0]]:
		_eq(c[0], int(c[0].get("flags")), c[1])
	th.finish()


func _eq(shot: Node, flags: int, time: float) -> void:
	var name_: String = shot.get_script().get_global_name()
	th.check("%s flags" % name_, int(shot.get("flags")) == flags, "%x vs %x" % [int(shot.get("flags")), flags])
	var t: float = float(shot.get("player_rehit")) if "player_rehit" in shot else PlayerDamage.REHIT
	th.check("%s protection time" % name_, is_equal_approx(t, time), "%.3f vs %.3f" % [t, time])
	shot.free()


## The flag word (0x82533088 with an enemy owner: side bit, bit 1 = a shot, element bits, 0x20000 for a negative blow; bit 8 is the class's own) and the time it leaves in the
## victim's list (0x82533c60 = the row's re-hit frames / 59.94). `row_time` false: the class takes the row's time for a player only, an enemy's shot keeps 1.0 s.
func _check(shot: Node, table: int, index: int, breakable: bool, row_time := true) -> void:
	var rows: Array = ItemCatalog.table(table)
	if index >= rows.size():
		th.check("missing item table %d row %d" % [table, index], false)
		shot.free()
		return
	var row: Dictionary = rows[index]
	var mask: int = int(row[{5: "o06", 6: "o12"}.get(table, "o0c")])
	var knock: int = int(row["o10" if table == 6 else "o08"])
	var expected: int = 0x40000002
	for bit: Array in [[0xff, 32], [0x600, 16], [0x800, 16], [0x1000, 0x800]]:
		expected |= (mask & int(bit[0])) * int(bit[1])
	if knock < 0 and not shot is EnemyDemonseed:   # 0x824f9d60 clears it
		expected |= 0x20000
	if breakable:
		expected |= 8
	_eq(shot, expected, float(row[{5: "o14", 6: "o2e"}.get(table, "o28")]) / 59.94 if row_time else 1.0)
