# Dual Crush (docs/COOP.md "Dual Crush", FACTS "Co-op"; RE closed M5/13 2026-12-07, build M5/14). One node per co-op stage (StageSession, not in Survival).
# Host dispatcher 0x8244f410, per player per frame on every console, here for the slots this console controls (`local_slots`, original +0x930 == 1):
#   hurt / dead / possessed (+0x93c) -> clear +0xa70 / +0xa68 / +0xa6c. DLL state 1 or 4 (idle / walk stop) -> TRIGGER 0x8244f608; 0x22 (standby) -> START check
#   0x8244f9a0 (only while no start is requested); 0x23 (ready): partner in 0x22 / 0x24 -> wait, partner in 0x23 -> go (+0x2b0 = 2), else abort (3); 0x24 (the move):
#   partner in 0x22..0x24 -> nothing, else abort; any other state -> the clear.
# TRIGGER: off in Survival; scan the other players that can act (0x82449450) for |dx| <= 24, |dy| <= 8 px between the body-rect anchors 0x82448998 (body box centre x,
#   standing rect bottom = feet - 1); the last in range is kept, a partner in standby FOR ME (its +0xa70 == me, +0xa68 set) stops the scan and makes me the JOINER
#   (else INITIATOR). Contact +0xa6c grows by dt while any partner is in range (cap 0.05 s, 0 with none) and must reach 0.05 s; then the MP / pair check 0x8244fbc0
#   (both MP >= o14); the prompt is refreshed; the press of RT (the `interact` action, bit 13 of +0xb24) puts me in standby (+0x28e) for that partner with the side.
#   NO standby time limit (CONFIRMED): standby ends on any newly pressed button, a hit, leaving the floor or losing the partner.
# START: partner resolves, in 0x22 and pointing at me; equal flags: both 1 -> the larger +0x938 (here: the larger slot) drops to joiner, both 0 never start; MP check
#   again; 0x8244fd40: index = pair table (A = the initiator), the initiator keeps its x, the joiner's target x = initiator x +- 24 by its side, y = own y,
#   duration o1a / 59.94, cost o14 -> DLL fields; +0x28f (start request). No range check once both stand by.
# DLL states (dllSoma; identical in the other DLLs), run from Player._player_update through player_update():
#   0x22 Enter 0x830a9ba0: anim 0xec, facing = side, +0x2b0 = 1, voice: the partner's name (cue partner id + 0x51) when a different character with id 1..10,
#        else START_WAZA (initiator) / ANSWER_WAZA (joiner). Update 0x830a9cd8: start request -> 0x23; not on the floor -> fall 0xf; any newly pressed button -> idle;
#        hurt -> the hurt states.
#   0x23 waits for +0x2b0: 2 -> 0x24, 3 -> idle.
#   0x24 Enter 0x830a9eb8: initiator SE 0x186; joiner start = own x, target from 0x8244fd40; countdown = duration; facing = side; the LOCAL instance pays the MP;
#        anim 0xed. Update 0x830aa078: 1 joiner glide x = start + (target - start) (t / 0.3)^2, both at target x at 0.3 s; 2 wait 0.5 s; 3 push the union object
#        (index, kind 0xb, param = joiner ? 1 : 0; Thousand Blades: param = own id != 3, anim 0xef) + voice WAZA01..10 by index; 4 wait for the countdown;
#        5 idle. Early ends: leaving the floor (fall) or, Thousand Blades only, being hurt zero the countdown; +0x2b0 == 3 (host abort) -> idle.
# INFERRED / ours: the +0x938 tie-break key (the slot), the prompt's anchor (over the partner, like the Water of Life prompt), no flinch in 0x23 and in 0x24
#   (except Thousand Blades): their Updates never call the hurt check, the damage still lands (PlayerDamage.take_hit, post_inv like Guard); the +0x1e4 countdown is
#   run from the push (COOP.md "o1a / 59.94 s after the 0.3 + 0.5 s set-up"; it is the DLL's shared action lock, M5/14 "Left open" re-check); the net layer's
#   `ready_seen` (a partner that went 0x23 -> 0x24 between two of this console's frames still counts as ready).
class_name DualCrush extends Node

signal changed(slot: int)   # a local player's Dual Crush fields changed (NetSession sends DUAL)
signal started(slot: int, index: int)
signal union_spawned(slot: int, obj: UnionObject)

const RANGE_X := 24.0       # 0x828fdf34 (fixed .data float, never stored)
const RANGE_Y := 8.0        # 0x828fdf38
const CONTACT := 0.05       # 0x821bfa40
const GLIDE := 0.3          # 0x83092234
const WAIT := 0.5           # 0x83092260
const JOIN_DX := 24.0       # 0x8244fd40: joiner target x = initiator x +- 24
const STANDBY := 0x22
const READY := 0x23
const MOVE := 0x24
const REQ_RUN := 1
const REQ_GO := 2
const REQ_ABORT := 3
const ANIM_STANDBY := 0xec
const ANIM_MOVE := 0xed
const ANIM_BLADES := 0xef
const SE_START := 0x186     # SE_PL_WAZA_ATK (initiator, 0x24 Enter)
const VOICE_START := "START_WAZA"    # variant 0x1c
const VOICE_ANSWER := "ANSWER_WAZA"  # variant 0x1d
const WAZA := ["WAZA01", "WAZA02", "WAZA03", "WAZA04", "WAZA05", "WAZA06", "WAZA07", "WAZA08", "WAZA10"]   # variants 0x12..0x19, 0x1b by index
const NAME_CUE := {1: "SOMA", 2: "ALCD", 3: "JONA", 4: "JULI", 5: "RICH", 6: "SHAN", 7: "CHAR", 8: "YOKO", 9: "MARI", 10: "CIMO"}   # partner id + 0x51 (0x52..0x5b)
const TRIGGER_STATES := [1, 4]

var players: Array = []
var local_slots: Array = []
var world: Node = null       # parent of the union objects
var survival := false
var hard := false            # save +0xfc4 (power x 2)
var copies: Array = []       # [slot, UnionObject] of the other players' unions
var gone := {}               # slots of members that left: no partner (member_left)
var recs := {}               # slot -> record (below)
var prompt: ActionPrompt = null
var prompt_target := -1
var press: Callable = Callable()   # slot -> bool: RT pressed this frame (tests); default GameInput.just("interact") for local slots

func setup(p_players: Array, p_local: Array, p_world: Node) -> void:
	players = p_players
	local_slots = p_local
	world = p_world
	process_priority = 10   # after the players (their DLL state ran this frame)
	for p in players:
		if is_instance_valid(p) and "dual" in p:
			p.dual = self

## +0xa70 partner slot, +0xa68 initiator flag, +0xa6c contact, DLL state / +0x28e / +0x28f / +0x2b0 and the 0x8244fd40 fields.
func rec(slot: int) -> Dictionary:
	if not recs.has(slot):
		recs[slot] = {"partner": -1, "initiator": false, "contact": 0.0, "state": 0, "standby_req": false, "start_req": false, "req": 0,
			"side": 0, "index": UnionTable.AURA_BLAST, "tx": 0.0, "ty": 0.0, "duration": 0.0, "cost": 0.0, "sub": 0, "t": 0.0, "countdown": 0.0,
			"start_x": 0.0, "ready_seen": false}
	return recs[slot]

func player(slot: int) -> Player:
	return players[slot] if slot >= 0 and slot < players.size() and is_instance_valid(players[slot]) else null

func slot_of(p: Node) -> int:
	return players.find(p)

func state_of(slot: int) -> int:
	return int(rec(slot).state)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:
	var shown := -1
	for slot in local_slots:
		var t := dispatch(slot, dt)
		if t >= 0:
			shown = t
	_show_prompt(shown)

# ---- body-rect anchor 0x82448998 (standing rect, + draw offset): (body box centre x, feet + rect bottom)
static func anchor(p: Player) -> Vector2:
	var r: Rect2 = p.def.body_box if p.def != null else Player.BODY_BOX
	return p.position + Vector2(r.get_center().x, r.end.y) + p.draw_offset

static func in_range(a: Player, b: Player) -> bool:
	var d := (anchor(b) - anchor(a)).abs()
	return d.x <= RANGE_X and d.y <= RANGE_Y

# 0x82449450(p, 0, 0, 1): able to act (Player.exe_can_act)
static func can_act(p: Player) -> bool:
	return p != null and is_instance_valid(p) and p.exe_can_act()

static func hurt(p: Player) -> bool:
	return p.hurt_t > 0.0 or p.knock or p.dead or SkeletonForm.is_skeleton(p) or p.possessed_by != null

func _clear(r: Dictionary) -> void:
	r.partner = -1
	r.initiator = false
	r.contact = 0.0

# ---- host dispatcher 0x8244f410 (one local slot); returns the slot the prompt is shown for (-1 none)
func dispatch(slot: int, dt: float) -> int:
	var p := player(slot)
	if p == null:
		return -1
	var r := rec(slot)
	if hurt(p):
		_clear(r)
		return -1
	match int(r.state):
		0:
			if p.exe_state in TRIGGER_STATES:
				return trigger(slot, dt)
			_clear(r)
		STANDBY:
			if not r.start_req:
				start_check(slot)
		READY:
			var ps := _partner_state(r)
			if ps == READY or (ps == MOVE and rec(r.partner).ready_seen):
				r.req = REQ_GO
			elif ps != STANDBY and ps != MOVE:
				r.req = REQ_ABORT
		MOVE:
			var pm := _partner_state(r)
			if pm < STANDBY or pm > MOVE:
				r.req = REQ_ABORT
	return -1

func _partner_state(r: Dictionary) -> int:
	return state_of(int(r.partner)) if player(int(r.partner)) != null else -1

# ---- trigger 0x8244f608 (local part)
func trigger(slot: int, dt: float) -> int:
	var r := rec(slot)
	if survival:
		r.contact = 0.0
		return -1
	var p := player(slot)
	var found := -1
	var flag := true
	for i in players.size():
		var o := player(i)
		if i == slot or gone.has(i) or o == null or not can_act(o) or not in_range(p, o):
			continue
		found = i
		var orc := rec(i)
		if int(orc.state) == STANDBY and int(orc.partner) == slot and orc.initiator:
			flag = false   # a partner in standby for me: I am the joiner
			break
	if found >= 0:
		r.contact = minf(float(r.contact) + dt, CONTACT)
	else:
		r.contact = 0.0
	if found < 0 or float(r.contact) < CONTACT:
		r.partner = -1
		return -1
	if not mp_ok(slot, found, flag):
		return -1
	if _pressed(slot):
		r.partner = found
		r.initiator = flag
		r.side = side_of(slot, found, flag)
		r.standby_req = true   # DLL vt+0x204: +0x28e = 1, +0x290 flag, +0x2a4 side, +0x2a8 partner id
	return found

func _pressed(slot: int) -> bool:
	if press.is_valid():
		return bool(press.call(slot))
	return InputMap.has_action("interact") and GameInput.just("interact") and (prompt == null or prompt.can_confirm())

## 0x8244fbc0: the pair's union row and both players' MP >= its cost o14.
func mp_ok(slot: int, partner: int, initiator: bool) -> bool:
	var i := pair_of(slot, partner, initiator)
	var c := UnionTable.cost(i)
	var a := player(slot)
	var b := player(partner)
	return a != null and b != null and _mp(a) >= c and _mp(b) >= c

static func _mp(p: Player) -> float:
	return p.mp_available()

## 0x8244fd40 index: A = the initiator on both consoles.
func pair_of(slot: int, partner: int, initiator: bool) -> int:
	var me := UnionTable.char_id(player(slot))
	var pa := UnionTable.char_id(player(partner))
	return UnionTable.pair_index(me, pa) if initiator else UnionTable.pair_index(pa, me)

## 0x8244fa98: 1 when my x > the partner's x, 0 when smaller; equal: the initiator = own facing (exe 0 right / 1 left), the joiner = 0 if the partner faces 1, else 1.
func side_of(slot: int, partner: int, initiator: bool) -> int:
	var a := player(slot)
	var b := player(partner)
	if a.position.x > b.position.x:
		return 1
	if a.position.x < b.position.x:
		return 0
	if initiator:
		return 1 if a.facing < 0 else 0
	return 0 if b.facing < 0 else 1

static func facing_of_side(side: int) -> int:   # facing = side, exe facing 1 = left (FACTS: facing flag 0 = right)
	return -1 if side == 1 else 1

## A member left (ours): no message will change its record again, so a partner waiting for it would stay in READY for good.
func member_left(slot: int) -> void:
	gone[slot] = true
	for e: Array in copies:
		if e[0] == slot and is_instance_valid(e[1]):
			e[1].finish()
	recs.erase(slot)

# ---- start check 0x8244f9a0 (in standby, local)
func start_check(slot: int) -> void:
	var r := rec(slot)
	var q := int(r.partner)
	var o := player(q)
	if o == null:
		return
	var orc := rec(q)
	if int(orc.state) != STANDBY or int(orc.partner) != slot:
		return
	if bool(r.initiator) == bool(orc.initiator):
		if not r.initiator:
			return   # both joiners never start
		if slot > q:
			r.initiator = false   # both pressed at once: the larger +0x938 drops to joiner (key INFERRED: the slot)
	if not mp_ok(slot, q, r.initiator):
		return
	fill(slot)
	r.start_req = true   # DLL vt+0x208: +0x28f = 1
	changed.emit(slot)

## 0x8244fd40: the DLL fields of a start (every console runs it for that player: local start, and the remote copy's message).
func fill(slot: int) -> void:
	var r := rec(slot)
	var q := int(r.partner)
	var p := player(slot)
	var o := player(q)
	if p == null or o == null:
		return
	r.index = pair_of(slot, q, r.initiator)
	r.side = side_of(slot, q, r.initiator)
	if r.initiator:
		r.tx = p.position.x
	else:
		r.tx = o.position.x + (JOIN_DX if int(r.side) == 1 else -JOIN_DX)
	r.ty = p.position.y
	r.duration = UnionTable.duration(int(r.index))
	r.cost = UnionTable.cost(int(r.index))

# ---- DLL states 0x22 / 0x23 / 0x24 (Player._player_update calls this first; true = the state owns the frame)
func player_update(p: Player, dt: float) -> bool:
	var slot := slot_of(p)
	if slot < 0:
		return false
	var r := rec(slot)
	var local := slot in local_slots
	if int(r.state) == 0:
		if r.standby_req:
			r.standby_req = false
			if local and p.on_ground and not hurt(p) and p.exe_state in TRIGGER_STATES:   # 0x830ac1e8: from idle only
				_enter_standby(slot, p)
				return true
		return false
	match int(r.state):
		STANDBY:
			if local and r.start_req:
				r.state = READY   # Enter 0x830a9df0
				changed.emit(slot)
				return _hold(p, dt)
			if not p.on_ground:
				_leave(slot, p, true)
				return false
			if hurt(p):
				_leave(slot, p, false)
				return false
			if local and _any_press(p):
				_leave(slot, p, false)
				return false
			return _hold(p, dt)
		READY:
			if int(r.req) == REQ_GO:
				r.req = 0
				_enter_move(slot, p)
				return true
			if int(r.req) == REQ_ABORT:
				r.req = 0
				_leave(slot, p, false)
				return false
			return _hold(p, dt)
		MOVE:
			return _move_update(slot, p, dt)
	return false

func _hold(p: Player, dt: float) -> bool:
	p.vel = Vector2.ZERO
	_publish_state(p)
	p._regen_mp(dt)   # MP regenerates every frame while alive (Player._regen_mp)
	return true

func _publish_state(p: Player) -> void:   # DLL state vt+0x3c0 (copies' motion word, diffusionFloor)
	var s := int(rec(slot_of(p)).state)
	if s != 0 and "exe_state" in p and int(p.exe_state) != s:
		p.exe_prev_state = p.exe_state
		p.exe_state = s

func _any_press(p: Player) -> bool:   # pressed mask (old ^ new) & new != 0
	if p.use_script:
		return false
	for a in GameInput.PLAYER_ACTIONS:
		if InputMap.has_action(a) and GameInput.just(a):
			return true
	return false

func _enter_standby(slot: int, p: Player) -> void:
	var r := rec(slot)
	r.state = STANDBY
	r.start_req = false
	r.req = REQ_RUN
	r.ready_seen = false
	_stop(p)
	p.facing = facing_of_side(int(r.side))
	p._play_dll(ANIM_STANDBY)
	_publish_state(p)
	var me := UnionTable.char_id(p)
	var pa := UnionTable.char_id(player(int(r.partner)))
	var cue := ""
	if pa != me and NAME_CUE.has(pa):
		cue = NAME_CUE[pa]
	else:
		cue = VOICE_START if r.initiator else VOICE_ANSWER
	SePlayer.voice(SePlayer.voice_prefix(p) + cue, p.position, p)
	changed.emit(slot)

func _stop(p: Player) -> void:
	p.vel = Vector2.ZERO
	if "dash_t" in p:
		p.dash_t = -1.0
	if "slide_t" in p:
		p.slide_t = -1.0
	if "turn_t" in p:
		p.turn_t = 0.0

func _leave(slot: int, p: Player, fall: bool) -> void:
	var r := rec(slot)
	r.state = 0
	r.start_req = false
	r.req = 0
	r.sub = 0
	r.ready_seen = false
	_clear(r)
	if fall:
		p.start_fall()
	elif "cur_anim" in p:
		p.cur_anim = ""   # idle picks its anim again
	changed.emit(slot)

func _enter_move(slot: int, p: Player) -> void:
	var r := rec(slot)
	r.state = MOVE
	r.sub = 1
	r.t = 0.0
	r.start_x = p.position.x
	r.countdown = float(r.duration)
	if r.initiator:
		p.se(SE_START)
	p.facing = facing_of_side(int(r.side))
	if slot in local_slots:
		p.spend_mp(float(r.cost))   # vt+0x94(-cost) when +0x22c == 1: each player pays on his own console
	p._play_dll(ANIM_MOVE)
	_publish_state(p)
	started.emit(slot, int(r.index))
	changed.emit(slot)

func _move_update(slot: int, p: Player, dt: float) -> bool:
	var r := rec(slot)
	if int(r.req) == REQ_ABORT:
		r.req = 0
		r.countdown = 0.0
		_leave(slot, p, false)
		return false
	if not p.on_ground:
		r.countdown = 0.0
		_leave(slot, p, true)
		return false
	if int(r.index) == UnionTable.THOUSAND_BLADES and hurt(p):
		r.countdown = 0.0
		_leave(slot, p, false)
		return false
	_hold(p, dt)
	r.t = float(r.t) + dt
	match int(r.sub):
		1:   # the joiner glides to the target x (quadratic), the initiator stays
			if not r.initiator:
				var u := minf(float(r.t) / GLIDE, 1.0)
				_set_x(p, float(r.start_x) + (float(r.tx) - float(r.start_x)) * u * u)
			if float(r.t) >= GLIDE:
				_set_x(p, float(r.tx) if not r.initiator else p.position.x)
				r.sub = 2
				r.t = 0.0
		2:
			if float(r.t) >= WAIT:
				r.sub = 3
				r.t = 0.0
				_push(slot, p)
				r.sub = 4
		4:
			r.countdown = float(r.countdown) - dt
			if float(r.countdown) <= 0.0:
				r.sub = 5
		5:
			_leave(slot, p, false)
			return false
	return true

func _set_x(p: Player, x: float) -> void:
	p.position.x = x
	if "fx" in p:
		p.fx = x

## Sub-step 3: 0x830ab720(index, kind 0xb, param, 0, 0, 0, 6) on the local instance only + voice WAZA by index.
func _push(slot: int, p: Player) -> UnionObject:
	var r := rec(slot)
	var i := int(r.index)
	var param := 0 if r.initiator else 1
	if i == UnionTable.THOUSAND_BLADES:
		param = 1 if UnionTable.char_id(p) != 3 else 0
		p._play_dll(ANIM_BLADES)
	SePlayer.voice(SePlayer.voice_prefix(p) + str(WAZA[i]), p.position, p)
	if not slot in local_slots:
		return null
	var partner := player(int(r.partner))
	var obj := UnionObject.make(i)
	obj.setup(p, partner, i, param, hard)
	_add_union(p, obj)
	union_spawned.emit(slot, obj)
	return obj

func _add_union(p: Player, obj: UnionObject) -> void:
	obj.set_meta(NetVisuals.LOCAL, true)
	obj.push_point = obj.position
	var parent: Node = world if world != null and is_instance_valid(world) else p.get_parent()
	if parent != null:
		parent.add_child(obj)

## Another player's union on this console. As in the original every console runs the pushed object itself (PASH, NETCODE.md 3); here it hits nothing, the
## owner's console sends its hits.
func spawn_copy(slot: int, index: int, param: int, partner: int, at: Vector2) -> UnionObject:
	var p := player(slot)
	if p == null or slot in local_slots or gone.has(slot):
		return null
	var obj := UnionObject.make(index)
	obj.setup(p, player(partner), index, param, hard)
	obj.walker = null
	obj.position = at
	_add_union(p, obj)
	copies = copies.filter(func(e: Array) -> bool: return is_instance_valid(e[1]))
	copies.append([slot, obj])
	return obj

## The take_hit rule (INFERRED, header): true while the running state never enters the hurt states (0x23; 0x24 except Thousand Blades).
func holds_hit(p: Player) -> bool:
	var slot := slot_of(p)
	if slot < 0:
		return false
	var r := rec(slot)
	return int(r.state) == READY or (int(r.state) == MOVE and int(r.index) != UnionTable.THOUSAND_BLADES)

# ---- remote copy (NetSession DUAL): its owner's console runs the states; this console mirrors the fields the dispatcher reads.
func apply_remote(slot: int, state: int, partner: int, initiator: bool, side: int, index: int) -> void:
	if slot in local_slots or gone.has(slot):
		return
	var r := rec(slot)
	if state == READY or (int(r.state) == READY and state == MOVE):
		r.ready_seen = true
	elif state == 0:
		r.ready_seen = false
	r.state = state
	r.partner = partner
	r.initiator = initiator
	r.side = side
	r.index = index
	if state == READY:
		fill(slot)   # 0x824634fc: every console fills the same DLL fields

## The fields a DUAL message carries for a local slot.
func pack(slot: int) -> Array:
	var r := rec(slot)
	return [slot, int(r.state), int(r.partner), bool(r.initiator), int(r.side), int(r.index)]

func _show_prompt(t: int) -> void:
	prompt_target = t
	if t < 0:
		if prompt != null:
			prompt.visible = false
		return
	if prompt == null:
		prompt = ActionPrompt.new("")
		var host: Node = world if world != null and is_instance_valid(world) else self
		host.add_child(prompt)
	prompt.show_to(player(t))
