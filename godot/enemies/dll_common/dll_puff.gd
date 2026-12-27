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

## A DLL's 100-byte effect record {type 0 / 1, kind, position, blend [14] = 1, palette row [15]} (host wrappers 0x822592e8 for an enemy, 0x82494de0 for a shot): a p_com00 anim from the
## fixed table of the type's ctor (0x8222d4d0 / 0x8222d5f8), no random pick; blend 1 = ADDITIVE in every one of them but the Killer Fish's death puffs (0, `FxSprite.spawn`); the colour field [9] is not used for
## types 0..4. The record carries its depth and layer (+0x40 / +0x44); every enemy gives its own part 0's (vt+0x3d0 / 0x3d4), so callers pass their own z. Its colour, flip and life are the defaults. An enemy-script node, so the co-op copies get it too.
const RECORD_ANIMS := [[0, 1, 2, 3, 4, 5, 10, 11], [6, 7, 8, 9]]

static func record(host: Node, type: int, kind: int, at: Vector2, palette_row := 0, z := DrawOrder.ENEMY) -> DllPuff:
	if host == null:
		return null
	var e := spawn(host, FxSprite.DIR, "a%03d" % RECORD_ANIMS[type][kind], at, z, Vector2.ZERO, true)
	e.material = FxSprite.spark_material(palette_row)
	return e

func _physics_process(dt: float) -> void:
	position += vel * dt
	super(dt)
