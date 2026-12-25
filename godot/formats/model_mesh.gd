# 2D meshes from the game's .model files (tools/model2json.mjs): a triangle list with positions in model units (1 unit = 360 px at zoom 1, 0x82475180), y up, z towards the viewer.
# A 2D canvas has no depth test, so the triangles are sorted back to front once, for each angle asked for.
class_name ModelMesh
const UNIT := 360.0

static var _data := {}
static var _turned := {}

static func load_model(path: String) -> Dictionary:   # {} when the asset is not baked
	if not _data.has(path):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_data[path] = d if d is Dictionary else {}
	return _data[path]

## The mesh turned by `angle` about its vertical axis, scaled to pixels, with `origin` (model units) at (0, 0).
static func build(path: String, scale_px: float, angle := 0.0, origin := Vector2.ZERO) -> ArrayMesh:
	var d := load_model(path)
	if d.is_empty():
		return null
	var c := cos(angle)
	var s := sin(angle)
	var pos: Array = d.positions
	var v := PackedVector2Array()
	var u := PackedVector2Array()
	var z := PackedFloat32Array()
	for i in int(d.vertices):
		var x := float(pos[i * 3])
		var w := float(pos[i * 3 + 2])
		v.append(Vector2(x * c + w * s - origin.x, origin.y - float(pos[i * 3 + 1])) * scale_px)
		z.append(w * c - x * s)
		u.append(Vector2(float(d.uv[i * 2]), float(d.uv[i * 2 + 1])))
	var tris: Array = []
	for k in range(0, d.indices.size(), 3):
		var a := int(d.indices[k])
		var b := int(d.indices[k + 1])
		var e := int(d.indices[k + 2])
		tris.append([z[a] + z[b] + z[e], a, b, e])
	tris.sort_custom(func(p, q): return p[0] < q[0])
	var idx := PackedInt32Array()
	for t in tris:
		idx.append_array([t[1], t[2], t[3]])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## The same, from `steps` prepared angles (each built when first shown).
static func turned(path: String, scale_px: float, angle: float, steps := 48) -> ArrayMesh:
	var k := posmod(roundi(angle / TAU * steps), steps)
	var key := "%s %.3f %d %d" % [path, scale_px, steps, k]
	if not _turned.has(key):
		_turned[key] = build(path, scale_px, TAU * k / steps)
	return _turned[key]
