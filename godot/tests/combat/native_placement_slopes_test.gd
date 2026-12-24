# Placement 0x8224ecc8 and first-frame drop 0x82240cb0: y = ray hit y + floor probe 0x823c2d80. The vertical ray steps 16 px, so from y 32 it stops at row 64 of a slope cell, and the
# probe returns min(surface row - (y & 15) - 1, 0): 0 on a slope whose surface is lower in the cell (the point stays on row 64 and gravity does the rest), all slope kinds alike.
# Godot row = exe row + 1.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	for tile in [0x41, 0x81, 0xa1, 0xc1, 0xe1]:
		var h := StageHit.new()
		h.w = 12; h.h = 12; h.data.resize(h.w * h.h * 2)
		h.set_grid_type(4, 4, tile)
		var x := 70
		var expected := 65.0   # exe row 64 + min(surface - 0 - 1, 0) = 64 for the surface rows 6, 3, 11, 1, 9 of these cells
		var result := BodyProbe.exe_place(h, Vector2(x, 32), 100)
		th.check("placement on slope 0x%x" % tile, result == Vector2(x, expected), "%s expected y %s" % [result, expected])
	th.finish()
