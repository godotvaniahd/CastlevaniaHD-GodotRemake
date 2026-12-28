# Headless test: godot --headless --path godot --script res://tests/stage/box_line_test.gd
# A line against a room object (0x823c5e20): [from, to, box x y w h, entry point or null], every result from running the exe's own routine (PowerPC emulator).
# A line that only grazes an edge or a corner goes past the box; an end on the box or a crossing of its inside is a hit.
extends SceneTree
var th := TestHarness.new(self)

const CASES := [
	[[50, 100], [200, 100], [100, 100, 40, 20], null],   # right along top
	[[200, 100], [50, 100], [100, 100, 40, 20], null],   # left along top
	[[50, 100], [100, 100], [100, 100, 40, 20], [100.0, 100.0]],   # right, ends on left side, top
	[[200, 100], [140, 100], [100, 100, 40, 20], [140.0, 100.0]],   # left, ends on right side, top
	[[50, 120], [200, 120], [100, 100, 40, 20], null],   # right along bottom
	[[200, 120], [50, 120], [100, 100, 40, 20], null],   # left along bottom
	[[50, 120], [100, 120], [100, 100, 40, 20], [100.0, 120.0]],   # right, ends on left side, bottom
	[[200, 120], [140, 120], [100, 100, 40, 20], [140.0, 120.0]],   # left, ends on right side, bottom
	[[50, 99], [200, 99], [100, 100, 40, 20], null],   # right along above
	[[200, 99], [50, 99], [100, 100, 40, 20], null],   # left along above
	[[50, 99], [100, 99], [100, 100, 40, 20], null],   # right, ends on left side, above
	[[200, 99], [140, 99], [100, 100, 40, 20], null],   # left, ends on right side, above
	[[50, 121], [200, 121], [100, 100, 40, 20], null],   # right along below
	[[200, 121], [50, 121], [100, 100, 40, 20], null],   # left along below
	[[50, 121], [100, 121], [100, 100, 40, 20], null],   # right, ends on left side, below
	[[200, 121], [140, 121], [100, 100, 40, 20], null],   # left, ends on right side, below
	[[50, 105], [200, 105], [100, 100, 40, 20], [100.0, 105.0]],   # right along inside
	[[200, 105], [50, 105], [100, 100, 40, 20], [140.0, 105.0]],   # left along inside
	[[50, 105], [100, 105], [100, 100, 40, 20], [100.0, 105.0]],   # right, ends on left side, inside
	[[200, 105], [140, 105], [100, 100, 40, 20], [140.0, 105.0]],   # left, ends on right side, inside
	[[100, 50], [100, 200], [100, 100, 40, 20], null],   # down along left side
	[[100, 200], [100, 50], [100, 100, 40, 20], null],   # up along left side
	[[100, 50], [100, 100], [100, 100, 40, 20], [100.0, 100.0]],   # down, ends on top, left side
	[[100, 200], [100, 120], [100, 100, 40, 20], [100.0, 120.0]],   # up, ends on bottom, left side
	[[140, 50], [140, 200], [100, 100, 40, 20], null],   # down along right side
	[[140, 200], [140, 50], [100, 100, 40, 20], null],   # up along right side
	[[140, 50], [140, 100], [100, 100, 40, 20], [140.0, 100.0]],   # down, ends on top, right side
	[[140, 200], [140, 120], [100, 100, 40, 20], [140.0, 120.0]],   # up, ends on bottom, right side
	[[99, 50], [99, 200], [100, 100, 40, 20], null],   # down along left-1
	[[99, 200], [99, 50], [100, 100, 40, 20], null],   # up along left-1
	[[99, 50], [99, 100], [100, 100, 40, 20], null],   # down, ends on top, left-1
	[[99, 200], [99, 120], [100, 100, 40, 20], null],   # up, ends on bottom, left-1
	[[141, 50], [141, 200], [100, 100, 40, 20], null],   # down along right+1
	[[141, 200], [141, 50], [100, 100, 40, 20], null],   # up along right+1
	[[141, 50], [141, 100], [100, 100, 40, 20], null],   # down, ends on top, right+1
	[[141, 200], [141, 120], [100, 100, 40, 20], null],   # up, ends on bottom, right+1
	[[109, 50], [109, 200], [100, 100, 40, 20], [109.0, 100.0]],   # down along middle
	[[109, 200], [109, 50], [100, 100, 40, 20], [109.0, 120.0]],   # up along middle
	[[109, 50], [109, 100], [100, 100, 40, 20], [109.0, 100.0]],   # down, ends on top, middle
	[[109, 200], [109, 120], [100, 100, 40, 20], [109.0, 120.0]],   # up, ends on bottom, middle
	[[100, 100], [150, 150], [100, 100, 40, 20], [100.0, 100.0]],   # starts at corner LT
	[[70, 130], [130, 70], [100, 100, 40, 20], null],   # diagonal onto corner LT
	[[140, 120], [190, 170], [100, 100, 40, 20], [140.0, 120.0]],   # starts at corner RB
	[[110, 150], [170, 90], [100, 100, 40, 20], null],   # diagonal onto corner RB
	[[50, 100], [120, 100], [100, 100, 40, 20], [100.0, 100.0]],   # along top, ends mid
	[[50, 100], [140, 100], [100, 100, 40, 20], [100.0, 100.0]],   # along top, ends far corner
	[[100, 50], [100, 110], [100, 100, 40, 20], [100.0, 100.0]],   # down left side, ends mid
	[[100, 50], [100, 120], [100, 100, 40, 20], [100.0, 100.0]],   # down left side, ends far corner
	[[200, 120], [120, 120], [100, 100, 40, 20], [140.0, 120.0]],   # along bottom from right, ends mid
	[[90, 90], [110, 110], [100, 100, 40, 20], [100.0, 100.0]],   # diag through corner into box
	[[100, 80], [120, 100], [100, 100, 40, 20], [120.0, 100.0]],   # diag ends mid top
	[[397, 411], [95, 65], [167, 95, 41, 102], [208.0, 194.4636]],
	[[164, 4], [258, 405], [195, 221, 51, 22], [214.8678, 221.0]],
	[[323, -26], [192, 321], [172, 299, 94, 90], [200.3055, 299.0]],
	[[132, 308], [78, -16], [132, 248, 22, 60], [132.0, 308.0]],
	[[26, 92], [274, 316], [188, 239, 66, 72], [188.75, 239.0]],
	[[270, 253], [294, 28], [270, 226, 44, 85], [270.0, 253.0]],
	[[231, 196], [405, 25], [231, 132, 43, 64], [231.0, 196.0]],
	[[37, 141], [433, 44], [37, 128, 23, 13], [37.0, 141.0]],
	[[29, 134], [190, 134], [29, 133, 41, 95], [29.0, 134.0]],
	[[229, 299], [206, 214], [229, 268, 72, 93], [229.0, 299.0]],
	[[149, 128], [106, 166], [149, 80, 26, 48], [149.0, 128.0]],
	[[107, 233], [-125, 233], [76, 162, 118, 94], [107.0, 233.0]],
	[[186, 236], [350, -32], [186, 194, 105, 114], [186.0, 236.0]],
	[[322, 113], [125, 348], [294, 128, 101, 32], [309.4255, 128.0]],
	[[237, 239], [-274, 68], [237, 174, 69, 65], [237.0, 239.0]],
	[[288, 38], [305, -6], [210, 25, 104, 13], [288.0, 38.0]],
	[[144, 179], [310, 35], [129, 79, 62, 100], [144.0, 179.0]],
	[[354, 211], [354, 45], [274, 147, 112, 64], [354.0, 211.0]],
	[[396, 49], [101, 258], [270, 69, 83, 98], [353.0, 79.4644]],
	[[11, 107], [-226, 400], [11, 62, 43, 45], [11.0, 107.0]],
	[[224, 105], [224, 214], [191, 35, 84, 70], [224.0, 105.0]],
	[[405, 275], [122, 350], [182, 282, 35, 101], [217.0, 324.8233]],
	[[262, 114], [397, -185], [262, 88, 70, 83], [262.0, 114.0]],
	[[292, 284], [132, 152], [292, 249, 119, 35], [292.0, 284.0]],
	[[258, 306], [178, -199], [258, 274, 10, 32], [258.0, 306.0]],
	[[70, 0], [193, 329], [68, 291, 109, 103], null],
	[[139, 161], [251, 330], [107, 48, 63, 4], null],
	[[-45, -49], [-47, 272], [136, 117, 76, 14], null],
	[[53, 331], [307, 331], [195, 110, 55, 93], null],
	[[368, 409], [272, 409], [112, 235, 38, 119], null],
	[[304, 196], [419, 156], [151, 61, 96, 43], null],
	[[195, 231], [198, 141], [97, 155, 37, 76], null],
	[[220, 391], [265, 391], [124, 206, 54, 86], null],
	[[315, -45], [315, -22], [83, 266, 108, 51], null],
	[[56, -54], [-221, -54], [296, 201, 83, 22], null],
	[[175, 405], [175, 686], [207, 263, 45, 109], null],
	[[227, 45], [227, 74], [196, 262, 104, 17], null],
	[[122, 152], [122, 153], [283, 102, 65, 53], null],
	[[265, 238], [221, 239], [169, 234, 77, 4], null],
	[[-24, -18], [384, -52], [282, 130, 5, 108], null],
]

class M extends RefCounted:
	var r: Rect2
	func active() -> bool: return true
	func solid_kind() -> bool: return true
	func rect() -> Rect2: return r

func _init() -> void:
	var bad := []
	var bad_ray := []
	var bad_sight := []
	for c: Array in CASES:
		var a := Vector2(c[0][0], c[0][1])
		var b := Vector2(c[1][0], c[1][1])
		var m := M.new()
		m.r = Rect2(c[2][0], c[2][1], c[2][2], c[2][3])
		var want := Vector2.INF if c[3] == null else Vector2(c[3][0], c[3][1])
		var got := StageHit.rect_entry(a, b, m.r)
		if (got == Vector2.INF) != (want == Vector2.INF) or (want != Vector2.INF and got.distance_to(want) > 0.05):
			bad.append([c, got])
		var h := StageHit.new()   # the same through the probes the enemies use, on an empty map
		h.w = 60
		h.h = 60
		h.data.resize(h.w * h.h * 2)
		h.movers = [m]
		var q := h._box_ray(a, b, 3)
		if (q == Vector2.INF) != (want == Vector2.INF) or (want != Vector2.INF and q.distance_to(want) > 0.05):
			bad_ray.append([c, q])
		if h._movers_cross(a, b, 3) != (want != Vector2.INF):
			bad_sight.append(c)
	th.check_eq("entry points as the exe (%d lines)" % CASES.size(), bad, [])
	th.check_eq("the ray probe", bad_ray, [])
	th.check_eq("the sight line", bad_sight, [])
	th.finish()
