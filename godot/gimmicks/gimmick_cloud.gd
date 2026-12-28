# cloud (background cloud layer, class 22, vtable 0x821e5fb8), docs/gimmicks/cloud.md "Cloud projection RE" (Opus 2026-11-16, partial). p0 texture 0..2 (cloud00/01/02), p1 count.
# Each cloud is a 3D record built by 0x8238bd50 from the respawn 0x8238b5e0: s = rand(70, 200), D = 1 + s / 2, lanes (x, y, z) = (D x frand(-1.05, 1.05) x 1.5, D x frand(0.25, 0.7), s),
# f4 = rand(100, 300), rotation frand(-pi, pi), velocity z = rand(-150, -80) per second (x / y stay), spin frand(-0.3, 0.3) rad/s, alpha 0. Tick 0x8238ba28: z += vz dt, rotation += spin dt.
# Screen position = lane xy / (1 + z / 2) in half-height units from the screen centre (+y up): the clouds APPROACH the viewer, they do not drift sideways.
# States (0x8238b8d8): 0 alpha += 2 dt to 1 -> 1; 1 visibility test 0x8238c0d8 (d = 1 + z / 2 > 0, |x| / d <= aspect x 1.1, |y| / d <= 1.1) else -> 2; 2 alpha -= 5 dt, at 0 respawn.
# Size = texture px x f4 / (1 + z / 2) (perspective layer camera, fix 6; the reference-to-render lane scaling is VMX-undecoded). +0x30 = the three angles (corrected 2026-12-28, f5 / f6 were taken for unused):
# tilt frand(-1.35, -1.15), roll frand(-0.05, 0.05), rotation: the cloud lies almost flat and turns in its own plane. The screen centre = the camera view.
# Purely visual: no collider, no sound, no messages.
class_name GimmickCloud extends Node2D
const NET_VARS := []         # online: decoration, random on every console
const DIR := "res://assets/gimmicks/cloud/"
var tex: Texture2D = null
var clouds: Array = []          # records {node, x, y, z, vz, f4, rot, spin, alpha, state}
var rng := RandomNumberGenerator.new()
var view := Rect2(0, 0, 640, 360)
var spawned := 0                # respawns requested (tests)
var zoom := 1.0                 # the original's camera zoom (layer 1 never zooms: sprites are divided by it, fix 7); sizes are px of its 1920 x 1080 picture
const UV_INSET := 0.01          # 0x8238bbd8: u, v only 0.01 .. 0.99 of the texture (fix 9)

static func add_to(so: Node, o: Dictionary) -> GimmickCloud:
	var p: Array = o.params
	var c := GimmickCloud.new()
	var t := int(p[0]) if p.size() > 0 else 0
	if t >= 3:
		t = 0
	var path := DIR + "cloud%02d.png" % t
	if ResourceLoader.exists(path):
		c.tex = load(path)
	c.z_index = DrawOrder.BG2   # clouds: layer 1 SRN2D_BG2, behind the stage bg
	so.add_child(c)
	for i in (int(p[1]) if p.size() > 1 else 0):
		c._spawn()
	return c

func _spawn() -> Dictionary:   # 0x8238b5e0 -> 0x8238bd50
	spawned += 1
	var s := rng.randi_range(70, 199)
	var d := s * 0.5 + 1.0
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.flip_v = true   # y-up quad: the picture is drawn upside down (0x8238bbd8, fix 8)
	if tex:
		var ts := tex.get_size()
		sp.region_enabled = true
		sp.region_rect = Rect2(ts * UV_INSET, ts * (1.0 - 2.0 * UV_INSET))   # fix 9
	sp.modulate.a = 0.0
	add_child(sp)
	var rec := {"node": sp, "x": d * rng.randf_range(-1.05, 1.05) * 1.5, "y": d * rng.randf_range(0.25, 0.7), "z": float(s), "vz": float(rng.randi_range(-150, -81)),
		"f4": float(rng.randi_range(100, 299)), "tilt": rng.randf_range(-1.35, -1.15), "roll": rng.randf_range(-0.05, 0.05), "rot": rng.randf_range(-PI, PI), "spin": rng.randf_range(-0.3, 0.3), "alpha": 0.0, "state": 0}
	clouds.append(rec)
	_place(rec)
	return rec

static func visible_test(x: float, y: float, z: float, aspect: float) -> bool:   # 0x8238c0d8
	var d := 1.0 + z * 0.5
	if d <= 0.0:
		return false
	if absf(x) / d > aspect * 1.1:
		return false
	return absf(y) / d <= 1.1

# Size (cloud.md fix 6, perspective layer camera read 2026-11-16 CONFIRMED / eye distance INFERRED-strong): texture px x f4 / (1 + z / 2); the 128 px texture makes the sprite scale f4 / (1 + z / 2).
static func cloud_scale(f4: float, z: float) -> float:
	return f4 / maxf(1.0 + z * 0.5, 0.05)

func _place(rec: Dictionary) -> void:   # perspective divide: ndc = lane xy / (1 + z / 2); pixel = centre + (ndc.x, -ndc.y) x H / 2
	var sp: Sprite2D = rec.node
	var d := maxf(1.0 + float(rec.z) * 0.5, 0.05)
	var stretch := 1.0 / (1.0 - 2.0 * UV_INSET) if tex else 1.0   # inset region stretched over the full quad (fix 9)
	var k := cloud_scale(rec.f4, rec.z) * stretch / zoom   # f4 / (1 + z / 2) (fix 6), zoom-free (fix 7)
	# The corners: Rx(tilt) Ry(roll) Rz(rot) (0x8238c2c8) x f4 (0x8238bee0), y up; here y points down. One call for place, plane and size (50 clouds a frame, M6/01).
	# Left out: the depth of the tilted corners themselves (at most 90 px against the camera distance of one screen height).
	var ca := cos(float(rec.rot))
	var sa := sin(float(rec.rot))
	var cx := cos(float(rec.tilt))
	var sxy := sin(float(rec.tilt)) * sin(float(rec.roll))
	var cy := cos(float(rec.roll))
	sp.transform = Transform2D(Vector2(ca * cy, -(sa * cx + ca * sxy)) * k, Vector2(sa * cy, ca * cx - sa * sxy) * k,
		view.get_center() + Vector2(rec.x / d, -rec.y / d) * (view.size.y * 0.5))
	if sp.modulate.a != rec.alpha:
		sp.modulate.a = rec.alpha

func step(dt: float) -> void:
	for rec in clouds.duplicate():
		rec.z += rec.vz * dt   # 0x8238ba28 (z and w lanes only)
		rec.rot = fposmod(rec.rot + rec.spin * dt, TAU)   # wrapped at 2 pi (0x8238ba28)
		match rec.state:
			0:
				rec.alpha += 2.0 * dt
				if rec.alpha > 1.0:
					rec.alpha = 1.0
					rec.state = 1
			1:
				if not visible_test(rec.x, rec.y, rec.z, view.size.x / view.size.y):
					rec.state = 2
			2:
				rec.alpha -= 5.0 * dt
				if rec.alpha <= 0.0:
					clouds.erase(rec)
					rec.node.queue_free()
					_spawn()
					continue
		_place(rec)

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	var cam := get_viewport().get_camera_2d() if get_viewport() else null
	if cam:
		zoom = cam.zoom.x / PlayerCamera.canvas_k(get_viewport())
		var size := get_viewport_rect().size / cam.zoom
		view = Rect2(cam.get_screen_center_position() - size * 0.5, size)
	step(dt)
