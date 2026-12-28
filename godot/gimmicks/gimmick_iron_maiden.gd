# ironMaiden (vtable 0x821e6698, create 0x82393ef8, init 0x82394090, pre-update 0x823942a8, update 0x823944b8, message 0x82395020, draw 0x82394e18;
# docs/gimmicks/ironMaiden.md). The open maiden traps a player who walks into the 16 x 32 rect at its base (param[0] == 0); the Puppet Master's
# switch (event 0x211) makes it take its target from anywhere. Door: anim 4 "close" (paused on its first frame = open while idle), plays to close,
# anim 2 "temae" held 0.6 s, anim 3 "open"; the caught player is held (0x82449328), pulled to the maiden x over 0.27 s, hidden and immune (DLL
# vt+0x3b0(1): draw skip 0x824476b8, resolver 0x8244bf10 returns -1), released at 0.35 x the open anim length with direct damage (0x82452010 kind 5)
# = max HP x 0.4 + 0.5 (Normal) / max HP + 0.5 (Hard), then the blood anim (p_puppet anim 15 "brood", 4 px up). SE 0xf9 (closing), 0x154 (release),
# 0xfa (empty reopen). A PushBox on top seals it (0x82395468). The warp packet 0x82395288 puts the standing body rect's bottom at y - 2 (= feet y - 1) and, at the
# release, the player into the knockback hop (DLL state 0x1c) with no speed; only the local player is placed / released / damaged (0x82372980, 0x82452010).
# State 5 ends at the door anim end (+0x124).
class_name GimmickIronMaiden extends StageMover
const DIR := "res://assets/gimmicks/ironma"
const BLOOD_DIR := "res://assets/enemies/boss_puppet"
const NET_VARS := []         # online: nothing is resynced, every console runs the sequence from the world message (a resync left the client's player hidden and held)
const PULL_T := 0.27        # 0x821de1a0 / 1 / 0x821dfd20
const CLOSED_T := 0.6       # 0x821c5144
const BOSS_DECIDE := 0.3    # 0x821c1240 (fraction of the close anim)
const RELEASE_K := 0.35     # 0x821e0208: a double (lfd), corrected 2026-11-16 from the misread float 1.675

var param0 := 0             # +0xf0: 0 = dropped to the floor, walk-in trap on; 1 = on its pedestal (part 0 drawn)
var boss_room := false      # +0xf4: set.dat param[1] != 0
var sealed := false         # !+0xf5
var state := 2              # +0xe4 (0 / 1 = load)
var pending := false        # +0x110
var who: Node2D = null      # +0x114
var boss_req := false       # +0x118
var asked := false          # online: the walk-in message went out, waiting for the broadcast
var caught := false         # +0x119
var decided := false        # +0x11a
var start_x := 0.0          # +0x108
var t := 0.0                # +0x10c
var door_t := 0.0           # door anim time
var door_anim := 4          # +0x11c
var door_play := false      # +0x128
var se_done := false        # +0x12d
var hidden_player := false  # +0xf6
var boss: Node = null       # [0x8291d8f4]+0x28c
var hard := false
var box_on_top: Callable = Callable()   # (point) -> bool: a PushBox at x -22 / 0 / +22, y - 16
var sf: SpriteFrames
var parts: Array = []        # 0 daiza, 1 oku, 2 door, 3 blood
var blood: AnimatedSprite2D = null
var blood_on := false

static func add_to(so: Node, o: Dictionary) -> GimmickIronMaiden:
	var m := GimmickIronMaiden.new()
	var p: Array = o.get("params", [0, 0])
	m.param0 = int(p[0]) if p.size() > 0 else 0
	m.boss_room = p.size() > 1 and int(p[1]) != 0
	var pos := Vector2(int(o.x), int(o.y))
	if m.param0 == 0 and so.get("hit") != null:   # 0x82377178(x, y, 0x40): down to the floor
		pos.y = BodyProbe.drop_to_floor(so.hit.point, pos, 64)
	m.position = pos
	m.hard = so.get("hard") == true
	m.box_on_top = func(pt: Vector2) -> bool: return push_box_at(so, pt)   # 0x82395468 (fix 2)
	m.z_index = DrawOrder.layer_depth(3, 5196.608)   # 0x82395178, draw 0x82394e18: the plates 5131 / 5197 and the door 5328, layer 3
	so.add_child(m)
	so.movers.append(m)
	m._make_sprites()
	return m

# 0x82395468: a PushBox room object at (x - 22 / x / x + 22, y - 16) seals the maiden (the points are tested against the crates' regions).
static func push_box_at(so: Node, pt: Vector2) -> bool:
	var y := pt.y - 16.0
	for c in so.movers:   # one pass over the movers (was three: one per probe point); the answer is an any(), order is free
		if c is GimmickPushBox and not c.dead:
			var rc: Rect2 = c.rect()
			if rc.has_point(Vector2(pt.x - 22.0, y)) or rc.has_point(Vector2(pt.x, y)) or rc.has_point(Vector2(pt.x + 22.0, y)):
				return true
	return false

func _make_sprites() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	sf = OpdLoader.load_object(DIR)
	var mat := OpdLoader.make_material(DIR)
	for i in 3:
		var a := StepSprite.new()
		a.sprite_frames = sf
		a.material = mat
		a.centered = false
		a.visible = i != 0 or param0 == 1   # part 0 (pedestal) only for param[0] == 1
		add_child(a)
		a.frame_changed.connect(_place.bind(a))   # with the step: placed in the own process it would show each new picture at the old one's offset
		parts.append(a)
	_play(0, 0, false)
	_play(1, 1, false)
	_play(2, door_anim, false)
	if FileAccess.file_exists(BLOOD_DIR + "/object.json"):
		blood = StepSprite.new()
		blood.sprite_frames = OpdLoader.load_object(BLOOD_DIR)
		blood.material = OpdLoader.make_material(BLOOD_DIR)
		blood.centered = false
		blood.visible = false
		blood.position = Vector2(0, -4)
		blood.z_as_relative = false
		blood.z_index = DrawOrder.PICKUP - 1   # layer 5, depth [0x8292277c] = 20131.072 (0x8239526c)
		add_child(blood)
		blood.frame_changed.connect(_place.bind(blood))

func _play(i: int, anim: int, playing: bool) -> void:
	if i >= parts.size():
		return
	var a: AnimatedSprite2D = parts[i]
	var n := "a%03d" % anim
	sf.set_animation_loop(n, false)
	a.animation = n
	a.frame = 0
	if playing:
		a.play(n)
	else:
		a.pause()
	_place(a)

func _place(a: AnimatedSprite2D) -> void:
	var offs: Dictionary = _offsets_of(a.sprite_frames)
	if offs.has(a.animation) and a.frame < offs[a.animation].size():
		var o: Vector2 = offs[a.animation][a.frame]
		if a.offset != o:
			a.offset = o

var _offs_cache := {}   # SpriteFrames -> its "offsets" meta (read once; the parts share one SpriteFrames, the blood has its own)
func _offsets_of(f: SpriteFrames) -> Dictionary:
	if not _offs_cache.has(f):
		_offs_cache[f] = f.get_meta("offsets")
	return _offs_cache[f]

func _anim_len(anim: int) -> float:   # 0x823d3460: anim length in seconds
	if sf == null:
		return [0.0, 0.0, 0.0, 68.0 / 59.94, 66.0 / 59.94][anim]
	var n := "a%03d" % anim
	var l := 0.0
	for k in sf.get_frame_count(n):
		l += sf.get_frame_duration(n, k)
	return (l - 1.0) / 59.94   # 0x823d3460: (ticks + part +0xa8 - 1) x 1/59.94; +0xa8 = 0 for gimmick parts (only the player body adds to it, 0x8244a068), ironMaiden.md

func rect() -> Rect2:   # trigger rect +0xf8..+0x100: x - 8 .. x + 8, y - 32 .. y
	return Rect2(position + Vector2(-8, -32), Vector2(16, 32))

# 0x823943b0: the player can be taken: alive, not held, not hidden, not protected after a hit, not petrified; on the ground (posture 0 / 1) when `standing`.
static func catchable(p, standing: bool) -> bool:
	if p == null or not is_instance_valid(p) or p.get("dead") == true or p.get("held_by") != null or p.get("in_maiden") == true:
		return false
	if not HitCheck.grab_safe(p) or HitCheck.petrified(p):
		return false
	if standing:   # walk-in: posture vt+0x28c 0 or 1 = on the ground, standing or low (crouch, slide)
		return p.get("on_ground") != false
	if SkeletonForm.is_skeleton(p):   # the boss takes no skeleton (vt+0xa8)
		return false
	return true

func _hold(p) -> bool:   # 0x82449328: host +0x97c = the maiden, DLL state 0x20, input lock
	if not catchable(p, false):
		return false
	p.held_by = self
	return true

func _release_player() -> void:   # 0x824493f0 + vt+0x3b0(0)
	if who != null and is_instance_valid(who):
		if who.get("held_by") == self:
			who.held_by = null
		who.set("in_maiden", false)
		who.visible = true
	hidden_player = false

## The player this console owns (0x82372980: remote copies follow the player stream); a stage-less maiden (tests) treats every player as local.
func _is_local(p: Node2D) -> bool:
	var so := get_parent() as StageObjects
	return so == null or so.local_player() == p

## 0x82395288 + 0x824626f0: the warp packet puts the standing body rect's bottom 2 px above the maiden point = feet y - 1 (Godot's rect bottom = feet - 1); velocity 0 while placed.
func _put_player(x: float) -> void:
	if who != null and is_instance_valid(who) and _is_local(who):
		who.position = Vector2(x, position.y - 1.0)
		if who is Player:
			who.fx = x
			who.fy = position.y - 1.0
			who.vel = Vector2.ZERO

# Boss event 0x211 (0x82395020 offline: the local player) -> taken from anywhere.
## The boss AI runs on the host only (clients' bosses are puppets), so online the event goes through the world-event path (StageObjects.act, kind "boss",
## arg = the target's slot): every console's maiden takes the same player, and the target's own console holds / hides / places its own player (M5/34;
## the exe's online path of 0x211 is unread, M5/30).
func boss_request_net(p) -> void:
	var so := get_parent()
	if so != null and "net_act" in so and so.net_act.is_valid() and so.players.has(p):
		so.act(self, "boss", float(so.players.find(p)))
	else:
		boss_request(p)

## Walk-in (0x823942a8): offline the player is taken at once. Online the sender posts message 0x211 {slot} (net packet 0xb, flag = walk-in) through the world path and waits for the
## broadcast (`asked` stops a re-send until the maiden is reset); every console takes the first writer.
func _walk_in(p: Node2D) -> void:
	var so := get_parent() as StageObjects
	if so != null and so.online() and so.players.has(p):
		asked = true
		so.net_send(self, so.players.find(p))
		return
	who = p
	boss_req = false
	pending = true

## Receive 0x823950e0 (packet kind 0xb, walk-in flag): ignored when the maiden has a request (+0x110) or a player (+0x114); else it takes that slot's player as a walk-in.
func net_recv(word: int, _slot: int) -> void:
	var so := get_parent() as StageObjects
	if so == null or pending or who != null or word < 0 or word >= so.players.size():
		return
	who = so.players[word]
	boss_req = false
	pending = true

func boss_request(p) -> void:
	if p == null or pending or who != null:
		return
	who = p
	pending = true
	boss_req = true

func update(dt: float, players: Array) -> void:
	for a in parts:
		_place(a)
	if blood != null and blood.visible:
		_place(blood)
	# pre-update 0x823942a8
	if state == 2:
		sealed = box_on_top.is_valid() and box_on_top.call(position)
		if not sealed and param0 == 0 and not pending and who == null and not asked:
			for p in players:
				if _is_local(p) and catchable(p, true) and LeverSwitch.centre_in(rect(), p):   # 0x82372980: the local player only
					_walk_in(p)
					break
	match state:
		2:
			if not pending:
				return
			if not boss_req:
				if catchable(who, true) and _hold(who):
					start_x = who.position.x
					caught = true
					_to_close()
				else:
					_reset()
			else:
				_to_close()
		3:
			door_t += dt
			if not se_done and door_t > PULL_T:
				SePlayer.play(0xf9, position)
				se_done = true
			if not boss_req:
				var k := clampf(door_t / PULL_T, 0.0, 1.0)
				_put_player(lerpf(start_x, position.x, k))
				if is_equal_approx(k, 1.0) and who != null and is_instance_valid(who):
					_hide_player()
			elif not decided and door_t / _anim_len(4) > BOSS_DECIDE:
				decided = true
				if catchable(who, false) and _hold(who):
					_hide_player()
					caught = true
					if boss != null and is_instance_valid(boss) and boss.has_method("maiden_message"):
						boss.maiden_message(1)   # 0x212
				else:
					caught = false
					if boss != null and is_instance_valid(boss) and boss.has_method("maiden_message"):
						boss.maiden_message(2)   # 0x213
			if hidden_player and not boss_req:   # a boss request only hides the player where it stands (the doll falls from that spot); it is placed when the door anim ends
				_put_player(position.x)
			if door_t >= _anim_len(4):
				se_done = false
				if caught:
					_put_player(position.x)
				t = 0.0
				door_anim = 2
				_play(2, 2, false)
				state = 4
		4:
			t += dt
			if caught:
				_put_player(position.x)
			if t >= CLOSED_T:
				door_anim = 3
				_play(2, 3, true)
				door_t = 0.0
				state = 5
		5:
			door_t += dt
			var ln := _anim_len(3)
			var k := door_t / ln
			if not caught:
				if k > RELEASE_K and not se_done:
					se_done = true
					SePlayer.play(0xfa, position)
			elif k <= RELEASE_K:
				_put_player(position.x)
			elif hidden_player or (who != null and is_instance_valid(who) and who.get("held_by") == self):
				if not se_done:
					se_done = true
					SePlayer.play(0x154, position)
				var p := who
				_release_player()
				_put_player(position.x)
				_hurt_released(p)
				_show_blood()
				t = 0.0
			if door_t >= ln:   # door part at its end (+0x124)
				se_done = false
				door_anim = 4
				_play(2, 4, false)
				state = 6 if caught else 7
		6:   # wait for the blood anim (+0x125)
			t += dt
			if t >= _blood_len():
				_reset()
		7:
			_reset()

## Release on the owning console only: the knockback hop (DLL state 0x1c, velocity 0; 0x82395288(.., 0)) and the direct damage (0x82452010 kind 5).
func _hurt_released(p: Node2D) -> void:
	if p == null or not is_instance_valid(p) or not _is_local(p):
		return
	if p is Player:
		p.knock_still()
	if "damage" in p and p.damage != null:
		var mhp: float = float(p.get("max_hp"))
		p.damage.drain(float(int(mhp * 0.4 + 0.5)) if not hard else float(int(mhp + 0.5)))

func _hide_player() -> void:   # DLL vt+0x3b0(1): not drawn, no damage, not targeted
	if who != null and is_instance_valid(who):
		who.set("in_maiden", true)
		who.visible = false
	hidden_player = true

func _to_close() -> void:
	sealed = false   # +0xf5 = 0 while closing
	door_t = 0.0
	se_done = false
	decided = false
	door_anim = 4
	_play(2, 4, true)
	state = 3

func _blood_len() -> float:
	if blood == null:
		return 0.0
	var l := 0.0
	for k in blood.sprite_frames.get_frame_count("a015"):
		l += blood.sprite_frames.get_frame_duration("a015", k)
	return (l - 1.0) / 59.94   # as _anim_len

func _show_blood() -> void:
	if blood != null:
		blood.visible = true
		blood.sprite_frames.set_animation_loop("a015", false)
		blood.play("a015")

func _reset() -> void:   # state 7: clear the player, back to 2
	if who != null and is_instance_valid(who) and who.get("held_by") == self:
		_release_player()
	who = null
	pending = false
	asked = false
	caught = false
	decided = false
	boss_req = false
	hidden_player = false
	if blood != null:
		blood.visible = false
	state = 2

func _exit_tree() -> void:
	_release_player()
