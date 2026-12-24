# warpFrame (00_05 x13, 00_09 x1; create 0x823ab558, vtable 0x821e7838, Init 0x823ab808, prompt slot 0x823aba00, warp sequence 0x823abb58, message handler 0x823ad3a8;
# docs/gimmicks/warpFrame.md "RE" + "RE pass 2"). A painting that swallows a player and puts them out at (p2, p3). Always the child of a `light`, which places it (0x206 {point}) and
# says whether it is active (0x20a byte: active = (index == byte)).
# - Init: index = (p1 != 0), destination = (p2, p3), range = p4; the frame point comes from the light, the floor = snapFloor(point, 0x80).
# - Prompt (state 1): active, not busy, the LOCAL player in range (same room as the frame, standing, |dx| <= p4, floor - 64 <= y <= floor, helper 0x823ad9f0) -> "Enter painting"
#   (text 0xc001b), RT answers with 0x209 -> busy, user = the player.
# - Sequence (state +0x140): 1 idle: busy + capturable -> the player is captured, walk toward the frame, camera focus on the frame (0.5 s, mode 1 = 2x) -> 2; 2: 0.5 s -> 3;
#   3: walk to the frame x (|dx| <= 2 or 2.0 s) -> 4; 4: |dy| <= 2 (or 2.0 s), the player enters the swallow state, the sprite copy + path set up (0x823ad498) -> 5; 5: 0.6 s (the copy fades
#   (1 - 2.5 t) over 0.4 s), then voice 0x51 (21 %) / 0x50 -> 6; 6 / 7: one clock t, dt x 0.15 for t >= 0.8 in state 6 and t <= 1.0 in state 7; 6 until 0.9 (sprite along the spline frame -> mid,
#   camera zoom 2 - 0.8 sin(phase)), 7 until 1.8 (mid -> destination), SE 0x1a -> 8; 8: 0.6 s, the player is put out at the destination -> 9; 9: 0.5 s camera return -> 10; 10: 1.0 s fade -> 1.
# Frame (+0xec) and destination (+0xf4) parts = the decoded wpicture.model mesh (tools/model2json.mjs -> wpicture.json: 214 vertices, 144 triangles) drawn orthographically as
# textured 2D triangles (x right, y up -> screen y down, z ignored); px per model unit = 360 x 1.08 (read, pass 3 fix 10).
# Pass 3 (fix 10-15): frame 62.8 x 79.6 px, parabola path, spin 20.944 rad/s + SE 0x13e per turn, sprite y-axis turn + depth scale, frame pick, flying frame part +0xf0, destination fade.
# INFERRED / NOT BUILT (docs "Open"): the spin latch order, the sprite pivot of the turn, the colour lanes of the parts
# and the online view of a warp.
class_name GimmickWarpFrame extends Node2D

const NET_VARS := ["active"]       # online: only the lamp's side is shared; the warp sequence is this console's own player's (StageObjects.gimmick_vars)
const SE_ARRIVE := 0x1a
const WALK_T := 2.0
const PROMPT := "Enter painting"   # text 0xc001b = cat 12 idx 27 = global 1137
const TEX := "res://assets/gimmicks_arc/wpicture/wpicture00.png"
const FOCUS_MODE := 1              # 0x82596ee8(0.5, frame point, 1): mode 1 (2x)
const SLOW := 0.15                 # 0x821c448c
const SPD0 := 2.9088821            # +0x184 start (0x821dfcc8), +0x188 (0x821dfccc) = 0.58177644, +0x18c accel (0x821dfcd0) = -2.5856731
const SPD1 := 0.58177644
const ACC0 := -2.5856731
const PX_UNIT := 388.8              # px per model unit: 360 (1 unit = 360 px at zoom 1, 0x82475180) x the part scale 1.08 (pass 3, fix 10)
const FRAME_SIZE := Vector2(62.8, 79.6)   # the frame on screen: 0.1616 x 0.2048 units x 388.8 (the 2D stand-in uses it; the mesh is scaled by PX_UNIT)
const MODEL := "res://assets/gimmicks_arc/wpicture/wpicture.json"
static var _mesh: ArrayMesh = null

var index := 0                   # +0x144
var dest := Vector2.ZERO         # +0x164 / +0x168
var range_px := 30.0             # +0x194
var frame_pt := Vector2.ZERO     # +0x148 / +0x14c (0 until the light's 0x206)
var floor_pt := Vector2.ZERO     # +0x198
var active := false              # +0x190
var busy := false                # +0x191
var state := 1                   # +0x140 (0 -> 1 at once)
var t := 0.0
var user: Node2D = null          # +0x100
var players: Array = []
var so: Node = null
var warps := 0
var use_pressed: Callable = Callable()
var prompt: ActionPrompt = null
var _saved_script := false
# swallow effect
var phase := 0.0                 # +0x180
var spd := 0.0                   # +0x184
var spd1 := 0.0                  # +0x188
var acc := 0.0                   # +0x18c
var mid := Vector2.ZERO          # +0x16c / +0x170 (the middle point of the sprite path, 0x823ad498)
var spr_pos := Vector2.ZERO      # +0x150 / +0x154
var voice_alt := false           # +0x13e: rand(0, 100) < 21 picked at state 4
var fade := 0.0                  # +0x138
var show_dest := false           # +0x13c
var cam_zoom := 1.0              # +0x128 (saved zoom)
var cam_fit := false             # +0x12c (camera +0x10)
var cam_mode := 0
var swallowed: Node2D = null     # the copy of the player's body sprite (+0xf8)
var tex: Texture2D = null
var _frame_draw: Node2D = null
var _dest_draw: Node2D = null
var _saved_pos := Vector2.ZERO

# The wpicture.model mesh (bottom-centre anchored, y flipped to screen), built once; null when the JSON is not baked (the 2D stand-in then draws).
static func model_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	if not FileAccess.file_exists(MODEL):
		return null
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MODEL))
	var pos: Array = d.positions
	var uv: Array = d.uv
	var b: Dictionary = d.bounds
	var sc := PX_UNIT
	var v := PackedVector2Array()
	var u := PackedVector2Array()
	for i in int(d.vertices):
		v.append(Vector2(float(pos[i * 3]) * sc, -(float(pos[i * 3 + 1]) - float(b.min[1])) * sc))
		u.append(Vector2(float(uv[i * 2]), float(uv[i * 2 + 1])))
	var idx := PackedInt32Array()
	for k in d.indices:
		idx.append(int(k))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _mesh

# The same mesh with the model origin at (0, 0) (part +0xf0 is placed at the swallowed sprite point by its model origin, y flipped to screen).
static var _mesh_o: ArrayMesh = null
static func model_mesh_origin() -> ArrayMesh:
	if _mesh_o != null:
		return _mesh_o
	if not FileAccess.file_exists(MODEL):
		return null
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MODEL))
	var pos: Array = d.positions
	var v := PackedVector2Array()
	var u := PackedVector2Array()
	for i in int(d.vertices):
		v.append(Vector2(float(pos[i * 3]), -float(pos[i * 3 + 1])) * PX_UNIT)
		u.append(Vector2(float(d.uv[i * 2]), float(d.uv[i * 2 + 1])))
	var idx := PackedInt32Array()
	for k in d.indices:
		idx.append(int(k))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = u
	arr[Mesh.ARRAY_INDEX] = idx
	_mesh_o = ArrayMesh.new()
	_mesh_o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _mesh_o

class PicDraw extends Node2D:
	var tex: Texture2D
	var region: Rect2
	var size: Vector2
	var alpha := 1.0
	var mesh: ArrayMesh = null   # the model mesh when baked (fix 9); else the 2D stand-in region
	func _draw() -> void:
		if tex != null and mesh != null:
			draw_mesh(mesh, tex, Transform2D.IDENTITY, Color(1, 1, 1, alpha))
		elif tex != null:
			draw_texture_rect_region(tex, Rect2(Vector2(-size.x * 0.5, -size.y), size), region, Color(1, 1, 1, alpha))

static func add_to(so_: Node, o: Dictionary) -> GimmickWarpFrame:
	var g := GimmickWarpFrame.new()
	var p: Array = o.params
	g.index = 1 if (p.size() > 1 and int(p[1]) != 0) else 0
	g.dest = Vector2(float(p[2]), float(p[3])) if p.size() > 3 else Vector2.ZERO
	g.range_px = float(p[4]) if p.size() > 4 else 30.0
	g.players = so_.players
	g.so = so_
	so_.add_child(g)
	g.build()
	return g

func build() -> void:
	prompt = ActionPrompt.new(PROMPT)
	prompt.visible = false
	add_child(prompt)
	if ResourceLoader.exists(TEX):
		tex = load(TEX)
		_frame_draw = PicDraw.new()
		_frame_draw.tex = tex
		_frame_draw.region = Rect2(0, 0, 256, 336)   # the gilt frame of the model texture (left half)
		_frame_draw.size = FRAME_SIZE
		_frame_draw.mesh = model_mesh()
		_frame_draw.z_index = DrawOrder.GIMMICK
		add_child(_frame_draw)
		_dest_draw = PicDraw.new()
		_dest_draw.tex = tex
		_dest_draw.region = Rect2(256, 0, 256, 336)  # the dark painting (right half): part +0xf4 at the destination
		_dest_draw.size = FRAME_SIZE
		_dest_draw.mesh = model_mesh()
		_dest_draw.z_index = DrawOrder.GIMMICK
		_dest_draw.visible = false
		fly_draw = PicDraw.new()   # part +0xf0 (pass 3, fix 14): the same frame model flying with the swallowed sprite, model origin at the sprite point
		fly_draw.tex = tex
		fly_draw.region = Rect2(0, 0, 256, 336)
		fly_draw.size = FRAME_SIZE
		fly_draw.mesh = model_mesh_origin()
		fly_draw.top_level = true
		fly_draw.z_index = DrawOrder.FRONT - 1
		fly_draw.visible = false
		add_child(fly_draw)
		add_child(_dest_draw)

func message_point(pt: Vector2) -> void:   # 0x206 from the light
	frame_pt = pt
	floor_pt = pt
	if so != null and so.get("hit") != null:
		floor_pt = Vector2(pt.x, so.snap_floor(int(pt.x), int(pt.y)))
	position = floor_pt
	if _dest_draw != null:
		_dest_draw.top_level = true
		_dest_draw.global_position = dest + Vector2(0, 0)
	if _frame_draw != null:
		_frame_draw.position = Vector2.ZERO

func message(b = null) -> void:   # 0x20a {side byte} from the light
	if b != null:
		active = (index == (1 if bool(b) else 0))

func use(p: Node2D) -> void:   # 0x209: only while active and not busy
	if active and not busy:
		busy = true
		user = p

func _local() -> Node2D:   # 0x8245cce8: the local player
	if so != null and so.has_method("local_player"):
		return so.local_player()
	for p in players:
		return p
	return null

# 0x823ad9f0(range): the local player; the room id at the player == the room id at the frame point; DLL posture vt+0x28c == 0 (not a low posture); |px - frame x| <= range;
# floor - 64 <= py <= floor (floor = +0x198). "Player position" = the body-box centre from 0x82448730 (CONFIRMED 2026-11-16, Player.target_point(): position + the posture box
# centre, standing 20.5 px above the feet), not the feet origin: a player standing on the floor row reads the frame's room (00_05 first light). Room id = high byte of the tile
# word at (int(x) >> 4, int(y) >> 4) (StageHit.room_px).
static func player_point(p: Node2D) -> Vector2:
	if p.has_method("target_point"):
		return p.target_point()
	return p.position

func in_range(p: Node2D) -> bool:
	if p == null:
		return false
	var pt := player_point(p)
	if so != null and so.get("hit") != null:
		var hit: StageHit = so.hit
		if hit.room_px(Vector2(int(pt.x), int(pt.y))) != hit.room_px(Vector2(int(frame_pt.x), int(frame_pt.y))):
			return false
	if p.has_method("low_posture") and p.low_posture():
		return false
	return absf(pt.x - frame_pt.x) <= range_px and pt.y >= floor_pt.y - 64.0 and pt.y <= floor_pt.y

func _pressed() -> bool:
	if use_pressed.is_valid():
		return use_pressed.call()
	return InputMap.has_action("interact") and GameInput.just("interact")

func _near_player() -> Node2D:
	var p := _local()
	if p != null and is_instance_valid(p) and not p.get("dead") and in_range(p):
		return p
	return null

func _cam() -> PlayerCamera:
	var c := get_viewport().get_camera_2d() if is_inside_tree() else null
	return c as PlayerCamera

func _release() -> void:
	if user != null and is_instance_valid(user):
		user.held_by = null
		user.use_script = _saved_script
		user.script_in = Vector3.ZERO
		user.visible = true
	_free_copy()
	var cam := _cam()
	if cam != null and state >= 1 and state <= 8 and cam.focus_pt != null:
		cam.release(cam_mode, 0.0)

func _free_copy() -> void:
	if swallowed != null and is_instance_valid(swallowed):
		swallowed.queue_free()
	swallowed = null
	_copy_spr = null
	if fly_draw != null:
		fly_draw.visible = false

# 0x823ad498: the sprite path frame -> mid -> destination (three points at 0 / 0.5 / 1; mid = the stage-clamped view centre of the midpoint at zoom 1.2, + 200 in the first
# slot (lane assignment INFERRED)), the camera phase constants.
func _setup_swallow() -> void:
	var m := (frame_pt + dest) * 0.5
	var cam := _cam()
	if cam != null:
		m = cam.clamped_centre(m, 1.2)
	mid = Vector2(m.x + 200.0, m.y)
	spr_pos = frame_pt
	phase = 0.0
	spd = SPD0
	spd1 = SPD1
	acc = ACC0

func _spline(seg: int, u: float) -> Vector2:   # 0x825fe9d8 / 0x825fec78 (pass 3, fix 11): both end segments of the open 3-point curve are quadratics = ONE parabola through frame, mid, destination
	var p0 := frame_pt
	var p1 := mid
	var p2 := dest
	var s := clampf(float(seg) + clampf(u, 0.0, 1.0), 0.0, 2.0)
	return p0 + s * 0.5 * (-3.0 * p0 + 4.0 * p1 - p2) + s * s * 0.5 * (p0 - 2.0 * p1 + p2)

func _swirl_step(dt: float) -> void:   # state 6 / 7 camera phase: phase += speed dt (wrapped), speed += accel dt
	phase = fposmod(phase + spd * dt, TAU)
	spd += acc * dt

func cam_zoom_now() -> float:   # 0x823ad930: 2 - 0.8 sin(phase)
	return 2.0 - 0.8 * sin(phase)

func _swirl_cam() -> void:   # 0x823ad930: the zoom set at once, the view centred on the swallowed sprite
	var cam := _cam()
	if cam != null:
		cam.set_view(cam_zoom_now(), spr_pos)

# The swallowed sprite (+0xf8): a holder at the sprite point (scaled by the turn + depth factor) with the player's frame as its child.
var _copy_spr: Sprite2D = null
var angle := 0.0                 # +0x158: the spin angle about the vertical axis
var whoosh_latch := false        # +0x19c
var pose_on := false             # +0x120: the swallowed frame is the warp pose (+0xfc) instead of +0xfe
var pose_idx := -1               # the OPD frame of the warp pose (DLL vt+0x268, picked at state 4 with the voice)
var fly_draw: PicDraw = null     # part +0xf0: the frame mesh that flies with the player
var whooshes := 0                # SE 0x13e plays (tests)
var final_pose := false          # the anim 0x38 frame was picked (state 7, once)
var last_whoosh_pos := Vector2.ZERO
const SE_WHOOSH := 0x13e
const SPIN := 20.943952          # 0x829238d4 (1200 deg/s)

func _make_copy() -> void:   # the player's body sprite taken over by the frame (+0xf8)
	_free_copy()
	var s = user.get("spr") if user != null else null
	if s == null or not (s is AnimatedSprite2D) or (s as AnimatedSprite2D).sprite_frames == null:
		return
	var a := s as AnimatedSprite2D
	var tx: Texture2D = a.sprite_frames.get_frame_texture(a.animation, a.frame)
	if tx == null:
		return
	swallowed = Node2D.new()
	swallowed.top_level = true
	swallowed.global_position = user.global_position
	swallowed.z_index = DrawOrder.PLAYER
	_copy_spr = Sprite2D.new()
	_copy_spr.texture = tx
	_copy_spr.centered = false
	_copy_spr.flip_h = a.flip_h
	_copy_spr.position = a.position   # the player's own placement (SpriteFlip: OPD offset, mirrored) relative to its origin
	swallowed.add_child(_copy_spr)
	so.add_child(swallowed)
	_saved_pos = a.position

func _swallow_mode(additive: bool) -> void:   # during the swallow: additive, layer 6 (front), scale (0.85 cos(angle), 0.85) x the depth factor
	if swallowed == null:
		return
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_copy_spr.material = m
		swallowed.z_index = DrawOrder.FRONT
		swallowed.scale = Vector2(0.85, 0.85)

# PERS2D / model depth factor (fix 16, zoom lanes read 2026-11-17): the 3D view and layer 6 scale the depth by the camera zoom:
# z = -(sin(phase) x zoom x H x 0.7037037) -> H / (H + z) = 1 / (1 - 0.7037 x zoom x sin(phase)); zoom = cam_zoom_now() (2 - 0.8 sin(phase)) in states 5..8.
static func depth_factor(ph: float, zoom: float) -> float:
	return 1.0 / (1.0 - 0.7037037 * zoom * sin(ph))

# Fix 17: the factor is applied about the screen (view) centre too: point' = centre + (point - centre) x k (world units under the Camera2D).
static func depth_point(point: Vector2, centre: Vector2, k: float) -> Vector2:
	return centre + (point - centre) * k

func _view_centre(fallback: Vector2) -> Vector2:   # global view centre (Camera2D screen centre)
	var cam := _cam()
	return cam.get_screen_center_position() if cam != null else fallback

func _place_copy() -> void:
	if swallowed != null:
		swallowed.global_position = (so as Node2D).to_global(spr_pos)
		if state >= 6:
			var k := depth_factor(phase, cam_zoom_now())
			swallowed.global_position = depth_point(swallowed.global_position, _view_centre(swallowed.global_position), k)   # fix 17
			swallowed.scale = Vector2(0.85 * cos(angle), 0.85) * k   # turned about the vertical axis by the spin angle; a negative cos mirrors
	_place_fly()

func _place_fly() -> void:   # part +0xf0: shown from the end of state 5 to 8, turned by -angle, scale 1.08 (in PX_UNIT) x the depth factor, at the sprite point
	if fly_draw == null:
		return
	fly_draw.visible = state >= 6 and state <= 8
	if fly_draw.visible:
		var k := depth_factor(phase, cam_zoom_now())
		var gp := (so as Node2D).to_global(spr_pos)
		fly_draw.global_position = depth_point(gp, _view_centre(gp), k)   # fix 17
		fly_draw.scale = Vector2(cos(angle), 1.0) * k

# Warp pose / anim 0x38 frames (fix 13): an OPD frame of the player's sprite set shown as the swallowed body.
static var _opd_cache := {}
func _show_frame(idx: int) -> void:
	if _copy_spr == null or user == null or idx < 0:
		return
	var dir := String(SkeletonForm.SKL_DIR) if SkeletonForm.is_skeleton(user) else String(user.get("def").sprite_dir) if user.get("def") != null else ""
	if dir == "":
		return
	if not _opd_cache.has(dir):
		_opd_cache[dir] = JSON.parse_string(FileAccess.get_file_as_string(dir + "/object.json"))
	var data = _opd_cache[dir]
	if data == null or idx >= data.frames.size() or data.frames[idx].get("png") == null:
		return
	var fr: Dictionary = data.frames[idx]
	var tx: Texture2D = load(dir + "/" + fr.png)
	if tx == null:
		return
	var mirror: bool = user.get("facing") != null and int(user.facing) < 0
	_copy_spr.texture = tx
	_copy_spr.flip_h = mirror
	_copy_spr.position = Vector2(SpriteFlip.mirror_x(float(fr.ox), float(tx.get_width()), mirror), float(fr.oy))

func _last_frame_of_anim_38() -> int:   # the last frame of the player's DLL anim 0x38 (0x8244a250 + 0x823d3460 length - half a frame)
	if user == null:
		return -1
	var sk := SkeletonForm.is_skeleton(user)
	var def = user.get("def")
	var an: int = SkeletonForm.skl_anim(0x38) if sk else (def.opd_of(0x38) if def != null else -1)
	var spr = user.get("spr")
	if an < 0 or spr == null or spr.sprite_frames == null:
		return -1
	var steps: Dictionary = spr.sprite_frames.get_meta("steps", {})
	var n := "a%03d" % an
	return int(steps[n][steps[n].size() - 1]) if steps.has(n) and steps[n].size() > 0 else -1

func _spin_step(dt: float) -> void:   # states 6 / 7: angle += 20.944 dt (the scaled dt), wrapped to [0, 2 pi)
	angle = fposmod(angle + SPIN * dt, TAU)

func _whoosh() -> void:   # 0x823ac978, states 6..8: one SE 0x13e per turn when the angle rises past pi / 2 (latch +0x19c)
	if angle > PI * 0.5:
		if not whoosh_latch:
			whoosh_latch = true
			whooshes += 1
			last_whoosh_pos = spr_pos
			SePlayer.play(SE_WHOOSH, (so as Node2D).to_global(spr_pos))
	elif angle < PI * 0.5:
		whoosh_latch = false

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	match state:
		1:   # idle (prompt slot 0x823aba00 + state 1)
			var np := _near_player() if (active and not busy) else null
			if prompt != null:
				if np != null and ActionPrompt.claim(np, ActionPrompt.KIND_PAINTING, self):
					prompt.show_to(np)
				else:
					prompt.visible = false
					ActionPrompt.release_all(self)
			if np != null and (prompt == null or prompt.can_confirm()) and _pressed():
				use(np)
			if busy:
				if user == null or not is_instance_valid(user) or user.get("dead") or user.get("held_by") != null:
					busy = false   # not capturable: busy cleared
					user = null
				else:
					_saved_script = user.use_script
					user.use_script = true   # captured: inputs replaced, walking steered by the frame
					user.script_in = Vector3.ZERO
					var cam := _cam()
					if cam != null:   # +0x128 zoom, +0x12c fit, saved mode; focus on the frame over 0.5 s (0x82596ee8(0.5, frame point, 1))
						cam_zoom = cam.z
						cam_fit = cam.fit
						cam_mode = cam.current_mode()
						cam.focus(frame_pt, FOCUS_MODE, 0.5)
					state = 2
					t = 0.0
					if prompt != null:
						prompt.visible = false
		2:
			t += dt
			if t >= 0.5:
				state = 3
				t = 0.0
		3:   # walk toward the frame x (|dx| <= 2 or 2.0 s)
			t += dt
			var dx := frame_pt.x - user.position.x
			if absf(dx) <= 2.0 or t >= WALK_T:
				user.script_in = Vector3.ZERO
				state = 4
				t = 0.0
			else:
				user.script_in = Vector3(signf(dx), 0.0, 0.0)
		4:   # |dy| <= 2 (or 2.0 s): the player is already on the floor, so this passes at once; the player enters the swallow state, the frame takes over the body sprite
			t += dt
			if absf(floor_pt.y - user.position.y) <= 2.0 or t >= WALK_T:
				user.script_in = Vector3.ZERO
				user.held_by = self
				_make_copy()
				user.visible = false
				voice_alt = randi() % 100 < 21   # Function_825C08C8(0, 100) < 0x15: the second voice variant
				var dfn = user.get("def")
				pose_idx = dfn.warp_frame(voice_alt, SkeletonForm.is_skeleton(user)) if dfn != null else -1   # DLL vt+0x268 pose (picked with the voice)
				pose_on = false
				angle = 0.0
				whoosh_latch = false
				final_pose = false
				_setup_swallow()
				state = 5
				t = 0.0
		5:   # 0.6 s: the copy fades (1 - 2.5 t) up to 0.4 s; then the voice 0x51 (the variant picked at state 4) / 0x50
			t += dt
			if swallowed != null:
				swallowed.modulate.a = clampf(1.0 - 2.5 * t, 0.0, 1.0) if t <= 0.4 else 0.0
			if t >= 0.6:
				SePlayer.voice(0x51 if voice_alt else 0x50, user.position, user)
				if swallowed != null:
					swallowed.modulate.a = 1.0
					_swallow_mode(true)
				state = 6
				t = 0.0
		6:   # the swallowed sprite travels frame -> mid (t x 1.111 = 0..1 over 0.9 s); dt x 0.15 from 0.8 s
			if t >= 0.8:
				dt *= SLOW
			t += dt
			spr_pos = _spline(0, t * 1.1111112)
			_swirl_step(dt)
			_spin_step(dt)
			if angle > PI * 0.5 and not pose_on:   # +0x120 set the first time the angle passes pi / 2: the back of the first turn shows the warp pose
				pose_on = true
				_show_frame(pose_idx)
			_whoosh()
			if t >= 0.9:
				phase = PI * 0.5
				spd = spd1
				acc = -acc
				state = 7
			_place_copy()
			_swirl_cam()
		7:   # mid -> destination; dt x 0.15 up to t = 1.0; at 1.8 s SE 0x1a, the sprite jumps to the destination
			if t <= 1.0:
				dt *= SLOW
			t += dt
			if t < 1.8:
				spr_pos = _spline(1, t * 1.1111112 - 1.0)
				_swirl_step(dt)
				_spin_step(dt)
				_whoosh()
				if t >= 1.5 and not final_pose and whoosh_latch and angle > PI * 0.5:   # from 1.5 s on the next pass: the last frame of the player's anim 0x38 to the end, latch cleared
					pose_on = false
					final_pose = true
					_show_frame(_last_frame_of_anim_38())
					whoosh_latch = false
				_place_copy()
				_swirl_cam()
			else:
				SePlayer.play(SE_ARRIVE, spr_pos)
				spr_pos = dest
				angle = 0.0   # at 1.8 s the spin angle and the phase are reset
				phase = 0.0
				_place_copy()
				_swirl_cam()
				state = 8
				t = 0.0
		8:   # 0.6 s, then the player is put out at the destination
			t += dt
			_whoosh()
			_place_fly()
			if t >= 0.6:
				_free_copy()
				user.fx = dest.x
				user.fy = dest.y
				user.position = Vector2(int(dest.x), int(dest.y))
				user.vel = Vector2.ZERO
				var cam := _cam()
				_release_player_only()
				fade = 0.0
				show_dest = true
				if cam != null and cam_fit:
					cam.release(PlayerCamera.FULL, 0.5)   # fit: the saved view point at mode 3, state +4 = 2
				warps += 1
				state = 9
				t = 0.0
		9:   # 0.5 s camera return: fit waits; otherwise the zoom lerps 2 -> the saved zoom centred on the player, then the follow is back
			var cam := _cam()
			t += dt
			if cam != null and not cam_fit and user != null and is_instance_valid(user):
				var e := minf(t * 2.0, 1.0)
				cam.set_view(cam_zoom * e + (1.0 - e) * 2.0, player_point(user))   # the body centre (0x82448730)
			if t >= 0.5:
				if cam != null and not cam_fit:
					cam.release(cam_mode, 0.0)
				state = 10
				t = 0.0
		10:  # 1.0 s fade of the destination part, then ready again
			t += dt
			fade = minf(t, 1.0)
			if t >= 1.0:
				show_dest = false
				busy = false
				user = null
				state = 1
				t = 0.0
	_update_visuals()

func _release_player_only() -> void:   # 0x823abb58 case 8: host flags cleared, the player visible again
	if user != null and is_instance_valid(user):
		user.held_by = null
		user.use_script = _saved_script
		user.script_in = Vector3.ZERO
		user.visible = true

func _update_visuals() -> void:
	if _dest_draw != null:
		_dest_draw.visible = show_dest
		if show_dest:
			_dest_draw.global_position = (so as Node2D).to_global(dest)
			_dest_draw.alpha = 1.0 - fade   # fade direction INFERRED (the value runs 0 -> 1, state 10)
			_dest_draw.queue_redraw()

func _exit_tree() -> void:   # a captured player never stays stuck when the frame is removed
	if state >= 2 and state <= 8:
		_release()
