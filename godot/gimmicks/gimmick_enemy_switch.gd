# enemySwitch (vtable 0x821e6118, create 0x8238eec8, ctor 0x8238ef20, Init 0x8238f070, watch step 0x8238f0a8, Update 0x8238f288, online receive 0x8238f398, send 0x8238f3c0),
# docs/gimmicks/enemySwitch.md. Exe 0.0.2.4, CONFIRMED. Invisible: it watches the nearest live enemy in its room and, when that enemy is gone, sends the open request to its
# children (the bossDoors of 00_10 / 00_11): mode p0 0 = 0x209, 1 = 0x20a byte 1, 2 = 0x20a byte 0 (every placement is mode 1).
# Target search: first look after (handle % 100) x 0.01 s (exe handle low 16 bits = the object pool slot (FIFO free list, session-dependent, enemySwitch.md "Reads of 2026-12-06"); the set.dat index stands in (same range)), then once per second; found -> fixed;
# not found by the 11th try (about 10.x s after load) -> fixed with no target. Fixed target: online only the host checks; the target is dropped when it no longer exists, is
# dying (killed / removed) -> done; no target -> done at once. Done: children messaged once, then the object removes itself.
# Online: the host relays `done` once (net_send, the exe's 0x82377978 packet kind 1); the guests' net_recv sets done (layout M5/30, ours INFERRED).
class_name GimmickEnemySwitch extends Node2D
var mode := 0                    # +0xe8 (p0 < 3)
var state := 0                   # +0xe4: 0 waits for the stage start (vt+0x50), 1 watching, 2 done
var started := false             # stage_start() called
var target_found := false        # +0xf4
var tries := 0                   # +0xfc
var target: Node = null          # +0x100
var done := false                # +0x104
var sent := false                # +0x105 (online relay sent)
var delay := 0.0                 # +0xf8
var children: Array = []         # the `+` bossDoors (set.dat parent links)
var stage: Node = null
var dead := false
var harmful := false
var messages: Array = []         # [child, "209" | true | false] log (tests)

static func add_to(so: Node, o: Dictionary) -> GimmickEnemySwitch:
	var g := GimmickEnemySwitch.new()
	g.position = Vector2(int(o.x), int(o.y))
	var m := int(o.params[0]) if o.params.size() > 0 else 0
	if m >= 0 and m < 3:
		g.mode = m
	g.delay = clampf(float((int(o.index) & 0xffff) % 100) * 0.01, 0.0, 1.0)
	g.stage = so
	so.add_child(g)
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)   # Update state 0 waits for vt+0x50, then flag +0xc |= 1 (watch step on)
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50
	started = true

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func _is_host() -> bool:
	var s = stage.get("session") if stage != null else null
	return s == null or s.is_host()

func _room(p: Vector2) -> int:
	if stage == null or not stage.has_method("_room_at"):
		return 0
	return stage._room_at(p)

func _live(e) -> bool:
	return e != null and is_instance_valid(e) and not e.get("removed") and not e.get("killed")

# nearest live enemy in the same cell room as (x, y) (0x8224d840(point, 1)): the enemy list + every zone's spawned enemies, no distance limit
func find_target() -> Node:
	if stage == null or not stage.has_method("all_enemies"):
		return null
	var room := _room(position)
	var best: Node = null
	var bd := INF
	for e in stage.all_enemies():
		if not _live(e) or e.get("active") == false:
			continue
		if _room(e.position) != room:
			continue
		var d: float = e.position.distance_squared_to(position)
		if d < bd:
			bd = d
			best = e
	return best

func step(dt: float) -> void:   # Update 0x8238f288 + watch step 0x8238f0a8
	match state:
		0:   # the first look delay counts from the stage start
			if started:
				state = 1
		1:
			if not done:
				_watch(dt)
			if done:
				_send()
				state = 2
		2:
			dead = true
			queue_free()

func _watch(dt: float) -> void:   # 0x8238f0a8
	if not target_found:
		delay -= dt
		if delay <= 0.0:
			delay += 1.0
			tries += 1
			var t := find_target()
			if t != null:
				target = t
				target_found = true
			elif tries > 10:   # not found by the 11th try
				target_found = true
		return
	if not _is_host():
		return
	if target != null and not _live(target):
		target = null
	if target == null:
		done = true

func _send() -> void:   # 0x8238f3c0
	for ch in children:
		if not is_instance_valid(ch):
			continue
		match mode:
			0:
				messages.append([ch, "209"])
				if ch.has_method("message_209"):
					ch.message_209()
			1:
				messages.append([ch, true])
				ch.message(true)
			2:
				messages.append([ch, false])
				ch.message(false)
	if not _is_host() or sent:
		return
	sent = true
	var so := stage as StageObjects   # 0x82377978(.., 1): online, once, the host relays the done packet (kind 1)
	if so != null and so.online():
		so.net_send(self, 1)

## Online receive 0x8238f398 (packet kind 1): while not done -> sent = done = true, the guest opens its doors without relaying back. The host's own echo finds done set.
func net_recv(_word: int, _slot: int) -> void:
	if not done:
		sent = true
		done = true
