# Soma takes damage from enemy contact and bone shots (docs/COMBAT.md "Enemy -> player", "Hit reaction on the player").
# Child of Player; reads enemies from StageObjects (zone members, set.dat enemies, bones).
# Damage = CvDamage.enemy_hits_player(enemy ATK, flags 0x40000009, DEF, MND, max HP, Player.elem_resist()). HP from player_default (Soma 300).
# Invincibility (exe 0x82447eb4, host byte +0x9a0): no fixed timer; it lasts while the hurt state runs (flinch 0x1a, hop 0x1c
# until landing) and ends once the DLL hit type obj+0x2b4 is 0 (COMBAT.md "Hurt states").
## Hit type determines flinch or knockback. The enemy re-hit interval is separate.
# GAPS: why an axe-knight projectile throws Soma (knock_strong is V-OBSERVED data), side rule INFERRED, state 0x1b/0x1f anims,
# death sequence/respawn, HP/MP regen. Hit sound + spark: SePlayer/HitSpark in take_hit.
class_name PlayerDamage extends Node2D
signal hurt(damage)
signal died
signal blocked   # Impervious Mail block (resolver 0x8244bf10): no damage, no invincibility
const FLINCH := 0.2       # state 0x1a (light flinch) duration: 0.2 s x (1 + 0.01*GetStat(0x17)), Enter 0x830a88e8 (launch dllSoma); stat 0x17 not built
const HELD_HIT_T := 0.2   # state 0x20 Update: anim 0x32 time after a hit while held (DAT_831b22e4 in dllCharlotte, shared core)
const REHIT := 1.0        # re-hit time of every enemy body (+0x208 = 1.0, base ctor 0x8223fd8c) and of every shot an enemy owns (+0x114 = 1.0, 0x82482080); others carry `player_rehit`
const REHIT_MIN := 0.25   # clamp of the entry a damaging or blocked hit writes (0x8244c4fc..0x8244c528, 0x8244c318)
const REHIT_MAX := 2.0
const CHANNELS := [0x80000000, 0x40000000, 0x20000000]   # list key of an attack with flag bit 0 / 1 / 2 (0x8224aea0; the attacks of the enemies have group 0)
const FURY_TIME := 10.0   # Fury Plate DEF timer set on a hit (host +0xb68 = DAT_82103b00 = 10, counted down by dt: 0x82451aa8, CONFIRMED)
const LANDING_INV: float = 0.50050056
const HIT_WINDOW := 1.6   # host +0x9a8 window (0x821ca718): the 4th hit inside it forces a knockback type
var player: Player
var stage: StageObjects
var hit_type := 0         # obj+0x2b4, resolved per hit
var hit_count := 0        # host +0x9a4
var hit_win := 0.0        # host +0x9a8
var fury_t := 0.0         # host +0xb68
var roll_override := -1   # tests: fixed value for the RNG % 10000 block roll
var post_inv: float = 0.0  # full protection after a respawn (CoopDeath)
var _landing_frame: int = -1
## The victim's re-hit list (host +0xb34, COMBAT.md "Protection after a hit"): channel key -> seconds. While an entry runs, no attack of that channel touches the player, whoever
## makes it. A hit writes its own time, a knockback landing 0.5005 s in all three. It counts down only while the player is not in a hurt state (+0x9a0, 0x824473e4).
var rehit_list := {}

const Rumble := preload("res://input/rumble.gd")

func setup(p: Player, st: StageObjects) -> void:
	player = p
	stage = st

# this console's own player (host +0x930 = 1): the only one whose pad rumbles
func _local() -> bool:
	return stage == null or stage.local_player() == null or stage.local_player() == player

## All three hit channels get the same protection on knockback recovery.
## A longer active window takes precedence.
func protect_landing() -> void:
	_landing_frame = Engine.get_physics_frames()
	_arm_landing()

func _arm_landing() -> void:   # 0x8224afa8 x 3: a longer running entry stays
	for k: int in CHANNELS:
		rehit_list[k] = maxf(float(rehit_list.get(k, 0.0)), LANDING_INV)

static func channel(flags: int) -> int:
	return CHANNELS[0] if flags & 1 else (CHANNELS[1] if flags & 2 else (CHANNELS[2] if flags & 4 else 0))

## The pair filter 0x8224e4e8: an attack of a listed channel does not touch the player.
func listed(flags: int) -> bool:
	return rehit_list.has(channel(flags))

func arm(flags: int, seconds: float) -> void:   # 0x8224aea0: replaces the entry
	rehit_list[channel(flags)] = clampf(seconds, REHIT_MIN, REHIT_MAX)


# Godot only (M6/01): no contact region of an enemy that is not a boss reaches this far from its point (the longest, the White Dragon's strike, 190 px), so the
# ~100 enemies elsewhere on the stage are not asked for their boxes every frame.
const FAR := 800.0

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)   # measured frame time clamped to 2/59.94 (exe 0x82222c08, roadmap M1/08)
	if player.dead:
		return
	var landed := _landing_frame == Engine.get_physics_frames()
	var hurt_state: bool = player.hurt_t > 0.0 or player.knock or landed   # the exe clears +0x9a0 after this update's list tick
	player.hurt_t = maxf(player.hurt_t - dt, 0.0)
	post_inv = maxf(post_inv - dt, 0.0)
	# Movement runs first. Age the old window, then keep the full landing grant.
	fury_t = maxf(fury_t - dt, 0.0)
	if not hurt_state:   # 0x824473e4: the list update 0x8224ae48 is skipped while the hurt flag is set
		for k in rehit_list.keys():
			rehit_list[k] -= dt
			if rehit_list[k] <= 0.0:
				rehit_list.erase(k)
	if landed:
		_arm_landing()
	if hit_count > 0:   # 0x82447650: window timer, counter reset after 1.6 s
		hit_win += dt
		if hit_win >= HIT_WINDOW:
			hit_win = 0.0
			hit_count = 0
	# No blink: nothing in the host draws from the invincible flag +0x9a0 (its readers: 0x824473e4 rumble gate, 0x82447f28 clear,
	# 0x8244c060 hit resolver, 0x82451e70 untouchable query; COMBAT.md "Invincibility visuals"). The hurt anim is the only visual.
	_guard_inks()   # AL-I-11: the shield registers its region every update (0x82469d18), whatever the player's invincibility; the query is the ink's
	if invincible():
		return
	var rect := player.body_rect()   # 8x39 body box, 8x15 in low posture (OPD box 0 on frames that have one)
	_guard_query()   # SH-O1: the guard pair first (0x8244b018 / 0x8244b5c8), independent of the body query below
	if _friendly_first(rect):   # PD-F1: another player's attack region ends this frame's body search before the enemy regions after it
		spike_check()
		return
	var d := 0.0
	var src_x := 0.0
	var strong := false
	var fl := 0x40000009   # enemy contact flags
	var contact := true
	var rehit := REHIT
	var hit_by: Object = null   # a listed shot may be a plain object (the shutters' EndBox), not a Node
	var slash_box: bool = false
	hit_point = Vector2.INF
	var def := player.defense()
	var mnd := player.magic_defense()
	var resist: Array = player.elem_resist()
	var at := player.position
	for e in stage.all_enemies():
		if not e.boss and (absf(e.position.x - at.x) > FAR or absf(e.position.y - at.y) > FAR):
			continue
		var native_regions: bool = e.has_method("native_contact_region")
		var region: Dictionary = e.native_contact_region(rect, player.position, stage.hit) if native_regions else {}
		if native_regions and region.is_empty(): continue
		var cf: int = e.contact_flags() if e.has_method("contact_flags") else 0x40000009   # an enemy whose contact box carries an ailment bit (Ectoplasm 0x2000)
		if listed(int(region.flags) if native_regions else cf):
			d = 0.0
			continue
		if native_regions:
			d = CvDamage.enemy_hits_player(e.atk, int(region.flags), def, mnd, player.max_hp, resist)
		else:
			d = e.contact_damage(rect, def, mnd, player.max_hp, resist, cf)
			if d > 0.0 and not _enemy_in_scope(e):   # the room test after the touch: the same answer, and the boxes of ~100 enemies are built once a frame, not twice (M6/01)
				d = 0.0
		if d > 0.0:
			src_x = e.position.x
			if e.has_method("contact_flags"):   # re-read: an enemy with several boxes (Death 0x40001009 / 0x40000021, slam circle) reports the box that hit this frame
				cf = e.contact_flags()
			fl = cf
			slash_box = e is EnemySuccubus and (cf & 0x20) != 0
			var touching: Variant = HitCheck.first(e.contact_boxes(), rect) if e.has_method("contact_boxes") else null
			if touching != null:
				hit_point = HitCheck.contact_point(touching, rect)
			strong = (cf & 0x20000) != 0 and (cf & 0x80000000) == 0   # resolver 0x8244c6f8: flag 0x20000 without bit 31 = strong (knocked back), e.g. the Puppet Master's body 0x40020009
			break
	if d <= 0.0:
		var h: StageHit = stage.hit
		var rooms: Variant = null if h == null or h.hit2.is_empty() else h.scope_set(h.room_px(player.position.floor()))   # = _in_scope per object, the query side once
		for b in stage.bones:
			if is_instance_valid(b) and b.harmful and not b.dead and (rooms == null or rooms.has(b.region_room if "region_room" in b else h.room_px(b.position.floor()))) and not b.has_meta(AttackReplay.COPY) and not ("owner_player" in b and b.owner_player == player):   # a replayed attack is judged by its ReplayVictim (Pvp.victim_hit); a player's own listed object (Soma's Yorick skull) never hurts its owner
				if player.skill != null and b is Node and player.skill.absorbs(b):   # Charlotte's Bound Spells eat a spell shot and learn it
					continue
				var r = HitCheck.first(b.hit_rects(), rect)
				if b.has_method("hits_rect"):   # exact polygon test (rotateNeedle); r stays a source point
					r = Rect2(b.position, Vector2.ZERO) if b.hits_rect(rect) else null
				if r != null and listed(b.flags):
					continue
				if r != null:
					rehit = float(b.player_rehit) if "player_rehit" in b else REHIT
					d = CvDamage.enemy_hits_player(b.atk, b.flags, def, player.magic_defense(), player.max_hp, resist)
					src_x = r.get_center().x
					hit_point = HitCheck.contact_point(r, rect)
					strong = b.get("knock_strong") == true
					fl = b.flags
					contact = false
					hit_by = b
			if d > 0.0:
				break
	if d > 0.0:
		var accepted := take_hit(d, src_x, strong, fl, contact, slash_box, rehit)
		if accepted and hit_by != null and hit_by.has_method("on_player_hit"):   # an enemy shot reacts to its hit (Harpy knife bounces, Featherblade fades); a refused one (-1: blocked) sends it no message (0x8244b258 sets the pair's +0xc)
			if hit_by is EnemyMinoShot:
				hit_by.on_player_hit(player.knock_field)
			else:
				hit_by.on_player_hit()
	else:
		spike_check()

## PD-F1 (M2/22 (b)10, CONFIRMED 0x8244b018 / 0x8244b258 / 0x8244bf10): the body query (mask 0x15) finds another player's attack region (weapon swing boxes, cast shots, guardian objects such as Brauner's blobs);
## the damage path refuses it (outside Survival / possession) and sets the result byte: no message 2 and the search STOPS at that pair. The search order is per room [the body's room, its .hit2 list,
## room 0], per room the player-side list (friendly attacks) before the enemy-side one: so a friendly overlap that ranks no later than the first enemy contact / shot overlap means no damage this frame.
func _friendly_first(rect: Rect2) -> bool:
	if stage == null or stage.session == null or StageSession.survival() or player.possessed_by != null:
		return false
	var best := 1000000
	for p in stage.session.players:
		if p == player or not is_instance_valid(p):
			continue
		var rs: Array = []
		if p.attack != null and p.attack.attacking:
			rs.append_array(p.attack.boxes())
		if p.soul != null:
			for sh in p.soul.shots:
				if is_instance_valid(sh) and sh.has_method("hit_rects"):
					rs.append_array(sh.hit_rects())
		for c in p.get_children():
			if "bats" in c:
				for o in c.bats:
					if is_instance_valid(o) and o.has_method("hit_rects"):
						rs.append_array(o.hit_rects())
		for r in rs:
			if HitCheck.overlap(r, rect):
				var c: Vector2 = r.get_center() if r is Rect2 else r.bounds().get_center()
				best = mini(best, _room_rank(c))
	if best >= 1000000:
		return false
	return best <= _enemy_rank(rect)

## Position of a region point in the search order [the body's room, its .hit2 list, room 0] (1000000 = not searched); without room data every region ranks 0.
func _room_rank(pt: Vector2) -> int:
	if stage == null or stage.hit == null or stage.hit.hit2.is_empty():
		return 0
	var order: Array = stage.hit.hit_rooms(stage.hit.room_px(player.position.floor()))
	var i := order.find(stage.hit.room_px(pt.floor()))
	return i if i >= 0 else 1000000

## Registration points of an enemy's contact regions: each part box at its own centre (0x82245af8); an enemy with no contact shape (custom geometry only) or a removed one: its position.
func _enemy_points(e: Node2D) -> Array:
	var out := []
	if not e.removed and e.visible:
		for s in e.contact_shapes():
			out.append(s.get_center())
	if out.is_empty():
		out.append(e.position)
	return out

func _enemy_in_scope(e: Node2D) -> bool:
	for c in _enemy_points(e):
		if _in_scope(c):
			return true
	return false

func _enemy_room_rank(e: Node2D) -> int:
	var best := 1000000
	for c in _enemy_points(e):
		best = mini(best, _room_rank(c))
	return best

## Rank of the first enemy contact box / harmful shot the body overlaps (the regions the loops below test); 1000000 = none.
func _enemy_rank(rect: Rect2) -> int:
	var best := 1000000
	for e in stage.all_enemies():
		if e.has_method("native_contact_region"):
			var region: Dictionary = e.native_contact_region(rect, player.position, stage.hit)
			if not region.is_empty(): best = mini(best, int(region.rank))
			continue
		if _enemy_in_scope(e) and e.contact_damage(rect, 1.0, 1.0, 1.0, [], e.contact_flags() if e.has_method("contact_flags") else 0x40000009) > 0.0:
			best = mini(best, _enemy_room_rank(e))
	for b in stage.bones:
		if is_instance_valid(b) and b.harmful and not b.dead and _in_scope(b.position) and HitCheck.first(b.hit_rects(), rect) != null:
			best = mini(best, _room_rank(b.position))
	return best

## SH-O1 (shield.md "Pair order", CONFIRMED 0x8244b018 / 0x8244b5c8 / 0x8244b258 / 0x8244b838): while a shield guard region exists, the first enemy attack box or enemy shot (stage order,
## at most one) touching it is consumed: no damage, no hurt state, the shot runs its guard reaction (its `on_guarded()`; a class whose exe guard slot is empty has none and passes the shield: SH-G2,
## shield.md "Shot guard reaction"). The body query that follows is independent: an attacker over both guard and body still damages. Returns true when something was blocked.
func _guard_query() -> bool:
	if player.guard_shield == null or not player.guard_shield.has_method("guard_rect"):
		return false
	var g: Rect2 = player.guard_shield.guard_rect()
	if g.size == Vector2.ZERO:
		return false
	var def := player.defense()
	for e in stage.all_enemies():
		if e.has_method("native_contact_region"):
			var region: Dictionary = e.native_contact_region(g, Vector2.ZERO, stage.hit, true)
			if region.is_empty(): continue
			if e.has_method("on_guarded"): e.on_guarded(g)
			_guard_shot_queries(g, null)
			return true
		if not _enemy_in_scope(e):
			continue
		var cf: int = e.contact_flags() if e.has_method("contact_flags") else 0x40000009
		if e.contact_damage(g, def, player.magic_defense(), player.max_hp, [], cf) > 0.0:
			if e.has_method("on_guarded"):
				e.on_guarded(g)   # AL-P2-2: only the Gurkha Master's boomerang hand reacts (the base handler returns on event 2)
			_guard_shot_queries(g, null)
			return true
	var taken: Node = null
	for b in stage.bones:
		if is_instance_valid(b) and b.harmful and not b.dead and _in_scope(b.position):
			var r = HitCheck.first(b.hit_rects(), g)
			if b.has_method("hits_rect"):
				r = Rect2(b.position, Vector2.ZERO) if b.hits_rect(g) else null
			if r != null:
				taken = b
				if b.has_method("on_guarded"):
					var cb := Callable(b, "on_guarded")
					if cb.get_argument_count() >= 1 and b.has_method("on_guarded_second"):
						b.on_guarded(float(player.knock_field))   # AL-P3-2: the guard query's velocity (knock x unit(vel), else reversed)
					else:
						HitCheck.mark_attack(b, g.get_center(), float(player.knock_field), Vector2.ZERO, player)   # AL-I-7 (0x824a36d8 / 0x823c7010): the guard region is the attacker (centre, owner +0x18)
						b.on_guarded()   # SH-G2: no on_player_hit fallback; a class with an empty exe slot has no on_guarded and flies on (it hurts through the body test)
						if "guard_keeps_hit" in b and not b.dead and b.has_method("on_guarded_second"):
							b.on_guarded_second()   # SH-G6: the bone / Yorick skull keep their hit byte: the shot's own query runs the reaction again in the same frame
				break
	if taken == null:
		return false
	_guard_shot_queries(g, taken)
	return true

## Even when an enemy body wins the shield query, overlapping shots still
## query the shield. The first shot, if any, was handled above.
func _guard_shot_queries(g: Rect2, taken: Node) -> void:
	for b: Variant in stage.bones:
		if b != taken and is_instance_valid(b) and b.harmful and not b.dead and b.has_method("on_guarded_second") and _in_scope(b.position):
			if HitCheck.first(b.hit_rects(), g) != null:
				b.on_guarded_second()

## AL-I-11 (0x824a36d8 guard branch): every shot with its own guard query (Brauner ink) over the guard region reacts, each on its own.
func _guard_inks() -> void:
	if stage == null or player.guard_shield == null or not player.guard_shield.has_method("guard_rect"):
		return
	var g: Rect2 = player.guard_shield.guard_rect()
	if g.size == Vector2.ZERO:
		return
	for b in stage.bones:
		if is_instance_valid(b) and b.has_method("guard_self_query") and b.guard_self_query() and _in_scope(b.position):
			var r: Rect2 = b.hurt_rect()
			if r.size != Vector2.ZERO and HitCheck.overlap(r, g):
				HitCheck.mark_attack(b, g.get_center(), float(player.knock_field), Vector2.ZERO, player)
				b.on_guarded()

# Room scope (STAGES.md "Stage values settled"): the player's query room is the room at its floored position (the body region +0x994 is registered there); it meets enemy contact / shot
# boxes registered in that room, its .hit2 list and room 0. Enemy boxes register at their own centre (0x82245af8), shots at their position. CONFIRMED (0x823c4e00, 0x823c4c40).
func _in_scope(region_pt: Vector2) -> bool:
	if stage == null or stage.hit == null:
		return true
	var h: StageHit = stage.hit
	if h.hit2.is_empty():
		return true
	return h.scope_sees(h.room_px(player.position.floor()), h.room_px(region_pt.floor()))

# Spike tiles (0x8244bb88, CONFIRMED 2026-10-24): 8 points over the player's collision box (2 columns: left / right edge; 4 rows: top ..
# bottom in thirds); a tile with bit 0x04 set, bit 0x08 clear, no slope bits 0xc0 and sub-type (t >> 4) & 3 of 0 or 1 hurts: resolver
# power 10 with flags 0x10007 (+ 0x820000 for sub-type 0) -> 0x10000 = percent: 10 % of max HP; sub-type 0 then plays SE 0x33
# (SE_HIT_SPIKE) at the player. Chapter 1 spikes are type 0x04 strips along walls / floors (STAGES.md). Skipped while untouchable.
# Re-hit gate (CONFIRMED 2026-10-25): 0x8244bb88 also returns while the re-hit list (host +0xb34) holds an active entry with key
# 0x80000000 or 0x40000000, whoever made it. The resolver writes 1.0 s (DAT_82102fdc) under 0x80000000 (flags 0x10007); it only runs while +0x9a0 is clear. So standing on spikes: hit, flinch 0.2 s, then 1.0 s free
# (the player can act), then hit again = one hit per 1.2 s (hurt type: sub-type 0 flags 0x830007 carry 0x20000 = strong -> knockback 5/6 on the ground, 9/10 in the air;
# sub-type 1 flags 0x10007 = normal 1/2 flinch / 7/8 hop; resolver 0x8244c6f8, CONFIRMED 2026-12-02).
const SPIKE_REHIT := 1.0
const SPIKE_POWER := 10.0
const SPIKE_FLAGS := 0x10007
const SPIKE_FLAGS_SUB0 := 0x820000
const SE_SPIKE := 0x33

static func is_spike(t: int) -> bool:
	return t & 4 != 0 and t & 8 == 0 and t & 0xc0 == 0 and ((t >> 4) & 3) <= 1

func spike_tile(r: Rect2) -> int:   # first spike tile type under the 8 sample points, else -1
	if stage == null or stage.hit == null:
		return -1
	for i in 2:
		var x := r.position.x + r.size.x * i
		for j in 4:
			var y := r.position.y + r.size.y / 3.0 * j
			var t := stage.hit.type_at(int(floor(x)) >> 4, int(floor(y)) >> 4)
			if is_spike(t):
				return t
	return -1

func spike_check() -> bool:
	if invincible() or player.dead or rehit_list.has(CHANNELS[0]) or rehit_list.has(CHANNELS[1]):
		return false
	var r := player.body_rect()
	var t := spike_tile(r)
	if t < 0:
		return false
	var sub0 := ((t >> 4) & 3) == 0
	var fl := SPIKE_FLAGS | (SPIKE_FLAGS_SUB0 if sub0 else 0)
	var d := CvDamage.enemy_hits_player(SPIKE_POWER, fl, player.defense(), player.magic_defense(), player.max_hp, player.elem_resist())
	if take_hit(d, player.position.x - player.facing * 8.0, false, fl, false, false, SPIKE_REHIT):
		if sub0:
			player.se(SE_SPIKE)
		return true
	return false

# Host resolver 0x8244c6f8 (CONFIRMED, re-read 2026-12-02): base type 1/2 from attacker side vs facing (odd = pushed away from facing).
# Strong flag S, in the exe's order: (1) the attack flags carry 0x20000 without bit 31 (spike sub-type 0 0x830007, rotate needle / guillotine
# 0x30081 / 0x300a1, enemy shots with a negative knock; `strong` = the same input for callers that pass it as data, e.g. V-observed knock_strong)
# -> S; (2) motion mode 1 (crouch, slide, hard landing): S only with room to stand (0x82455910); (3) Hercules Ring (stat 0x13 != 0) clears S;
# (4) Feather Gear (stat 0x1b != 0) sets S; (5) 4th hit inside 1.6 s (host +0x9a4 >= 3) sets S. Then ground 1/2, mode 1 3/4, strong 5/6
# (hop 0x1c) on the ground, air 7/8, strong air 9/10.
func resolve_hit_type(src_x: float, strong := false, _contact := false, flags := 0) -> int:
	var in_front := (src_x - player.position.x) * player.facing > 0.0
	var t := 1 if in_front else 2
	var low: bool = player.on_ground and player.has_method("low_posture") and player.low_posture()
	if (flags & 0x20000) != 0 and (flags & 0x80000000) == 0:
		strong = true
	if strong and low and player.has_method("stone_room") and not player.stone_room():
		strong = false
	if player.equip_stat.get(0x13, 0) != 0:   # Hercules Ring
		strong = false
	if player.equip_stat.get(0x1b, 0) != 0:   # Feather Gear
		strong = true
	if hit_count >= 3:   # contact alone never gets here (V-OBSERVED: it does not knock Soma back): it lands at most every 1.2 s
		strong = true
	if not player.on_ground:
		return t + (8 if strong else 6)
	if strong:
		return t + 4
	return t + 2 if low else t   # motion mode 1: 3 / 4

# Direct damage 0x82452010(player, dmg, kind) (Succubus kiss): HP loss with the hit effect, no flinch, no invincibility test; Ancient Armor
# (t 0x1d > 0) replaces it with max HP x stat %. Returns true when it killed. Look of the number / spark as take_hit (INFERRED).
func _death_voice() -> void:   # 0x830a93b0: not in skeleton form (vt+0xa8)
	if not SkeletonForm.is_skeleton(player):
		SePlayer.voice(SePlayer.death_cue(player), player.position, player)

func drain(d: float) -> bool:
	if d <= 0.0 or player.dead:
		return false
	var a := float(player.equip_stat.get(0x1d, 0))
	if a > 0.0:
		d = player.max_hp * a * 0.01
	d = floorf(maxf(d, 1.0))
	player.hp = maxf(player.hp - d, 0.0)
	DamageNumber.spawn_player(player, int(d), DamageNumber.ROW_PLAYER)
	if _local():
		Rumble.hit(1)   # 0x82452188
	if player.hp <= 0.0:
		player.held_by = null
		player.die(0)
		_death_voice()
		hurt.emit(d)
		died.emit()
		return true
	hurt.emit(d)
	return false

var hit_point := Vector2.INF   # contact point of the coming hit: spark, blood and hit sound (0x8244b258 -> 0x8244bf10)

func take_hit(d: float, src_x: float = 0.0, strong: bool = false, flags: int = 0x40000009, contact: bool = false, slash_box: bool = false, rehit: float = -1.0) -> bool:   # rehit: the attack's re-hit time, < 0 = the caller keeps its own list
	if d <= 0.0 or player.dead or invincible() or player.in_maiden:   # resolver 0x8244bf10: ignored while host +0x9a0 is set or inside an iron maiden (DLL vt+0x3b4)
		return false
	# Final Guard (DLL state 0x27, SO-B2-6): blocks every hit without percent damage through the same path as the block below (no damage, no invincibility)
	if not flags & CvDamage.FLAG_PERCENT and player.skill != null and player.skill.has_method("blocks_hits") and player.skill.blocks_hits():
		blocked.emit()
		return false
	# Block (0x8244bf10): only blockable hits (not percent damage 0x10000), after the invincibility test, before any damage
	if not flags & CvDamage.FLAG_PERCENT and player.block_threshold() > 0:
		var roll := roll_override if roll_override >= 0 else randi() % 10000
		if roll < player.block_threshold():
			if rehit >= 0.0:
				arm(flags, rehit)
			blocked.emit()
			return false
	if not flags & CvDamage.FLAG_PERCENT:   # end of 0x82452198 (not for percent hits): Feather Gear (t 0x1b < 0) x(1 + v/100), then minimum 1
		d = maxf(d * player.damage_taken_mult() * (1.0 - guard_factor()), 1.0)   # the skill's guard factor (Jonathan's Guard) is cut in the same function
	# 0x8244bf10 after 0x82452198: Ancient Armor replaces the damage, Berserker Mail scales it, Fury Plate arms its DEF timer, minimum 1
	if player.equip_stat.get(0x1d, 0) > 0:
		d = player.ancient_damage()
	d *= player.berserker_taken_mult()
	if player.equip_stat.get(0x22, 0) > 0:
		fury_t = FURY_TIME
	d = floorf(maxf(d, 1.0))   # HP -= (int)damage (0x8244bf10)
	# strong flag S from the flags, room to stand, Hercules Ring, Feather Gear and the 4th-hit counter (0x8244c6f8, COMBAT.md "Hit type resolution")
	hit_type = resolve_hit_type(src_x, strong, contact, flags)
	var shake := Rumble.hit_strength(hit_type)
	if shake >= 0 and _local():
		Rumble.hit(shake)
	# 0x8244c88c: count < 3 -> (start window at 0 on the first) count += 1; count >= 3 -> strong, count stays 3 until the window ends.
	if hit_count == 0:
		hit_win = 0.0
	if hit_count < 3:
		hit_count += 1
	# 0x8244bf10 -> 0x8244dca0 per landed attack flag 0x4000 / 0x2000 / 0x8000 (poison, curse, stone; docs/PLAYER_AILMENTS.md). The stone overrides the hit type
	# (0xb / 0xc -> state 0x1e) and so replaces the flinch. Applied only to a survivor (the exe applies first; a dead player's ailments do not matter).
	var stoned: bool = player.ailments != null and player.hp - d > 0.0 and player.ailments.on_hit(flags, src_x - player.position.x)
	player.hp = maxf(player.hp - d, 0.0)
	if player.hp > 0.0:   # end of 0x8244bf10 (0x8244c698 -> 0x8244e3c8): Astral Brooch / Blood Cloak (t 0x11) turn a hit taken into MP; AddMP refuses a dead player
		player.mp = minf(player.mp + maxf(float(player.equip_stat.get(0x11, 0)), 0.0), player.max_mp)
	if player.hurt_coins > 0:
		Pickup.spawn_hurt_coins(player.get_parent(), player, player.hurt_coins, player.body_rect().get_center())   # 0x82452df0 after every hurt (SO-P4 Mimic)
	if rehit >= 0.0:   # 0x8244c4fc: flinch 0.2 s + 1.0 s = the shortest gap V's log shows between zombie contacts (74 and 76 frames)
		arm(flags, rehit)
	# 0x8244c3b4 -> hit effect 0x82228d38(pos, attack flags, resisted elements, 0): same element spark + SE_HIT_* as on enemies (ENEMY_AI.md), a resisted element
	# is left out. The percent branch of 0x82452198 reports no element.
	var feedback: int = flags if flags & CvDamage.FLAG_PERCENT else flags & ~player.resisted_flags()
	var centre: Vector2 = hit_point if hit_point.is_finite() else player.body_rect().get_center()   # 0x823c70a8 of the two shapes
	hit_point = Vector2.INF
	player.se_cue(SePlayer.hit_cue(feedback), centre)
	if not slash_box or BloodEffect.spawn(player.get_parent(), centre, Vector2(1.0 if player.position.x >= src_x else -1.0, 0.0) * BloodEffect.HIT_SPEED, feedback, 0) == null:
		AttackFx.tag(HitSpark.spawn_hit(player.get_parent(), centre, feedback))   # no element = the neutral row 0xd5, as on enemies
	DamageNumber.spawn_player(player, int(d), DamageNumber.ROW_PLAYER)   # red (V-OBSERVED); position INFERRED
	if player.hp <= 0.0:   # 0x830ab1b0 tests P+0x134 (dead) before the hit type: state 0x1f, no flinch / knockback / hurt voice
		player.die(hit_type)
		_death_voice()   # 0x1f Enter: voice variant 0xb / 0xc (random bit) -> VX_SOM_OUT1/2 (cue map INFERRED)
		hurt.emit(d)
		died.emit()
		return true
	if player.held_by != null:   # held, state 0x20 Update: a hit type other than 0 / 0xd only plays anim 0x32 for 0.2 s; no flinch, no knockback
		if hit_type != 0 and hit_type != 0xd:
			player.held_hit_t = HELD_HIT_T
		hurt.emit(d)
		return true
	if stoned:
		hurt.emit(d)
		return true
	if player.dual != null and player.dual.holds_hit(player):   # Dual Crush 0x23 / 0x24 (not Thousand Blades): the Update never enters the hurt states (INFERRED, stage/dual_crush.gd); the list entry runs at once
		hurt.emit(d)
		return true
	var guarded := guard_factor() > 0.0 and not player.skill.flinches(hit_type)
	if not guarded:
		SePlayer.voice(SePlayer.hurt_variant(hit_type), player.position, player)   # Enter 0x830a87e8 / 0x830a8938: voice variant 7/8/9 (types 1..4), 10 (5..10)
	if guarded:   # Guard (dllJonathan 0x8313bd08): no hurt state; the guard Update pushes him for hit types 5 / 6 / 9 / 10 (guard.md)
		player.skill.on_guarded_hit(hit_type)
		# Guard updates 0x831325f8 / 0x83132848 clear the hit type each frame. Resolver 0x8244bf10
		# keeps only the re-hit entry written above, which runs at once: no second hit for 1.0 s.
	elif hit_type >= 5 and hit_type <= 10:
		player.knockback(hit_type)   # Ground and airborne knockback share the same recovery.
	else:
		# state 0x1a (anim 0x32 for type 1, else 0x36); types 3 / 4 = state 0x1b (anim 0x37, low posture, ends crouched)
		player.hurt_low = hit_type == 3 or hit_type == 4
		player.hurt_anim = Player.A_HURT_T1 if hit_type == 1 else (Player.A_HURT_LOW if player.hurt_low else Player.A_HURT)
		player.hurt_t = FLINCH
	hurt.emit(d)
	return true

## Share of the damage the player's skill absorbs right now (Guard 0.5), 0 without a skill.
func guard_factor() -> float:
	return player.skill.damage_factor() if player.skill != null else 0.0

var stage_over := false   # host +0x948: the stage result is set (0x8245cfa0), nothing touches the player any more (0x82451e70)

func invincible() -> bool:   # host +0x9a0: set by the hit resolver 0x8244c694, cleared at 0x82447fac
	return stage_over or player.hurt_t > 0.0 or player.knock or post_inv > 0.0 or player.body_hidden or (player.skill != null and player.skill.invulnerable())   # skill: Alucard Mist (INFERRED)
