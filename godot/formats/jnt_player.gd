# Plays a .jnt2 joint-skeleton animation (docs/JNT2.md) from tools/jnt2.mjs skeleton.json + the baked OPD frames.
# Mirrors the exe's player (default.xex 0x823d1070 tick, 0x823cffc8 pose solve, 0x823d01a0 draw):
# one Sprite2D per joint, flat (world transforms are solved here, not by a node hierarchy).
#   var p := JntPlayer.new(); p.load_dir("res://assets/enemies/final00"); add_child(p); p.play(2, true)
class_name JntPlayer
extends Node2D

const TICK := 1.0 / 60.0   # durations are 60 Hz ticks (timer += speed * dt * 60, 0x823d10ac)

var sk: Dictionary
var frames: Array
var sprites: Array[Sprite2D] = []
var flip := false          # object facing (obj+0x10 bit0): negates x and angles
var speed := 1.0           # obj+0x60
var base_angle := 0        # obj+0x30, u16 angle units (0x10000 = 360 deg)
var body_scale := 1.0           # obj+0x20 / +0x24 (Menace 2.0, Last.jnt2 Load 0x8229df28): joint lengths and sprites; the attachment points 0x823cf090 multiply by it too
var anim := -1
var step := 0
var loop := true           # caller flag (bit1 of the play request), not in the file
var finished := false
var timer := 0.0

func _init() -> void:
	process_physics_priority = 1000
# per joint state: current/previous local angle (s16) and length (s8), solved world pos/angle
var cur_a: PackedInt32Array
var prev_a: PackedInt32Array
var cur_l: PackedInt32Array
var prev_l: PackedInt32Array
var from_pose := 0
var to_pose := 0
var wx: PackedFloat32Array
var wy: PackedFloat32Array
var wa: PackedInt32Array
# Root motion (0x823d0e48, play flags bit5/6 = 0x62 / 0x60): the pose's anchor joint is pinned at the object x and
# `anchorY` px above the object y, so the object position is the ground contact. Opt-in (the enemy code sets the flags).
var ground_anchor := false
var pin_x := false        # also pin the anchor joint's x on the object x (Menace: no walk, the exe's x pin is exact); default off = root-motion scheme below
var anchor_off := Vector2.ZERO
# Root motion of the pinned joint, node space x summed since the last take_root_dx(): the object moves by the opposite of the anchor joint's
# own per-tick travel (feet planted in the world). Applying it to the object instead of pinning the joint x in the draw keeps the body
# continuous when the anchor switches between the two legs (the old x pin hopped the whole body by the foot spacing, 40..60 px, at each step).
var _root_dx := 0.0
# Joints the enemy code has taken off the skeleton (0x823cf568 detach / 0x823cf638 re-attach): the draw leaves their sprite alone,
# the owner places it (Gurkha Master's thrown hand, joint 24).
var detached := {}
var skel_hidden := {}   # joints whose sprite is replaced by an overlay part (Menace: the exe's skeleton hide bit 2, 0x822a1360): not drawn, no state change

# Joints whose sprite shows another OPD frame (the part the exe draws at that joint instead, Gergoth's leggings off: joint 6 -> frame 0x3d, 14 -> 0x3e).
var frame_override := {}
# Canvas-origin frames (frdm / sedm / thdm: every part's ox, oy already holds its place in the assembled body, as fm68 / ya_skl): the part is
# drawn at its joint's travel since this rest pose (INFERRED, the exe's per-part pivot was not traced). -1 = off (pivot-style frames).
var rest_pose := -1
var rest_x := PackedFloat32Array()
var rest_y := PackedFloat32Array()
var draw_shift := Vector2.ZERO   # canvas-origin frames: where the canvas origin sits against the joint object (sprites only; joint_pos and the attachment points stay raw)
var use_pivot := false   # draw each frame with its OPD pivot (object.json px / py) on the joint point, as the exe's frame draw 0x823d2648 does (frdm.md "Draw")

func load_dir(dir: String) -> void:
	sk = JsonCache.read(dir + "/skeleton.json")
	var obj = JsonCache.read(dir + "/object.json")
	frames = obj.frames.map(func(f: Dictionary) -> Dictionary: return f.duplicate())   # its own list: every entry gets its texture below
	var mats := {}   # palette row -> material: joint table byte +3 (key "prio" in skeleton.json) goes into the sprite's row +0x54 (0x823d01a0); only the Gurkha Master has rows other than 0
	var n: int = sk.joints.size()
	for c in get_children():
		c.queue_free()
	sprites.clear()
	for i in n:
		var s := Sprite2D.new()
		s.centered = false
		var row := int(sk.joints[i].get("prio", 0))
		if not mats.has(row):
			mats[row] = OpdLoader.make_material(dir)
			if row != 0 and mats[row] != null:
				(mats[row] as ShaderMaterial).set_shader_parameter("palette_offset", row)
		s.material = mats[row]
		add_child(s)
		sprites.append(s)
	for k in frames.size():
		frames[k]["tex"] = load(dir + "/" + frames[k].png) if frames[k].png != null else null
	# 0x823d01a0 walks the list backwards, assigning base depth then
	# subtracting 0.001 for each earlier entry. The render queue sorts ascending
	# (0x8261bc20) and draws forward (0x8261ae30): list[0] is BEHIND.
	# Non-positive local ranks preserve that order without lifting enemy parts
	# above objects at the next global depth band.
	var d: Array = sk.draw
	for i in n:
		sprites[i].visible = false
	for k in d.size():
		sprites[int(d[k])].z_index = k - (d.size() - 1)
		sprites[int(d[k])].set_meta("drawn", true)
	cur_a.resize(n); prev_a.resize(n); cur_l.resize(n); prev_l.resize(n); wa.resize(n)
	wx.resize(n); wy.resize(n)
	_set_pose(0)

# Authored relative depth of a joint; use when restoring temporary overlays.
func joint_draw_z(j: int) -> int:
	var order: Array = sk.draw
	var rank := order.find(j)
	return rank - (order.size() - 1) if rank >= 0 else 0

# Lowest z the player assigns to its joints (the rearmost one, draw list[0]); an overlay
# the exe draws at "joint depth - 0.001" goes at min_draw_z() - 1 in the owner's space.
func min_draw_z() -> int:
	return 1 - maxi(sk.draw.size(), 1)

func anim_count() -> int:
	return sk.anims.size()

# 0x823d13f8 (start step, snap): from = steps[start].pose, to = the next step's pose (or steps[0] when it is the only/last step and looping).
# Enables canvas-origin frames: the rest pose is the first pose of anim 0.
func use_canvas_rest() -> void:
	rest_pose = int(sk.anims[0].steps[0].pose)
	var keep_a := cur_a.duplicate(); var keep_l := cur_l.duplicate(); var keep_p := prev_a.duplicate(); var keep_pl := prev_l.duplicate(); var keep_f := from_pose
	_set_pose(rest_pose)
	rest_x = wx.duplicate(); rest_y = wy.duplicate()
	cur_a = keep_a; cur_l = keep_l; prev_a = keep_p; prev_l = keep_pl; from_pose = keep_f
	_solve()

# Request byte +0x78: every request of every jnt enemy writes 0 (blend) except its load's first anim (Gergoth also 4 and 0x16). blend() = such a request;
# the first one ever has no pose to start from and snaps, as the load does.
func blend(i: int, do_loop := true, start_step := 0) -> void:
	play(i, do_loop, start_step, anim < 0)

func play(i: int, do_loop := true, start_step := 0, snap := true) -> void:
	if i < 0 or i >= sk.anims.size():
		return
	anim = i
	loop = do_loop
	step = clampi(start_step, 0, sk.anims[i].steps.size() - 1)
	timer = 0.0
	finished = false
	if snap:
		_set_pose(int(sk.anims[i].steps[step].pose))
	else:
		# 0x823d13f8, request byte +0x78 == 0: retain current local pose
		# and use it as the interpolation origin, rather than snapping all parts.
		from_pose = int(sk.anims[i].steps[step].pose)
		prev_a = cur_a.duplicate()
		prev_l = cur_l.duplicate()
	to_pose = _next_pose()
	_solve()

func _steps() -> Array:
	return sk.anims[anim].steps

func _next_pose() -> int:
	var st := _steps()
	if step == st.size() - 1:
		return int(st[0].pose) if loop else from_pose
	return int(st[step + 1].pose)

# 0x823cff40: snap every joint to a pose (current = previous = pose values)
func _set_pose(p: int) -> void:
	from_pose = p
	var pj: Array = sk.poses[p].joints
	for i in pj.size():
		cur_a[i] = int(pj[i].angle); prev_a[i] = cur_a[i]
		cur_l[i] = int(pj[i].len); prev_l[i] = cur_l[i]
	_solve()

# Advances on the physics step with the clamped dt (like StepSprite / PlayerBodyAnim), after every logic node (priority 1000), so a boss's
# logic reads the pose the last step left; docs/ARCHITECTURE.md "Timing".
func _physics_process(delta: float) -> void:
	# 0x823d1070 adds speed * dt * 60 once per host update. Quantizing
	# into whole tick() calls changes fractional poses and boundary handling.
	tick(minf(delta, Player.DT_MAX))

# 0x823d1070 plus the root motion of the anchor joint (see _root_dx)
func tick(dt := TICK) -> void:
	var before := wx.duplicate() if ground_anchor else wx
	var a := int(sk.poses[from_pose].anchor) if ground_anchor and anim >= 0 else -1   # the planted foot is the one of the pose BEFORE the tick (0x823d0e48): a new foot is pinned where it stands after it
	_tick(dt)
	if ground_anchor:
		if a >= 0 and a < wx.size():
			_root_dx -= (-1.0 if flip else 1.0) * (wx[a] - before[a])
		# 0x823cf748: a new planted foot is pinned at the whole pixel (int) it stands on
		var n := int(sk.poses[from_pose].anchor) if anim >= 0 else -1
		if a >= 0 and n >= 0 and n != a and n < wx.size():
			var owner_node := get_parent() as Node2D   # enemies stand at world positions
			var foot := position.x + (owner_node.position.x if owner_node != null else 0.0) + _root_dx + (-wx[n] if flip else wx[n])
			_root_dx += float(int(foot)) - foot

# Root motion since the last call (node space x), cleared by the call.
func take_root_dx() -> float:
	var d := _root_dx
	_root_dx = 0.0
	return d

func _tick(dt := TICK) -> void:
	if anim < 0:
		return
	if finished or speed * dt == 0.0:
		_solve()   # 0x823d0e48 still solves a held/paused pose
		return
	var st := _steps()
	var dur := float(st[step].dur)
	timer += speed * dt * 60.0
	if timer >= dur:
		timer -= dur
		step += 1
		_set_pose(to_pose)
		if step == st.size():
			step = 0
		if step == st.size() - 1 and not loop:
			finished = true   # 0x48 |= 2: holds the last pose
			_draw_sprites()
			return
		to_pose = _next_pose()
		_draw_sprites()
		return
	var b := blended()
	cur_a = b[0]; cur_l = b[1]
	_solve()

# [angles, lengths] of the current step at `timer`: prev_a / prev_l eased towards to_pose. Also used online to leave a derivable pose out of a snapshot.
func blended() -> Array:
	var st := _steps()
	var t := clampf(timer / float(st[step].dur), 0.0, 1.0)
	match int(st[step].ease):
		1: t = sin(t * PI / 2)                 # ease out
		2: t = 1.0 - sin(t * PI / 2 + PI / 2)  # ease in
		3: t = (1.0 - sin(t * PI + PI / 2)) * 0.5  # ease in-out
	var a := cur_a.duplicate(); var l := cur_l.duplicate()
	var tj: Array = sk.poses[to_pose].joints
	for i in tj.size():
		var da := wrapi(int(tj[i].angle) - prev_a[i], -32768, 32768)   # (short) difference: shortest way round
		a[i] = int(da * t + prev_a[i])
		l[i] = int((int(tj[i].len) - prev_l[i]) * t + prev_l[i])
	return [a, l]

# [angles, lengths] of a pose table entry (what _set_pose writes).
func pose_values(p: int) -> Array:
	var a := cur_a.duplicate(); var l := cur_l.duplicate()
	var pj: Array = sk.poses[p].joints
	for i in pj.size():
		a[i] = int(pj[i].angle); l[i] = int(pj[i].len)
	return [a, l]

# 0x823cffc8: parents come before children in the table
func _solve() -> void:
	var js: Array = sk.joints
	for i in js.size():
		var j = js[i]
		var p := int(j.parent)
		if p < 0:
			wx[i] = float(sk.header.rootX); wy[i] = float(sk.header.rootY)
			wa[i] = (cur_a[i] + base_angle) & 0xffff
		else:
			var dir := float(((int(j.quarter) << 14) + wa[p]) & 0xffff) * TAU / 65536.0
			wx[i] = wx[p] + cos(dir) * cur_l[i] * body_scale
			wy[i] = wy[p] + sin(dir) * cur_l[i] * body_scale
			wa[i] = (cur_a[i] + (wa[p] if j.inheritAngle else base_angle)) & 0xffff
	_anchor()
	_draw_sprites()

# 0x823d0e48: anchor joint of the from-pose to y = -anchorY (x is root motion, see tick()); the offset moves every sprite and joint point.
func _anchor() -> void:
	if not ground_anchor:
		return
	var pose: Dictionary = sk.poses[from_pose]
	var a := int(pose.anchor)
	if a < 0 or a >= wx.size():
		return   # no anchor: the object keeps its last placement (0x823d0e48)
	anchor_off = Vector2(0.0, -float(pose.anchorY) * body_scale - wy[a])
	if pin_x:   # play flag bit 5 kept literally (0x823d0e48: +0x3c = +0x18 - anchor.x): the anchor joint stands on the object x
		anchor_off.x = wx[a] if flip else -wx[a]

# joint position in node space (facing applied, anchor offset included)
func joint_pos(j: int) -> Vector2:
	return Vector2(-wx[j] if flip else wx[j], wy[j]) + anchor_off

# Shared pts8 hit-region decoder 0x823cf090. Bytes 3/4 are width/height;
# flip bits belong to the joint table, not to either extent byte.
# The angle is the joint's OWN pose angle (joint record +0x10, `lhz` at 0x823cf230), not the solved one (+0xc: parents added, negated when the facing flips);
# a flip only reverses x. Until 2026-12-25 the solved angle was used: every box of a joint enemy facing its flipped side sat mirrored about its joint.
# Detached parts supply their own point/rotation and only the vertical flip.
func attachment_box(r: Array, origin := Vector2.ZERO, detached_point: Variant = null, detached_angle := 0.0, detached_flip_y := false) -> Rect2:
	var j := int(r[5])
	var offset := float((int(r[0]) << 8) | int(r[1])) * TAU / 65536.0
	var point := origin + joint_pos(j)
	var angle := float(cur_a[j]) * TAU / 65536.0 + offset
	var jf: Dictionary = sk.joints[j]
	var sx := -1.0 if flip != bool(jf.get("flipX", false)) else 1.0
	var sy := -1.0 if bool(jf.get("flipY", false)) else 1.0
	if detached_point != null:
		point = detached_point
		angle = detached_angle + offset
		sx = 1.0
		sy = -1.0 if detached_flip_y else 1.0
	var distance := float(r[2]) * body_scale
	var center := point + Vector2(sx * cos(angle), sy * sin(angle)) * distance
	var half := Vector2(float(int(r[3]) >> 1), float(int(r[4]) >> 1)) * body_scale
	return Rect2(center - half, half * 2.0)

# Hide / show the skeleton sprite of joint j (an overlay part draws it instead).
func set_hidden(j: int, on: bool) -> void:
	if on == skel_hidden.has(j):
		return
	if on:
		skel_hidden[j] = true
		if j < sprites.size():
			sprites[j].visible = false
	else:
		skel_hidden.erase(j)
		_draw_sprites()

# Place a sprite part (a child of this node) the way joint j's own sprite is placed (0x823d01a0: position = joint point, rotation = the joint angle,
# the same facing flips) but showing `frame`; extra_rot is added to the rotation in the joint's turning sense (the exe's part rotation = -angle - extra).
func place_overlay(s: Sprite2D, j: int, frame: int, extra_rot := 0.0) -> void:
	if wx.is_empty() or frame < 0 or frame >= frames.size() or frames[frame].tex == null:
		s.visible = false
		return
	var js: Array = sk.joints
	var f = frames[frame]
	var hf := flip != bool(js[j].flipX)
	var vf := bool(js[j].flipY)
	s.texture = f.tex
	s.flip_h = hf
	s.flip_v = vf
	var ox := float(f.ox) - (float(f.get("px", 0)) if use_pivot else 0.0)
	var oy := float(f.oy) - (float(f.get("py", 0)) if use_pivot else 0.0)
	s.offset = Vector2(-ox - f.w if hf else ox, -oy - f.h if vf else oy)
	var a := float(wa[j]) * TAU / 65536.0
	var rx: float = wx[j] - (rest_x[j] if rest_x.size() > j else 0.0)
	var ry: float = wy[j] - (rest_y[j] if rest_y.size() > j else 0.0)
	s.position = _draw_point(rx, ry)
	s.rotation = (-a - extra_rot) if flip else (a + extra_rot)
	s.scale = Vector2(body_scale, body_scale)

## Truncate the final world point, including the fractional skeleton origin.
## Keep the solved joints at full precision for attachments and collisions.
func _draw_point(rx: float, ry: float) -> Vector2:
	var local: Vector2 = Vector2(-rx if flip else rx, ry) + anchor_off + draw_shift
	var world: Vector2 = to_global(local)
	return to_local(Vector2(int(world.x), int(world.y)))

# 0x823d01a0
func _draw_sprites() -> void:
	if wx.is_empty():
		return
	var js: Array = sk.joints
	var pj: Array = sk.poses[from_pose].joints
	for i in js.size():
		if detached.has(i):
			continue
		var s := sprites[i]
		if skel_hidden.has(i):
			s.visible = false
			continue
		var fr := int(pj[i].frame)
		if fr < 0:
			fr = int(js[i].frame)
		if frame_override.has(i):
			fr = int(frame_override[i])
		if fr < 0 or fr >= frames.size() or frames[fr].tex == null or not s.has_meta("drawn"):
			s.visible = false
			continue
		var f = frames[fr]
		var hf := flip != bool(js[i].flipX)
		var vf := bool(js[i].flipY)
		s.visible = true
		s.texture = f.tex
		s.flip_h = hf
		s.flip_v = vf
		var ox := float(f.ox) - (float(f.get("px", 0)) if use_pivot else 0.0)   # part x - pivot x (0x823d46c8)
		var oy := float(f.oy) - (float(f.get("py", 0)) if use_pivot else 0.0)
		s.offset = Vector2(-ox - f.w if hf else ox, -oy - f.h if vf else oy)
		var a := float(wa[i]) * TAU / 65536.0
		var rx: float = wx[i] - (rest_x[i] if rest_x.size() > i else 0.0)
		var ry: float = wy[i] - (rest_y[i] if rest_y.size() > i else 0.0)
		s.position = _draw_point(rx, ry)
		s.rotation = -a if flip else a
		s.scale = Vector2(body_scale, body_scale)

# ---- online replication (EnemyBase.net_skeleton): the play state of a puppet's skeleton. The host's AI calls play() / sets flip, speed and the
# visibility; a puppet runs none of it, so it takes this state and ticks on by itself until the next differing snapshot.
const NET_STATE_SIZE := 9
func net_state() -> Array:
	return [anim, loop, step, timer, speed, flip, visible, finished, frame_override]

func net_apply(a: Array) -> void:
	if a.size() < NET_STATE_SIZE or int(a[0]) < 0:
		return
	var an := int(a[0])
	var st := int(a[2])
	if an != anim or bool(a[1]) != loop or st != step or bool(a[7]) != finished:
		play(an, bool(a[1]), st)
		finished = bool(a[7])
		if finished:
			_draw_sprites()
	if absf(float(a[3]) - timer) > 2.0 * maxf(speed, 1.0):
		timer = float(a[3])
	speed = float(a[4])
	flip = bool(a[5])
	visible = bool(a[6])
	frame_override = a[8]
	_draw_sprites()
