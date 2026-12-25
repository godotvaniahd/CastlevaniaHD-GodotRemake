# PushBox (vtable 0x821e71f0, create 0x823a1a70, ctor 0x823a1ac8, Init 0x823a1cc8, region slot 0x823a1d58, physics step 0x823a1e38, Update 0x823a28b8, Draw 0x823a29c0,
# message handler 0x823a2a80, move 0x823a22e0, carry 0x823a2cd0, stand-on contact 0x823a2f50, pusher add 0x823a3200), docs/gimmicks/PushBox.md. Exe 0.0.2.4, CONFIRMED unless tagged.
# A 32 x 32 solid crate, (x, y) = bottom centre, rect (x - 16, y - 32) .. (x + 16, y) (room object kind 3). Floor probes at (x -+ 15, y + 2): neither finds a floor -> falls
# (vy = min(vy + 500 dt, 500), no pushing); else the nearer surface within 15 px snaps y. Pushers (a player in a walk state facing the crate: the point 3 px past its front edge at
# feet - 8 lies in the crate): n = right-facing minus left-facing pushers, vx = sign(n) x (20 + 8 (|n| - 1)) px/s; wall probe ahead at (x -+ 16 + vx dt, y - 16) blocks.
# A crate with a crate on top cannot be pushed and does not carry. Riders and pushers are carried by the move (0x205). Draw: p_box00 frame 0 at (x, y + 1), layer 3 depth
# handle x 0.001 + 20131.072 (in front of the players). Not breakable (rule 9: no region, no HP). No sounds / effects.
# The player-side stand-on contact 0x204 is the player move step 0x82457b80 (read 2026-11-15: standing local players, weight 1, FAITHFUL: riders = players standing on the top). INFERRED / GAPS: the player's push sender is mapped to Player.walk_dir + facing + the
# front-edge probe (the exe tests DLL state 2 / 3 / 0x15 and posture < 2); the floor / wall probes see terrain and the other crates (the exe's probes also see room objects:
# the crate-on-crate rule); the snap target is y + 2 + probe offset = the free row above the surface; online (net_send / net_recv, fix 0x216): the host relays its integer position whenever it changes, guests follow it (the accumulated velocity of the exe packet is not sent: guests do not simulate; layout M5/30, ours INFERRED).
class_name GimmickPushBox extends StageMover
const DIR := "res://assets/gimmicks/box00"
const GRAVITY := 500.0           # 0x821cbb08
const BASE_SPEED := 20.0         # 0x820f8cdc
const EXTRA_SPEED := 8.0         # 0x821c0328
const HALF := 16.0
const SIZE := 32.0
const PROBE := 15.0              # 0x821f8a70
const SNAP := 15.0               # 0x821c4528

var vx := 0.0                    # +0xf0
var vy := 0.0                    # +0xf4
var on_floor := false
var on_top := 0                  # boxes on top (+0x140)
var pushers: Array = []          # [[player, dir]] (+0x104)
var riders: Array = []           # players standing on it (+0x144)
var harmful := false
var dead := false
var started := false             # stage_start() called: Update state 1 -> 2 (vt+0x50 cleared), physics step on
var hit: StageHit = null
var siblings: Array = []         # the other PushBoxes of the stage (a shared Array)
var spr: Sprite2D = null
var so: StageObjects = null
var net_pos := Vector2.INF       # guest: the last position received (0x216)
var sent_pos := Vector2.INF       # host: the last integer position relayed (a float vector: kept out of the gimmick digest)

static func add_to(so: Node, o: Dictionary) -> GimmickPushBox:
	var b := GimmickPushBox.new()
	b.position = Vector2(int(o.x), int(o.y))
	b.w = SIZE
	b.h = SIZE
	b.solid = true   # kind 3
	b.hit = so.hit if "hit" in so else null
	b.z_index = DrawOrder.layer_depth(3, 20131.072 + (int(o.index) if o.has("index") else 0) * 0.001)
	for c in so.movers:
		if c is GimmickPushBox:
			b.siblings = c.siblings
			break
	b.siblings.append(b)
	b.build()
	b.so = so as StageObjects
	so.add_child(b)
	if b.hit != null:
		b.hit.movers.append(b)
	so.movers.append(b)
	if so.has_method("on_stage_start"):
		so.on_stage_start(b.stage_start)   # Update state 1 waits for vt+0x50, then flag +0xc |= 2 (physics step on)
	else:
		b.stage_start()                     # a test parent without the hook: started at once
	return b

func stage_start() -> void:   # 0x8247c3b0: state 1 -> 2, the physics step and the stand-on contact run from now on
	started = true

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var f: Dictionary = data.frames[0]
	spr = Sprite2D.new()
	spr.centered = false
	spr.texture = load(DIR + "/" + f.png)
	spr.material = OpdLoader.make_material(DIR)
	spr.position = Vector2(f.ox, f.oy + 1.0)   # drawn at (x, y + 1)
	add_child(spr)

func rect() -> Rect2:   # region rect (x - 16, y - 32) .. (x + 16, y)
	return Rect2(position.x - HALF, position.y - SIZE, SIZE, SIZE)

func _riding(p) -> bool:
	if not ("fx" in p) or not p.on_ground or p.dead:
		return false
	var r := rect()
	return absf(p.fy - r.position.y) < 1.0 and p.fx >= r.position.x - 4.0 and p.fx < r.end.x + 4.0

# ---- terrain probes (tile terrain + the other crates, which are room objects in the exe)
func _floor_off(px: float, py: float) -> int:   # offset <= 0 that lifts (px, py) to the free row above the floor; 0 = none
	var o := 0
	if hit != null:
		o = hit.floor_ofs(int(floor(px)), int(floor(py)))
	var pt := Vector2(px, py)
	for b in siblings:
		if b != self:
			var r: Rect2 = b.rect()
			if r.has_point(pt):
				o = mini(o, int(r.position.y) - 1 - int(floor(py)))
	return o

func _wall(px: float, py: float, right: bool) -> bool:   # 0x823c2720 / 0x823c2468
	if hit != null:
		var e := hit.edge_r(int(floor(px)), int(floor(py))) if right else hit.edge_l(int(floor(px)), int(floor(py)))
		if e != 0:
			return true
	var pt := Vector2(px, py)
	for b in siblings:
		if b != self and b.rect().has_point(pt):
			return true
	return false

# stand-on contact 0x823a2f50: a crate whose bottom edge rests on this crate's top is a box on top of it (+0x140)
func _count_on_top() -> void:
	on_top = 0
	var top := rect().position.y - 1.0
	for b in siblings:
		if b == self:
			continue
		var r: Rect2 = b.rect()
		if absf(b.position.y - top) < 1.5 and r.end.x > position.x - HALF and r.position.x < position.x + HALF:
			on_top += 1

# the push sender 0x82458d18: a walking player (posture < 2) whose point 3 px past the front edge, at feet - 8, is in the crate pushes it in its facing direction
func push_dir(p) -> int:
	if not ("walk_dir" in p) or p.walk_dir == 0 or not p.on_ground or p.dead:
		return 0
	var br: Rect2 = p.body_rect()
	var f: int = p.facing
	var front := (br.end.x if f > 0 else br.position.x) + 3.0 * f
	var pt := Vector2(front, p.fy - 8.0)
	return f if rect().has_point(pt) else 0

func update(dt: float, players: Array) -> void:   # called by StageObjects each frame
	if not started:   # state 1: no physics step (no fall, no push, no carry, no relay) before the stage start
		return
	pushers.clear()
	for p in players:
		var d := push_dir(p)
		if d != 0:
			pushers.append([p, d])
	riders = players.filter(_riding)
	_count_on_top()
	if so != null and so.online() and not so.is_host():
		_follow()
		return
	physics_step(dt)
	if so != null and so.online():
		_relay()

func physics_step(dt: float) -> void:   # 0x823a1e38 + move 0x823a22e0
	var old := position
	var lo := _floor_off(position.x - PROBE, position.y + 2.0)
	var ro := _floor_off(position.x + PROBE, position.y + 2.0)
	if lo == 0 and ro == 0:   # falling
		on_floor = false
		vx = 0.0
		vy = minf(vy + GRAVITY * dt, GRAVITY)
	else:
		on_floor = true
		var o := lo if (ro == 0 or (lo != 0 and absi(lo) < absi(ro))) else ro
		if absi(o) < int(SNAP):
			position.y = float(int(floor(position.y)) + 2 + o)
		vy = 0.0
	if on_floor and on_top == 0:   # pushing
		var n := 0
		for pu in pushers:
			n += 1 if pu[1] > 0 else -1
		vx = signf(float(n)) * (BASE_SPEED + EXTRA_SPEED * float(absi(n) - 1)) if n != 0 else 0.0
	elif on_floor:
		vx = 0.0
	if vx != 0.0:
		var ahead := position.x + (HALF if vx > 0.0 else -HALF) + vx * dt
		if _wall(ahead, position.y - 16.0, vx > 0.0):
			vx = 0.0
		else:
			position.x += vx * dt
	position.y += vy * dt
	_carry(position - old)

## Guest (online, not the host): overwrite the position with the last 0x216 values (+0x16c..+0x178) instead of simulating; riders and pushers are carried by the difference.
func _follow() -> void:
	if net_pos == Vector2.INF:
		return
	var old := position
	position = net_pos
	vx = 0.0
	vy = 0.0
	on_floor = _floor_off(position.x - PROBE, position.y + 2.0) != 0 or _floor_off(position.x + PROBE, position.y + 2.0) != 0   # the guest re-probes the floor
	_carry(position - old)

func net_recv(word: int, _slot: int) -> void:   # 0x216 {position}: packed (x + 0x8000) | (y + 0x8000) << 16 (our layout, INFERRED; the exe adds the accumulated velocity)
	if so != null and not so.is_host():
		net_pos = Vector2((word & 0xffff) - 0x8000, ((word >> 16) & 0xffff) - 0x8000)

## Host: whenever the integer position changed, relay it (0x823a2290) and reset the accumulators.
func _relay() -> void:
	var ip := position.floor()
	if ip == sent_pos:
		return
	sent_pos = ip
	so.net_send(self, ((int(ip.x) + 0x8000) & 0xffff) | (((int(ip.y) + 0x8000) & 0xffff) << 16))

func _carry(d: Vector2) -> void:
	if on_top == 0 and d != Vector2.ZERO:   # carry 0x823a2cd0: 0x205 (vx dt, vy dt) to every rider and pusher
		var carried := riders.duplicate()
		for pu in pushers:
			if not carried.has(pu[0]):
				carried.append(pu[0])
		for p in carried:
			p.fy += d.y
			StageMover.carry_x(p, d.x)
			p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))
