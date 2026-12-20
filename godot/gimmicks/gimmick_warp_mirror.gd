# warpMirror (class 26, ctor 0x823add10, vtable 0x821e7908), docs/gimmicks/warpMirror.md (RE pass 1 fix list 1-4). One object = two mirrors: own (x, y) and
# (p0, p1); p2 type 0..2 (>= 3 -> 0; Init 0x823adf68). Load 0x823adfc0: all THREE textures are layers of one mirror (not one per type);
# slots (pointer table, batch 5): _00 golden frame, _01 glass sheen, _02 white 104 x 88 silhouette; passes: 1 the stage _bg picture through the _02 mask (+ reflection), 2 _01, 3 _00.
# Update 0x823ae6c0: 2 idle (action box per mirror i < type: type 0 none, 1 mirror 0 only, 2 both, 0x823ae37c; the LOCAL player inside + RT -> 0x209) -> 3 (take
# control 0x82449450; refused = back to 2: the player is possessed, +0x93c, with scripted input +0x940) -> 4 the player's own walk (input 1 right / 2 left by the sign
# of mirror x - body point x) until |dx| <= 2 or 3 s -> 5 scripted Jump (pressed once, then held; 0x824495e8 bit 0x10) until |body point y - mirror centre y| <= 5 or
# after 1 s: camera glide 0x82596ee8(0.5 s, the other mirror's centre, mode -1; skipped in Full Screen), SE 0x209 at the player's body point BEFORE the move, release
# + put the player's standing body box centre on the other mirror's centre (x, y - 51.5) with zero speed in the fall state (0x823c66d8), type 1: weights 1 / 0 -> 6 1.0 s
# (type 1 cross-fade w0 = 1 - f, w1 = f) -> camera follow resumes (state 2 only), back to 2. Reflection (0x823ae168 / 0x823afaa0): the local player's current frame,
# flip and palette, when its frame rect overlaps a mirror rect, at (player + (4, -4)) in that mirror and at the same offset in the paired mirror; weights: type 0 own
# mirror 1 / other 0, type 2 other 1 / own 0, type 1 w0 = 0 / w1 = 1 (then the warp cross-fade); alpha = weight (every type). Draw (0x823aebf8, all layer 2): pass 1
# texture _02 (dchd_mask) with the reflection clipped by it, then _01, then _00. The skeleton form's frame is the player's own sprite (SkeletonForm swaps it to skl_pl).
# INFERRED: RT is the action (FACTS controls row).
class_name GimmickWarpMirror extends Node2D
const DIR := "res://assets/gimmicks/wmirror00/"
const W := 102.0
const H := 87.0
const LIFT := 8.0       # 0x823af7f0 / 0x823aebf8: rect and pictures sit 8 px above the set.dat point (0x821c0328)
const PROMPT := "Enter mirror"   # text cat 12 idx 26 = global 1136 (FACTS contextual action labels); action prompt like warpFrame
const SE_WARP := 0x209           # SE_GM_WARP_MIRROR
const REFL_OFF := Vector2(4, -4)
const WALK_TIME := 3.0           # state 4 give-up
const MOVE_TIME := 1.0           # state 5 give-up (0x828f7fe8 = state 6 length too)
var mirrors: Array = []      # world Vector2 (bottom centre)
var type := 0
var state := 2
var t := 0.0
var chosen := -1             # +0x1a4
var player: Node2D = null
var players: Array = []
var warps := 0
var prompt: ActionPrompt = null
var use_pressed: Callable = Callable()
const NET_VARS := []         # online: nothing is shared, the warp sequence is this console's own player's (StageObjects.gimmick_vars)
var local_only := true       # reads the local player's input (online: StageObjects.localize_gimmicks)
var weights := [0.0, 1.0]    # +0x120 / +0x150 (type 1: 0 / 1)
var refl_mirror := -1        # +0x198: the mirror the frame overlaps (the other one is its pair), -1 = no reflection
var cam_on := false          # +0x1b0 / the camera hand-off flag
const CAM_MODE := -1                      # 0x82596ee8 mode -1: keep the zoom, no fit
var focus_hook: Callable = Callable()     # tests: (point, mode, time)
var release_hook: Callable = Callable()   # tests: () the follow resumes
var masks: Array = []        # per mirror: the _02 silhouette Sprite2D with clip_children
var bgpics: Array = []       # per mirror: pass 1's stage background picture (region = rect x1 - sheen offset, rect y1, 102 x 87)
var bg_tex: Texture2D = null # the stage _bg picture (found beside the object host; tests may set it)
var refl: Array = []         # per mirror: the reflection Sprite2D
var sheens: Array = []       # per mirror: the pass-2 sheen Sprite2D (texture _01), ADDITIVE blend (blend state [0x82931b60], EFFECTS.md "Blend modes"; fix 6)
var frames_: Array = []      # per mirror: the pass-3 frame Sprite2D (texture _00), normal alpha
var last_se_pos := Vector2.ZERO   # where SE 0x209 played (the player's body point before the move; tests)

static func add_to(so: Node, o: Dictionary) -> GimmickWarpMirror:
	var p: Array = o.params
	var m := GimmickWarpMirror.new()
	m.mirrors = [Vector2(int(o.x), int(o.y)), Vector2(int(p[0]), int(p[1]))]
	m.type = int(p[2]) if p.size() > 2 and int(p[2]) < 3 else 0   # Init: p2 < 3 else 0
	m.players = so.players
	so.add_child(m)
	m.prompt = ActionPrompt.new(PROMPT)
	m.prompt.visible = false
	m.add_child(m.prompt)
	m.build()
	return m

# Three stacked layers per mirror in layer 2 (pass order _02 mask < reflection < _01 sheen < _00 frame): the _02 node is the mask (clip_children) of the reflection.
func build() -> void:
	var z0 := DrawOrder.layer_depth(2, 20458.752)   # layer 2, depth base [0x82923940] = 20458.752 (batch 1 emulation, read 2026-11-16; passes 20524.287 / 20543.949 / 20563.609 / 20583.270)
	var gate := ShaderMaterial.new()
	gate.shader = preload("res://gimmicks/warp_mirror_mask.gdshader")
	var tex: Array = []   # by file number 00, 01, 02
	for n in 3:
		var path := DIR + "wmirror00_%02d.png" % n
		tex.append(load(path) if ResourceLoader.exists(path) else null)
	for pos in mirrors:
		var mask := Sprite2D.new()
		mask.texture = tex[2]
		mask.centered = false
		mask.position = pos - Vector2(floorf(W * 0.5), H + LIFT)   # fix 8: the 104 x 88 silhouette is stretched over the 102 x 87 quad (mask UV 0..1)
		mask.scale = Vector2(W / 104.0, H / 88.0)
		mask.z_index = z0
		mask.z_as_relative = false
		mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		mask.material = gate
		add_child(mask)
		masks.append(mask)
		var bp := Sprite2D.new()   # pass 1 colour: the stage _bg picture, region = the mirror rect shifted by the sheen offset (warpMirror.md fix 8)
		bp.centered = false
		# Top-level sprites bypass the clip. Cancel the silhouette stretch on the two child layers.
		bp.scale = Vector2.ONE / mask.scale
		bp.region_enabled = true
		bp.region_rect = Rect2(mask.position, Vector2(W, H))
		mask.add_child(bp)
		bgpics.append(bp)
		var r := Sprite2D.new()
		r.centered = false
		r.visible = false
		r.scale = bp.scale
		mask.add_child(r)
		refl.append(r)
		for k in [1, 2]:   # pass 2 = _01 (sheen), pass 3 = _00 (frame)
			var s := Sprite2D.new()
			s.texture = tex[2 - k]
			s.centered = false
			s.position = pos - Vector2(W * 0.5, H + LIFT)
			s.z_index = z0 + k
			s.z_as_relative = false
			if k == 1:
				s.material = OpdLoader.blend_material(OpdLoader.BLEND_ADD)   # pass 2 additive; passes 1 and 3 normal alpha ([0x82931b4c]); 1:1 pixels (UV = screen offset / texture size)
				sheens.append(s)
			else:
				frames_.append(s)
			add_child(s)

func box(i: int) -> Rect2:
	return Rect2(mirrors[i] - Vector2(floorf(W * 0.5), H + LIFT), Vector2(2.0 * floorf(W * 0.5), H))

func _pressed() -> bool:
	if use_pressed.is_valid():
		return use_pressed.call()
	return InputMap.has_action("interact") and GameInput.just("interact")

# Player's body point 0x82448730 (the body-box centre) and the frame rect (frame size, centred on it) for the reflection overlap test (0x823afaa0).
func _body_point(p: Node2D) -> Vector2:
	var cb := Rect2(-4, -44, 8, 43)
	if p.has_method("col_box"):
		cb = p.col_box()
	return p.position + cb.get_center()

func _frame_rect(p: Node2D) -> Rect2:
	var c := _body_point(p)
	var sz := Vector2(32, 48)
	var s = p.get("spr")
	if s is AnimatedSprite2D and s.sprite_frames != null:
		var tex := (s as AnimatedSprite2D).sprite_frames.get_frame_texture(s.animation, s.frame)
		if tex != null:
			sz = tex.get_size()
	return Rect2(c - sz * 0.5, sz)

# Reflection pick + weights (0x823afaa0, every frame while a local player exists).
func update_reflection() -> void:
	refl_mirror = -1
	var p := _local()
	if p == null:
		_show_reflection(null)
		return
	var fr := _frame_rect(p)
	for i in 2:
		if fr.intersects(box(i)):
			refl_mirror = i
			break
	if refl_mirror >= 0:
		if type == 0:
			weights[refl_mirror] = 1.0
			weights[1 - refl_mirror] = 0.0
		elif type == 2:
			weights[1 - refl_mirror] = 1.0
			weights[refl_mirror] = 0.0
		# type 1: weights stay as set (0 / 1, then the warp cross-fade)
	_show_reflection(p)

func _local() -> Node2D:   # 0x82372980 / 0x823ae418: only the local player (remote copies follow the player stream)
	var so := get_parent() as StageObjects
	var p: Node2D = so.local_player() if so != null else (players[0] if not players.is_empty() else null)
	if p != null and is_instance_valid(p) and not p.get("dead"):
		return p
	return null

func centre(i: int) -> Vector2:   # 0x823c66d8: the warp target = the mirror rect's centre
	return Vector2(mirrors[i].x, mirrors[i].y - LIFT - H * 0.5)

func reflection_pos(i: int, p: Node2D) -> Vector2:   # feet position of the reflection in mirror i (mirror refl_mirror: player + (4, -4); the pair: same offset)
	return mirrors[i] + (p.position - mirrors[refl_mirror]) + REFL_OFF

func _show_reflection(p: Node2D) -> void:
	for i in refl.size():
		var r: Sprite2D = refl[i]
		var s = p.get("spr") if p != null else null
		var on: bool = p != null and refl_mirror >= 0 and s is AnimatedSprite2D and s.sprite_frames != null
		r.visible = on and weights[i] > 0.0
		if not on:
			continue
		var tex := (s as AnimatedSprite2D).sprite_frames.get_frame_texture(s.animation, s.frame)
		if tex == null:
			r.visible = false
			continue
		r.texture = tex
		r.offset = s.offset
		r.flip_h = s.flip_h
		r.scale = s.scale / masks[i].scale
		r.material = s.material   # the player's palette word +0x1a2
		r.modulate.a = weights[i]   # alpha byte = weight x 255
		r.global_position = reflection_pos(i, p) + (s as Node2D).position

func _cam() -> PlayerCamera:
	var c := get_viewport().get_camera_2d() if is_inside_tree() else null
	return c as PlayerCamera

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	update_reflection()
	update_sheen()
	match state:
		2:
			chosen = -1
			var lp := _local()
			if lp != null:
				for i in mini(type, mirrors.size()):   # 0x823ae37c: only mirrors i < type are entrances
					if LeverSwitch.centre_in(box(i), lp):   # 0x82372980
						chosen = i
						player = lp
			if prompt != null:
				if chosen >= 0 and ActionPrompt.claim(player, ActionPrompt.KIND_MIRROR, self):
					prompt.show_to(player)
				else:
					prompt.visible = false
					ActionPrompt.release_all(self)
			if chosen >= 0 and (prompt == null or prompt.can_confirm()) and _pressed():
				if prompt != null:
					prompt.visible = false
				if player.get("possessed_by") != null:
					return   # control 4: 0x82449450 refused (the player is already possessed): back to state 2
				player.possessed_by = self   # control 1: possessed (+0x93c) with scripted input +0x940
				player.forced_dir = 0
				state = 4
				t = 0.0
		4:
			t += dt
			var dx: float = mirrors[chosen].x - _body_point(player).x
			if absf(dx) <= 2.0 or t >= WALK_TIME:
				player.forced_dir = 0   # input 0x10
				player.forced_jump = 1  # 0x824495e8 bit 0x10: Jump pressed once, then held (the Player turns 1 into 2)
				state = 5
				t = 0.0
			else:
				player.forced_dir = 1 if dx > 0.0 else -1   # 1 = right, 2 = left: the player's own walk and anims
		5:
			t += dt
			var dy := absf(_body_point(player).y - centre(chosen).y)
			if dy <= 5.0 or t >= MOVE_TIME:
				_warp()
		6:
			t += dt
			var f := minf(t / 1.0, 1.0)
			if type == 1:
				weights[0] = 1.0 - f   # +0x120
				weights[1] = f         # +0x150
			if t >= 1.0:
				_end_handoff()
				state = 2
				t = 0.0

# State 5 -> 6: camera glide, SE 0x209 at the body point (before the move), control 3 = release and move by (other mirror point - player position).
func _warp() -> void:
	var to := centre(1 - chosen)
	var cam := _cam()
	if not cam_on and not (cam != null and cam.fit):   # Full Screen (camera +0x10): no glide, no end release
		cam_on = true
		if focus_hook.is_valid():
			focus_hook.call(to, CAM_MODE, 0.5)
		elif cam != null:
			cam.focus(to, CAM_MODE, 0.5)   # 0x82596ee8(0.5 s, the other mirror's centre, mode -1)
	last_se_pos = _body_point(player)
	SePlayer.play(SE_WARP, last_se_pos)
	player.possessed_by = null
	player.forced_dir = 0
	player.forced_jump = 0
	var feet: Vector2 = to - player.stand_box().get_center()   # the standing body box centre on the target (0x823c66d8)
	player.fx = feet.x
	player.fy = feet.y
	player.position = Vector2(int(floor(player.fx)), int(floor(player.fy)))
	player.start_fall()   # velocity 0, fall state
	warps += 1
	if type == 1:
		weights = [1.0, 0.0]
	state = 6
	t = 0.0

func _end_handoff() -> void:   # [0x8291d9cc]+4 = 2: the camera follows the player again
	if cam_on:
		cam_on = false
		var cam := _cam()
		if release_hook.is_valid():
			release_hook.call()
		elif cam != null:
			cam.resume_follow()   # camera state 2 only: no mode switch, no zoom or view snap

func _exit_tree() -> void:
	if player != null and is_instance_valid(player) and player.get("possessed_by") == self:
		player.possessed_by = null
		player.forced_dir = 0
		player.forced_jump = 0

# Pass 1 colour (0x823aebf8, batch 5): u = (rect x1 - sheen offset) / bg width, v = rect y1 / bg height over a 102 x 87 quad: the region of the stage _bg picture
# in background pixels. Sheen offset (+0x10c / +0x13c) = clamp((mirror x - view centre x) x 0.05, -50, 50) every frame (view centre 0x82596e30, CAMERA.md).
func sheen_offset(i: int, view_x: float) -> float:
	return clampf((mirrors[i].x - view_x) * 0.05, -50.0, 50.0)

func update_sheen() -> void:
	if bg_tex == null and is_inside_tree() and get_parent() != null and get_parent().get_parent() != null:
		for c in get_parent().get_parent().get_children():   # the stage host: its _bg Sprite2D (DrawOrder.STAGE_BG)
			if c is Sprite2D and c.z_index == DrawOrder.STAGE_BG and c.texture != null:
				bg_tex = c.texture
				break
	var cam := _cam()
	var vx: float = cam.get_screen_center_position().x if cam != null else mirrors[0].x
	for i in bgpics.size():
		var bp: Sprite2D = bgpics[i]
		bp.texture = bg_tex
		var x1: float = mirrors[i].x - floorf(W * 0.5)
		bp.region_rect = Rect2(x1 - sheen_offset(i, vx), mirrors[i].y - H - LIFT, W, H)
