## Bible (row 5, global id 1556; ctor 0x8250e3b0, update 0x8250e818, JONATHAN.md 4 "The other eleven objects"). An outward spiral: speed
## 100 px/s, heading turning 2.3 pi rad/s (y down: forward, then down, back, up); a phase turning at the same rate wraps every 3pi/2, and in
## the part past pi/2 the speed grows 300 px/s^2. After 5 + int((b + 1) / 3) phases it fades over 0.5 s (no hit) and is gone. No tile or
## enemy response: it passes walls and pierces. Sound 0x17 at the start.
## The sound loops until the Bible ends (handle +0x18c); flying pages: BiblePages.
class_name BelmontBible extends BelmontShot

const SPAWN := Vector2(15, -20)
const SPEED0 := 100.0
const TURN := 7.22566        ## 0x82900824 (2.3 pi)
const GROW := 300.0

var speed := SPEED0          ## +0x180
var heading := 0.0           ## +0x178
var phase := 0.0             ## +0x17c
var phases := 0              ## +0x188
var fade_t := 0.0

static func phase_count(lb: int) -> int:
	return int((lb + 1) / 3) + 5

func _start() -> void:
	set_frame("uy00", 14 if b == 8 else 13)
	vel = Vector2(SPEED0 * dir, 0.0)
	se = Player.attack_loop(self, 0x17, position)   # M-B1: SE_SW_BIBLE loops until the fade end (handle +0x18c)
	z_index = DrawOrder.FRONT   # BI-L1: layer 5, depth 30000 (0x8250e740); its ghosts and pages at 25000 = behind it
	if get_parent() != null:   # BI-A1: afterimage (life 0.3, scale0 1.0, interval 0.02) of the Bible frame
		trail_a = AfterimageTrail.new()
		trail_a.z_index = DrawOrder.FRONT - 1
		trail_a.set_frame_source(spr.texture, spr.position, spr.flip_h, false)
		trail_a.material = spr.material
		trail_a.start(0.3, 1.0, 0.02)
		get_parent().add_child.call_deferred(trail_a)
		pages = BiblePages.new()   # BI-P1: the flying pages (effect 2)
		pages.z_index = DrawOrder.FRONT - 1
		pages.big = b == 8   # level 9: the quad is doubled (+0x43)
		get_parent().add_child.call_deferred(pages)

func _update(dt: float) -> void:
	phase += TURN * dt
	heading += TURN * dt
	if phase > PI / 2.0:
		speed += GROW * dt
		if phase > 1.5 * PI:
			phase = 0.0
			phases += 1
	vel = Vector2(speed * cos(heading) * dir, speed * sin(heading))
	if pages != null and is_instance_valid(pages) and not fading_out and phases < phase_count(b):
		pages.feed(heading, global_position, int(dir))   # feed `0x8250eee8` every update until the end flag
	if trail_a != null and is_instance_valid(trail_a) and not fading_out:
		trail_a.record_frame(global_position, rotation)
	if phases >= phase_count(b):
		harmful = false
		fade_t += dt
		fade(fade_t, 510.0)
		if fade_t > 0.5:
			if pages != null and is_instance_valid(pages):
				pages.finish()
			if not fading_out:   # the sound stops and the afterimage stops spawning; the object goes once the last ghost has expired
				fading_out = true
				Player.attack_loop_stop(se)
				spr.visible = false
				vel = Vector2.ZERO
				if trail_a != null and is_instance_valid(trail_a):
					trail_a.stop()
			if trail_a == null or not is_instance_valid(trail_a) or trail_a.samples.is_empty():
				remove()

var se: AudioStreamPlayer2D = null
var trail_a: AfterimageTrail = null
var pages: BiblePages = null
var fading_out := false

func remove() -> void:
	Player.attack_loop_stop(se)
	if pages != null and is_instance_valid(pages):
		pages.finish()   # the effect ends when its last page is dead
	if trail_a != null and is_instance_valid(trail_a):
		trail_a.stop()
		trail_a.queue_free()   # the dtor of the exe clears the afterimage too; the ghosts of a normal end are waited for above
	super.remove()

func _exit_tree() -> void:   # a loop voice must not outlive its owner (audit 2026-11-28)
	Player.attack_loop_stop(se)
