## Wrecking Ball (row 10, global id 1561; ctor 0x825764a0, update 0x82576ac8, JONATHAN.md 4 "The other eleven objects"): the held (item type 1)
## subweapon. A ball 72 px from a pivot at the cast point + (-4 x facing, -26), the pivot follows the thrower's body; the angle starts at
## 0 (pi facing left) and turns 2pi x 1.4 rad/s (clockwise on screen facing right). Always hurting, no tile response, sound 0x19 every
## 0.7 s. Gone when the hold ends (`release`, base vt+0x5c -> +0x16d): the thrower keeps pose 0xde until B is up and 0.7 s passed.
## The ball lies at pivot + 72 (cos, sin) (CONFIRMED, wrecking-ball.md); the 24 chain links (frame 20) are drawn as plain sprites between
## pivot and ball; the sprite scale 1 + b / 16 is set in the draw (CONFIRMED; box not scaled).
class_name BelmontWreckingBall extends BelmontShot

const PIVOT := Vector2(-4, -26)
const RADIUS := 72.0         ## +0x178
const TURN := TAU * 1.4      ## 0x8292f834
const LINKS := 24            ## +0x170
const SOUND_EVERY := 0.7

var pivot := Vector2.ZERO
var a := 0.0                 ## +0x17c
var sound_t := 1.0           ## +0x174 starts at 1 (0x82576528): the first whoosh comes with the first update
var released := false
var follow: Callable = Callable()   ## () -> Vector2 cast point of the thrower (pre-step 0x825769b8)
var _links: Array = []

func place(cast: Vector2) -> void:
	pivot = cast + Vector2(PIVOT.x * dir, PIVOT.y)
	a = 0.0 if dir > 0 else PI
	position = pivot + Vector2(RADIUS * cos(a) - 25.0 * dir * sin(a), RADIUS * 2.0 / 3.0 * sin(a) - 25.0 * dir * cos(a))

func _start() -> void:
	set_frame("uy02", 5 if b == 8 else 4)
	art_scale = 1.0 + float(b) / 16.0
	var o := opd("uy02")
	if not o.is_empty() and o.frames.size() > 20:
		var f: Dictionary = o.frames[20]
		for i in LINKS:
			var l := Sprite2D.new()
			l.texture = OpdLoader.held(UY + "uy02/" + f.png)
			l.material = OpdLoader.make_material(UY + "uy02")
			l.top_level = true
			l.z_index = z_index
			add_child(l)
			_links.append(l)
	_place_links()

func release() -> void:
	released = true

func _update(dt: float) -> void:
	if released:
		remove()
		return
	if had_follow and not follow.is_valid():   # C6: the thrower (cast host) was removed: the hold is over
		remove()
		return
	if follow.is_valid():
		had_follow = true
		var c: Vector2 = follow.call()
		pivot = c + Vector2(PIVOT.x * dir, PIVOT.y)   # WB-P1: the pivot follows the thrower in x and y
	a += TURN * dir * dt
	phase = fposmod(phase + TURN * dir * dt, TAU)
	var tri := (phase if phase <= PI / 2.0 else (PI - phase if phase <= 3.0 * PI / 2.0 else phase - TAU)) / (PI / 2.0)
	depth = 2500.0 * tri * float(dir)
	art_scale = 1.0 + float(b) / 16.0 + 0.4 * tri * float(dir)   # WB-D1
	z_index = DrawOrder.WEAPON if depth > 0.0 else -1   # a larger depth is nearer the camera: in front of the player for half a turn, behind for the rest
	position = pivot + Vector2(RADIUS * cos(a) - 25.0 * dir * sin(a), RADIUS * 2.0 / 3.0 * sin(a) - 25.0 * dir * cos(a))   # WB-M1
	sound_t += dt
	if sound_t > SOUND_EVERY:
		sound_t = 0.0
		Player.attack_se(self, 0x19, position)   # SE_SW_MORNINGSTAR
	_place_links()

func _place_links() -> void:
	var step := (pivot - position) / float(LINKS)   # WB-L1: link i at ball + i x step (link 0 on the ball)
	for i in _links.size():
		_links[i].global_position = position + step * float(i)
		_links[i].visible = not (i <= 4 and absf(depth) <= 0.3)
		_links[i].z_index = z_index if i > 0 else DrawOrder.WEAPON
	if _links.is_empty() or dead:
		return
	if ribbon == null:   # WB-R2: motion blur of the outer half of the chain (class 0x82234d08)
		ribbon = EdgeRibbon.make(get_parent(), 0.9, [0x88ccffcc, 0xddeeff00, 0x88ccff88, 0xddeeff00], 0.05, 0.2)
	elif not is_instance_valid(ribbon) or ribbon.is_queued_for_deletion():
		return
	ribbon.z_index = z_index
	ribbon.add(position, position + step * 12.0)

var had_follow := false
var phase := 0.0   # depth phase B (+0x184)
var depth := 0.0   # D (+0x188)
var ribbon: EdgeRibbon = null
