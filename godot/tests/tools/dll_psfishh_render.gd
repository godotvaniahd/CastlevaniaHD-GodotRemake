# Debug render (not headless): godot --path godot --script res://tests/tools/dll_psfishh_render.gd -- <out prefix>
# DLL_PSfishh (docs/enemies/DLL_PSfishh.md): two fish men (facing right / left, the second with the base piece) on a floor: wait, turn, breath, recover, death (pieces sink, puffs, fade); nothing may be left 5 s after.
extends SceneTree
const DIR := "res://assets/enemies_dlc/04/dll_psfishh/fmhb"
var f := 0
var shot_at := {}
var zs: Array = []
var t := Node2D.new()
var stage := Node2D.new()
var pre := "user://dllfishh"

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: pre = a[0]
	var hit := StageHit.new()
	hit.w = 60
	hit.h = 20
	hit.data.resize(60 * 20 * 2)
	for y in 20:
		for x in 60:
			hit.data[(y * 60 + x) * 2] = 1
	for x in 60:
		hit.set_type(x, 10, 3)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.3, 0.4)
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	bg.z_index = -4000
	root.add_child(bg)
	var fl := ColorRect.new()
	fl.color = Color(0.2, 0.2, 0.15)
	fl.position = Vector2(0, 160)
	fl.size = Vector2(960, 16)
	fl.z_index = -3000
	stage.add_child(fl)
	stage.scale = Vector2(3, 3)
	stage.position = Vector2(0, 20)
	root.add_child(stage)
	stage.add_child(t)
	t.position = Vector2(220, 160)
	for i in 2:
		var z := EnemyDllPSfishh.new()
		z.position = Vector2(100 + 250 * i, 160)
		z.facing = 1 if i == 0 else -1
		z.param = i
		z.hit = hit
		z.is_solid = hit.point
		z.room_at = func(p: Vector2) -> int: return hit.room_at(int(p.x) >> 4, int(p.y) >> 4)
		stage.add_child(z)
		z.setup(DIR, {"stats": StageObjects._dlc_stats("DLL_PSfishh")}, t, i == 1)
		zs.append(z)

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

func _physics_process(_d: float) -> bool:
	f += 1
	for i in 2:   # the muzzle puff (PS3-dll-psfishh-1): one picture 6 frames after each fish's first breath
		if zs[i].muzzle_puffs.size() > 0 and not shot_at.has(i):
			shot_at[i] = f
		if shot_at.has(i) and f == shot_at[i] + 6:
			_snap("muzzle%d" % i)
	match f:
		30: _snap("wait")
		200: _snap("turn")
		330: _snap("breath")
		420: _snap("recover")
		600:
			for e in zs: e.kill()
		620: _snap("dead0")
		660: _snap("dead1")
		1300:
			var left := stage.get_children().filter(func(c): return c is EnemyBase and not c.removed)
			var fx := stage.get_children().filter(func(c): return c is AnimatedSprite2D and not c is EnemyBase)
			print("fish left: ", left.size(), " effects left: ", fx.size(), " shots: ", zs[0].shots_requested + zs[1].shots_requested)
			return true
	return false
