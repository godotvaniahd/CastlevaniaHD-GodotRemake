# Headless test: godot --headless --path godot/godot --script res://tests/formats/json_cache_test.gd
# The parsed data files are kept and shared (M6/01, 2026-12-28): one parse per file, read-only down to the last list, and what callers get out of it is their own.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/axe_k00"

func _init() -> void:
	var dir := DIR
	if not FileAccess.file_exists(dir + "/object.json"):
		for d in DirAccess.get_directories_at("res://assets/enemies"):
			if FileAccess.file_exists("res://assets/enemies/%s/object.json" % d): dir = "res://assets/enemies/" + d; break
	var a: Dictionary = JsonCache.read(dir + "/object.json")
	th.check("the same object at every read", is_same(a, JsonCache.read(dir + "/object.json")))
	th.check_eq("the content is the file's", JSON.stringify(a), JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))))
	th.check("read-only at every depth", a.is_read_only() and a.frames.is_read_only() and a.frames[0].is_read_only() and a.anims[0].steps.is_read_only())
	var s1 := OpdLoader.load_object(dir)
	var s2 := OpdLoader.load_object(dir)
	s1.get_meta("offsets")["x"] = [Vector2.ONE]
	s1.add_animation("x")
	th.check("two loads are two SpriteFrames with offset tables of their own", s1 != s2 and not s2.has_animation("x") and not s2.get_meta("offsets").has("x"))
	th.check("the pictures are shared, the frame data too", s1.get_frame_texture("a000", 0) == s2.get_frame_texture("a000", 0) and is_same(s1.get_meta("frames"), s2.get_meta("frames")))
	var loops := s1.get_animation_loop("a000")
	s1.set_animation_loop("a000", not loops)
	s1.get_meta("offsets")["a000"][0] = Vector2(77, 77)
	var s3 := OpdLoader.load_object(dir)
	th.check("a caller's changes never reach the next one", s3.get_animation_loop("a000") == loops and s3.get_meta("offsets")["a000"][0] != Vector2(77, 77) and s2.get_meta("offsets")["a000"][0] != Vector2(77, 77))
	var plain := OpdLoader._build(dir, false, Vector2.ZERO, [])
	var same := plain.get_animation_names() == s3.get_animation_names() and plain.get_meta_list() == s3.get_meta_list()
	for a_name in plain.get_animation_names():
		same = same and plain.get_animation_speed(a_name) == s3.get_animation_speed(a_name) and plain.get_animation_loop(a_name) == s3.get_animation_loop(a_name) and plain.get_frame_count(a_name) == s3.get_frame_count(a_name)
		for i in plain.get_frame_count(a_name):
			same = same and plain.get_frame_duration(a_name, i) == s3.get_frame_duration(a_name, i) and plain.get_frame_texture(a_name, i) == s3.get_frame_texture(a_name, i)
	th.check("a copy equals a freshly built set in every value", same)
	OpdLoader.keep_for("00_00"); OpdLoader.load_object(dir); OpdLoader.keep_for("00_00")
	var kept := OpdLoader._masters.size()
	OpdLoader.keep_for("00_01")
	th.check("kept for the same stage, dropped for another", kept > 0 and OpdLoader._masters.is_empty())
	var moved := OpdLoader.load_object(dir, true, Vector2(1000, 0))
	th.check("a load with a shifted origin leaves the shared data alone", JSON.stringify(a) == JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))) and moved.get_meta("offsets")["a000"][0].x > s2.get_meta("offsets")["a000"][0].x + 500.0)
	th.finish()
