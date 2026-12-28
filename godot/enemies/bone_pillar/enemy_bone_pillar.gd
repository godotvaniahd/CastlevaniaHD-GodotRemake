# Bone Pillar ("honeb") per docs/enemies/honeb.md (checklist run 2026-11-02). The set.dat entry is the pillar controller (vtable 0x821e4450); it builds a
# stack of skulls (vtable 0x821e43a0), each its own enemy with EnemyParam HP. This node is one skull; make_stack() returns the skulls above it.
# param low nibble = skull count, clamped 1..15. Slot i sits 27 px (0x821d9c34) above slot i - 1; a skull whose slot is inside a tile is left out.
# Slots (controller aux 0x82329310 + top point 0x823284e8, read 2026-11-07): skull 0's slot is its landed point (never moves offline); skull i+1's slot
# = skull i's slot - 27 while skull i is alive, = skull i's slot once it is removed (+0x1d2, set by the kill at once). A skull above its slot falls
# (Think 0x82326ff8: vy += 600 dt + 0.5 T^2 per frame, T = the fall time) and snaps onto it (x and y, velocity 0).
# The controller registers ONE room object for the whole pillar (driver 0x82328998 -> 0x823c40f8 kind 3 = solid): x +-10 around skull 0, from the top
# point (top alive slot - 27) down to skull 0's slot; re-registered when the alive count changes, dropped at 0. Godot: `Column` (StageHit.movers).
# Skull boxes 0x82327d00 register flags part(+0x40 = 0, never set) | 0x40000008 = hittable only, no contact damage.
# Think states (+0xf3b8): 0 dormant (frame part 0 = OPD frame 0 drawn, body sprite hidden) until the target point is in the same room and within 192 px;
# 1 idle (anim 0, wait rand(20, 40) * 0.1 s, hard rand(15, 20) * 0.1; counts down only within 128 px, the room test uses (x, y - 15)); at 0:
# the target ahead (dx x dir >= 0, dir = +1 for flip != 0) -> 2 attack (anim 1 open, anim 2 hold frand(0.1, 0.5), anim 3 + fire flag), else 3 turn
# (anim 4, then the side flips, wait += 1 s). 4 dying: the 7 parts of frame 21 fade (alpha 255 - step per update, step rand(4, 8) = 4..7 each) while
# moving by the part integrator (initial velocity (0, frand(60, 120)) = downwards, spin 0, restitution 0.1, gravity 400); 5 gone.
# Boxes 0x82327d00: the first frame box of the visible body sprite (else frame part 0), x widened 6 px (0x821bd5bc) each side, flags | 0x40000008; none while dying.
# Hooks: is_solid(p), room_at(p), spawn_shot(fireball).
class_name EnemyBonePillar extends EnemyBase
const S_DORMANT := 0
const S_IDLE := 1
const S_ATTACK := 2
const S_TURN := 3
const S_DEAD := 4
const S_GONE := 5
const STEP := 27.0              # 0x821d9c34 (the top point constant 0x821f8e90 is the same)
const GRAVITY := 600.0         # 0x821c6d4c
const WAKE_RANGE := 192.0     # 0x82103bec
const FIRE_RANGE := 128.0     # 0x821c0708
const MOUTH := Vector2(20, -14)   # 0x820f8cdc, 0x821f96d0
const ROOM_DY := 15.0           # 0x821f8a70: the idle-state room test point is (x, y - 15)
const BOX_PAD := 6.0            # 0x821bd5bc
const DIE_FRAME := 21           # frame part +0xf8[1] (Load 0x82326bc8: 0x82242c88(this, 0x15))
const DIE_GRAVITY := 400.0      # +0xf354 = 0x821eb7e0
const DIE_REST := 0.1           # f2 of 0x82247d00 (0x821037d8)
const DIE_VY_MIN := 60.0        # 0x821c3000
const DIE_VY_MAX := 120.0       # 0x821c3110
# frame 21 parts [ox, oy, w, h] (OPD, feet origin)
const DIE_PARTS := [[4, -8, 16, 8], [-2, -6, 16, 8], [2, -19, 16, 8], [2, -14, 16, 8], [-8, -16, 24, 16], [-6, -28, 24, 16], [-17, -28, 16, 16]]

var param := 1
var below: EnemyBonePillar = null
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var wait := 0.0                 # +0xf3c4
var hold := 0.0                 # +0xf3c0
var sub := 0                    # +0xf3bc
var fall_vy := 0.0
var shots := 0
var dying := false              # death running (skulls above stop resting on this one at once)
var parts: Array = []           # [sprite, velocity, alpha, fade step, contacts]
var root_skull: EnemyBonePillar = null   # skull 0 (the controller's first skull)
var slot_gap := 1               # stack slots between this skull and `below` (a slot inside a tile made no skull: it counts as an alive one)
var base_slot := Vector2.ZERO   # skull 0: +0xf3b0 / +0xf3b4 after the first-frame placement
var placed := false             # the controller put this skull on its slot (skull 0: landed, +0xf3a6)

func make_stack() -> Array:
	var n := clampi(param & 0xf, 1, 15)
	var out := []
	var prev := self
	var prev_i := 0
	root_skull = self
	for i in range(1, n):
		var slot := position - Vector2(0, STEP * i)
		if hit != null and hit.floor_ofs(int(slot.x), int(slot.y), false, true) != 0:   # 0x82328df0: a slot inside a tile is skipped (+0xe = 0)
			continue
		var s: EnemyBonePillar = get_script().new()
		s.param = 1
		s.position = slot
		s.below = prev
		s.root_skull = self
		s.slot_gap = i - prev_i
		prev_i = i
		s.facing = facing
		s.is_solid = is_solid
		s.room_at = room_at
		s.spawn_shot = spawn_shot
		s.hit = hit
		out.append(s)
		prev = s
	return out

func _init_state() -> void:
	state = S_DORMANT
	sub = 0
	show_frame(0)   # dormant: the frame part (OPD frame 0), the body sprite stays hidden until the wake
	if below == null and hit != null:   # first Think (+0xf3a5 = 0): lift out of the floor, else a 256 px line probe (0x823c37d0) down to it
		var ofs := hit.floor_ofs(int(position.x), int(position.y), false, true)
		if ofs != 0:
			position.y += ofs
		else:
			var h := hit.ray_cast(position, position + Vector2(0, 256), 3, true)
			if h != Vector2.INF:
				position.y = h.y + hit.floor_ofs(int(h.x), int(h.y), false, true)
	if below == null:
		base_slot = position
		placed = true

func _next_wait() -> float:
	return rng.randi_range(15, 19) * 0.1 if hard else rng.randi_range(20, 39) * 0.1   # rand(a, b) excludes b (0x825c08c8): 2.0..3.9 s, hard 1.5..1.9 s

func gone() -> bool:   # +0x1d2 (the kill sets it at once; the shards keep falling afterwards)
	return removed or dying

# +0xf3b0 / +0xf3b4 as the controller aux keeps them (0x82329310 / 0x823284e8).
func slot() -> Vector2:
	if below == null:
		return base_slot
	var b := below.slot()
	return b if below.gone() else b - Vector2(0, STEP * slot_gap)

# Top point of the pillar (controller +0xf410 after the aux loop): the top skull's slot - 27, or its slot when removed.
func top_point() -> Vector2:
	var t: EnemyBonePillar = self
	while t._above != null:
		t = t._above
	return t.slot() if t.gone() else t.slot() - Vector2(0, STEP)
var _above: EnemyBonePillar = null

func alive_count() -> int:
	var n := 0
	var t: EnemyBonePillar = self
	while t != null:
		if not t.gone(): n += 1
		t = t._above
	return n

func _room_ok(p: Vector2) -> bool:   # 0x823c3150 at the target point and at p
	if not room_at.is_valid():
		return true
	return room_at.call(_tp()) == room_at.call(p)

func _near(r: float, p: Vector2) -> bool:   # same room and the 2D distance (0x824f19d0) from the target point under r
	if target == null or not _room_ok(p):
		return false
	return position.distance_to(_tp()) < r

func _think(dt: float) -> void:
	if state == S_GONE:
		return
	if dying:
		_dying(dt)
		return
	var sl := slot()
	if below != null and not placed and root_skull != null and root_skull.placed:
		position = sl   # 0x82328df0: the controller puts skull i on its slot once skull 0 has landed
		placed = true
	if position.y >= sl.y:   # on (or below) the slot: snap x / y, velocity 0, T = 0
		position = sl
		fall_vy = 0.0
		fall_t = 0.0
	else:   # above it: fall, T += dt, vy += 0.5 T^2 + 600 dt; the base integrates the position after the Think
		fall_t += dt
		fall_vy += GRAVITY * dt + 0.5 * fall_t * fall_t
		position.y += fall_vy * dt
	match state:
		S_DORMANT:
			if _near(WAKE_RANGE, position):
				play(0, true)
				state = S_IDLE
				wait = _next_wait()
		S_IDLE:
			if _near(FIRE_RANGE, position - Vector2(0, ROOM_DY)):
				wait -= dt
				if wait < 0.0:
					var ahead := (_tp().x - position.x) * facing >= 0.0
					if ahead:
						state = S_ATTACK
						sub = 0
						play(1, false)
					else:
						state = S_TURN
						play(4, false)
		S_TURN:
			if anim_finished():   # 0x82326ff8 state 3: +0xf3c8 negated, wait += 1, 0x82242a88 faces the point (x + dir, ..): flip 2 / +0x78 = (+1, 0) for dir > 0
				facing = -facing
				_place_sprite()
				wait += 1.0
				state = S_IDLE
				play(0, true)
		S_ATTACK:
			match sub:
				0:
					if anim_finished():
						sub = 1
						play(2, true)
						hold = rng.randf_range(0.1, 0.5)
				1:
					hold -= dt
					if hold < 0.0:
						sub = 2
						play(3, false)
						_fire()
				2:
					if anim_finished():
						state = S_IDLE
						play(0, true)
						wait = _next_wait()

func _fire() -> void:   # vt+0x6c 0x82326e48: part 0 position + (20*facing, -14)
	shots += 1
	var f := EnemyFireball.new()
	f.facing = facing
	f.atk = atk
	CharlotteBound.tag(f, self)   # BS-C2: once per caster (Fireball 1869)
	f.is_solid = is_solid
	f.position = position + MOUTH * Vector2(facing, 1)
	f.setup(asset_dir, sf, spr.material)
	if spawn_shot.is_valid():
		spawn_shot.call(f)
	else:
		f.free()

# Boxes 0x82327d00: the first frame box only (frame 9's mouth box is not registered), x widened by 6 px on both sides.
func boxes() -> Array:
	if state >= S_DEAD:
		return []
	var out := []
	for b in HitCheck.frame_boxes(sf, spr.animation, spr.frame).slice(0, 1):
		var w := {"x": float(b.x) - BOX_PAD, "y": b.y, "w": float(b.w) + 2.0 * BOX_PAD, "h": b.h}
		out.append(SpriteFlip.box(w, position, facing != art_dir, 0.0, origin_shift))
	return out

# OnDeath 0x82327ab0: base rewards, state 4, body and frame part 0 hidden, frame part 1 (frame 21, 7 parts) shown with the body's flip; every part is
# registered with 0x82247d00(spin 0, restitution 0.1, vel (0, frand(60, 120))), alpha 255, fade step rand(4, 8); gravity 400; SE_EN_SKEL_SMALL_OUT.
func _on_death() -> void:
	state = S_DEAD
	dying = true
	SePlayer.play_cue("SE_EN_SKEL_SMALL_OUT", position)
	spr.visible = false
	_fling()

func _fling() -> void:
	_clear_parts()
	if sf == null or not sf.has_meta("frames"):
		return
	var f = sf.get_meta("frames")[DIE_FRAME]
	var tex := OpdLoader.held("%s/frames/%03d.png" % [asset_dir, DIE_FRAME]) as Texture2D
	if tex == null:
		return
	var mirror := facing != art_dir
	for p in DIE_PARTS:
		var s := Sprite2D.new()
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(p[0] - f.ox, p[1] - f.oy, p[2], p[3])
		s.texture = at
		s.material = spr.material
		s.centered = false
		s.flip_h = mirror
		s.top_level = true
		var ptex := OpdLoader.held("%s/frames/%03d_p%d.png" % [asset_dir, DIE_FRAME, parts.size()]) as Texture2D   # the part's own cell (opd2godot --part-pngs 21)
		if ptex != null:
			s.texture = ptex
		s.z_index = z_index
		var px: float = -(p[0] + p[2]) if mirror else p[0]
		add_child(s)
		s.global_position = to_global(Vector2(px, p[1]))
		parts.append([s, Vector2(0.0, rng.randf_range(DIE_VY_MIN, DIE_VY_MAX)), 255, rng.randi_range(4, 7), 0])

# The integrator probes the part slot point = sprite position + part vt+0x9c = the cell centre (0x823d5918, grasha.md), spin 0 here.
# Think state 4: the part integrator 0x82247fd0 (EnemyParts.step), then every part loses its fade step; all at 0 -> state 5.
# Part hook vt+0xa4 0x823285e8 (PH-5): the first contact turns the slot off (the piece stops at the pushed-out point, no bounce, and keeps fading).
func _dying(dt: float) -> void:
	var any := false
	for p in parts:
		var s: Sprite2D = p[0]
		if int(p[4]) == 0:
			var half := s.texture.get_size() * 0.5
			var r := EnemyParts.step(hit, s.global_position + half, p[1], 0.0, DIE_REST, DIE_GRAVITY, dt)
			p[1] = r.vel
			s.global_position = r.pos - half
			if r.contact:
				p[4] = 1
				p[1] = Vector2.ZERO
		if p[2] > 0:
			p[2] = maxi(p[2] - p[3], 0)
			s.modulate.a = p[2] / 255.0
			any = true
	if not any:
		state = S_GONE
		removed = true
		visible = false

func _clear_parts() -> void:
	for p in parts:
		if is_instance_valid(p[0]):
			p[0].queue_free()
	parts.clear()

func _reset() -> void:
	dying = false
	removed = false
	_clear_parts()
	spr.visible = true
	_init_state()

# No contact damage (0x82327d00: flags 0x40000008, the part flags +0x40 stay 0): the skull is only a target.
func contact_boxes() -> Array:
	return []

# The pillar's room object (driver 0x82328998, read 2026-11-07): rect (top.x - 10, top.y) .. (slot0.x + 10, slot0.y) (0x821f89d0 = 10), kind 3
# (= tile bits floor + blocks below / sides: solid, INFERRED from the tile bit meaning), room id at its centre; re-registered when the alive count
# or a slot changes (+0xf404), removed when no skull is left. Players stand on it and cannot walk through it (StageHit.movers proxy).
class Column:
	var base: EnemyBonePillar
	func rect() -> Rect2:
		var b := base.slot()
		var t := base.top_point()
		return Rect2(Vector2(t.x - 10.0, t.y), Vector2(20.0, b.y - t.y))
	func solid_kind() -> bool:
		return true
	func active() -> bool:
		return is_instance_valid(base) and base.placed and base.alive_count() > 0
func column() -> Column:
	var c := Column.new()
	c.base = self
	return c

# Links each skull to the one above (the controller walks its handle list upwards); call once the stack is built.
func link_stack(stack: Array) -> void:
	var prev: EnemyBonePillar = self
	for s in stack:
		prev._above = s
		prev = s

func _pivot_x() -> float:   # sprite and boxes mirror about the OPD pivot (0, 0) = the position, not the body box centre
	return 0.0
