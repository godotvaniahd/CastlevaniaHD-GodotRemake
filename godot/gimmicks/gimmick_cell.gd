# cell (00_02; never placed: spawned by cellController; create 0x82383918, vtable 0x821e5dd0, Init 0x82383c18, Load 0x82383e48, region slot 0x82383e90, Update 0x82383f60,
# Draw 0x82384310, messages 0x82384380, hit check 0x823873c0, jelly mesh 0x823847f8 / physics 0x82384a80 / kick 0x823852f8, burst setup 0x82385748 / step 0x82385ce0 / draw 0x82386328;
# docs/gimmicks/cell.md "RE", "pass 2a", "pass 2b"). A breakable flesh block: solid (tile 3 in the live grid) until one hit breaks it into 16 flying pieces.
# - Type table 0x821d70c8: 0 / 1 / 2 = 32 / 64 / 128 px, cell0_01 / 00 / 02, broken by player-side attacks and by the regions below; 3 / 4 / 5 the same sizes (cell1_01 / 00 / 02 + _nrm), broken only by
#   enemy-side regions whose owner has object flag 0x40 (Menace ctor 0x8229d490 and Brauner ctor 0x82268368: in 00_02 only Menace's attacks).
# - States (+0x108): 0 request textures (type 7: wait forever) -> 1 mesh setup, start delay frand(0, 1) -> 2 timer to the delay (drawn, not breakable) -> 3 jelly physics (types 0..2) +
#   hit check; a hit: broken, tiles cleared to 0, burst setup, SE 0x119 at the centre -> 4 burst step until every piece's life is 0 -> 5 dead.
# - Init: tile byte 3 written under every 16 x 16 cell of the block from (x - w/2 + 1, y - h/2 + 1); region = the block + 4 px each side.
# - Strength: player-side region 200 along the attack direction; flagged enemy-side region = |knock| capped at 600.
# Player attack direction (0x82227f00, read 2026-12-05): the attack region's knock vector (swings: held x / facing +-1, 0; shots: their velocity), centre difference only for a zero vector.
# Types 3..5 shader = dchd_normalmap, decoded from the PS3 demo's RSX microcode (tools/rsx_fp_dis.py; docs/gimmicks/viscera.md "Shader").
# Online (M4/09 relays, cellController.md fix 6): a hit goes 0x205 -> the controller (GimmickCellController.relay_hit) -> net_send of the quantized event word; every console's
# copy breaks from the broadcast (the controller's net_recv -> message_impulse); the attacker's console (player attacks, types 0..2) / the host (enemy regions, every type) runs the hit check.
class_name GimmickCell extends Node2D

const SIZES := [32, 64, 128, 32, 64, 128]
const TEXTURES := ["cell0_01", "cell0_00", "cell0_02", "cell1_01", "cell1_00", "cell1_02"]   # 0x821d70b0
const DIR := "res://assets/gimmicks_arc/"
const SE_BREAK := 0x119          # SE_GM_CELL_TSUBUSU2
const PLAYER_STRENGTH := 200.0   # 0x821d7aa4
const KNOCK_CAP := 600.0         # 0x821c6d4c
const NODES := 5
const K := 90.0                  # +0x6b0
const DAMP := 0.95
const ENERGY_MIN := 0.06
const KICK_INNER := 40.0
const KICK_BORDER := 130.0
const PIECES := 16
const VIEW_MARGIN := 256.0
const EMPTY := [-1, Rect2(), [], Rect2()]
const GRAVITY := 500.0
const PIECE_LIFE := 1.2          # x size / 8 (pass 2c: burst setup life = 1.2 x h x 0.25 x 0.5)
const SE_BURST_SMALL := 0x119    # type table word +4, types 0..2 (burst setup 0x82385748)
const SE_BURST_ENEMY := 0x19f    # types 3..5 (SE_GM_SHOKUDAI_HAKAI_STONE)
const DENT_PLAYER := 0.125       # 0x821dc450: dent depth = w x 0.125 (neighbours x 0.5)
# dchd_normalmap (as GimmickViscera.SHADER): f = dot(normalize(L), 2 nrm - 1) / normalize(L).z; out = (tex.rgb x f, tex.a) x vertex colour, clamped 0..1 by the target.
const NORMAL_SHADER := """shader_type canvas_item;
uniform sampler2D nrm : filter_linear, repeat_enable;
uniform vec3 light_dir = vec3(0.0, 0.0, 1.0);
// Fragment COLOR already includes an unscrolled texture sample.
varying vec4 vertex_tint;
void vertex() {
	vertex_tint = COLOR;
}
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec3 n = texture(nrm, UV).xyz * 2.0 - 1.0;
	vec3 l = normalize(light_dir);
	float f = dot(l, n) / l.z;
	COLOR = clamp(vec4(c.rgb * f, c.a) * vertex_tint, 0.0, 1.0);
}
"""

const NET_VARS := ["variant", "state", "broken", "dead", "burst_done", "timer", "delay", "energy", "dir", "strength"]   # online: the break is shared, the jelly motion is each console's own
var type := 0                    # +0x10c
var size := 32                   # w = h
var state := 0                   # +0x108
var broken := false              # +0x2858
var dead := false                # +0x2859
var variant := 0                 # +0x118 = rand(0, 2)
var corners := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])   # types 3..5 quad corners TL, TR, BR, BL (+0x27fc..+0x2804, written at load, fix 13)
var delay := 0.0                 # +0x6b8
var timer := 0.0                 # +0x11c
var energy := 1.0                # +0x6ac
var quiver_t := 0.0
var jclock := 0.0                # the jelly clock (+0x11c)
var node_count := 0              # 25 once the mesh is set up
var rest := PackedVector2Array()   # per node (5 x 5, row-major): rest position (y up)
var disp := PackedVector2Array()   # displacement
var vel := PackedVector2Array()
var drawn := PackedVector2Array()  # the last drawn vertex (node_pos) per node: a redraw is queued only when one changes
var pinned := PackedByteArray()    # 0 / 1 flags
var dent := PackedByteArray()
var border := PackedByteArray()
var kicked := PackedByteArray()
var kick := PackedFloat64Array()   # kick delay
var table := PackedInt32Array()    # neighbour indices (types 0..2)
var dir := Vector2.ZERO          # +0x284c / +0x2850 (y down here)
var strength := 0.0              # +0x2854
var pieces: Array = []
var controller: Node = null
var tex: Texture2D = null
var nrm: Texture2D = null
var hit: StageHit = null
var so: Node = null
var mat: ShaderMaterial = null
var kicks := 0
var burst_done := false
var redraw_pending := false
var seen := true                 # on screen in the last update (_in_view)

static func add_to(p_so: Node, centre: Vector2, p_type: int, p_ctrl: Node = null) -> GimmickCell:
	var c := GimmickCell.new()
	c.type = p_type
	c.size = SIZES[p_type] if p_type >= 0 and p_type < 6 else 0
	c.position = centre
	c.controller = p_ctrl
	c.so = p_so
	c.hit = p_so.get("hit")
	c.z_index = DrawOrder.layer_depth(3, 20000.0)   # layer 3 ORTHO2D depth 20000 (pass 2c): in front of the characters
	p_so.add_child(c)
	c.init_cell()
	return c

func _tiles(v: int) -> void:   # every 16 x 16 cell under the block, from (x - w/2 + 1, y - h/2 + 1): w / 16 x h / 16 cells (0x823c21a8)
	if hit == null:
		return
	var x0 := int(position.x - size * 0.5 + 1.0)
	var y0 := int(position.y - size * 0.5 + 1.0)
	for j in size / 16:
		for i in size / 16:
			hit.set_type((x0 + i * 16) >> 4, (y0 + j * 16) >> 4, v)

func hurt_rect() -> Rect2:   # region +0x2818..+0x2824: the block + 4 px each side
	return Rect2(position.x - size * 0.5 - 4.0, position.y - size * 0.5, size + 8.0, size)

func init_cell() -> void:   # Init 0x82383c18
	if size == 0:
		return
	_tiles(3)
	variant = randi() % 2   # Load 0x82383e48: rand(0, 2)
	corners = roll_corners(type, variant)
	if type < 3 and so != null and "candles" in so:
		so.candles.append(self)   # types 0..2: any player-side attack (the shared candle list: hurt_rect / take_hit)
	_load_textures()

func _load_textures() -> void:   # 0x823844e0
	var n: String = TEXTURES[type]
	var p: String = DIR + n + "/" + n + ".png"
	if ResourceLoader.exists(p):
		tex = load(p)
	if type >= 3:
		var pn: String = DIR + n + "/" + n + "_nrm.png"
		if ResourceLoader.exists(pn):
			nrm = load(pn)
			var gc := controller as GimmickCellController
			if gc != null and gc.shared_mat != null:
				mat = gc.shared_mat
			else:
				var sh := Shader.new()
				sh.code = NORMAL_SHADER
				mat = ShaderMaterial.new()
				mat.shader = sh
				mat.set_shader_parameter("nrm", nrm)
				if gc != null:
					gc.shared_mat = mat
			material = mat

# ---- jelly mesh 0x823847f8: 25 nodes (5 x 5); rest = (col w / 4 - w / 2, h / 2 - row h / 4) with y UP; displacement state from 0; centre pinned
func _mesh_setup() -> void:
	var cnt := NODES * NODES
	rest.resize(cnt)
	disp.resize(cnt)
	vel.resize(cnt)
	drawn.resize(cnt)
	pinned.resize(cnt)
	dent.resize(cnt)
	border.resize(cnt)
	kicked.resize(cnt)
	kick.resize(cnt)
	for n in cnt:
		var col := n % NODES
		var row := n / NODES
		var is_border := col == 0 or col == NODES - 1 or row == 0 or row == NODES - 1
		rest[n] = Vector2(col * size / 4.0 - size / 2.0, size / 2.0 - row * size / 4.0)
		disp[n] = Vector2.ZERO
		vel[n] = Vector2.ZERO
		kick[n] = randf_range(0.0, 0.3) if is_border else randf_range(0.0, 0.5)
		kicked[n] = 0
		pinned[n] = 1 if n == 12 else 0
		dent[n] = 0
		border[n] = 1 if is_border else 0
		drawn[n] = node_pos(n)
	node_count = cnt
	if type < 3:
		table = _neighbours()
	energy = 1.0
	jclock = 0.0
	quiver_t = 0.0

static func _neighbours(w := NODES) -> PackedInt32Array:   # w x w grid, 4 entries per node: up, down, left, right; a missing neighbour is the node itself (contributes disp - disp = 0 to the spring sum)
	var out := PackedInt32Array()
	for n in w * w:
		var col := n % w
		out.append(n - w if n >= w else n)
		out.append(n + w if n < w * (w - 1) else n)
		out.append(n - 1 if col > 0 else n)
		out.append(n + 1 if col < w - 1 else n)
	return out

# kick 0x823852f8: inner node velocity += (frand(-40, 40), frand(-40, 40)); border nodes += normalize(rest) x 130 under the parity rules (INFERRED reading)
func _kick(n: int) -> Vector2:   # the velocity it adds
	kicks += 1
	if border[n] == 0:
		return Vector2(randf_range(-KICK_INNER, KICK_INNER), randf_range(-KICK_INNER, KICK_INNER))
	var col := n % NODES
	var row := n / NODES
	var on_tb := row == 0 or row == NODES - 1
	var on_side := col == 0 or col == NODES - 1
	if (on_tb and n % 2 == 0) or (on_side and row % 2 == 0):
		return rest[n].normalized() * KICK_BORDER
	return Vector2.ZERO

# physics 0x82384a80 (types 0..2, state 3, every frame)
func _dents(players: Array) -> void:   # 0x82386ef8 (pass 2c): the 0x204 contacts = the standing players' feet; the five top-row pin flags are cleared every frame first
	for n in NODES:
		dent[n] = 0
	if players.is_empty():
		return
	var h := float(size)
	var r := hurt_rect()
	for p in players:
		if not is_instance_valid(p) or not ("fx" in p) or not p.on_ground or p.dead:
			continue
		if not r.has_point(Vector2(p.fx, p.fy + 1.0)):
			continue
		var best := -1
		var bd := h
		for n in NODES:
			var dd := absf(p.fx - (position.x + rest[n].x))
			if dd < bd:
				bd = dd
				best = n
		if best < 0:
			continue
		dent[best] = 1
		disp[best] = Vector2(disp[best].x, -size * DENT_PLAYER)
		for m in [best - 1, best + 1]:
			if m < 0 or m >= NODES:
				continue
			if absf(p.fx - (position.x + rest[m].x)) <= h * 0.0625 + h * 0.25:
				dent[m] = 1
				disp[m] = Vector2(disp[m].x, -size * DENT_PLAYER * 0.5)

func _jelly(dt: float) -> void:
	var d := pow(DAMP, 60.0 * dt)
	jclock += dt
	energy *= d
	var damp := energy >= ENERGY_MIN
	var ds := disp   # local names: a member access per node and frame was half of the cost (227 cells on 00_02, M6/01)
	var vs := vel
	var tb := table
	for n in node_count:
		if pinned[n] != 0 or dent[n] != 0:   # a pinned node is neither spring- nor velocity-integrated (0x82384a80 skips +0x28 != 0)
			continue
		var v := vs[n]
		if damp:
			v *= d
		if kicked[n] == 0 and jclock > kick[n]:
			kicked[n] = 1
			v += _kick(n)
		var dn := ds[n]
		var k4 := n * 4
		vs[n] = v + ((ds[tb[k4]] - dn) + (ds[tb[k4 + 1]] - dn) + (ds[tb[k4 + 2]] - dn) + (ds[tb[k4 + 3]] - dn)) * K * dt
	for n in node_count:   # second loop of 0x82384a80: positions move only after every velocity is updated (one combined loop diverged: ch3 cells grew to the screen)
		if pinned[n] == 0 and dent[n] == 0:
			ds[n] += vs[n] * dt
	disp = ds
	vel = vs
	if energy < ENERGY_MIN:   # settled: after 1 s the cell quivers again (new delays frand(0, 0.3), kicks re-armed)
		quiver_t += dt
		if quiver_t >= 1.0:
			quiver_t = 0.0
			jclock = 0.0
			energy = 1.0
			for n in node_count:
				kick[n] = randf_range(0.0, 0.3)
				kicked[n] = 0

func _refresh_drawn() -> bool:   # true when a drawn (whole-pixel) vertex changed since the last draw
	var ds := disp
	var rs := rest
	var dr := drawn
	var changed := false
	for n in node_count:   # node_pos(n) inlined (the hot path)
		var dp := ds[n] * (0.5 if border[n] != 0 else 1.0)
		var p := Vector2(rs[n].x + int(dp.x), -(rs[n].y + int(dp.y)))
		if p != dr[n]:
			dr[n] = p
			changed = true
	if changed:
		drawn = dr
	return changed

## Does the camera show the block (with a margin for the wobble and one frame of camera travel)? Without a camera: yes. The view is worked out once per physics frame and kept on the stage.
func _in_view() -> bool:
	if so == null or not is_inside_tree():
		return true
	var view: Rect2 = _shared()[1]
	return not view.has_area() or view.has_point(global_position)

## What every cell of the stage needs once per physics frame, kept on the stage: [frame, camera view (no area = no camera), flagged boxes, their outer bound].
func _shared() -> Array:
	var frame := Engine.get_physics_frames()
	var cache: Array = so.get_meta("cell_shared", EMPTY)
	if cache[0] == frame:
		return cache
	var view := Rect2()
	var cam := get_viewport().get_camera_2d() if is_inside_tree() else null
	if cam != null:
		var area := get_viewport_rect().size / cam.zoom
		view = Rect2(cam.get_screen_center_position() - area * 0.5, area).grow(VIEW_MARGIN)
	var boxes := _scan_flagged_boxes()
	var bound := Rect2()
	for i in boxes.size():
		bound = boxes[i] if i == 0 else bound.merge(boxes[i])
	cache = [frame, view, boxes, bound]
	so.set_meta("cell_shared", cache)
	return cache

func is_breakable_by_player() -> bool:
	return type < 3

# ---- break: hit check 0x823873c0 / message 0x205
func take_hit(_power: float, by: Node2D = null) -> bool:   # a player-side region (types 0..2 only: types 3..5 are not on the candle list)
	if type >= 3 or state != 3 or broken:
		return false
	var net := _net()
	if net != null and by != net.local_player():
		return false   # online only the attacker's console decides (0x205 -> controller -> 0x210); the others break from the broadcast
	var d := Vector2(1, 0)   # attack direction 0x82227f00 (fix 15, 17): the attack region's knock vector when non-zero, else cell region centre - attack region centre
	if has_meta("attack_knock"):
		d = get_meta("attack_knock") as Vector2
		remove_meta("attack_knock")
		remove_meta("attack_centre")
	elif has_meta("attack_centre"):
		d = hurt_rect().get_center() - (get_meta("attack_centre") as Vector2)   # a zero knock vector (effect / stage regions): the centre-difference fallback
		remove_meta("attack_centre")
	elif by != null and is_instance_valid(by):
		d = position - (by.position + Vector2(0, -16))   # no attack box known (a message relay): attacker -> cell stand-in
	var imp := player_impulse(d)
	if net != null and controller is GimmickCellController:
		(controller as GimmickCellController).relay_hit(self, imp)   # the break itself arrives with the broadcast (the controller's net_recv)
		return true
	_break(imp, imp.length())
	return true

func _net() -> StageObjects:   # the stage when an online session drives it, else null
	var s := so as StageObjects
	return s if s != null and s.online() else null

# Player-side region impulse (read 2026-11-16): d = normalize(attack direction, zero passes through), impulse = (d.x x 200, -d.y x 200); the exe negates y because its piece space is
# render y-up, Godot's pieces are y-down, so here the same impulse is (d.x x 200, d.y x 200).
static func player_impulse(d: Vector2) -> Vector2:
	return d.normalized() * PLAYER_STRENGTH

func take_enemy_region(region_centre: Vector2, knock := Vector2.ZERO) -> bool:   # a flagged enemy-side region (every type): |knock| capped at 600
	if state != 3 or broken:
		return false
	if _net() != null and controller is GimmickCellController:   # online only the host's enemies run: its region hit is relayed like a player's (flag 1 when |knock| > 205)
		(controller as GimmickCellController).relay_hit(self, knock if knock.length() <= KNOCK_CAP else knock.normalized() * KNOCK_CAP)
		return true
	var k := knock
	var s := minf(k.length(), KNOCK_CAP)   # fix 16: a zero knock vector = direction 0, strength 0 (the pieces only fall)
	_break(k, s)
	return true

func message_impulse(v: Vector2) -> void:   # 0x205 {vector} while not broken (the controller's break order / relay)
	if not broken and state >= 3:
		_break(v, v.length())

func _break(d: Vector2, s: float) -> void:
	broken = true
	dir = d.normalized()   # zero stays zero (the engine normalize passes (0, 0) through)
	strength = s

func _start_burst() -> void:   # 0x82385748
	_tiles(0)   # the region slot: every grid cell of the block cleared to 0
	pieces.clear()
	var q := size / 4.0
	for k in PIECES:
		var col := k & 3
		var row := k >> 2
		var ang := deg_to_rad(randf_range(-40.0, 40.0))
		var sp := randf_range(-100.0, 100.0) + strength
		pieces.append({"col": col, "row": row, "pos": Vector2(col * q + q * 0.5 - size / 2.0, row * q + q * 0.5 - size / 2.0), "rate": randf_range(1.0, 8.0),
			"life": PIECE_LIFE * size / 8.0, "scale_k": randf_range(0.5, 2.0), "vel": dir.rotated(ang) * sp, "angle": 0.0, "spin": randf_range(-3.0 * PI, 3.0 * PI)})
		_piece_mesh(pieces[k])
	timer = 0.0
	SePlayer.play(SE_BURST_ENEMY if type >= 3 else SE_BURST_SMALL, position)   # the type table's word +4

# Each piece is a 3 x 3 mini-jelly (pass 5, y up, spacing s = h / 8 about the piece centre): every node but the pinned centre rests at distance s, and starts displaced back onto the square.
func _piece_mesh(p: Dictionary) -> void:
	var s := size * 0.125
	var prest := PackedVector2Array()
	var pdisp := PackedVector2Array()
	var pvel := PackedVector2Array()
	for n in 9:
		var sq := Vector2(n % 3 - 1, 1 - n / 3) * s
		var r := sq.normalized() * s
		prest.append(r)
		pdisp.append(sq - r)
		pvel.append(Vector2.ZERO)
	p["rest"] = prest
	p["disp"] = pdisp
	p["jvel"] = pvel

func _piece_springs(p: Dictionary, nb: PackedInt32Array, dt: float) -> void:
	var pdisp: PackedVector2Array = p.disp
	var pvel: PackedVector2Array = p.jvel
	var d := pow(DAMP, 60.0 * dt)
	for n in 9:
		if n == 4:
			continue
		var sum := Vector2.ZERO
		for m in 4:
			sum += pdisp[nb[n * 4 + m]] - pdisp[n]
		pvel[n] = pvel[n] * d + sum * K * dt
	for n in 9:   # positions move only after every velocity is updated
		pdisp[n] += pvel[n] * dt
	p.disp = pdisp
	p.jvel = pvel

func piece_node(p: Dictionary, n: int) -> Vector2:   # mini-jelly node (row-major from the top left), y up, from the piece centre
	return p.rest[n] + p.disp[n]

func _burst_step(dt: float) -> bool:   # 0x82385ce0: false when every piece's life is 0
	var alive := false
	var nb := _neighbours(3)
	for p in pieces:
		_piece_springs(p, nb, dt)
		p.life = maxf(p.life - p.rate * dt, 0.0)   # rate = frand(1, 8): the raw life is in 1.2 x h / 8 units
		p.vel.y += GRAVITY * dt   # gravity 500 px/s^2 (y down here; the exe works y up with y -= 500 dt)
		p.pos += p.vel * dt
		p.angle += p.spin * dt
		if p.life > 0.0:
			alive = true
	return alive

# ---- Update 0x82383f60
func step(dt: float) -> void:
	if size == 0:
		return
	if type >= 3 and controller != null and state >= 2 and state <= 4:
		var gc := controller as GimmickCellController
		if mat != null and gc != null and gc.light_frame != Engine.get_physics_frames():   # the controller's sway cone vector = the dchd_normalmap light vector MaterialParams[0]; the material is shared, set once per frame
			gc.light_frame = Engine.get_physics_frames()
			mat.set_shader_parameter("light_dir", gc.sway_vec)   # cone vector (cos a sin b, -sin a, cos a cos b), unit length
	match state:
		0:   # request textures; type 7 (no row) waits forever
			state = 1
		1:   # textures ready: mesh setup, start delay frand(0, 1), timer 0
			_mesh_setup()
			redraw_pending = true
			delay = randf_range(0.0, 1.0)
			timer = 0.0
			state = 2
		2:
			timer += dt
			if timer >= delay:
				timer = 0.0
				state = 3
		3:
			if not broken:
				seen = _in_view()
				if type < 3 and seen:   # nobody sees it: the wobble (picture only, each console its own) rests
					_dents(so.players if so != null and "players" in so else [])
					_jelly(dt)
				if not broken:
					_enemy_check()
			if broken:   # the next Update: its own SE 0x119, tiles cleared, burst setup (+ the type table SE), timer 0
				SePlayer.play(SE_BREAK, position)
				_start_burst()
				state = 4
		4:
			timer += dt
			if not _burst_step(dt):
				dead = true
				state = 5
				visible = false
				if so != null and "candles" in so:
					so.candles.erase(self)
				queue_free()
	# a redraw only when the picture changes: the mesh just built, a drawn (whole-pixel) vertex moved, or a burst frame (types 3..5 are one static quad)
	if state == 4 or (state == 3 and type < 3 and not broken and seen and _refresh_drawn()) or (redraw_pending and state >= 2):
		redraw_pending = false
		queue_redraw()

# every type: a region of an enemy whose owner carries object flag 0x40 (Menace, Brauner: the only owners in the exe; 0x823873c0 mask bit 6: 0x40000041 for types 0..2, 0x40000040 for 3..5)
func _flagged_boxes() -> Array:   # the contact boxes (Rect2) of the living Menace / Brauner enemies (object flag 0x40) of the stage; one scan of all enemies per physics frame (_shared), not one per cell
	return _shared()[2]

func _scan_flagged_boxes() -> Array:
	var out := []
	for e in (so.all_enemies() if so.has_method("all_enemies") else []):
		if not is_instance_valid(e) or not (e is EnemyMenace or e is EnemyBrauner) or e.removed or e.hp <= 0.0:
			continue
		for b in e.contact_boxes():
			if b is Rect2:
				out.append(b)
	return out

func _enemy_check() -> void:
	if so == null:
		return
	var sh := _shared()
	var boxes: Array = sh[2]
	if boxes.is_empty():
		return
	var r := hurt_rect()
	if not r.intersects(sh[3]):
		return
	var net := _net()
	if net != null and not net.is_host():
		return   # a remote copy never runs its own hit check
	for b in boxes:
		if r.intersects(b):
			take_enemy_region(b.get_center())
			return

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

# ---- draw: 4 x 4 deformed quads (0x82384f40; vertex = rest + displacement, halved on the 16 border nodes, UV = rest-grid fraction INFERRED); state 4 the burst pieces
func node_pos(n: int) -> Vector2:   # node n drawn position (y down), local to the cell centre
	var dp: Vector2 = disp[n] * (0.5 if border[n] != 0 else 1.0)
	dp = Vector2(int(dp.x), int(dp.y))   # truncated toward zero to whole pixels (fctiwz, 0x82384f40)
	var v: Vector2 = rest[n] + dp
	return Vector2(v.x, -v.y)

var _grid_uv := PackedVector2Array()             # the 5 x 5 nodes' texture points (variant and texture of this cell)
static var _grid_index := PackedInt32Array()

func _draw() -> void:
	if tex == null or size == 0:
		return
	if state == 4:
		_draw_burst()
		return
	if node_count == 0 or state < 2:
		return
	if type >= 3:   # types 3..5 = ONE quad (0x82384f40: cols = rows = 1); vertex colours = `corners` (written at load, fix 13)
		var hs := size * 0.5
		var cp := PackedVector2Array([Vector2(-hs, -hs), Vector2(hs, -hs), Vector2(hs, hs), Vector2(-hs, hs)])
		_quad(cp, _uvs(0, 0, 1, 1), Color.WHITE, corners)
		return
	var pts := PackedVector2Array()
	pts.resize(node_count)
	for n in node_count:
		pts[n] = node_pos(n)
	if _grid_uv.is_empty():
		for n in node_count:   # corner of a quad of _uvs: neighbouring quads agree on it
			var col := mini(n % NODES, NODES - 2)
			var row := mini(n / NODES, NODES - 2)
			_grid_uv.append(_uvs(col, row, 4, 4)[[0, 1, 3, 2][n % NODES - col + 2 * (n / NODES - row)]])
	if _grid_index.is_empty():
		for row in NODES - 1:
			for col in NODES - 1:
				var n := row * NODES + col
				_grid_index.append_array([n, n + 1, n + NODES + 1, n, n + NODES + 1, n + NODES])   # two triangles per quad, as _quad
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _grid_index, pts, PackedColorArray([Color.WHITE]), _grid_uv, PackedInt32Array(), PackedFloat32Array(), tex.get_rid())

# UV of quad (c, r) of a cols x rows grid = (c / cols, r / rows) .. ((c + 1) / cols, (r + 1) / rows); the outer edge is pulled in by half a texel (0x823876b8)
func _uvs(col: int, row: int, cols: int, rows: int) -> PackedVector2Array:
	var tw := float(tex.get_width()) if tex != null else 1.0
	var th := float(tex.get_height()) if tex != null else 1.0
	var u0 := float(col) / cols + (0.5 / tw if col == 0 else 0.0)
	var u1 := float(col + 1) / cols - (0.5 / tw if col == cols - 1 else 0.0)
	var v0 := float(row) / rows + (0.5 / th if row == 0 else 0.0)
	var v1 := float(row + 1) / rows - (0.5 / th if row == rows - 1 else 0.0)
	if variant == 1:   # fix 14: the variant mirrors u (u = 1 - u, step -du; cell draw 0x82384f40 and burst draw 0x82386328 pass +0x118 to 0x823876b8)
		u0 = 1.0 - u0
		u1 = 1.0 - u1
	return PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])

# one textured quad as two triangles (draw_polygon fails to triangulate a quad whose corners cross or collapse)
func _quad(pts: PackedVector2Array, uvs: PackedVector2Array, col: Color, cols := PackedColorArray()) -> void:
	for t in [[0, 1, 2], [0, 2, 3]]:
		var tp := PackedVector2Array([pts[t[0]], pts[t[1]], pts[t[2]]])
		if absf((tp[1] - tp[0]).cross(tp[2] - tp[0])) < 1e-6:
			continue
		var cc := PackedColorArray([col, col, col]) if cols.size() < 4 else PackedColorArray([cols[t[0]], cols[t[1]], cols[t[2]]])
		draw_primitive(tp, cc, PackedVector2Array([uvs[t[0]], uvs[t[1]], uvs[t[2]]]), tex)   # no triangulation (slivers made draw_polygon print errors)

func alpha_of(life: float) -> float:   # n = life x 8 / h; 1 when n >= 0.3 (0x821c1240), else clamp(n x 3.3333, 0, 1)
	var n := life * 8.0 / size
	return 1.0 if n >= 0.3 else clampf(n * 3.3333, 0.0, 1.0)

func _draw_burst() -> void:   # 0x82386328: 8 x 8 quads; each piece = 2 x 2 quads of its 3 x 3 mini-jelly (rest + displacement), rotated by the spin angle, corners truncated to whole pixels
	for p in pieces:
		if p.life <= 0.0:
			continue
		var col := Color(1, 1, 1, alpha_of(p.life))
		var rot: float = p.angle
		for sr in 2:
			for sc in 2:
				var pts := PackedVector2Array()
				for cn in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
					var nd := piece_node(p, (sr + int(cn.y)) * 3 + sc + int(cn.x))
					var lp: Vector2 = Vector2(nd.x, -nd.y).rotated(rot) + p.pos
					var wp := position + lp
					pts.append(Vector2(int(wp.x), int(wp.y)) - position)
				_quad(pts, _uvs(int(p.col) * 2 + sc, int(p.row) * 2 + sr, 8, 8), col)

# Corner colours (Load 0x82383e48 -> 0x823846a8, batch 5 read, fix 13): types 0..2 white; types 3..5: r = frand(0, 100); r < 12.5 all white; else i, j = rand(0, 6), level(k) = (k + 5) x 20 for
# k = 0..4, 255 for k = 5: bottom-right (+0x27fc) = grey level(i), bottom-left (+0x2800) = grey level(j), the non-white top corner (+0x2804) = grey min(int(0.9 x (level(i) + level(j))), 255);
# alpha 255. Corner order TL, TR, BR, BL = (white, top, grey(j) = +0x2800, grey(i) = +0x27fc) for variant 0, (top, white, same BR, same BL) for variant 1: only the top pair swaps
# (cellController.md / cell.md pass 4, 2026-12-05).
static func level_of(k: int) -> int:
	return 255 if k >= 5 else (k + 5) * 20

static func roll_corners(t: int, v: int, rnd := RandomNumberGenerator.new()) -> PackedColorArray:
	var w := Color.WHITE
	if t < 3 or rnd.randf_range(0.0, 100.0) < 12.5:
		return PackedColorArray([w, w, w, w])
	var li := level_of(rnd.randi_range(0, 5))
	var lj := level_of(rnd.randi_range(0, 5))
	var br := Color8(lj, lj, lj)   # +0x2800
	var bl := Color8(li, li, li)   # +0x27fc
	var tg := mini(int(0.9 * float(li + lj)), 255)
	var top := Color8(tg, tg, tg)
	if v == 1:
		return PackedColorArray([top, w, br, bl])   # variant 1: only the top pair swaps
	return PackedColorArray([w, top, br, bl])

# The player attack that hit this cell (note_attack from the attack walks, before hit_candle): the box overlapping the cell's region; its centre is the attack region centre of 0x82227f00.
## Break walls (+0x1a4) and candles (+0x16c) read the same vector; a candle also the attacking object's knock value (+0x18 -> +0x168) for the speed of its pieces.
static func note_attack(c: Object, boxes: Array, knock := Vector2.ZERO, speed := 0.0) -> void:
	c.set_meta("attack_speed", speed)
	var b = null
	for hb in HitCheck.rects_of(c):
		b = HitCheck.first(boxes, hb)
		if b != null:
			break
	if b == null:
		return
	var r: Rect2 = b if b is Rect2 else b.bounds()
	c.set_meta("attack_centre", r.get_center())
	if knock != Vector2.ZERO:   # the attack region's knock vector (swings CharacterAttack.knock_vec(), shots their velocity); zero keeps the centre fallback
		c.set_meta("attack_knock", knock)
	elif c.has_meta("attack_knock"):
		c.remove_meta("attack_knock")

## The noted hit direction of `c` (its centre `at`): the attack's vector, else centre - attack box centre; ZERO when nothing was noted.
static func noted_push(c: Object, at: Vector2) -> Vector2:
	if c.has_meta("attack_knock"):
		return c.get_meta("attack_knock")
	return at - (c.get_meta("attack_centre") as Vector2) if c.has_meta("attack_centre") else Vector2.ZERO
