# Co-op death flow: grave, skeleton form, skeleton respawn, Water of Life (docs/COOP.md "Death and skeleton form" + "Revive", roadmap M5/08, 09, 10).
# One node per stage (child of the StageSession, made only when the session is co-op: solo never makes a skeleton, a solo death is game over).
# Each console runs the flow for the players it controls (`local_slots`; original +0x930 == 1); a remote copy only follows its owner's messages.
#   First death (F true, `0x8244eab0`): once the player is down (death hop landed, Player.down) and not a skeleton: +0xa74 = 1 and a grave at the death spot
#     (`0x823784c8`, point A = body point, point B = the death spot). The console counts +0xa78 up; 2.0 s after down (0x821d8f38) it calls
#     `0x8244ece0(p, mode != Survival)` (become skeleton) and `0x8244e608` (respawn + revive), then three 5.0 s timers (INFERRED post-respawn invulnerability).
#   Respawn place `0x8244e608`: a normal death in co-op: where the player lies (death spot); a SKELETON dying: the newest grave of that player whose point is
#     valid (`0x82378650`), else the start point slot % count. A skeleton's death costs 3:00 (`+0x54 += 1`, not in Survival); a normal death costs nothing.
#   Water of Life (item 0x927): held as a flag (`+0xa7c`, never a count, never for a skeleton collector); the holder presses RT next to a skeleton
#     (|dx| <= 24, |dy| <= 8, last qualifying slot) to clear the flag and send the use; the target's console revives it (`0x82462834` -> `0x8244ece0(p, 0)`).
# INFERRED / open: the skeleton-death respawn delay (the doc gives the 2.0 s only for the first death: the same timer is used), the 5.0 s invulnerability
# meaning, RT = the `interact` action, the position of the
# range test (feet here, the exe reads 0x82448998).
class_name CoopDeath extends Node

signal grave_spawned(slot: int, grave: Grave)
signal became_skeleton(slot: int)
signal respawned(slot: int, at: Vector2)
signal water_used(user_slot: int, target_slot: int)   # the net layer sends this to every console (item 0x927, target slot)

const DOWN_TO_SKELETON := 2.0      # 0x821d8f38
const POST_RESPAWN_INV := 5.0      # 0x8224afa8 flags 1 / 2 / 4 (INFERRED invulnerability)
const WATER_ID := 0x927
const WATER_SE := 0x187
const VOICE_USE := 0x61            # 0x82453960 is Player::PlayVoice: the user speaks at the press
const VOICE_BACK := 0x5d           # ... and the revived player after
const VOICE_BACK_T := 1.0          # 0x82102fdc, +0xb2c: armed by every return from the skeleton form (0x8244ece0(p, 0))
const RANGE_X := 24.0              # 0x821cba90
const RANGE_Y := 8.0               # 0x821c0328

var session: StageSession = null
var hit: StageHit = null
var objects: StageObjects = null
var hud: Hud = null
var world: Node2D = null
var survival := false              # play mode 2: the player comes back normal, no penalty
var local_slots: Array = []        # slots controlled on this console
var graves: Array = []             # {"player": slot, "grave": Grave}, never shrunk: graves stay all stage ([0x8291d8fc]+0x10c)
var starts: Array = []             # start points by slot % count (objects.start_point when empty)
var recs := {}                     # slot -> {"grave": bool (+0xa74), "t": float (+0xa78), "penalized": bool}
var prompt_target := -1            # slot shown by the Water of Life prompt (-1 none)
var prompt: ActionPrompt = null   # action window over the target (icon only: 0x82454750 takes the player id, no text; same window and placement as the action prompts, INFERRED)
var dlc_flag: Callable = Callable() # slot -> bool, DLL vt+0x248 (INFERRED: the grave look 1)
var char_id_of: Callable = Callable()   # slot -> character id (vt+0x240), for the grave look

func setup(p_session: StageSession, p_objects: StageObjects, p_hud: Hud, p_world: Node2D = null) -> void:
	session = p_session
	objects = p_objects
	hud = p_hud
	hit = p_objects.hit if p_objects != null else null
	world = p_world if p_world != null else (p_objects as Node2D)
	local_slots = [p_session.local_slot]
	process_priority = 10   # after the players (their `down` / `dead` flags are set this frame)

func _rec(slot: int) -> Dictionary:
	if not recs.has(slot):
		recs[slot] = {"grave": false, "t": 0.0, "penalized": false}
	return recs[slot]

func player(slot: int) -> Variant:
	return session.players[slot] if slot >= 0 and slot < session.players.size() and is_instance_valid(session.players[slot]) else null

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:
	if session == null or not session.coop:
		return
	for slot in local_slots:
		var p = player(slot)
		if p == null:
			continue
		if session.result == 1 and SkeletonForm.is_skeleton(p):
			apply_water(slot)   # boss chest open = stage result 1: every local skeleton comes back (0x824470b8 -> 0x8244ece0(p, 0) + 0x8244e608), M5/12
			continue
		_death_step(slot, p, dt)
		_water_step(slot, p)

# ---- first death / skeleton death
func _death_step(slot: int, p: Node2D, dt: float) -> void:
	var r := _rec(slot)
	if float(r.get("voice_t", 0.0)) > 0.0:   # 0x8244e798, start: silent when dead or a skeleton again
		r.voice_t -= dt
		if r.voice_t <= 0.0 and not p.dead and not SkeletonForm.is_skeleton(p):
			SePlayer.voice(VOICE_BACK, p.position, p)
	var skel := SkeletonForm.is_skeleton(p)
	if skel and p.dead and not r.penalized:   # wasSkeleton and now dead: penalty count += 1 (not in Survival), floating text type 10
		r.penalized = true
		if not survival and hud != null:
			hud.add_skeleton_death()
	if not p.down:
		return
	if not skel and not r.grave:   # 0x8244eab0: once, the grave at the death spot
		r.grave = true
		r.t = 0.0
		spawn_grave(slot, p)
	r.t += dt
	if r.t >= DOWN_TO_SKELETON:
		r.t = 0.0
		var was_skel := skel
		if not survival and not was_skel:
			SkeletonForm.become(p, world, objects)
			became_skeleton.emit(slot)
		respawn(slot, p, was_skel or survival)

## A remote copy (NetSession._apply_player, ours): its owner's console runs the flow; this console only mirrors the grave of a first death, with the same
## once-rule (+0xa74): down and not a skeleton. The flag clears when the copy is alive in normal form again (Water of Life revive, Survival respawn).
## The host also charges a copy's skeleton death to its clock, the one that counts online (the exe adds +0x54 for a copy's synced hit too, 0x824626f0).
func remote_step(slot: int, p: Node2D) -> void:
	if not session.coop or slot in local_slots:
		return
	var r := _rec(slot)
	var skel := SkeletonForm.is_skeleton(p)
	if not p.dead:
		r.penalized = false
	elif skel and not r.penalized and session.is_host():
		r.penalized = true
		if not survival and hud != null:
			hud.add_skeleton_death()
	if p.down and not skel and not r.grave:
		r.grave = true
		spawn_grave(slot, p)
	elif not p.dead and not skel and (survival or r.get("revived_seen", false)):
		r.grave = false
	r.revived_seen = skel   # co-op: a skeleton seen, then normal form alive = revived (a fresh death makes a new grave)

func spawn_grave(slot: int, p: Node2D) -> Grave:
	var a: Vector2 = p.target_point() if p.has_method("target_point") else p.position   # point A = body point (0x82448998)
	var b: Vector2 = p.position                                                         # point B = the death spot (+0x8fc / +0x900)
	var cid: int = char_id_of.call(slot) if char_id_of.is_valid() else (p.def.char_id if p.get("def") != null and p.def != null else 1)
	var dlc: bool = dlc_flag.call(slot) if dlc_flag.is_valid() else false
	var g := Grave.new()
	g.setup(hit, slot, a, b, Grave.look_for(graves.size(), cid, dlc))
	if world != null and is_instance_valid(world):
		world.add_child(g)
	graves.append({"player": slot, "grave": g})
	grave_spawned.emit(slot, g)
	return g

# 0x82378650(player id): the newest grave of that player whose point is valid (+0x134 != -1); INF = none.
func grave_point(slot: int) -> Vector2:
	for i in range(graves.size() - 1, -1, -1):
		var e: Dictionary = graves[i]
		if e.player == slot and is_instance_valid(e.grave) and e.grave.is_valid():
			return e.grave.respawn_point()
	return Vector2.INF

func start_point(slot: int) -> Vector2:
	if not starts.is_empty():
		return starts[slot % starts.size()]
	return objects.start_point(slot) if objects != null else Vector2.ZERO

# 0x8244e608: place + revive. `at_grave`: a skeleton dying (or Survival) uses the grave, a normal death stays where it lies.
func respawn(slot: int, p: Node2D, at_grave: bool) -> void:
	var at: Vector2 = p.position
	if at_grave:
		at = grave_point(slot)
		if at == Vector2.INF:
			at = start_point(slot)
	p.position = at
	p.fx = at.x
	p.fy = at.y
	p.vel = Vector2.ZERO
	p.dead = false
	p.down = false
	if SkeletonForm.is_skeleton(p):   # its body was not drawn while it lay in pieces
		p.spr.visible = true
	p.hp = p.max_hp
	p.cur_anim = ""
	if p.ailments != null:   # AIL-3: timers / accumulators / status / presses back to 0 (0x8244e488)
		p.ailments.reset()
	if p.get("skill") is CharlotteBound:   # TR-1: Bound Spells' absorb cooldown is zeroed on reset (0x8244e5a8)
		p.skill.absorb_cool.clear()
	if p.damage != null:
		p.damage.post_inv = POST_RESPAWN_INV
	var r := _rec(slot)
	r.penalized = false
	if survival:
		r.grave = false   # the player is back in normal form: the next death is a first death again (grave, 2.0 s, respawn); in Co-op the grave flag stays (a skeleton dies without a new grave)
	respawned.emit(slot, at)

# ---- Water of Life
# Pickup message 0x104 -> 0x82460f40: the item 0x927 is not added to the inventory (count cap 0); it sets the flag, only for a non-skeleton collector.
static func pick_up(p: Node2D, item_id: int) -> bool:
	if item_id != WATER_ID:
		return false
	if SkeletonForm.is_skeleton(p):
		return false   # a skeleton's pickup is lost
	p.set_meta("water_of_life", true)   # a flag, not a count
	return true

# Trigger 0x8244e798: every frame, local player, flag set, able to act: the last other player in slot order within 24 / 8 that is a skeleton and not dead.
func water_target(slot: int) -> int:
	var p = player(slot)
	if p == null or not SkeletonForm.holds_water(p) or SkeletonForm.is_skeleton(p) or p.dead:
		return -1
	var found := -1
	for i in session.players.size():
		var o = player(i)
		if i == slot or not session.is_present(i) or o == null or o.dead or not SkeletonForm.is_skeleton(o):
			continue
		var d: Vector2 = (o.position - p.position).abs()
		if d.x <= RANGE_X and d.y <= RANGE_Y:
			found = i
	return found

func _water_step(slot: int, p: Node2D) -> void:
	var t := water_target(slot)
	prompt_target = t
	_show_prompt(t)
	if t >= 0 and prompt.can_confirm() and InputMap.has_action("interact") and GameInput.just("interact"):
		use_water(slot, t)

func _show_prompt(t: int) -> void:
	if t < 0:
		if prompt != null:
			prompt.visible = false
		return
	if prompt == null:
		prompt = ActionPrompt.new("")
		(world if world != null else self).add_child(prompt)
	prompt.show_to(player(t))

# The press: flag cleared, effect 0x61 + SE 0x187 at the user, the use goes to every console; the target's own console revives it.
func use_water(user_slot: int, target_slot: int) -> void:
	var u = player(user_slot)
	if u == null or not SkeletonForm.holds_water(u):
		return
	u.set_meta("water_of_life", false)
	SePlayer.voice(VOICE_USE, u.position, u)
	SePlayer.play(WATER_SE, u.position)   # SE 0x187 = SE_PL_REVIBE
	water_used.emit(user_slot, target_slot)
	if target_slot in local_slots:
		apply_water(target_slot)

# Handler 0x82462834: the target is a skeleton controlled on this console: normal form back (full max HP, MP unchanged), no move.
func apply_water(target_slot: int) -> void:
	var t = player(target_slot)
	if t == null or not SkeletonForm.is_skeleton(t):
		return
	SkeletonForm.revive(t)
	var r := _rec(target_slot)
	r.voice_t = VOICE_BACK_T
	r.grave = false   # a later death is a first death again (the grave flag +0xa74 belongs to the earlier body)
	r.t = 0.0
	r.penalized = false
