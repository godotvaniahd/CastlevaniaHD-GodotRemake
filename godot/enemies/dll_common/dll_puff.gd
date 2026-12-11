class_name DllPuff extends StepSprite
## A one-shot stage-level effect sprite of a DLL (effect record: OPD `dir_path`, one anim played once, freed when it ends). An enemy-script node (res://enemies/), so
## the co-op world source streams it (NetVisuals._world_made); the client's copy is a plain mirror sprite and never runs this script (docs/CoopSync.md).

var vel := Vector2.ZERO   # effect record +0x1c velocity (px/s); the base update 0x822285a8 does pos += v dt

## Adds the puff to `host` and starts it. `at` is in `host`'s space. `vel` = the record's velocity; `use_pivot` = the OPD frames are placed about their pivot
## (the owner's own OPD, loaded with the pivot).
static func spawn(host: Node, dir_path: String, anim: String, at: Vector2, z: int, v := Vector2.ZERO, use_pivot := false) -> DllPuff:
	var e := DllPuff.new()
	e.vel = v
	var fsf := OpdLoader.load_object(dir_path, use_pivot)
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

func _physics_process(dt: float) -> void:
	position += vel * dt
	super(dt)
