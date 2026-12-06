class_name DllPuff extends StepSprite
## A one-shot stage-level effect sprite of a DLL (effect record: OPD `dir_path`, one anim played once, freed when it ends). An enemy-script node (res://enemies/), so
## the co-op world source streams it (NetVisuals._world_made); the client's copy is a plain mirror sprite and never runs this script (docs/CoopSync.md).

## Adds the puff to `host` and starts it. `at` is in `host`'s space.
static func spawn(host: Node, dir_path: String, anim: String, at: Vector2, z: int) -> DllPuff:
	var e := DllPuff.new()
	var fsf := OpdLoader.load_object(dir_path)
	fsf.set_animation_loop(anim, false)
	e.sprite_frames = fsf
	e.material = OpdLoader.make_material(dir_path)
	e.centered = false
	e.position = at
	e.z_index = z
	host.add_child(e)
	e.frame_changed.connect(func() -> void: e.offset = fsf.get_meta("offsets")[e.animation][e.frame])
	e.animation_finished.connect(e.queue_free)
	e.play(anim)
	e.offset = fsf.get_meta("offsets")[anim][0]
	return e
