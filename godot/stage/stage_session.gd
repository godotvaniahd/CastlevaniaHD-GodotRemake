# Stage session (solo): score counters, result code and the end flow (docs/RESULTS.md, roadmap M1/30, M1/31).
# Save-side counters (exe 0.0.2.4, CONFIRMED): kill +0x4b58 (0x82223e70), gold +0x4b7c (0x82223f68), item +0x4ba0 (0x82224060),
# no-damage bonus +0x4bc4, time bonus +0x4bc8, no-damage flag +0x4bcc; all cleared at stage start (0x824794dc).
#   kill  += enemy EXP (EnemyParam rec+0x18, OnDeath 0x822478a0)
#   gold  += gold value per pickup (launch 0.0.1.4, 0x82448374; matches V's 162 run) or, with TU 0.0.2.4, max(10, gold / 10)
#           (0x8246113c, bulk 0x824590cc); GOLD_SCORE_TU selects. V's console runs the launch build (V 2026-10-18, matches 162); default = TU (project target).
#   item  += chest open value {200,500,300,500,1000,800,200}[type] (0x823a9634) and per item 100 (category 14: 5000, 13: 0) (0x82459050)
#   clear (result > 0, mode != 2, 0x8247b4d0): no-damage bonus += 10000 if the flag survived; time bonus = min(int(remaining / limit
#   * 30000), 99999) (constant 0x821e0224, remaining 0x82592938, limit default 5999). Total = sum of the five (0x8241fcf8).
# Result codes (0x825950b0): 1 clear, -1 time up, -2 all dead. Player view (FACTS, V): death -> "Failed" splash -> Results; clear ->
# loot bubble -> "Success" splash -> Results; time up probably like death.
# The splash is stage/result_splash.gd (exe 0.825a2a60, docs/menus/game-over.md); the Results start when it is done and the result jingle has ended
# (BGM_005 / 006 Success, BGM_008..012 Failed). Gap: the loot bubble before Success is not built; the
# Results "Next" target (Single Player lobby) does not exist yet: Next reloads the stage.
class_name StageSession extends Node
signal finished(result: int)
signal restart                 # Results "Next"
signal ending(first_clear: bool)   # Results A after the chapter 6 clear (staff roll, ending.md); first_clear = the first Normal clear (ends on the title)
signal ended(code: int)        # the result was set here (the host broadcasts it, net/net_session.gd)
const CHEST_SCORE := [200, 500, 300, 500, 1000, 800, 200]
const TIME_K := 30000.0
const TIME_MAX := 99999
const NO_DAMAGE := 10000
const GOLD_SCORE_TU := true    # target = title-update build (V 2026-10-18); false = launch rule (raw gold), as on V's unpatched console
const FADE_TIME := 0.5         # stage task state 17: fade after the splash + jingle (docs/menus/game-over.md "Stage task around the splash")
const RESULTS_WAIT := 1.0      # state 18 -> Results (bonuses / records, 1.0 s, RESULTS.md)

# Play mode (save singleton +0xfb8, SURVIVAL.md "Mode flag"): 0 local / solo, 1 Co-op, 2 Survival. Set when the stage is built (host: from the lobby
# choice at team creation 0x8240f870; client: from the host's settings on join 0x8240fda8) and read by every Survival rule through survival().
const MODE_SOLO := 0
const MODE_COOP := 1
const MODE_SURVIVAL := 2
static var play_mode := 0
static func survival() -> bool:
	return play_mode == MODE_SURVIVAL
# High Score, best clear time and clear flags are written only when mode != 2 (0x82479998 state 18); play time per character still counts.
static func records_allowed() -> bool:
	return not survival()
const SURVIVAL_LIMIT := 180.0   # time limit +0x64 in Survival (0x821db888), not 1800 (0x821dc920)

var kill := 0
var gold := 0
var item := 0
var time_bonus := 0
var no_damage_bonus := 0
var no_damage := true
var result := 0
var clear_time := -1.0         # seconds; -1 = "--:--.--"
var hud: Hud = null
var ui: CanvasLayer = null
var _t := 0.0
var _phase := 0                # 0 playing, 1 splash + jingle, 2 fade, 3 wait, 4 results
var results: ResultsScreen = null
var stage_id := ""             # "00_00".. (stage record words 4 / 5 pick the jingle); set by the loader
var splash: ResultSplash = null
var jingle: AudioStreamPlayer = null
var jingle_cue := ""           # the cue name started at the result ("" = none)
var _jingle_len := 0.0         # seconds of the jingle stream (0 = none: nothing to wait for)
var _jingle_t := 0.0
var _fade_rect: ColorRect = null

static func item_category(id: int) -> int:   # BASE table 0x821d4878: category = last i with BASE[i] <= id
	var c := 0
	for i in GimmickChest.BASE.size():
		if id >= GimmickChest.BASE[i]:
			c = i
	return c

static func item_value(id: int, count := 1) -> int:   # 0x82459050; money and hearts never get there (gold score 0x82223f68, 0x8245bca8)
	match item_category(id):
		1, 2, 13: return 0
		14: return 5000 * count
	return 100 * count

# ---- Players of the run (docs/COOP.md "Session design"): solo = 1 player hosted locally, online co-op = 2+. Online prototype: net/net_session.gd (COOP.md "Prototype").
var souls: SomaSouls = null       # Soma's soul slots and absorb counters (characters/soma/attacks/soma_souls.gd); drops on kill
var save: SaveData = null         # kills and play time per character (docs/SAVE.md); null = not counted
var _play_s := 0                  # whole seconds of the stage clock already added to the save
var objects: StageObjects = null   # the stage objects (hit map, pickup list); set by setup()
var players: Array = []          # slot order; slot index = list position
var coop := false                # = original F / play mode (0x8243f6d0): 2+ players
var coop_death: CoopDeath = null # co-op only (stage/coop_death.gd)
var dual_crush: DualCrush = null # co-op only, not Survival (stage/dual_crush.gd)
var own_loot := {}               # offline co-op: chest -> {slot: item id} of the non-opener players' own rolls (tests)

func init_players(p_players: Array) -> void:
	players = p_players
	coop = p_players.size() >= 2
	if is_inside_tree() and multiplayer.multiplayer_peer == null:   # `multiplayer` = this subtree's API (an online session sets an ENet peer first, net/)
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()   # solo = a host without peers

# Host authority: enemies, chests, clock, scores. The offline peer is the server.
func is_host() -> bool:
	if not is_inside_tree():
		return true
	var mp := multiplayer
	return mp.multiplayer_peer == null or mp.is_server()

# set.dat mode filter (0x8243f6d0): 1 = co-op only, 2 = solo only, else always.
func mode_allows(mode: int) -> bool:
	return (mode != 1 and mode != 2) or (mode == 1 and coop) or (mode == 2 and not coop)

# Enemy target, re-picked every frame (ENEMY_AI.md "Target player selection"): nearest by 2D Euclidean distance, ties -> lowest slot,
# dead / downed players still targetable.
# Enemy +0x2c pick (ENEMY_AI.md "Target player selection"): distance from the enemy to the player's target point (+0x60 source = body centre,
# Player.target_point), dead / downed players included, strict less so ties keep the lowest slot.
func nearest_player(pos: Vector2) -> Node2D:
	var best: Node2D = null
	var bd := INF
	for i in players.size():
		var p: Variant = players[i]
		if not is_instance_valid(p) or not is_present(i):
			continue
		var tp: Vector2 = p.target_point() if p.has_method("target_point") else p.position
		var d: float = pos.distance_squared_to(tp)
		if d < bd:   # strict: ties keep the lowest slot
			bd = d
			best = p
	return best

func is_dead(p) -> bool:
	return p == null or p.get("dead") == true

# false = the member of this slot left the session: the team list no longer holds it (0x8247d450), its copy is no target and not part of "all dead".
func is_present(slot: int) -> bool:
	return not in_session_fn.is_valid() or bool(in_session_fn.call(net_id(slot)))

func is_skeleton(p) -> bool:
	return SkeletonForm.is_skeleton(p)   # skeleton form after the first co-op death (stage/skeleton_form.gd, COOP.md; node meta "skeleton")

# Run end (V 2026-10-18): the session ends (Failed -> Results) when ALL players are dead. Solo: the one player.
func all_dead() -> bool:
	if players.is_empty():
		return false
	for i in players.size():
		if is_present(i) and not is_dead(players[i]) and not is_skeleton(players[i]):
			return false
	return true

func scaling_players() -> int:   # CvDamage.enemy_stats n_players (HP/ATK scaling); read at spawn only, never rescaled (M5/15 SC-1 / SC-2)
	return maxi(1, member_count()) if coop else 1   # exe: the session member count (dead / skeleton members count) and only with a network session (0x8243f6d0); offline = 1

# `player` = one player or an Array of them. Adopts the StageObjects session (enemy targeting, mode filters read it).
func setup(player, so: StageObjects, p_hud: Hud) -> void:
	hud = p_hud
	objects = so
	var list: Array = player if player is Array else [player]
	if so.session != null and so.session != self and not so.session.is_inside_tree():
		so.session.free()
	so.session = self
	init_players(list)
	GameInput.stage_lock = false   # a new stage
	for e in so.all_enemies():
		e.died.connect(_on_enemy_died)
	if so.is_inside_tree():
		hook_chests(so.get_tree().get_nodes_in_group("chests").filter(func(c): return so.is_ancestor_of(c)))   # this stage's chests (several stages can share one tree in tests)
	for p in list:
		if p.get("damage") != null:
			p.damage.hurt.connect(func(_d): no_damage = false)   # +0x4bcc cleared on a hit (0x8244e318); online: only the local player's PlayerDamage runs, so each console keeps its own flag (V 2026-11-08)
			p.damage.died.connect(func():
				p.dead = true
				if not survival() and all_dead():   # the all-dead check (-2) is not tested in Survival: a downed player comes back 2.0 s later (0x825950b0)
					end(-2))
	if hud:
		hud.time_up.connect(func(): end(survival_result() if survival() else -1))   # Survival: time up = Win / Draw / Lose from the score table (0x825950b0)
	Pickup.on_collect = _on_pickup
	if hud != null and survival():   # the crown follows the leader of the live score table
		hud.crown_scores = func() -> Array:
			var out := []
			for i in players.size():
				var id := net_id(i)
				if is_instance_valid(players[i]) and scores.has(id) and (not in_session_fn.is_valid() or bool(in_session_fn.call(id))):
					out.append([scores.score_of(id), players[i]])
			return out
	EnemyBone.survival = survival()   # a player-side bone (Soma's Skeleton soul) struck by another player breaks only in Survival (0x8249e568)
	SaveData.damage_hook = (func(v: int): add_kill_score(v)) if survival() else Callable()   # Survival Kill Score: every damage number the local player deals to an enemy (0x82246df0, 0x8229ceb8, 0x822bb528)
	if coop:   # co-op death flow: grave, skeleton form, respawn, Water of Life (M5/08..10); solo never makes a skeleton
		coop_death = CoopDeath.new()
		add_child(coop_death)
		coop_death.setup(self, so, p_hud, so)
		coop_death.survival = survival()   # Survival: grave, 2.0 s, back in NORMAL form at full HP, respawn point = the newest grave else the start point, 5.0 s invincibility, no time penalty
		if not survival():   # Dual Crush (M5/14, stage/dual_crush.gd): co-op only, off in Survival (the trigger 0x8244f608 skips play mode 2)
			dual_crush = DualCrush.new()
			add_child(dual_crush)
			dual_crush.setup(players, coop_death.local_slots, so)
			dual_crush.hard = SaveData.sel_hard

func hook_chests(chests: Array) -> void:
	for c in chests:
		_hook_chest(c)

func _hook_chest(c) -> void:
	c.chest_opened.connect(func(ch, _p, id):
		item += CHEST_SCORE[clampi(ch.type, 0, 6)]
		if id > 0: item += item_value(id))
	c.boss_chest_opened.connect(func(_ch): end(1))
	c.chest_opened.connect(func(ch, p, _id): offline_loot(ch, p))

# Offline co-op (V-OBSERVED 2026-10-31 / 2026-11-15, FACTS "Co-op boss chest loot"): every other player this console controls rolls its OWN loot from the
# chest (its character, LCK, Thief / Soul Eater counts), a skeleton too (the boss chest revives it at result 1 anyway). The opener keeps its roll (never two).
# Online, NetSession._own_roll does this per console. The blue chest in co-op stays the opener's Water of Life only.
func offline_loot(c, opener) -> void:
	if not coop or c.type == GimmickChest.BLUE:   # a Mimic chest rolls only once its Mimic is gone: an ordinary chest then (as NetSession._own_roll)
		return
	if is_inside_tree() and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		return
	var slots: Array = coop_death.local_slots if coop_death != null else range(players.size())
	for s in slots:
		var q: Variant = players[s] if s >= 0 and s < players.size() else null
		if q == null or not is_instance_valid(q) or q == opener:
			continue
		var pl: Player = q
		var kind: int = pl.def.char_id if pl.def != null else 1
		var lck: float = pl.lck + pl.lck_bonus
		var st: Dictionary = pl.equip_stat
		var id: int = c.roll(kind, lck, int(st.get(0x0e, 0)), int(st.get(0x0a, 0)))
		if id > 0:
			c.queue_give(q, id)
		own_loot[c] = own_loot.get(c, {})
		own_loot[c][s] = id

func _on_enemy_died(e) -> void:
	var rec: Dictionary = e.stats.get("record", {})
	# Online kill credit CONFIRMED from the exe (2026-12-06, RESULTS.md "Co-op score ownership"): every console replays the death, but only the player who struck the LAST
	# blow gets the points and the kill counters (exe: the Kill Score adder fires when solo, or online and the enemy's attacker `FUN_8224e700` resolves to a player with
	# `+0x930==1`; = our `own_hit`). Solo keeps crediting every kill (the one player).
	if not coop or e.get("own_hit") != false:
		add_kill_score(EnemyBase._s32(rec, "o18", "o1a"))
		if save != null:   # per-character kill counter (0x82224ae8 from the enemy death paths; solo: the kill is Soma's)
			save.add_kill(SaveData.sel_char)
			save.add_monster_kill(int(rec.get("index", -1)))   # Monster Compendium counter (OnDeath 0x82247990)
	_drop_item(e, rec)
	_drop_soul(e, rec)

# Item drop roll (0x82242f18, docs/COMBAT.md): the LOCAL player's LCK, Thief Ring count (stat 0x0e) and character kind, not the killer's.
# Spawns a Pickup with flags 4 (0x82377e78) at the enemy; spawn frame INFERRED (here: when `died` fires).
func _drop_item(e: Node2D, rec: Dictionary) -> void:
	var p := local_player()
	if p == null:
		return
	var id := item_drop(rec, randi(), randi(), soul_lck(p), thief_rings(p), char_kind(p))
	if id <= 0:
		return
	var parent: Node = e.get_parent() if e.is_inside_tree() else null
	if parent == null:
		return
	var pk := Pickup.new()
	pk.id = id
	pk.flags = 4
	pk.position = e.position
	pk.player = p
	pk.players = players
	pk.hit = objects.hit if objects != null else null
	parent.add_child(pk)
	if objects != null:
		objects.pickups.append(pk)

static func char_kind(p: Object) -> int:   # kind of the permission check 0x823c98b0 = the player's current character id (DLL vt+0x240)
	var d: Variant = p.get("def")
	return int(d.char_id) if d != null else 1

static func _equip_count(p: Object, stat: int) -> int:   # pieces worn with this equip stat
	var st = p.get("equip_stat")
	return int(st.get(stat, 0)) if st is Dictionary else 0

static func thief_rings(p: Object) -> int:
	return _equip_count(p, 0x0e)

static func _adj(x: int, t: int) -> int:
	for i in t:
		x = int(((x & 0xffff) + 5) * 1.5)
	return x

static func _item_roll(w: int) -> int:
	return (((w & 0xff) + ((w >> 24) & 0xff)) * ((w >> 16) & 0xff)) % 1000

static func _packed_item(rec: Dictionary, hi: String, lo: String) -> int:   # -1 = none; else the item id (0 = none)
	var v := EnemyBase._s32(rec, hi, lo)
	if v == 0xffffffff:
		return -1
	var cat := (v >> 16) & 0xffff
	return GimmickChest.BASE[cat] + (v & 0xffff) if cat < GimmickChest.BASE.size() else 0

# Item id dropped by a kill (0 = nothing). `w1` / `w2` = the RNG words of the rare and the common roll (the common word is used only when the rare one fails).
static func item_drop(rec: Dictionary, w1: int, w2: int, lck: int, thief: int, kind: int) -> int:
	var rare := _packed_item(rec, "o20", "o22")
	var r48 := int(rec.get("o48", 0)) & 0xffff
	if r48 != 0 and (rare <= 0 or GimmickChest.allowed(rare, kind)) and _item_roll(w1) < _adj(r48 + lck, thief):
		return maxi(rare, 0)   # -1 / 0: nothing drops, the common item is not tried
	var r46 := int(rec.get("o46", 0)) & 0xffff
	if r46 == 0:
		return 0
	var common := _packed_item(rec, "o1c", "o1e")
	if common > 0 and GimmickChest.allowed(common, kind) and _item_roll(w2) < _adj(r46 + lck, thief):
		return common
	return 0

# Soul drop roll (0x82243248): the LOCAL player's LCK (base + bonus, 0x822300f0) and Soul Eater Ring count (GetStat 0x0a), not the killer's.
func _drop_soul(e: Node2D, rec: Dictionary) -> void:
	if souls != null:
		var p := local_player()
		if p == null or is_dead(p) or is_skeleton(p):   # gate: vt+0x9c dead, vt+0xa8 skeleton
			return
		var sid := SomaSouls.kill_drop(rec, randi(), soul_lck(p), soul_rings(p))
		if sid > 0:   # the drop object flies to the player and posts the pick-up (soul_drop.gd); absorbed then, not now
			var at: Vector2 = e.position
			var hb: Array = e.hurt_boxes() if e.has_method("hurt_boxes") else []
			if not hb.is_empty() and hb[0] is Rect2:
				at = hb[0].get_center()   # INFERRED spawn point: the body centre (exe: enemy +0x58)
			var parent: Node = e.get_parent() if e.is_inside_tree() else null
			if parent == null:
				_on_soul_absorbed(sid, p)
			else:
				SoulDrop.spawn(parent, at, sid, p, _on_soul_absorbed)

var local_slot := 0   # the slot controlled on this console (original +0x930 = 1); solo 0
func local_player() -> Node2D:
	return players[local_slot] if local_slot < players.size() else null

static func soul_lck(p: Object) -> int:
	if p.get("lck") == null:
		return 0
	return int(float(p.get("lck")) + float(p.get("lck_bonus") if p.get("lck_bonus") != null else 0.0))

static func soul_rings(p: Object) -> int:
	return _equip_count(p, 0x0a)

# Pick-up event 0x104 from the soul drop (handler 0x82460f40): skipped for a dead or skeleton player; soul level + 1, name notice.
func _on_soul_absorbed(sid: int, p) -> void:
	if p == null or not is_instance_valid(p) or is_dead(p) or is_skeleton(p) or souls == null:
		return
	souls.absorb(sid)
	_item_gained(SomaSouls.item_id(sid))
	if p is Node:
		PhraseBubble.show_item(p, SomaSouls.item_id(sid))

## Item Score of a gained item that did not come out of a chest (0x82460f40 -> 0x82459050, touched treasures 0x8245b100): +100, hidden treasures +5000.
func _item_gained(id: int) -> void:
	if survival() and (hud == null or not hud.timer_started):   # 0x82224060: in Survival only while the stage timer runs
		return
	item += item_value(id)

func _on_pickup(pid: int, _by = null) -> void:
	if survival() and item_category(pid) == 13:   # Item Score: a use item applied without consuming (0x8245b100(inv, id, 0)) adds o12 x 10; used from the inventory it adds nothing
		var d := ItemDef.of(pid)
		if d != null:
			item += d.use_amount() * 10
		return
	if Pickup.GOLD.has(pid):
		var v: int = Pickup.GOLD[pid]
		gold += gold_score(v)
		return
	_item_gained(pid)

static func gold_score(v: int, tu: bool = GOLD_SCORE_TU) -> int:
	if not tu:
		return v                                   # launch 0x82448370
	return maxi(10, v / 10) if v > 0 else v / 10  # TU 0x8246113c

func total() -> int:
	return kill + gold + item + time_bonus + no_damage_bonus

var _remote_end := false

# Online Results per-player list (RESULTS.md "Co-op score ownership", NETCODE.md 4): the exe computes scores per console like ours and carries every player's Total on the
# wire (in the PAMA player stream and on channel 8 every 500 ms at the stage-end page). The "name + Total" LIST drawn on the Results screen is our addition (modelled on
# Unity `SendScore`/`ReciveScore`, V-approved 2026-11-08; the exe's own Results display was not re-read). Co-op fills it from the channel 8 reports (STAGE_END,
# `_stage_end_scores_to_results`), Survival from the live table. slot -> {name, total}; `local_slot` (above) = this console's slot (NetSession.attach).
var other_scores := {}
var player_names: Array = []
# Survival (SURVIVAL.md "Scoring"): the live Total table of every player (exe save +0x4bd0), filled by the player-state packets (net/net_session.gd).
var scores := ScoreTable.new()

static func net_id(slot: int) -> int:   # the table's network id of a roster slot (0 = free entry)
	return slot + 1

# Kill Score adder 0x82223e70: in Survival it returns unless the stage timer runs (stage flag 0x40 = Hud.timer_started).
func add_kill_score(v: int) -> void:
	if survival() and (hud == null or not hud.timer_started):
		return
	kill += v

# Player event 2 back on the attacker's console (0x824626f0, adds at 0x82462f04 / 0x82462f28): + damage x 10, + 500 when the victim died from the hit (+100 for a skeleton
# victim: unreachable, nobody becomes a skeleton in Survival); the damage also counts in the character's damage counter (clamp 99 999 999).
func pvp_scored(damage: int, victim_dead: bool) -> void:
	add_kill_score(damage * 10)
	if victim_dead:
		add_kill_score(500)
	if save != null:
		save.add_damage(SaveData.sel_char, damage)

# The Survival Total of the local player enters the table (the exe stores it when it sends its own packet, 0x8243f738).
func publish_total() -> void:
	scores.set_score(net_id(local_slot), total())

# Online client: the host decided the result (clear, time up, all dead, abort). Scores are per player (each console's own counters, V 2026-11-08);
# the time bonus comes from this console's clock, which the host keeps in sync.
func end_remote(code: int) -> void:
	_remote_end = true
	end(code)
	_remote_end = false

# The co-op session is lost (host gone). Original (0x82479998 states 12 / 17, 0x8247ec70; NETCODE.md 6 "Host-loss screen flow"): the network error notice takes the
# place of Results. Without a result yet: the stage fades out with no splash, bonuses or record. With one: its splash and record still run, then the notice.
signal network_lost
var net_lost := false

func connection_lost() -> void:
	if net_lost:
		return
	net_lost = true
	if result != 0:
		return
	if hud:
		hud.running = false
	_make_ui()
	_make_fade()
	_phase = 2
	_t = 0.0

func end(code: int) -> void:
	if result != 0 or net_lost:
		return
	if not is_host() and not _remote_end and not survival():
		return   # online client: only the host ends a run (clear / time up / all dead / abort). Survival: every console computes its own result (0x825950b0)
	result = code
	GameInput.stage_lock = true   # 0x8245cfa0: every player +0x950 = 1 (no pad input any more) and +0x948 = 1 (untouchable)
	for p in players:
		if is_instance_valid(p) and p.get("damage") != null:
			p.damage.stage_over = true
	if hud:
		hud.running = false
	if code > 0 and not survival():   # Survival gives no No-Damage Bonus and no Time Bonus (0x82479998 state 18, mode != 2)
		clear_time = hud.elapsed if hud else 0.0
		if no_damage:
			no_damage_bonus += NO_DAMAGE
		var limit: float = hud.time_limit if hud and hud.time_limit > 0.0 else 5999.0   # stage limit [+0x64], <= 0 -> 5999
		var rem := hud.remaining(true) if hud else 0.0
		time_bonus = mini(int(rem / limit * TIME_K), TIME_MAX)
	if survival():
		_survival_scores_to_results()
	if survival() and not is_host() and not _host_ended:   # round-over barrier: a client's flow waits for the host's message 7 (0x8247d3a0, flow state 11)
		_waiting_barrier = true
	else:
		_phase = 1
		_show_splash()   # the splash starts on the result frame (no delay, game-over.md MN-game-over-3)
	_t = 0.0
	ended.emit(code)   # after the bonuses: the host broadcasts the result with the final scores

# ---- Survival round end (SURVIVAL.md "Round end and result", stage update 0x825950b0, flow 0x82479998 states 11 / 12) ----
var members_fn := Callable()      # () -> int: members of the session (vt+0x34 of [0x82903500]); default = the players of the stage
var in_session_fn := Callable()   # (network id) -> bool: the player is still in the session (vt+0x7c lookup)
var _host_ended := false          # message 7 received (a client), or the connection is lost: state 12
var _waiting_barrier := false     # the own result is set, the flow waits for message 7
var _wait_t := 0.0                # state 12 without an own result: +0xcc, counts to SURVIVAL_WAIT
const SURVIVAL_WAIT := 10.0       # 0x82103b00
const RESULT_WIN := 2
const RESULT_DRAW := 3
const RESULT_LOSE := 4

func member_count() -> int:
	return int(members_fn.call()) if members_fn.is_valid() else players.size()

# Time up (elapsed >= 180 s): a player that is not this console and no longer in the session counts -1; max = the highest score, mine = this console's score (both start at -1).
func survival_result() -> int:
	publish_total()
	var me := net_id(local_slot)
	var mx := -1
	var mine := -1
	for e in scores.entries():
		var id := int(e[0])
		var sc := int(e[1])
		if id == me:
			mine = sc
		elif in_session_fn.is_valid() and not bool(in_session_fn.call(id)):
			sc = -1
		mx = maxi(mx, sc)
	if mine > mx:   # max covers this console's score too (the exe's loop updates max with every entry, mine included)
		mx = mine
	if mx == mine and mine != 0:
		return RESULT_WIN    # every console tied at the top with a non-zero score wins; the empty table also wins
	if mx == mine and mine == 0:
		return RESULT_DRAW
	return RESULT_LOSE

# Message 7 from the host (round over): the barrier opens. A console without an own result keeps waiting (10 s, then You Win).
func survival_host_ended() -> void:
	_host_ended = true
	if _waiting_barrier:
		_waiting_barrier = false
		_phase = 1
		_show_splash()
		_t = 0.0

# Connection lost during the stage: the same state-12 rule (own result, else You Win after 10 s).
func survival_connection_lost() -> void:
	if result != 0:
		survival_host_ended()
	else:
		_host_ended = true

# The Results list of the other players in Survival comes from the live table.
func _survival_scores_to_results() -> void:
	other_scores.clear()
	for e in scores.entries():
		var slot := int(e[0]) - 1
		if slot == local_slot or slot < 0:
			continue
		_set_other_score(slot, int(e[1]))

# Co-op: each member's Total is in its stage-end report (page 0x25 has waited for all of them).
func _stage_end_scores_to_results() -> void:
	other_scores.clear()
	for slot: int in end_wait.reports:
		_set_other_score(slot, int(end_wait.reports[slot][0]))

func _set_other_score(slot: int, value: int) -> void:
	other_scores[slot] = {"name": str(player_names[slot]) if slot < player_names.size() else "Player", "total": value}

func _physics_process(dt: float) -> void:   # game logic on the physics tick (audit 2026-11-29)
	if survival() and result == 0 and _phase == 0:
		if hud != null and hud.timer_started and hud.running and member_count() < 2:
			end(-1)   # fewer than 2 members while the timer runs: Failed (flag 0x400)
		elif _host_ended:
			_wait_t += dt
			if _wait_t >= SURVIVAL_WAIT:
				end(RESULT_WIN)   # state 12: no own result after 10.0 s -> You Win

func _process(dt: float) -> void:
	if _phase == 0:
		if save != null and hud != null:   # play time: whole seconds of the stage clock as they pass (0x825950b0)
			var s := int(hud.elapsed)
			if s > _play_s:
				save.add_play_time(SaveData.sel_char, s - _play_s)
				_play_s = s
		return
	_t += dt
	if _phase == 1:
		_jingle_t += dt
		if (splash == null or splash.finished) and _jingle_t >= _jingle_len:
			_phase = 2
			_t = 0.0
	elif _phase == 2:
		if _fade_rect != null:
			_fade_rect.color.a = clampf(_t / FADE_TIME, 0.0, 1.0)
		if _t >= FADE_TIME:
			_phase = 3
			_t = 0.0
	elif _phase == 3 and _t >= RESULTS_WAIT:
		_phase = 4
		if ui:
			for c in ui.get_children():
				c.queue_free()
		if not net_lost:
			_open_stage_end_page()
			return
		if result != 0:
			finished.emit(result)   # that result's record is written (state 18); never page 0x25
		network_lost.emit()

# Page 0x25 (docs/menus/online-results-extras.md): the stage end is a riffle page (RifflePage, next page 0x26 Results) that asks for the next page once the riffle base allows
# (page time >= 0.75 s, SE kind 6 per leaf) and, online, once every member has reported (`end_wait`, set by NetSession.attach). The exe also writes the leaderboards / films here
# (cut, DECISIONS).
const StageEndWait := preload("res://net/stage_end_wait.gd")
var end_wait: StageEndWait = null   # null = solo
var stage_end_page: RifflePage = null

func _open_stage_end_page() -> void:
	finished.emit(result)   # the result is set: records, the pause closes (as before the page existed)
	var page := RifflePage.new()
	if end_wait != null:
		end_wait.begin(total())
		page.ready_test = func() -> bool: return page.book.time >= PageRiffle.READY_TIME and end_wait.ready()
	page.done.connect(_open_results.bind(page))
	stage_end_page = page
	add_child(page)

# a book page of the stage end (0x25 or Results) is up and not leaving: where a lost session opens the network error pages
func stage_end_open() -> bool:
	if results != null:
		return not results.leaving
	return is_instance_valid(stage_end_page)

func _open_results(page: RifflePage) -> void:
	if end_wait != null:
		end_wait.close()
		if not survival():
			_stage_end_scores_to_results()
	stage_end_page = null
	results = ResultsScreen.create(self)
	add_child(results)
	results.next.connect(func(): restart.emit())
	results.ending.connect(func(): ending.emit(results.first_clear))
	page.queue_free()

# Result jingle (stage task 0x82479998 states 13 / 14, music manager 0x82599xxx): the stage music is cut at once (stop message 0xd); Success starts BGM_005
# (BGM_006 when the stage record word 5 == 1), Failed -1 / -2 starts BGM_008 + v, v = stage record word 4 (1..4, else 0; CONFIRMED, 0x82593eb0). Survival results: no music change.
static func jingle_cue_for(code: int, fail_word := 0, success_word := 0) -> String:
	if StageSession.survival() or code == -3:
		return ""
	if code == 1 or code == -4:   # Replay errors use the success jingle without earning clear bonuses.
		return "BGM_006" if success_word == 1 else "BGM_005"
	if code == -1 or code == -2:
		return "BGM_008" if fail_word < 1 or fail_word > 4 else "BGM_%03d" % (8 + fail_word)
	return ""

func _start_jingle() -> void:
	var rec: Dictionary = {}
	var p := "res://assets/stage_bgm.json"
	if FileAccess.file_exists(p):
		var d = JSON.parse_string(FileAccess.get_file_as_string(p))
		if d is Dictionary:
			rec = d.get(stage_id, {})
	jingle_cue = jingle_cue_for(result, int(rec.get("fail_jingle", 0)), int(rec.get("success_alt", 0)))
	if jingle_cue == "" or not is_inside_tree():
		return
	for b in get_tree().get_nodes_in_group("bgm"):
		if b.has_method("stop_music"):
			b.stop_music()
	var path := "res://assets/audio/%s.ogg" % jingle_cue
	if not ResourceLoader.exists(path):
		return   # --no-audio rebuild: nothing to wait for
	var ogg := load(path) as AudioStreamOggVorbis
	if ogg == null:
		return
	ogg.loop = false
	_jingle_len = ogg.get_length()
	jingle = AudioStreamPlayer.new()
	jingle.stream = ogg
	jingle.volume_db = -80.0 if BgmPlayer.muted else StageBgm.gain_db(jingle_cue) + SoundVolume.offset_db(SoundVolume.Group.MUSIC)   # the XACT category of every BGM cue
	add_child(jingle)
	jingle.play()

func _make_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 20
	add_child(ui)

func _show_splash() -> void:
	_make_ui()
	splash = ResultSplash.create(result)
	if splash != null:
		ui.add_child(splash)
	_make_fade()
	_start_jingle()

func _make_fade() -> void:
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.color = Color(0, 0, 0, 0)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fl := CanvasLayer.new()
	fl.layer = 25
	ui.add_child(fl)
	fl.add_child(_fade_rect)
