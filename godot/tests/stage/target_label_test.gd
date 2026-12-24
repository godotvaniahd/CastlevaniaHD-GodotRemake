# Headless: godot --headless --path godot --script res://tests/stage/target_label_test.gd
# Stage start = Full Screen (puppet.md PT1) and the boss Target label (PT3).
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var p := Node2D.new()
	p.position = Vector2(300, 700)
	root.add_child(p)
	var cam := PlayerCamera.new()
	p.add_child(cam)
	cam.setup(Vector2(6000, 1500))
	var fit := cam.zoom_for(PlayerCamera.FULL)
	th.check("stage start: Full Screen zoom %.3f, fit flag" % cam.z, cam.fit and absf(cam.z - fit) < 1e-6 and cam.z < 1.0)
	th.check("stage start: fitted view", cam.off.distance_to(cam._fit_off(fit)) < 0.01)
	var e := EnemyBase.new()
	e.position = Vector2(3000, 900)
	root.add_child(e)
	cam.start_intro(e.position, 8.5)
	var t := 0.0
	var landed := false
	while cam.intro_state <= 1 and t < 5.0:
		cam._intro_step(1.0 / 60.0)
		t += 1.0 / 60.0
		if cam.intro_state == 2 and not landed:
			landed = true
	th.check("intro start zoom = fit zoom", absf(cam.intro_z0 - fit) < 1e-6)
	th.check("state 1 ends on zoom 1.0 (%.7f)" % cam.z, landed and absf(cam.z - 1.0) <= 1e-5)
	var lab := TargetLabel.create(cam, e)
	root.add_child(lab)
	await process_frame
	th.check("label visible during the intro", lab.want_visible())
	var sp := lab.screen_point()
	var want := (e.position - cam.global_position) * cam.zoom.x
	th.check("label point = enemy screen point (base TargetUIOffset (0, 0))", sp.distance_to(want) < 0.01)
	lab._process(0.0)
	th.check("English row, 256 x 128 quad", lab.spr.visible and lab.spr.region_rect == Rect2(0, 128, 256, 128))
	# 0x825b2fa8 / PS3 Surface::Target::onDraw: quad top-left (sx - 128, sy - 128), size 256 x 128, layer 7 y down -> the bottom centre is on the point
	var s := lab.spr.scale.x
	th.check("quad bottom centre on the point", (lab.spr.position + Vector2(128.0, 128.0) * s).distance_to(sp) < 0.01)
	e.target_ui_offset = Vector2(0.0, -64.0)
	lab._process(0.0)
	th.check("TargetUIOffset raises the label", lab.screen_point().distance_to(want + Vector2(0.0, -64.0) * cam.zoom.x) < 0.01 and lab.spr.position.y < sp.y - 128.0 * s)
	e.target_ui_offset = Vector2.ZERO
	# per-class offsets read from the exe (docs/CAMERA.md "Boss Target label")
	var pup := EnemyPuppet.new()
	th.check("Puppet ctor offset (0, -5000) (0x822aca54)", pup.target_ui_offset == Vector2(0.0, -5000.0))
	pup.free()
	var asy := EnemyAsyu.new()
	th.check("Astarte offset (0, -64) (0x8225f954)", asy.target_ui_offset == Vector2(0.0, -64.0))
	asy.free()
	var bra := EnemyBrauner.new()
	th.check("Brauner offset (0, -80) (0x8226ad1c)", bra.target_ui_offset == Vector2(0.0, -80.0))
	bra.free()
	# Dracula controller: Load (0, -48); latch (0, -16) once form 1 is outside states 1 / 3 / 8; +0x58 held while form 1 is in 1 / 3
	var dra := EnemyDracula.new()
	dra.target_ui_offset = Vector2(0.0, -48.0)
	dra.position = Vector2(100, 200)
	th.check("Dracula before start: spawn + (0, -48)", dra.target_ui_point() == Vector2(100, 152))
	dra.started = true
	dra.tui_base = dra.position
	var f1 := DraculaForm1.new()
	f1.position = Vector2(400, 300)
	f1.state = 8
	dra._track_label(f1, true)
	th.check("form 1 intro: base follows, no latch", dra.target_ui_point() == Vector2(400, 252) and not dra.tui_latch)
	f1.state = 1
	f1.position = Vector2(500, 300)
	dra._track_label(f1, true)
	th.check("form 1 hidden: base held", dra.target_ui_point() == Vector2(400, 252))
	f1.state = 4
	dra._track_label(f1, true)
	th.check("form 1 attacking: latch (0, -16)", dra.tui_latch and dra.target_ui_point() == Vector2(500, 284))
	f1.free()
	dra.free()
	cam.intro_state = 6
	cam.fit = false
	th.check("hidden after the intro outside Full Screen", not lab.want_visible())
	cam.fit = true
	th.check("visible in Full Screen", lab.want_visible())
	e.killed = true
	th.check("hidden once the enemy is killed", not lab.want_visible())
	e.killed = false
	e.free()
	th.check("hidden once the enemy is freed", not lab.want_visible())
	th.finish()
