# Headless test: godot --headless --path godot/godot --script res://tests/formats/index_filter_test.gd
# A palette-index picture must never be blended before its palette lookup: every node with the palette shader has the nearest filter, or its material resolves four taps itself
# (`smooth_taps`, the exe's P0.x = 0 path). 2026-12-28: the HUD digits had bright green pixels, menu icons, pens and arrows wrong browns (they inherited the smooth filter).
extends SceneTree
var th := TestHarness.new(self)
var bad := {}
var n_seen := 0

func _eff(n: Node) -> int:
	while n != null:
		if n is CanvasItem and n.texture_filter != CanvasItem.TEXTURE_FILTER_PARENT_NODE: return n.texture_filter
		if n is Viewport and not n is Window: return CanvasItem.TEXTURE_FILTER_LINEAR if n.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR else CanvasItem.TEXTURE_FILTER_NEAREST
		n = n.get_parent()
	return CanvasItem.TEXTURE_FILTER_NEAREST

# a built-in texture given to a function of our own makes the engine report "!actions.custom_samplers.has" for every such shader (2026-12-28)
func _passed_on(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with(".") and d != "assets" and d != "addons": _passed_on(dir.path_join(d), out)
	var re := RegEx.create_from_string("(\\w+)\\s*\\(\\s*(?:SCREEN_|NORMAL_|SPECULAR_SHININESS_)?TEXTURE\\b")
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gdshader") or f.ends_with(".gdshaderinc"):
			for m in re.search_all(FileAccess.get_file_as_string(dir.path_join(f))):
				if not m.get_string(1).begins_with("texture") and not m.get_string(1).begins_with("texel"): out.append("%s: %s" % [f, m.get_string(1)])

func _scan(n: Node, where: String) -> void:
	if n is CanvasItem and n.material is ShaderMaterial and n.material.shader != null and n.material.shader.resource_path.get_file().begins_with("palette"):
		n_seen += 1
		if n.material.get_shader_parameter("smooth_taps") != true and _eff(n) != CanvasItem.TEXTURE_FILTER_NEAREST: bad["%s %s" % [where, n.get_path()]] = true
	for c in n.get_children(): _scan(c, where)

func _init() -> void:
	create_timer(120.0).timeout.connect(func() -> void: th.fail("watchdog"); th.finish())
	SePlayer.enabled = false
	GameInput.setup(); MenuInput.setup()
	SaveData.sel_char = 1
	var s := SaveData.new_game()
	s.init_all_characters()
	await process_frame
	var handed := []
	_passed_on("res://", handed)
	th.check_eq("no shader hands a built-in texture to a function", handed, [])
	var pages := {"grimoire": Grimoire.create(s), "shop": Shop.create(s, 1), "help": HelpOptions.create(s), "sound": SoundSettings.create(s), "camera": CameraSettings.create(s), "screen": ScreenSettings.create(s),
		"window": WindowSettings.create(s), "controller": ControllerSettings.create(s), "items": ItemCompendium.create(s), "monsters": MonsterCompendium.create(s), "main": MainMenu.new(), "lobby": SoloLobby.new()}
	for k: String in pages:
		root.add_child(pages[k])
		for i in 3: await process_frame
		if k == "lobby":
			pages[k]._enter(SoloLobby.Mode.CHARS)
			pages[k]._open_color(1)
		if k == "grimoire": pages[k].open_slot(0)
		if k == "shop": pages[k]._enter(Shop.Mode.LIST)
		await process_frame
		_scan(pages[k], k)
		pages[k].queue_free()
		await process_frame
	th.check_eq("no menu picture is blended before its palette lookup", bad.keys(), [])
	th.check("the scan saw the pages' index pictures (%d)" % n_seen, n_seen > 100)
	bad.clear()
	n_seen = 0
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	l.build(host, "00_00", [{"char": 1, "color": 0}, {"char": 2, "color": 0}, {"char": 3, "color": 0}], 0, false)
	for i in 120:
		await process_frame
		if i % 30 == 29: _scan(root, "stage")
	th.check_eq("nor any in a running stage with three players (HUD digits, comrades' faces, sprites)", bad.keys(), [])
	th.check("the scan saw the stage's sprites (%d)" % n_seen, n_seen > 100)
	th.finish()
