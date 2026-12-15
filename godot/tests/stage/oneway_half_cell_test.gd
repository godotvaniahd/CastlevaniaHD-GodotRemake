# Headless test: godot --headless --path godot --script res://tests/stage/oneway_half_cell_test.gd
# Bug report 2026-12-15 (chapter 4, Fuma "floating" on the organ-pipe tops): a lower-half one-way cell (0x31) has its standing surface at row 8 of the cell
# (floor probe 0x823c2d80, StageHit.floor_ofs), the upper-half 0x21 and the thin 0x01 at row 0. The player used row 0 for every one-way cell, 8 px too high.
extends SceneTree
var th := TestHarness.new(self)

func _grid(tile: int) -> StageHit:
	var h := StageHit.new()
	h.w = 20
	h.h = 20
	h.data.resize(h.w * h.h * 2)
	h.data[(10 * h.w + 5) * 2 + 1] = tile
	h.data[(10 * h.w + 6) * 2 + 1] = tile
	return h

func _drop(key: int, h: StageHit) -> Player:
	var kit := CharacterRegistry.kit(key)
	var p := Player.new()
	p.def = kit.player_def()
	p.use_script = true
	p.hit = h
	p.facing = 1
	p.fx = 96.0; p.fy = 100.0; p.on_ground = false
	p.position = Vector2(p.fx, p.fy)
	root.add_child(p)
	kit.build(p, null, SaveData.new())
	return p

func _init() -> void:
	var h31 := _grid(0x31)
	th.check("oneway_floor: 0x31 surface is row 8, not row 0", h31.oneway_floor(96, 168) and not h31.oneway_floor(96, 160) and not h31.oneway_floor(96, 169))
	var h21 := _grid(0x21)
	th.check("oneway_floor: 0x21 surface stays row 0", h21.oneway_floor(96, 160) and not h21.oneway_floor(96, 168))
	for case in [[11, "Fuma"], [4, "Julius"], [1, "Soma"]]:
		for pair in [[h31, 168], [h21, 160]]:
			var p := _drop(case[0], pair[0])
			await th.wait_until(func() -> bool: return p.on_ground, 300)
			th.check("%s lands on the %s cell at feet y %d" % [case[1], "0x31" if pair[1] == 168 else "0x21", pair[1]], p.on_ground and int(p.position.y) == pair[1], "y %s" % p.position.y)
			p.queue_free()
	th.finish()
