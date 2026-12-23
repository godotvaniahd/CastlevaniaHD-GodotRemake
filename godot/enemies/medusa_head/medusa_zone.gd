# Medusa zone (exe class vtable 0x821e2d18, init 0x822c69f0 pool, update 0x822c6c00; docs/enemies/medusa.md "Zone"). Solo reading (F clear):
# idle until the local player stands inside the zone rect (inclusive), then wakes every pooled head with a start delay frand(0.5, 2) x index
# and keeps running for good. Each update it tells the heads which side to start on (away from the player: right when the player is in the left half),
# and a dead head (removed) waits frand(0.5, 2) s and is reset at that side's edge at a random y. spawnLimit: a respawn is refused once limit < count,
# the count starts at the pool size and goes up by one per respawn; the update that pushes it past the limit still resets that head and ends the zone.
class_name MedusaZone extends Node

var heads: Array = []
var pending: Array = []                # per head: the respawn timer is running (entry +4)
var timers: Array = []                 # per head: entry +8
var spots: Array = []                  # per head: entry +0xc respawn point
var rect := Rect2()
var limit := 0                         # +0xd8
var count := 0                         # +0xd4
var done := false                      # +0xe0
var active := false                    # +0x10c == 1
var players: Array = []
var coop := false
var _rng := RandomNumberGenerator.new()

static func add_to(parent: Node, z: Dictionary, pool_heads: Array, p_players: Array, p_coop: bool) -> MedusaZone:
	var mz := MedusaZone.new()
	mz._rng.randomize()
	mz.rect = Rect2(float(z.x0), float(z.y0), float(z.x1) - float(z.x0), float(z.y1) - float(z.y0))
	mz.limit = int(z.spawnLimit)
	mz.count = int(z.pool)
	mz.heads = pool_heads
	mz.players = p_players
	mz.coop = p_coop
	for h in pool_heads:
		mz.pending.append(false)
		mz.timers.append(0.0)
		mz.spots.append(Vector2.ZERO)
		h.zone = Rect2()   # the head's rect +0xf428..+0xf434 is the zero vector from its ctor until the zone wakes (0x822c6c00 state 0)
		h.coop = p_coop
		h.active = true    # not dormant (read 2026-11-15): the stage load activates every enemy and every zone member (vt+0x54 broadcast 0x8224ce60 from
		                   # 0x8247c3b0), so a pooled head runs its states before the wake with the zero rect (it crosses at the map origin)
	parent.add_child(mz)
	return mz

func _inside(p: Vector2) -> bool:   # 0x822c7d30: inclusive rect test on the player position
	return p.x >= rect.position.x and p.x <= rect.end.x and p.y >= rect.position.y and p.y <= rect.end.y

func _player_pos() -> Vector2:
	if players.is_empty() or not is_instance_valid(players[0]):
		return Vector2(-1e9, -1e9)
	return players[0].position

func _any_inside() -> bool:   # co-op: 0x822c7ac0 (not read): any player inside, INFERRED
	for p in players:
		if is_instance_valid(p) and _inside(p.position):
			return true
	return false

func _physics_process(dt: float) -> void:
	# All heads of a zone have the same authority. Activation itself rolls
	# positions, so skip it too when this is the guest's pool.
	if not heads.is_empty() and is_instance_valid(heads[0]) and heads[0].puppet:
		return
	dt = minf(dt, Player.DT_MAX)
	if not active:
		var inside := _any_inside() if coop else _inside(_player_pos())
		if inside:
			_activate()
		return
	if done:
		return
	var pp := _player_pos()
	var inside := _inside(pp)
	var left := true
	if not coop:
		if inside:
			left = pp.x >= (rect.end.x - rect.position.x) * 0.5 + rect.position.x
		else:
			left = _rng.randi_range(0, 1) == 1
	for i in heads.size():
		var h: EnemyMedusaHead = heads[i]
		if not is_instance_valid(h):
			continue
		if not coop and inside:
			h.side_left = left
			h.side_right = not left
		if not pending[i]:
			if h.removed:
				pending[i] = true
				timers[i] = _rng.randf_range(0.5, 2.0)
				spots[i] = Vector2(rect.position.x if left else rect.end.x, _rng.randf_range(rect.position.y, rect.end.y))
		else:
			timers[i] -= dt
			if timers[i] < 0.0:
				if limit != 0:
					if limit < count:
						continue
					if h.removed:
						count += 1
					if limit < count:
						done = true
				h.position = spots[i]
				h.facing = -1 if (rect.end.x - rect.position.x) * 0.5 + rect.position.x <= spots[i].x else 1
				h.reset()
				pending[i] = false
				h.zone = rect

# Zone state 0 -> 1 (0x822c6c00): per pool head i, the edge away from the player (solo: player x in the left half -> the right edge; co-op: rand(0, 2) != 0 ->
# left): position = (x0 or x1, frand(y0, y1)), facing vector +0x78 = (+1, 0) at the left edge / (-1, 0) at the right one, the rect, and the start delay
# +0xf438 = frand(0.5, 2) x i (the pool entry's timer); the head's state is not touched (one already flying goes on from the edge at once).
func _activate() -> void:
	active = true
	var pp := _player_pos()
	for i in heads.size():
		var h: EnemyMedusaHead = heads[i]
		if not is_instance_valid(h):
			continue
		var left := true
		if not coop:
			left = pp.x >= rect.position.x + rect.size.x * 0.5
		else:
			left = _rng.randi_range(0, 1) != 0
		h.position = Vector2(rect.position.x if left else rect.end.x, _rng.randf_range(rect.position.y, rect.end.y))
		h.facing = 1 if left else -1
		var t := _rng.randf_range(0.5, 2.0)
		timers[i] = t
		h.delay = t * float(i)
		h.zone = rect
