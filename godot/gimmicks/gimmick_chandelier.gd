# chandelier (vtable 0x821e5f08, create 0x82389d80, ctor 0x82389dd8, Init 0x82389fa0, region slot 0x8238a078, tilt step 0x8238a1a8, Update 0x8238a2a0, Draw 0x8238a358,
# message handler 0x8238a460, quad rebuild 0x8238ab78, weigh 0x8238a868, carry-down 0x8238a598), docs/gimmicks/chandelier.md. Exe 0.0.2.4, CONFIRMED unless tagged.
# A 128 x 16 one-way slab (room-object kind 1) whose top edge runs through (x, y), tilted by `angle` (> 0 lowers the left end). Riders are weighed: weight += |contact - (x, y)| / 64
# on the side of the contact (left when dx < 0); w = clamp(left - right, -1, 1); target = w x 4 deg; the angle turns at 8 deg/s. Riders on the side that goes down are carried
# by d x |sin new - sin old|; a landing plays SE 0x117 (0x116 "higher"). Draw: p_chand0 frame p0 rotated by the angle about (x, y), layer 3 depth 20000 (in front of the players).
# set.dat: p0 = draw frame. Not breakable (rule 9: no region), does not hurt, no online slot.
# Riders = the players standing on the surface: the exe's riders are the bodies that send the room-object contact 0x204, and only the local players do (the player move step
# 0x82457b80: point (x, feet + 1), weight 1, word = the DLL state; enemies never, STAGES.md "Room-object contact 0x204", CONFIRMED 2026-11-15). The clink (0x8238a460): each player's
# last word (0 when it is not on the slab this frame); when the word changes and is 0x11..0x15 (the landing states) it plays 0x116 for 0x13 (hard / knock-back landing), else 0x117,
# at the contact point; walking on (states 2 / 3) is silent. The rising side is the player's whole-pixel step-up (PLAYER_PHYSICS step 4, fix 9).
class_name GimmickChandelier extends StageMover
const DIR := "res://assets/gimmicks/chand"
const HALF := 64.0               # 0x821f8af0
const THICK := 16.0              # 0x821f89f0
const MAX_TILT := 0.0698132      # 4 deg
const TURN := 0.139626           # 8 deg/s (0x828f7708)
const WEIGHT_UNIT := 0.015625    # 0x821df710 = 1 / 64
const SE_HIGHER := 0x116         # SE_GM_CHANDELIER_HIGHER
const SE_NORMAL := 0x117         # SE_GM_CHANDELIER_NORMAL

var angle := 0.0                 # +0xf8
var left := 0.0                  # +0xfc
var right := 0.0                 # +0x100
var frame := 0                   # +0xf4
var harmful := false
var dead := false
var spr: Sprite2D = null
var riders: Array = []           # this frame's riders (players)
var was_riding := {}             # player -> the last contact word (DLL state, Player.exe_state)
var sounds: Array = []
var landings := 0

static func add_to(so: Node, o: Dictionary) -> GimmickChandelier:
	var c := GimmickChandelier.new()
	c.position = Vector2(int(o.x), int(o.y))
	c.frame = int(o.params[0]) & 0xffff if o.params.size() > 0 else 0
	c.solid = false   # kind 1: one-way
	c.z_index = DrawOrder.layer_depth(3, 20000.0)
	c.build()
	so.add_child(c)
	if so.hit:
		so.hit.movers.append(c)
	so.movers.append(c)
	return c

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var f: Dictionary = data.frames[mini(frame, data.frames.size() - 1)]
	spr = Sprite2D.new()
	spr.centered = false
	spr.texture = load(DIR + "/" + f.png)
	spr.material = OpdLoader.make_material(DIR)
	spr.position = Vector2(f.ox, f.oy)
	add_child(spr)

# quad (0x8238ab78): P0 = (x - 64 c, y + 64 s), P3 = (x + 64 c, y - 64 s), P1 = P0 + (16 s, 16 c), P2 = P3 + (16 s, 16 c)
func quad() -> PackedVector2Array:
	var c := cos(angle)
	var s := sin(angle)
	var p0 := position + Vector2(-HALF * c, HALF * s)
	var p3 := position + Vector2(HALF * c, -HALF * s)
	var d := Vector2(THICK * s, THICK * c)
	return PackedVector2Array([p0, p3, p3 + d, p0 + d])

func rect() -> Rect2:   # AABB of the quad (the top edge test is oneway_y)
	var q := quad()
	var r := Rect2(q[0], Vector2.ZERO)
	for i in range(1, 4):
		r = r.expand(q[i])
	return r

# top edge row at world px: y - (px - x) tan(a); -1 outside the slab
func oneway_y(px: int) -> int:
	var dx := float(px) - position.x
	if absf(dx) > HALF * cos(angle):
		return -1
	return int(floor(position.y - dx * tan(angle)))

func surface_at(fx: float) -> float:
	return position.y - (fx - position.x) * tan(angle)

func _riding(p) -> bool:
	if not ("fx" in p) or not p.on_ground or p.dead:
		return false
	return absf(p.fx - position.x) <= HALF * cos(angle) + 3.0 and absf(p.fy - surface_at(p.fx)) < 1.5

func update(dt: float, players: Array) -> void:   # called by StageObjects each frame
	riders = players.filter(_riding)
	weigh()
	tilt_step(dt)

# weigh 0x8238a868: contacts = the riders' feet
func weigh() -> void:
	left = 0.0
	right = 0.0
	var now := {}
	for p in riders:
		var pt := Vector2(p.fx, p.fy + 1.0)   # contact point (x, feet + 1), 0x82457b80
		var w := pt.distance_to(position) * WEIGHT_UNIT
		if pt.x - position.x < 0.0:
			left += w
		else:
			right += w
		var word: int = int(p.get("exe_state")) if p.get("exe_state") != null else 0   # contact word +0x24 = the DLL state (vt+0x3c0)
		now[p] = word
		if word != int(was_riding.get(p, 0)) and word >= 0x11 and word <= 0x15:   # changed and a landing state
			var cue := SE_HIGHER if word == 0x13 else SE_NORMAL
			landings += 1
			sounds.append(cue)
			SePlayer.play(cue, pt)
	was_riding = now

# tilt step 0x8238a1a8
func tilt_step(dt: float) -> void:
	var w := clampf(left - right, -1.0, 1.0)
	var target := w * MAX_TILT
	var old := angle
	var step := TURN * dt
	if absf(target - angle) <= step:
		angle = target
	elif target > angle:
		angle += step
	else:
		angle -= step
	if angle == old:
		return
	rotation = -angle
	for p in riders:   # carry-down 0x8238a598 for the side that goes down; the rising side is lifted in whole pixels until its bottom row is above the slab top (the player's step-up)
		var dx: float = p.fx - position.x
		var down := (dx < 0.0 and angle > old) or (dx >= 0.0 and angle < old)
		if down:
			var d := Vector2(p.fx, p.fy).distance_to(position)
			p.fy += d * absf(sin(angle) - sin(old))
		else:
			while int(p.fy) - 1 >= surface_at(p.fx):   # bottom row at or below the slab top: step up one pixel (fraction of fy kept)
				p.fy -= 1.0
		p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))
