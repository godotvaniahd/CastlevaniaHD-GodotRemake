## Soma's Nebula (weapon row 0x48) cast object: a curved chain of 30 links on top of the snake-sword swing (docs/attacks/weapon-type/snake-sword.md
## "Nebula (weapon row 0x48) cast object", NEB-1..6; class vtable 0x821f33a0, ctor 0x82585b48, update 0x82586828, aim 0x82587160, boxes 0x82587a00).
## Started by SomaAttack._on_swing_start; the hits go through WeaponCasts.hits (meta "casts" + "snap" of the attack node, like the Nunchakus).
## States: 0 wait 0.1 s then aim + build, 1 extend (0.1 s), 2 hold (0.2 s) -> removed. The swing's end or the owner's removal frees it earlier.
## Pass 8 (CONFIRMED): the double 12 px anchor offset (cast point = body-rect middle), the release compare and the enemy-scan mask 0x40000008 are as built; the draw was
## fixed in SO-P8-3 (frame 0 links, frame 1 unmirrored tip, normal blend, no anim). Still INFERRED: the line probe room test.
class_name WeaponNebula extends Node2D

const ROW := 0x48
const SPR_DIR := "res://assets/fx/weapon/wp/wpa4"
const LINKS := 30
const LINK_LEN := 3.0                    # 0x821be748
const AIM_AT := 0.1                      # state 0 timer
const EXTEND := 0.1
const HOLD := 0.2                        # 0x82103d38
const DEFAULT_ANGLE := -10.0             # deg, 0x829024c4
const CLAMP_ANGLE := 60.0                # deg, 0x829024c8
const W_ANGLE := 10.0                    # deg, 0x829024d4
const AMP := 50.0                        # deg, 0x829024cc
const BOX_HALF := 2.0                    # 0x821f8940
const SPARK_EVERY := 0.04                # 0x821d5368
const SPARK_FADE := 0.27
const SPARK_ANIM := 0x1c
const PLAYER_RANGE := 160.0              # 0x821be488
const OFF_X := 12.0
const OFF_Y_CROUCH := -3.0
const OFF_Y_STAND := -5.0

var dir := 1
var state := 0
var dead := false
var done: Dictionary = {}
const NET_SKIP := ["atk", "owner_node"]   # online replica (NetVisuals): not read by _draw
var atk: Node = null                     # the owner's CharacterAttack (swing end, stage, targets)
var owner_node: Node2D = null
var offset := Vector2.ZERO               # +0x178: position - owner body point
var crouch := false
var _t := 0.0
var _spark_t := 0.0
var _counter := 0                        # +0x1b0: 0 .. 6 every frame
var tip := 0                             # +0x1ac: tip link index
var angle_deg := DEFAULT_ANGLE
var links: Array = []                    # {off: Vector2 (from the anchor), a: float}
var frames: Array = []
var steps: Array = []
var _age := 0.0
var _cache := {}

static func start(a: Node) -> WeaponNebula:
	var n := WeaponNebula.new()
	n.setup(a)
	var snap := {"kind": a.kind, "power": a.power(), "flags": a.flags, "rehit_time": a.rehit_time}
	n.set_meta("snap", snap)
	var arr: Array = WeaponCasts.live(a)
	arr.append(n)
	a.set_meta("casts", arr)
	var w: Node = a.player.get_parent() if a.player.get_parent() != null else a
	w.add_child(n)
	return n

func setup(a: Node) -> void:
	atk = a
	owner_node = a.player
	dir = -1 if ("facing" in owner_node and owner_node.facing < 0) else 1
	crouch = bool(a.crouch) if "crouch" in a else false
	var cast: Vector2 = _body()
	var pos := cast + Vector2(OFF_X * dir, OFF_Y_CROUCH if crouch else OFF_Y_STAND)   # ctor 0x82585b48
	offset = pos - cast
	position = pos
	if FileAccess.file_exists(SPR_DIR + "/object.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
		frames = data.frames
		steps = data.anims[0].steps

## The replayed copy (AttackReplay Cast.NEBULA, recorded when the owner's chain is built): the copy of the owner as anchor, the owner's aim angle, the chain already extending.
func setup_copy(p: Node2D, p_dir: int, p_crouch: bool, angle: float) -> void:
	owner_node = p
	dir = -1 if p_dir < 0 else 1
	crouch = p_crouch
	offset = Vector2(OFF_X * dir, OFF_Y_CROUCH if crouch else OFF_Y_STAND)
	position = _body() + offset
	if FileAccess.file_exists(SPR_DIR + "/object.json"):
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPR_DIR + "/object.json"))
		frames = data.frames
		steps = data.anims[0].steps
	angle_deg = angle
	_build(angle)

func _body() -> Vector2:
	if owner_node == null or not is_instance_valid(owner_node):
		return position
	return owner_node.target_point() if owner_node.has_method("target_point") else owner_node.position

func anchor() -> Vector2:   # +0x18c / +0x190
	return position + Vector2(OFF_X * dir, OFF_Y_CROUCH if crouch else OFF_Y_STAND)

# ---- aim (0x82587160)
func _aim() -> Variant:
	var a := anchor()
	var s := _scene_targets()
	var enemy: Variant = null
	var possessed: bool = owner_node != null and owner_node.get("possessed_by") != null
	if not possessed:
		for k in range(1, 11):
			var x0 := a.x if dir > 0 else a.x - 16.0 * k
			var box := Rect2(x0, a.y - 8.0 * k, 16.0 * k, 16.0 * k)
			for e in s.enemies:
				if _hits_box(e, box):
					enemy = _enemy_point(e)
					break
			if enemy != null:
				break
	var player_pt: Variant = null
	var best := PLAYER_RANGE
	for p in s.players:   # Survival / possessed: other players in front within 160 px, nearer wins
		var bp: Vector2 = p.target_point() if p.has_method("target_point") else p.position
		var dx := (bp.x - a.x) * dir
		var d := bp.distance_to(a)
		if dx > 0.0 and d < best:
			best = d
			player_pt = bp
	var target: Variant = enemy
	if player_pt != null:
		if enemy == null or best <= a.distance_to(enemy):   # a tie goes to the player
			target = player_pt
	if target == null:
		return null
	var hit: StageHit = atk.stage.hit if atk != null and atk.stage != null else null
	if hit != null and hit.room_px(position) != hit.room_px(target) and hit.ray_hit(position, target):
		return null   # other room: the line to the target must be clear (0x823c37d0 mode 3)
	return target

func _scene_targets() -> Dictionary:
	var out := {"enemies": [], "players": []}
	if atk == null:
		return out
	for e in atk._targets():
		if not is_instance_valid(e) or e.get("removed") == true or float(e.get("hp")) <= 0.0:
			continue
		if e is PvpTarget:
			if e.hittable() and is_instance_valid(e.player):
				out.players.append(e.player)
		else:
			out.enemies.append(e)
	var possessed: bool = owner_node != null and owner_node.get("possessed_by") != null
	if possessed and atk.stage != null and atk.stage.session != null:
		out.players = []
		for p in atk.stage.session.players:
			if p != owner_node and is_instance_valid(p):
				out.players.append(p)
	return out

func _hits_box(e: Node, box: Rect2) -> bool:
	for hb in (e.hurt_boxes() if e.has_method("hurt_boxes") else []):
		var r: Rect2 = hb.bounds() if hb is HitQuad else hb
		if HitCheck.overlap(box, r):
			return true
	return false

func _enemy_point(e: Node) -> Vector2:
	if e.has_method("target_point"):
		return e.target_point()
	var bs: Array = e.hurt_boxes()
	if not bs.is_empty():
		var r: Rect2 = bs[0].bounds() if bs[0] is HitQuad else bs[0]
		return r.get_center()
	return e.position

# ---- chain (0x82586828 state 0): a_u = (sin(u^2 2 pi / 450) w 50 deg + 2 angle) c_u
func _build(angle: float) -> void:
	links.clear()
	var w := clampf(absf(angle) / W_ANGLE, 0.0, 1.0)
	var sum := Vector2.ZERO
	for u in LINKS:
		var c := clampf(float(u) / 30.0, 0.0, 1.0)
		var a := (sin(float(u) * float(u) * TAU / 450.0) * w * deg_to_rad(AMP) + 2.0 * deg_to_rad(angle)) * c
		sum += Vector2(cos(a) * dir * LINK_LEN, sin(a) * LINK_LEN)
		links.append({"off": sum, "a": a})
	state = 1
	_t = 0.0
	tip = 0

func link_pos(i: int) -> Vector2:
	return anchor() + (links[i].off as Vector2)

func chain_length() -> float:   # distance of the last link from the anchor along the first-to-last chord (tests)
	return (links[LINKS - 1].off as Vector2).length() if links.size() == LINKS else 0.0

func _ready() -> void:
	z_index = DrawOrder.EFFECT_ORTHO   # start 0x82586500: layer 3, depth 25000
	if FileAccess.file_exists(SPR_DIR + "/object.json"):
		material = OpdLoader.make_material(SPR_DIR)

func step(dt: float) -> void:
	if dead:
		return
	_age += dt
	if owner_node == null or not is_instance_valid(owner_node) or (atk != null and not atk.attacking):
		_free()   # released: the swing anim ended / the owner left (+0x5c release, mode 4)
		return
	position = _body() + offset   # follows the owner
	_counter = (_counter + 1) % 7
	match state:
		0:
			_t += dt
			if _t >= AIM_AT:
				var tgt: Variant = _aim()
				if tgt != null:
					var a := anchor()
					angle_deg = clampf(rad_to_deg(atan2(tgt.y - a.y, dir * (tgt.x - a.x))), -CLAMP_ANGLE, CLAMP_ANGLE)
				else:
					angle_deg = DEFAULT_ANGLE
				_build(angle_deg)
				if atk is CharacterAttack:   # Survival online: the other consoles replay the chain from here (the hit boxes start now)
					AttackReplay.record_cast(atk, ReplayKinds.Cast.NEBULA, self, [dir, crouch, angle_deg])
		1:
			_t += dt
			tip = mini(LINKS - 1, int(clampf(_t * 10.0, 0.0, 1.0) * float(LINKS)))
			if _t >= EXTEND:
				tip = LINKS - 1
				_t = 0.0
				state = 2
		2:
			_t += dt
			if _t >= HOLD:
				_free()
				return
	if state == 1 or state == 2:
		_spark_t += dt
		if _spark_t >= SPARK_EVERY:
			_spark_t = 0.0
			var fx := AttackFx.fx_sprite(get_parent(), SPARK_ANIM, link_pos(tip))
			if fx != null:
				fx.life = SPARK_FADE
				fx.material = FxSprite.spark_material(0)   # +0x5b = 1: additive
				fx.fade_out = true
		queue_redraw()

func _free() -> void:
	dead = true
	queue_free()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

# 0x82587a00: a 4 x 4 box at the tip every frame and one at every 7th link from the frame counter (links below the tip).
func hit_rects() -> Array:
	if dead or (state != 1 and state != 2) or links.size() != LINKS:
		return []
	var out: Array = []
	out.append(Rect2(link_pos(tip) - Vector2(BOX_HALF, BOX_HALF), Vector2(2 * BOX_HALF, 2 * BOX_HALF)))
	var i := _counter
	while i < tip:
		out.append(Rect2(link_pos(i) - Vector2(BOX_HALF, BOX_HALF), Vector2(2 * BOX_HALF, 2 * BOX_HALF)))
		i += 7
	return out


## The draw parts (exe 0x82586208): links 0 .. tip - 1 = p_wpa4 frame 0 at the link point, rotation a_u x dir, mirrored by dir; the tip = frame 1, rotation a_tip x dir,
## never mirrored (part 1's flip is never written); the tip is drawn last (on top). {frame, pos (world), rot, flip_x}.
func draw_parts() -> Array:
	var out: Array = []
	if state == 0 or links.size() != LINKS:
		return out
	for i in range(0, tip):
		out.append({"frame": 0, "pos": link_pos(i), "rot": float(links[i].a) * float(dir), "flip_x": dir < 0})
	out.append({"frame": 1, "pos": link_pos(tip), "rot": float(links[tip].a) * float(dir), "flip_x": false})
	return out

func _draw() -> void:
	if frames.size() < 2:
		return
	for part in draw_parts():
		var f: Dictionary = frames[int(part.frame)]
		var tex: Texture2D = _cache.get(f.png)
		if tex == null:
			tex = load(SPR_DIR + "/" + f.png)
			_cache[f.png] = tex
		draw_set_transform(to_local(part.pos), part.rot, Vector2(-1.0 if part.flip_x else 1.0, 1.0))
		draw_texture(tex, Vector2(f.ox, f.oy))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
