# The exe's "Captured" texture (object [0x8291da34], render order 0x68; docs/enemies/imp.md "Optcam capture point"): one copy of the screen per frame, taken after the stage
# background layers 0..2 and before layer 3, so it never holds players, enemies, shots or effects. Every shader that reads hint_screen_texture (optcam, Soul Steal,
# the Summon Spirit ripple) samples it: after a BackBufferCopy, Godot makes no further copy of its own. One node per viewport, which frees itself when nobody asks for it any more.
class_name StageCapture extends BackBufferCopy

const Z := (DrawOrder.BG_OBJECT + DrawOrder.ENEMY_BACK) / 2   # behind the first character band, in front of the BG objects
const KEEP := 0.1     # s without a request until it goes
const META := "stage_capture"
var idle := 0.0

## Called every frame by a node whose material samples the capture.
static func request(user: Node) -> void:
	if user == null or not user.is_inside_tree():
		return
	var vp := user.get_viewport()
	var c: Variant = vp.get_meta(META) if vp.has_meta(META) else null
	if not is_instance_valid(c) or c.is_queued_for_deletion():
		c = StageCapture.new()
		vp.set_meta(META, c)
		vp.add_child.call_deferred(c)
	c.idle = 0.0

func _init() -> void:
	name = "StageCapture"
	copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	z_as_relative = false
	z_index = Z
	process_mode = Node.PROCESS_MODE_ALWAYS

func _process(dt: float) -> void:
	idle += dt
	if idle > KEEP:
		queue_free()
