## B-button cast host shared by every character: B, Up+B, Side+B, Down+B pick one of four slots; the shared gate, the cast state
## (cuts, push time, anim end), the shots and their per-slot target re-hit list. Add as a child of Player.
## A character extends this and implements `_request`, `_resolve_anim` and `_push` (ARCHITECTURE.md "CharacterSpells");
## the cast rules come from Soma's B cast (SOULS.md "B cast in the DLL").
class_name CharacterSpells extends Node2D

const SLOT_B := 0      ## equip word 8, request kind 2
const SLOT_UP := 1     ## equip word 9, kind 3
const SLOT_SIDE := 2   ## equip word 10, kind 4
const SLOT_DOWN := 3   ## equip word 11, kind 5
const MUZZLE := Vector2(0, -20)   ## cast origin from the feet when the owner has no body box (tests)
const PUSH_TIME := 0.1835169      # 0x830c10b4 (bits 0x3e3bebd8, just above 11/59.94): a pending shot is pushed once the cast state is this old
const BASE_INT := 5.0             ## INT of the base characters in player_default (COMBAT.md table)

var player: Node2D
var world: Node2D = null          # shots are added here (stage in the game: same coordinates as the enemies)
var stage: StageObjects = null    # live game: zone enemies come from stage.all_enemies()
var enemies: Array = []           # static list (tests)
var gate: CharacterAttack = null  # state gate shared with the weapon swing (state_accepts, attacking)
var shots: Array = []
var rehit := {}                   # enemy -> {key (slot kind): seconds left} (target re-hit list, 0x8224aea0 / 0x8224ae48)
var last_open := 0                # id of the last refused spell whose effect is not built (0 = none)
var int_total := -1.0             # INT incl. equipment + enchant (set from GrimoireStats by DebugInventory._sync_equip); < 0: _base_int()
# --- cast state (obj+0x260 = spell kind while it runs) ---
var spells: Array = [0, 0, 0, 0]      # global item ids in equip words 8..11 (B, Up, Side, Down)
var save: SaveData = null

var casting := false
var body_clock_owned := false
var cast_air := false             # air overlay 0x19 (else stand 0x17)
var cast_from_dash := false       # previous state was the back-dash (obj+0x240 == 6): no back-dash cancel
var cast_t := 0.0                 # state time obj+0x238 (0 at Enter, += dt before each later update)
var cast_tick := 0.0              # body anim ticks played
var cast_ticks := 40.0            # length of the body anim
var cast_opd := 24                # OPD anim index of the cast (until the first cast: Soma's stand cast)
var cast_fresh := false           # Player restarts the body anim
var cast_pending := {}            # shot not pushed yet (obj+0x28c clear), {} after the push
var cast_held: Array = []         # shots released when the cast ends (Merman holder)
var cast_dropped := 0             # requests accepted (MP paid) but dropped (crouching without room to stand)

## Attaches the host: `p` the player, `w` where shots go, `foes` a static enemy list (tests), `g` the weapon swing that shares the state gate.
func setup(p: Node2D, w: Node2D, foes: Array, g: CharacterAttack) -> void:
	player = p
	world = w
	enemies = foes
	gate = g

## Virtual: an accepted press for slot `dir` (SLOT_*): pick the slot's spell, pay its MP, start the cast. The shared gate already passed.
func slot_for(dir: int) -> int:   # 0x82450c88: the slot's own spell, else the B spell when it is the only one equipped
	if spells[dir] != 0:
		return dir
	var n := 0
	for s in spells:
		if s != 0:
			n += 1
	return SLOT_B if n == 1 and spells[SLOT_B] != 0 else -1

## Level 1..9 = copies held (cap 9); no save = level 1 (INFERRED for the learning / spirit spells; Alucard overrides with its own floor).
func level_of(id: int) -> int:
	if save == null:
		return 1
	return clampi(save.count(id), 1, 9)

func _request(_dir: int) -> bool:
	return false

## Share of the character's skill list held (0x82451ba8): copies capped at 9, summed, over 9 x count; an empty list gives 1.
func held_share(ids: Array) -> float:
	if ids.is_empty():
		return 1.0
	if save == null:
		return 0.0
	var n := 0
	for i in ids:
		n += clampi(save.count(int(i)), 0, 9)
	return float(n) / (ids.size() * 9)

# --- Heal zones (CharlotteHeal): Charlotte's spell and the Philosopher's Stone of Yoko and Maria ---
const STONE_KEY := 6           # hit key of the Stone's request (stack +0x5c of the call 0x82449304)
var healed := 0.0              # HP restored by Heal zones (test counter)

## Virtual: the player_default / player_<name>.def skill list, for the mastery of a learning spell.
func skill_list() -> Array:
	return []

## Philosopher's Stone (0x82449240 -> 0x8244ca98 row 2 kind 5): the learning spell Heal without a cast state. `level` = Stones held (1..9), the power is the category-8
## formula with this character's INT and skill list.
func stone_heal(level: int) -> void:
	var r := ItemCatalog.row(CharlotteShot.HEAL)
	var lo := float(r.get("o1c", 0))
	var d := lo + (float(r.get("o1e", 0)) - lo) * 0.125 * float(clampi(level, 1, 9) - 1) * held_share(skill_list())
	var h := CharlotteHeal.new()
	h.setup_spell(d + (d / 64.0 + 0.25) * intel(), cast_origin())
	h.healer = _heal
	CharlotteShot.tag(h, CharlotteShot.HEAL)
	wire_heal(h)
	_add_shot(h, STONE_KEY, float(r.get("o28", 0)) * TargetRehit.FRAME_S)

func wire_heal(h: CharlotteHeal) -> void:
	h.heal_target = player
	h.heal_point = _heal_point   # HE-P1: the caster must stand in the column too
	h.partners = _heal_partners

## Heal zone hit on the caster: raises the HP, clamped to the maximum.
func _heal(amount: float) -> void:
	player.hp = minf(player.hp + amount, player.max_hp)
	healed += amount

func _heal_point() -> Vector2:
	return player.body_rect().get_center() if player.has_method("body_rect") else player.global_position

## HE-P1: the co-op partners (the stage's other players); empty offline solo.
func _heal_partners() -> Array:
	var out: Array = []
	if stage != null:
		for q in stage.players:
			if q != player and is_instance_valid(q):
				out.append(q)
	return out

## Virtual: sets cast_opd / cast_ticks for the cast pose (DLL anim id `aid`).
func _resolve_anim(_aid: int) -> void:
	pass

## Virtual: spawns the pending cast's shots (cast_pending) and returns them.
func _push() -> Array:
	return []

## Virtual: INT without equipment.
func _base_int() -> float:
	return BASE_INT

## The spells come from the save's equip words: read them again (after an equip change).
func reload_slots() -> void:
	pass

## An equipped ability reveals breakable walls (GimmickBreakWall.reveal_check).
func reveals_walls() -> bool:
	return false

## The soul slot model when this character absorbs souls (stage kills drop soul orbs into it); null = no soul orbs.
func soul_slots() -> SomaSouls:
	return null

## Pressed direction -> slot. Down first, then Left/Right, then Up; B otherwise.
func direction() -> int:
	if GameInput.held("down"):
		return SLOT_DOWN
	if GameInput.held("left") or GameInput.held("right"):
		return SLOT_SIDE
	if GameInput.held("up"):
		return SLOT_UP
	return SLOT_B

## INT used by spell damage.
func intel() -> float:
	return int_total if int_total >= 0.0 else _base_int()

## Body centre of the player (0x82448730), or the feet + MUZZLE without a body box.
func cast_origin() -> Vector2:
	if player.has_method("target_point"):
		return player.target_point()
	var facing: int = player.facing if "facing" in player else 1
	return player.position + MUZZLE * Vector2(facing, 1)

## RequestAttack busy check (0x830a6520): a spell kind is running; CharacterAttack.request refuses while this is true.
func cast_busy() -> bool:
	return casting

func _on_ground() -> bool:
	return player.on_ground if "on_ground" in player else true

## RequestAttack for a spell slot: refused while a cast or a weapon swing runs and in states that refuse the weapon swing; then `_request`.
func request(dir: int) -> bool:
	if casting:
		return false
	if gate != null and gate.attacking:
		return false   # a weapon swing runs: the host busy flag refuses B too (soul attack 0x82450c88 is only tried in the same non-busy branch; MEASURED, FACTS)
	if gate != null and not gate.state_accepts():
		return false
	return _request(dir)

# Enters the cast state (stand 0x17 or air overlay 0x19 with a spell kind); the caller then sets the pose and the pending shot.
func _start_cast() -> void:
	casting = true
	body_clock_owned = false
	cast_air = not _on_ground()
	cast_from_dash = "dash_t" in player and player.dash_t >= 0.0 and not cast_air
	cast_t = 0.0
	cast_tick = 0.0
	cast_fresh = true
	cast_held = []

# Length of the cast body anim from the player sprite (keeps cast_ticks when the anim is not loaded).
func _measure_cast() -> void:
	if "spr" in player and player.spr != null and player.spr.sprite_frames != null:
		var sf: SpriteFrames = player.spr.sprite_frames
		var n := body_anim()
		if sf.has_animation(n):
			var t := 0.0
			for i in sf.get_frame_count(n):
				t += sf.get_frame_duration(n, i)
			cast_ticks = t

## Body anim of the cast (Player plays it).
func body_anim() -> String:
	return "a%03d" % cast_opd

## Cast anims in Player's shared anim names (Soma's OPD numbering): stand, air, hold. They play once.
static func cast_anim_names() -> Array:
	return ["a%03d" % 24, "a%03d" % 26, "a%03d" % 78]

## Back-dash cancel (0x830aac88 -> 0x830aba90): stand cast only, not one that came out of a back-dash.
func can_dash_cancel() -> bool:
	return casting and not cast_air and not cast_from_dash

## Ends a running cast (hurt, back-dash).
func cancel() -> void:
	if casting:
		_end()

func _end() -> void:
	casting = false
	body_clock_owned = false
	cast_pending = {}
	for h in cast_held:
		if is_instance_valid(h) and h.has_method("release"):
			AttackReplay.record_release(player, h)
			h.release()
	cast_held = []

# One frame of the cast state (Enter frame excluded): cuts first (0x830aac88 runs before the push check), then the push, then the anim end.
func _cast_step(dt: float) -> void:
	if ("hurt_t" in player and player.hurt_t > 0.0) or ("knock" in player and player.knock) or ("dead" in player and player.dead):
		_end()
		return
	if cast_air and _on_ground():
		_end()   # landing helper 0x830abb10: no stand anim for the cast -> overlay exited
		return
	if not cast_air and not _on_ground():
		_end()   # floor lost 0x830ab300 -> fall 0xf
		return
	cast_t += dt
	cast_tick += dt * OpdLoader.TICK_RATE
	if not cast_pending.is_empty() and cast_held.is_empty() and cast_t >= PUSH_TIME:
		_push()
	if _cast_finished():
		_end()

# Default: the cast ends with its body animation. Fixed-time states override this
# predicate so their seconds-based duration is independent of the animation clock.
func animation_completes_cast() -> bool:
	return true

func body_animation_loops() -> bool:
	return false

func body_animation_finished() -> void:
	if casting and body_clock_owned and animation_completes_cast():
		_end()

func _cast_finished() -> bool:
	if body_clock_owned:
		return false   # live Player dispatches vt+0x188 after advancing the body clock
	return cast_tick >= maxf(cast_ticks - 1.0, 0.0)

## Adds a shot to the world: `key` = re-hit key (slot + 2), `rt` = re-hit seconds. Fills is_solid / room_of from the stage when the shot has them.
func _add_shot(s: Node2D, key := 2, rt := 0.0) -> void:
	if not s.has_meta("rehit_fixed"):   # SO-G14: the companion of a DLL cast keeps the caster's shared key
		s.set_meta("rehit_key", key)
	s.set_meta("rehit_time", rt)
	if stage != null and stage.hit != null:
		wire_stage(s, stage.hit)
	AttackReplay.record_shot(player, s, key, rt)   # Survival online: the other consoles replay this shot and judge it on the victim's console (before _ready: the state `setup` made)
	if (s.get_script() as Script).resource_path.begins_with(NetVisuals.ENEMY_NODES):   # a soul that casts an enemy's shot: this player's, for the visual stream
		AttackFx.tag(s)
	world.add_child(s)
	shots.append(s)

## The stage hooks of a shot (tile / room / overlay tests, probes): from this stage's StageHit. Shared by the owner's `_add_shot` and the copy a replay spawns.
static func wire_stage(s: Node2D, hit: Variant) -> void:
	if "is_solid" in s:
		s.is_solid = hit.point
	if "pre_hit" in s and s.pre_hit == null:
		s.pre_hit = hit   # SO-P6-2: shells with ctor byte +0x15e = 1 (Ghost Chaser, Nightmare) run the forward room trace
	if "overlay_at" in s:
		s.overlay_at = hit.overlay_point   # AL-I-2: 0x823c2230 reads the dynamic overlay byte only
	if s is CharlotteRagingFire or s is DllShotFumaFugubara or s is SpecterLantern:
		s.hit = hit
	if "beam_row" in s:
		s.beam_row = hit.beam_row
	if "face_ceil" in s:
		s.face_ceil = hit.ceil_ofs
		s.face_floor = hit.floor_ofs
		if "band_floor" in s:   # SO-P7-5: the Gergoth band-bottom clip skips one-way cells
			s.band_floor = func(x: int, y: int) -> int: return hit.floor_ofs(x, y, true, true)
	if "room_of" in s:
		s.room_of = hit.room_px
	if "tile_type" in s:
		s.tile_type = func(p: Vector2) -> int: return BelmontShot.contact_type(hit, p)
	if "stage_hit" in s:   # S-N1 / A-S1 probes
		s.stage_hit = hit
	if "type_at" in s and not s.type_at.is_valid():   # A-T1: the collision byte at a pixel (0x823c2230)
		s.type_at = func(p: Vector2) -> int: return hit.type_at(int(floor(p.x)) >> 4, int(floor(p.y)) >> 4)

func _targets() -> Array:
	var out := enemies.duplicate()
	if stage != null:
		out.append_array(stage.all_enemies())
	return out

## The enemies of this frame, each with its hurt shapes and their bounds. A stage has over a hundred enemies and Spittle Bone's soul up to 75 flames: asking every enemy again for every
## flame took 15 ms a frame (2026-12-28).
func _live_targets() -> Array:
	var out := []
	for e in _targets():
		if not is_instance_valid(e):
			continue
		var shapes := []   # none while it cannot be hit; the walk asks again after a strike
		if not e.removed and e.visible and e.hp > 0.0 and not (e.has_method("hittable") and not e.hittable()):
			shapes = e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()
		out.append([e, shapes, bounds_of(shapes)])
	return out

static func _with_bounds(list: Array, shapes: Callable) -> Array:
	var out := []
	for c in list:
		if is_instance_valid(c) and not ("broken" in c and c.broken):
			out.append([c, bounds_of(shapes.call(c))])
	return out

## The rectangle around all shapes, 1 px wider on every side: only a quick "far away" test, HitCheck decides. No shapes = far away from everything.
static func bounds_of(shapes: Array) -> Rect2:
	var out := Rect2(INF, INF, 0, 0)
	var first := true
	for x in shapes:
		var b: Rect2 = x if x is Rect2 else x.bounds()
		out = b.abs() if first else out.merge(b.abs())
		first = false
	return out if first else out.grow(1.0)

func _physics_process(_dt: float) -> void:
	var dt := minf(_dt, Player.DT_MAX)
	if casting:
		_cast_step(dt)   # before the press: a request of this frame is the Enter frame (state time 0, no push possible)
	if InputMap.has_action("soul") and GameInput.just("soul"):
		request(direction())
	tick_rehit(dt)
	shots = shots.filter(func(s): return is_instance_valid(s) and not s.dead)
	var foes: Array = []       # [enemy, hurt shapes, bounds]: read once for all shots of this frame and again after every strike (a strike may change any enemy)
	var stale := true
	var near_candles: Array = []
	var breakables: Array = []   # enemy shots that a player shot can break
	var bones_n := -1
	var candles_read := false
	for s in shots:
		var rects: Array = s.hit_rects()
		if rects.is_empty():
			continue
		if stage != null:
			if stage.player_attacks != null:
				stage.player_attacks.register(s, rects)
			if not candles_read:
				candles_read = true
				near_candles = _with_bounds(stage.candles, func(c: Object) -> Array: return HitCheck.rects_of(c))
			var reach := bounds_of(rects)
			break_candles(s, rects, near_candles.filter(func(c: Array) -> bool: return reach.intersects(c[1], true)).map(func(c: Array) -> Object: return c[0]))
		var key: int = s.get_meta("rehit_key", 2)
		var replayed: bool = s.has_meta(AttackReplay.OWNED)   # recorded for the other consoles: judged on the victim's console, no attacker-side PvP hit (RP-2)
		if stale:
			stale = false
			foes = _live_targets()
		var own_shape: bool = s.has_method("overlaps")   # a shot with its own shape (Soul Steal circle)
		var span := bounds_of(rects)
		for foe: Array in foes:
			if not stale and not own_shape and not span.intersects(foe[2], true):   # after a strike of this shot everything is read live
				continue
			var e: Variant = foe[0]
			if not is_instance_valid(e) or e.removed or not e.visible or e.hp <= 0.0 or (e.has_method("hittable") and not e.hittable()):
				continue
			if replayed and e is PvpTarget:
				continue
			var lst: Dictionary = rehit.get(e, {})
			if lst.get(key, 0.0) > 0.0:
				continue
			var shapes: Array = foe[1] if not stale else (e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes())   # this shot has struck already
			var bi := HitCheck.first_hurt_by(shapes, func(hb) -> bool: return s.overlaps([hb.bounds() if hb is HitQuad else hb]) if own_shape else HitCheck.any(rects, hb))   # a shot with its own shape (Soul Steal circle)
			if bi >= 0:
				if e.has_method("hittable_by") and not e.hittable_by(player):   # room lock: the exe resolves a shot to its owner player (0x82248c48) before the room test (asyu 0x822619c8, Death 0x822c63e8, DLL host 0x8225afa0)
					continue
				stale = true
				HitCheck.mark_part(e, bi)
				mark_shot_contact(e, s, rects, player)
				var dealt := HitCheck.strike(e, s.power, int(s.get_meta("hit_flags", 0)), [player])
				if dealt > 0.0 and is_instance_valid(player) and player.has_method("on_dealt_damage"):
					player.on_dealt_damage()   # SO-P3 Succubus (message 0x114)
				lst[key] = TargetRehit.clamp_time(s.get_meta("rehit_time", 0.0))
				rehit[e] = lst
				_on_shot_hit(s, e)
				if _is_guard(e, bi) and s.has_method("_on_solid"):
					s.set_meta("guard_shape", (e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes())[bi])   # SO-G14: which guard region was touched
					s._on_solid()   # shared fix 2 (0x82534be0): a guard region (flag 0x10) calls slot +0x90, not +0x94
				elif s is SomaSoulAxe:
					if _is_guard(e, bi):   # AT-P2-4 (axe.md "Player axe struck by guards and enemy shots", 0x8249a140): a guard region reverses the axe
						s.on_guarded()
				elif s is YokoShot:
					s.on_hit(e, _is_guard(e, bi))
				elif s.has_method("on_hit"):
					s.on_hit(e)
				rects = s.hit_rects()
				if rects.is_empty():
					break
		if s is SomaSoulAxe and s.harmful and stage != null:
			_axe_struck_by_shots(s)
			rects = s.hit_rects()
		if stage != null and not rects.is_empty():
			if stale or bones_n != stage.bones.size():
				bones_n = stage.bones.size()
				breakables = stage.bones.filter(func(b: Variant) -> bool: return is_instance_valid(b) and b.has_method("take_player_hit"))
			if not breakables.is_empty():
				hit_bones(s, rects, key, breakables)

## AT-P2-4: the player axe queries with mask 0xc; an enemy shot / enemy weapon object attack box (owner entity bit 3 / 5) touching it reverses it once
## (0x8249a140 -> vt+0x84: n += 1, harmless, gravity on). Enemy bodies and the player's own / a partner's shots do nothing to it.
func _axe_struck_by_shots(ax: SomaSoulAxe) -> void:
	for b in stage.bones:
		if not is_instance_valid(b) or b is SomaSoulAxe or b == ax or shots.has(b) or stage.net_shots.values().has(b):
			continue
		if not ("harmful" in b) or not b.harmful or ("dead" in b and b.dead) or not b.has_method("hit_rects"):
			continue
		if _overlaps(ax.hit_rects(), b.hit_rects()):
			ax.on_guarded()
			return

## Breakable enemy shots (rule 9): a player shot region (bit 0) meets a shot region with bit 3, whose hit callback runs (Brauner's ink 0x824a36d8 / stone
## 0x824aa358, Yorick's skull): the same re-hit list per target as enemies; the attacker data (+0x18 = |o08|, region vector = velocity) goes through mark_attack.
func hit_bones(s: Node2D, rects: Array, key: int, list: Array = stage.bones) -> void:
	for b in list:
		if not is_instance_valid(b) or b == s or not b.has_method("take_player_hit") or ("dead" in b and b.dead):
			continue
		var lst: Dictionary = rehit.get(b, {})
		if lst.get(key, 0.0) > 0.0 or not _overlaps(rects, b.shapes() if b.has_method("shapes") else [b.hurt_rect()]):
			continue
		mark_shot_contact(b, s, rects, player)
		b.take_player_hit(s.power, int(s.get_meta("hit_flags", 0)), s.global_position)
		lst[key] = TargetRehit.clamp_time(s.get_meta("rehit_time", 0.0))
		rehit[b] = lst
		if s is YokoShot or s is ShanoaGlyphShot or s is ShanoaDlcShot:   # Breakable shots count as bodies. Blue Splash bounces and Holy Lightning pierces.
			s.on_hit(b)
		if s is CharlotteSpellObj:   # CH-R9: a spell that ends on its first enemy also ends on a breakable shot (piercing ones have an empty on_hit)
			s.on_hit(b)
		if s is BelmontShot:   # shared fix 2 (0x82534be0, flag 8): the same +0x94 reaction as on an enemy: Knife / Kunai / Shuriken / Paper Airplane end, the piercing ones fly on
			s._on_enemy(b)

## A shot's velocity: the knock vector its attack region carries (zero for a spell without one).
## Enemy reactions read the owner and the shot's motion before resolving damage.
static func mark_shot_contact(target: Object, shot: Node2D, rects: Array, caster: Node2D) -> void:
	var center: Vector2 = rects[0].get_center() if rects[0] is Rect2 else shot.global_position
	HitCheck.mark_attack(target, center, float(shot.get_meta("knock_speed", 0.0)), _shot_vel(shot), caster)
	if not target is EnemyBase: HitCheck.mark_object_contact(target, rects)

static func _shot_vel(s: Node2D) -> Vector2:
	return s.vel if "vel" in s and s.vel is Vector2 else Vector2.ZERO

## Every live spell box breaks candles, as any player attack box does (ATTACK_AND_CANDLES.md); the spell walk had no candle test (V 2026-10-31).
func break_candles(s: Node2D, rects: Array, candles: Array) -> void:
	for c in candles:
		if is_instance_valid(c) and not ("broken" in c and c.broken) and _overlaps(rects, HitCheck.rects_of(c)):
			GimmickCell.note_attack(c, rects, _shot_vel(s), float(s.get_meta("knock_speed", 0.0)))
			if "next_flags" in c: c.next_flags = int(s.get_meta("hit_flags", 0))
			HitCheck.mark_object_contact(c, rects)
			if stage != null and stage.has_method("hit_candle"):
				stage.hit_candle(c, s.power, player)
			else:
				c.take_hit(s.power, player)
			if not ("dead" in s and s.dead):
				candle_contact(s, c)

## 0x823c5098 message 2 from a flag-8 region with no owner entity (a candle): the shot's own enemy-body slot runs; no use-counter points (_on_shot_hit is not called).
static func candle_contact(s: Node2D, c: Node2D) -> void:
	if s.has_method("on_candle"):
		s.on_candle(c)   # a class whose message-2 slot differs from its on_hit (owner readers, message-1-only parts)
	elif s is BelmontShot:
		s._on_enemy(c)
	elif s.has_method("on_hit"):
		s.on_hit(c)

## Virtual: shot `s` has just hit enemy `e` (use counters).
func _on_shot_hit(s: Node2D, _e: Node2D) -> void:
	if s.has_meta("skill_id") and save != null and "def" in self:   # Yoko's spirits, Maria's beasts: the use counter of their row (0x82534b38 -> 0x8245d008)
		save.add_use_points(int(get("def").char_id), int(s.get_meta("skill_id")), hit_points())

## F0, the stage's set.dat float 0 (STAGES.md; chapter 1 normal = 1). `stage.data` is the `_set_hard.dat` file in Hard, so F0 is 4..4.5 there (docs/HARD_MODE.md).
func stage_float() -> float:
	if stage != null and stage.data.has("statScale"):
		return float(stage.data["statScale"].get("normal", [1.0])[0])
	return 1.0

## Use-counter points of one enemy hit (`0x8245d008`): max(1, int(F0 x int(1 + Master Rings))).
func hit_points() -> int:
	var ring := float(player.equip_stat.get(0x0c, 0)) if player != null and "equip_stat" in player else 0.0
	return maxi(1, int(stage_float() * float(int(1.0 + ring))))

## 0x8224ae48 (target Tick): every entry counts down by dt and is cleared at <= 0. Runs before the hit checks, as the enemy Tick runs before
## the frame's hit queries; an entry of one frame (Merman) therefore allows a hit on the next frame.
func tick_rehit(dt: float) -> void:
	for e in rehit.keys():
		if not is_instance_valid(e):
			rehit.erase(e)
			continue
		var lst: Dictionary = rehit[e]
		for k in lst.keys():
			lst[k] -= dt
			if lst[k] <= 0.0:
				lst.erase(k)

static func _overlaps(a: Array, b: Array) -> bool:
	for r in a:
		for eb in b:
			if HitCheck.overlap(r, eb):
				return true
	return false

## Hurt shape `bi` of enemy `e` is a guard region (region flag 0x10: Axe Knight shield while raised, Final Guard halberd squares).
static func _is_guard(e: Object, bi: int) -> bool:
	if e.has_method("guard_boxes"):
		return bi < e.guard_boxes().size()
	if e.has_method("shield_up") and e.shield_up():
		return bi == 0
	return false

## A player shot uses the sign for the strong flag and the magnitude for
## hit reactions. Callers select the damage record, which can differ from the cast.
static func set_shot_contact(shot: Node2D, attributes: int, blow: int, extra_flags: int = 0) -> int:
	var flags: int = 0x80000002 | extra_flags
	flags |= ((attributes & 0xff) << 5) | ((attributes & 0xe00) << 4) | ((attributes & 0x1000) << 11)
	if blow < 0:
		flags |= 0x20000
	shot.set_meta("hit_flags", flags)
	shot.set_meta("knock_speed", float(absi(blow)))
	return flags
