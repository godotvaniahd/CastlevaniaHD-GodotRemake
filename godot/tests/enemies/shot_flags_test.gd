## Compare enemy hit regions with the extracted attack rows, including the sign of the knock value.
extends SceneTree

var th: TestHarness = TestHarness.new(self)


func _init() -> void:
	# Souls. The ordinary seed ball is separate from the three Demonseed children.
	_check(EnemyArrow.new(), 6, 9, true)
	_check(EnemyYorickSkull.new(), 6, 20, true)
	_check(EnemyDemonseed.new(), 6, 22, true)
	_check(EnemyBone.new(), 6, 23, true)
	_check(EnemyFeatherblade.new(), 6, 32, false)
	_check(EnemyFlameShot.new(), 6, 39, false)
	_check(EnemyIceNeedle.new(), 6, 40, true)
	# Learning rows. The enemy gunman's bullet inherits its flash's row.
	_check(EnemyGunmanBullet.new(), 8, 1, false)
	_check(EnemySpray.new(), 8, 4, false)
	_check(EnemyFireball.new(), 8, 8, true)
	_check(EnemyMermanShot.new(), 8, 9, false)
	_check(EnemyEnergyFlow.new(), 8, 20, false)
	for kind: int in range(4):
		var glyph: EnemyGlyphShot = EnemyGlyphShot.new()
		glyph.kind = kind
		_check(glyph, 9, kind, kind == 1)
	th.finish()


## These rows only use the low eight element bits. Breakability is supplied by the shot class.
func _check(shot: Node, table: int, index: int, breakable: bool) -> void:
	var rows: Array = ItemCatalog.table(table)
	if index >= rows.size():
		th.check("missing item table %d row %d" % [table, index], false)
		shot.free()
		return
	var row: Dictionary = rows[index]
	var mask: int = int(row["o12" if table == 6 else "o0c"])
	var knock: int = int(row["o10" if table == 6 else "o08"])
	var expected: int = 0x40000001 | ((mask & 0xff) << 5)
	if knock < 0:
		expected |= 0x20000
	if breakable:
		expected |= 8
	var actual: int = int(shot.get("flags"))
	th.check("%s row %d" % [row.name, index], actual == expected, "%x vs %x" % [actual, expected])
	shot.free()
