# magnetHook (Magnes anchor points, class 6, vtable 0x821e68e8), docs/gimmicks/magnetHook.md.
# Params = (x, y) pairs, one anchor each; every anchor draws p_com00 anim 0x2f (held until the stage start: play flag vt+0x50 == 0) in layer 2 (Update 0x82398d20: every OPD instance layer 2, depth
# [0x82922968], runtime value unread -> the BG band) and registers a 0x40000000 point collider (shape 0x821e1934) in the room of the OBJECT's own (x, y)
# (0x82398ee8), not of the point. No solid, damage, sound or messages. Shanoa's Magnes and Julius query `points_in_room(room of the player)`.
class_name GimmickMagnetHook extends Node2D
const DIR := "res://assets/fx/common/com00"
const ANIM := 0x2f
var points: Array = []      # world Vector2
var started := false        # stage_start() called: the anim play flag (vt+0x50 == 0) is on
var room := -1              # room id of the object's own (x, y) (StageHit.room_px, 0x823c3150); -1 = unknown (tests / no grid): every query sees the points
var z := DrawOrder.BG_OBJECT - 1   # layer 2 depth [0x82922968] = 20524.287 (read 2026-11-16): in front of the fg tiles, just behind the candles (20589.824)

static func add_to(so: Node, o: Dictionary) -> GimmickMagnetHook:
	var h := GimmickMagnetHook.new()
	var p: Array = o.params
	for i in range(0, p.size() - 1, 2):
		h.points.append(Vector2(int(p[i]), int(p[i + 1])))
	if "hit" in so and so.hit != null:
		h.room = so.hit.room_px(Vector2(int(o.x), int(o.y)))
	so.add_child(h)
	h.add_to_group("magnet_hooks")
	h.build()
	if so.has_method("on_stage_start"):
		so.on_stage_start(h.stage_start)   # Draw 0x82398e00: play flag = vt+0x50 == 0 (the anim holds before the stage start)
	else:
		h.stage_start()                     # a test parent without the hook: started at once
	return h

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50: every point's anim advances from now on
	started = true
	for s in get_children():
		if s is AnimatedSprite2D:
			s.play()

# The anchors a player standing in `r` can query: the collider is a room object of this hook's room, so only players of that room see it (r < 0 or no room: all).
func points_in_room(r: int) -> Array:
	return points if room < 0 or r < 0 or r == room else []

# Every hook point of the stage a player in room `r` can query (the two users, Shanoa's Magnes and Julius).
static func query(tree: SceneTree, r: int) -> Array:
	var out := []
	for h in tree.get_nodes_in_group("magnet_hooks"):
		if h.has_method("points_in_room"):
			out.append_array(h.points_in_room(r))
		elif "points" in h:
			out.append_array(h.points)
	return out

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var sf := OpdLoader.load_object(DIR)
	var mat := OpdLoader.make_material(DIR)
	var n := "a%03d" % ANIM
	for pt in points:
		var s := StepSprite.new()
		s.sprite_frames = sf
		s.material = mat
		s.centered = false
		s.position = pt
		s.z_index = z
		s.z_as_relative = false   # an absolute layer (the host's own z is not added)
		add_child(s)
		s.play(n)
		if not started:
			s.pause()   # play flag = vt+0x50 == 0: hold the first frame until the stage start
		s.offset = sf.get_meta("offsets")[n][0]

# 0x823c3440(x, y): the NEAREST hook point of `pts` (the room's 0x40000000 colliders) by the distance to the shape centre, no distance cap (batch 5 read);
# the caller's own latch test (Shanoa d^2 <= 4096, Julius: inside the weapon box) comes after. null when there is none.
static func nearest(pts: Array, from: Vector2) -> Variant:
	var best = null
	var bd := INF
	for q: Vector2 in pts:
		var d := from.distance_squared_to(q)
		if d < bd:
			bd = d
			best = q
	return best
