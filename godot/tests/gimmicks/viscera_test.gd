# Headless: godot --headless --path godot --script res://tests/gimmicks/viscera_test.gd
# viscera (docs/gimmicks/viscera.md): Init params (00_02 object 0), scroll 0.1 /s wrapped to [0, 1), wobble 0.4488 rad/s wrapped, light axis (fix 7). Draw: tube mesh arrays (docs "RE pass 2").
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	var so := Node2D.new()
	root.add_child(so)
	# p6 -1, p7 0x333333ff, p8 10.0 (0x41200000), p9 7.0 (0x40e00000)
	var g := GimmickViscera.add_to(so, {"x": 1952, "y": 1152, "params": [8, 1, 1200, 32, 2, 12, -1, 0x333333ff, 0x41200000, 0x40e00000]})
	th.check("Init: centre, p0, depth range 1199, segments 32, rows 2 x 12", g.centre == Vector2(1952, 1152) and g.p0 == 8 and g.depth_range == 1199.0 and g.segments == 32 and g.rows_a * g.rows_b == 24)
	th.check("scroll speed 1 / 10 = 0.1 /s, wobble speed pi / 7 = 0.4488", absf(g.scroll_speed - 0.1) < 1e-6 and absf(g.wobble_speed - PI / 7.0) < 1e-5, str([g.scroll_speed, g.wobble_speed]))
	th.check("colours p6 0xffffffff, p7 0x333333ff", g.colour_a == 0xffffffff and g.colour_b == 0x333333ff)
	for i in 60:
		await physics_frame
	th.check("1 s: scroll about 0.1, wobble about 0.449, clock about 1", absf(g.scroll - 0.1) < 0.02 and absf(g.wobble - 0.4488) < 0.05 and absf(g.clock - 1.0) < 0.1, str([g.scroll, g.wobble, g.clock]))
	g.scroll = 0.99
	for i in 20:
		await physics_frame
	th.check("scroll wraps to [0, 1)", g.scroll >= 0.0 and g.scroll < 0.1)
	th.check("light axis: a = pi/6 cos(pi t/2), b = -pi/6 sin^2(pi t/2), unit vector", absf(g.light_ab().x - PI / 6.0 * cos(PI * 0.5 * g.clock)) < 1e-6 and absf(g.light_ab().y + PI / 6.0 * pow(sin(PI * 0.5 * g.clock), 2.0)) < 1e-6 and absf(g.light_vec().length() - 1.0) < 1e-5)
	g.clock = 0.0
	th.check("light axis at t = 0: a = pi/6, b = 0 (vector (0, -0.5, 0.866))", absf(g.light_ab().x - PI / 6.0) < 1e-6 and absf(g.light_ab().y) < 1e-6 and absf(g.light_vec().y + 0.5) < 1e-5)
	# draw: 32 x 24 quads, edge radii from p1, centre-to-rim colour lerp, layer 2 depth 5000 band
	g.wobble = 0.0
	g.scroll = 0.25
	var arr := g.build_arrays()
	var verts: PackedVector2Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	th.check("mesh: shared grid 33 x 25 vertices, 32 x 24 quads x 6 indices", verts.size() == 33 * 25 and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() == 32 * 24 * 6)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	th.check("quad (segment 0, ring 0) corners = (0, 1), (0, 0), (1, 0), (1, 1)", idx[0] == g.vert_index(0, 1) and idx[1] == g.vert_index(0, 0) and idx[2] == g.vert_index(1, 0) and idx[5] == g.vert_index(1, 1))
	th.check("positions follow edge_radii exactly (edge 3 and 0, every ring)", (func():
		for k in [0, 3, 32]:
			var rr := g.edge_radii(k)
			for j in 25:
				if absf(verts[g.vert_index(k, j)].length() - rr[j]) > 1e-2:
					return false
		return true).call())
	g.wobble = 1.3
	var arr2 := g.build_arrays()
	th.check("the wobble moves the inner rings (disc animates; the rim radius is wobble-free: full phase cycles)", (arr2[Mesh.ARRAY_VERTEX] as PackedVector2Array)[g.vert_index(5, 6)] != verts[g.vert_index(5, 6)] and absf((arr2[Mesh.ARRAY_VERTEX] as PackedVector2Array)[g.vert_index(5, 6)].length() - g.edge_radii(5)[6]) < 1e-2)
	g.wobble = 0.0
	var r := g.edge_radii(3)
	th.check("edge radii start at p1 = 1 and grow (step 49.96)", r.size() == 25 and r[0] == 1.0 and r[24] > r[0] + 24 * 49.96 * 0.2 and r[24] < 1.0 + 24 * 49.96 * 2.2 + 1.0, str(r[24]))
	th.check("edge 0 and edge 32 reuse the wave of edge 1", g.edge_radii(0) == g.edge_radii(1) and g.edge_radii(32) == g.edge_radii(1))
	# quad 0 (segment 0, ring 0): corner 1 = (r(0, 0), theta 0) = (1, 0); corner 0 = (r(0, 1), 0) on +x
	var v00 := g.vert_index(0, 0)
	var v01 := g.vert_index(0, 1)
	th.check("vertex (edge 0, ring 0) is (p1, 0), (edge 0, ring 1) lies on +x", verts[v00].is_equal_approx(Vector2(1, 0)) and absf(verts[v01].y) < 1e-4 and verts[v01].x > 1.0)
	th.check("u = 1 - row / 24 (scroll in the shader), v = k / 32", absf(uvs[v00].x - 1.0) < 1e-5 and absf(uvs[v01].x - (1.0 - 1.0 / 24.0)) < 1e-5 and uvs[v00].y == 0.0 and absf(uvs[g.vert_index(1, 0)].y - 1.0 / 32.0) < 1e-6)
	th.check("the shader subtracts the scroll from u", g.mat != null and g.mat.shader.code.contains("UV - vec2(scroll, 0.0)"))
	th.check("dchd_normalmap (RSX decode): f = dot(L, n) / L.z, not clamped before the colour multiply", g.mat != null and g.mat.shader.code.contains("dot(l, n) / l.z") and not g.mat.shader.code.contains("normalize(texture(nrm"))
	th.check("colour: white at ring 0, 0x333333 at the rim ring", cols[v00].is_equal_approx(Color.WHITE) and absf(cols[v01].r - (1.0 - (1.0 - 0.2) / 24.0)) < 1e-3)
	th.check("last ring colour reaches 0x333333", absf(cols[g.vert_index(0, 24)].r - 0.2) < 1e-3, str(cols[g.vert_index(0, 24)]))
	th.check("layer 2 depth 5000: behind the bg picture (depth 10000) and the room tiles", g.z_index < DrawOrder.STAGE_BG and g.z_index > DrawOrder.BG2 and g.z_index == DrawOrder.layer_depth(2, 5000.0))
	var w := GimmickViscera.add_to(so, {"x": 1952, "y": 1152, "params": [8, 1, 1200, 32, 2, 12, -1, 0x333333ff, 0x41200000, 0x40e00000]})
	w.set_physics_process(false)
	w.started = false
	for k in 30: w._physics_process(1.0 / 60.0)
	var still := w.scroll == 0.0 and w.clock == 0.0
	w.stage_start()
	for k in 30: w._physics_process(1.0 / 60.0)
	th.check("the disc moves from the stage start on (0x823bd584)", still and w.scroll > 0.0)
	th.finish()
