# Headless test: godot --headless --fixed-fps 60 --path godot/godot --script res://tests/formats/jnt_palette_row_test.gd
# Joint table byte +3 of a .jnt2 is the palette row of the joint's picture: 0x823d01a0 writes it (+ the object's shift +0x3a, 0) into the sprite's row +0x54. Only the Gurkha Master uses it:
# row 3 on 15 joints = his green armour (rows 0..2 would be red; press picture of 2010, docs/ref/README.md "Pictures from the web"). Until 2026-12-28 it was taken for a draw priority.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await process_frame
	for n: String in ["troop", "final00", "thdm00", "dula00"]:
		var dir := "res://assets/enemies/" + n
		var jp := JntPlayer.new()
		root.add_child(jp)
		jp.load_dir(dir)
		var want: Array = JsonCache.read(dir + "/skeleton.json").joints.map(func(j: Dictionary) -> int: return int(j.prio))
		var got := jp.sprites.map(func(s: Sprite2D) -> int:
			var v: Variant = (s.material as ShaderMaterial).get_shader_parameter("palette_offset")
			return int(v) if v != null else 0)
		th.check_eq("%s: row per joint" % n, got, want)
		if n == "troop":
			th.check_eq("Gurkha Master: 15 joints in row 3, the rest in row 0", [got.count(3), got.count(0)], [15, 10])
			# the armour colour itself: row 3 of the palette is green where row 0 is red
			var pal: Image = (load(dir + "/palette.png") as Texture2D).get_image()
			var a := pal.get_pixel(3, 0)
			var b := pal.get_pixel(3 * 16 + 3, 0)
			th.check("row 0 red %s, row 3 green %s" % [a, b], a.r > a.g and b.g > b.r)
			var mats := {}
			for s: Sprite2D in jp.sprites: mats[s.material] = true
			th.check_eq("one material per row", mats.size(), 2)
		jp.free()
	th.finish()
