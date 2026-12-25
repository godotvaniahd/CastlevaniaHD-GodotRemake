## The Belmont martial arts: the host's input history, the command matcher, button-started arts and the art states (JONATHAN.md 5, RICHTER.md 3). Shared by Jonathan and the
## later Belmonts: the character hands in a table of art rows (command or trigger, cost, anim ids, motion numbers), see JonathanArts.table(), RichterArts.table().
## It is the player's `skill` and wraps the RB skill (the Guard) as `inner`: while no art runs, the inner skill gets the frame and its hooks are forwarded.
## Row keys: "art" (martialartsset index), "state" (DLL state id, docs only), "command" (newest step first), "cost" (MP, fallback for the item record),
## "kind" (motion: "knee", "strike", "roll", "rise", "dash", "flip", "dropkick"), "anim" (DLL anim id), "se" (SE sound id, -1 none), "invuln" ([from, to] seconds after the Enter), the
## motion numbers of the kind, and the optional trigger / air keys documented in RichterArts.
class_name BelmontArts extends CharacterSkill

## First global item id of the martial arts (martialartsset index + this).
const ITEM_BASE := 2221
## The matched art waits this long for a state that can start it (the host holds one buffered action; the expiry is INFERRED).
const BUFFER_TIME := 0.5
## Anim id of the landing pose of the knee (DLL id 2).
const ANIM_LAND := 2
## The knee keeps 1/3 of its speed when it lands faster than this.
const LAND_KEEP_ABOVE := 150.0
const LAND_KEEP := 1.0 / 3.0

var table: Array = []
## The RB skill (the Guard) this part wraps; null without one.
var inner: CharacterSkill = null
var commands := BelmontCommands.new()
var save: SaveData = null

## Row index of the running art, -1 = none.
var running := -1
var t := 0.0
## Row index waiting for a state that can start it, -1 = none.
var pending := -1
var pending_t := 0.0
## Art motion state (px/s, px/s^2 toward zero).
var vx := 0.0
var vy := 0.0
var decel := 0.0
var grav := 0.0
var phase := 0
var phase_t := 0.0
var switched := false
## The running art damaged an enemy (candles, bones and attack switches are in hit_done; damage is damage, V 2026-10-28) (Richter's Spin Kick then flies back, "back_on_hit"; V's Xenia log 2026-10-28, RICHTER.md 3).
var hit_landed := false
## Candles and bones the running art already hit (once per art).
var hit_done := {}

## Tests: the held word (BelmontCommands bits) and a jump press this frame.
var script_keys := 0
var script_jump := false
## Tests: RB / LB / an attack button (X, Y or B) pressed this frame.
var script_rb := false
var script_lb := false
var script_attack := false

## Once-per-air flags set by an art's Enter ("sets_flag") and checked in the air ("air_flag"); cleared while on the ground (Richter obj+0x349 / 0x34a / 0x34b,
## RICHTER.md 1). Jonathan's rows use none.
var air_flags := {}
## The running art has no invulnerability (Richter's Somersault out of the Sliding Kick).
var no_invuln := false
## Seconds of the running art's body anim (its anim-end rule fires there).
var anim_s := INF
var _end_anim_done := false
## The jump button that started the Sliding Kick is still held (Update byte +0x18, 0x83372a00): cleared for good by the first update without it.
var jump_hold := false
## The knee has touched down (its floor-lost rule applies from then on).
var touched := false
## Event 1 (body afterimage trail, EFFECTS.md "Player DLL effect events"): the display gate (sprite +0x4c == 1.0 blocks it) is unread, so it is a flag (roadmap M2/22).
const TRAIL_ENABLED := true
var trail: AfterimageTrail = null
## The running art's dust emitter (event 0xc), faded when the art ends.
var dust: PlayerDust = null

func setup_arts(p: Player, rows: Array, s: SaveData, guard: CharacterSkill) -> void:
	player = p
	table = rows
	save = s
	inner = guard
	p.skill = self

# --- CharacterSkill hooks: an art state, else the wrapped skill ---
func busy() -> bool:
	return running >= 0 or (inner != null and inner.busy())

## Richter's Sliding Kick (kind "dropkick", state 0x28) has the low body rect (vt+0x290 0x83371590, CONFIRMED).
func low_posture() -> bool:
	return (running >= 0 and String(table[running]["kind"]) == "dropkick") or (inner != null and inner.low_posture())

func rooted() -> bool:
	return inner != null and inner.rooted()

func pose() -> String:
	return inner.pose() if inner != null else ""

## A held whip that landed starts the stand hold on its last frame (Player asks the skill; the arts wrap the whip, so forward it).
func take_seek_end() -> bool:
	return inner != null and inner.has_method("take_seek_end") and inner.take_seek_end()

func damage_factor() -> float:
	return inner.damage_factor() if inner != null else 0.0

func flinches(hit_type: int) -> bool:
	return inner.flinches(hit_type) if inner != null else true

func on_guarded_hit(hit_type: int) -> void:
	if inner != null:
		inner.on_guarded_hit(hit_type)

## Hit refused: inside the art's invulnerable window (vt+0x218), measured from the Enter.
func invulnerable() -> bool:
	if running >= 0:
		if String(table[running]["kind"]) == "dropkick" and not player.can_stand():
			return true   # Sliding Kick Update 0x83372b78: without room to stand the pending hit is dropped
		if no_invuln:
			return false
		var w: Array = table[running]["invuln"]
		return t >= float(w[0]) and t < float(w[1])
	return inner != null and inner.invulnerable()

## Re-hit list key of the arts in CharacterAttack.rehit_of.
const REHIT_KIND := 2
## Kick arts (Spin Kick 2, Sliding Kick 9) are scaled by the Spiked Boots stat.
const KICK_ARTS := [2, 9]
const STAT_BOOTS := 3
## Hit flag of a body attack, and of an art with a knock-back class (`o08` != 0).
const FLAG_BODY := 0x80000004
const FLAG_KNOCK := 0x20000
## Sonic Strike's second body box lasts this long from the dash start (obj+0x27d, JONATHAN.md 5).
const STRIKE_BOX_TIME := 0.2669

## Power of art `art` (`0x82451758`): int(o1c x max(ATK of the X hand, ATK of the Y hand) x 0.01), x (1 + 0.01 x Spiked Boots) for the kick arts.
## 0 for the evasions (o1c 0) and without a weapon swing host.
func art_damage(art: int) -> float:
	var d := ItemDef.of(ITEM_BASE + art)
	var atk := player.attack if player != null else null
	if d == null or atk == null:
		return 0.0
	var best := maxf(atk.hand_power(0), atk.hand_power(1))
	var boots := 1.0
	if art in KICK_ARTS and "equip_stat" in player:
		boots += 0.01 * float(player.equip_stat.get(STAT_BOOTS, 0))
	return float(int(float(d.row.get("o1c", 0)) * best * 0.01 * boots))

## Hit flags of an art: element bits of `o0c` (weapon table), body attack, knock-back class from `o08`.
func art_flags(art: int) -> int:
	var d := ItemDef.of(ITEM_BASE + art)
	if d == null:
		return FLAG_BODY
	var f: int = FLAG_BODY | (0x100000 if art == 9 else 0)
	var bits := int(d.row.get("o0c", 0))
	for i in ItemDef.WEAPON_FLAG_TABLE.size():
		if bits & (1 << i):
			f |= int(ItemDef.WEAPON_FLAG_TABLE[i])
	if int(d.row.get("o08", 0)) != 0:
		f |= FLAG_KNOCK
	return f

## Body contacts use the positive part of the signed art blow.
func art_knock_speed(art: int) -> float:
	var item: ItemDef = ItemDef.of(ITEM_BASE + art)
	return maxf(0.0, float(item.row.o08)) if item != null else 0.0

## Re-hit time of an art per target: `o26` frames / 59.94.
func art_rehit(art: int) -> float:
	var d := ItemDef.of(ITEM_BASE + art)
	return float(d.row.get("o26", 0)) * TargetRehit.FRAME_S if d != null else 0.0

## World attack boxes of the running art this frame: the body frame's box 1 (Danger Knee, Uppercut), and for Sonic Strike the body-sized second
## box from the dash start for STRIKE_BOX_TIME: the host builds it from the posture rect +0x980..+0x98c (0x8244a450, box index past the frame's own boxes).
func art_boxes() -> Array:
	if running < 0:
		return []
	var out := []
	var r = player.attack_rect()
	if r != null:
		out.append(r)
	elif String(table[running]["kind"]) == "strike" and phase >= 1 and phase_t < STRIKE_BOX_TIME:
		var r2 := player.col_box()
		out.append(Rect2(player.position + r2.position, r2.size))
	return out

# The art's boxes through the shared swing hit path (candles, bones, enemies, the art re-hit list).
func _hits() -> void:
	var atk := player.attack
	if atk == null:
		return
	var art := art_id()
	var pw := art_damage(art)
	if pw <= 0.0:
		return
	if not atk.hit_enemy.is_connected(_on_art_hit):
		atk.hit_enemy.connect(_on_art_hit)
	var bs := art_boxes()
	if not bs.is_empty():
		var fl := art_flags(art)
		var rt := art_rehit(art)
		var rec := false   # replayed on the other consoles: the body frame's box 1, and Sonic Strike's second box (the copy's body rect for the rest of its time)
		if player.attack_rect() != null:
			rec = AttackReplay.record_body(player, pw, fl, rt)
		else:
			rec = AttackReplay.record_body(player, pw, fl, rt, 2, STRIKE_BOX_TIME - phase_t)
		var saved_speed: float = atk.knock_speed
		atk.knock_speed = art_knock_speed(art)
		atk._apply_boxes(bs, hit_done, {"kind": REHIT_KIND, "power": pw, "flags": fl, "rehit_time": rt, "replayed": rec}, null, player.position)
		atk.knock_speed = saved_speed

func _on_art_hit(_e, _dmg) -> void:
	if running >= 0:
		hit_landed = true

func art_id() -> int:
	return int(table[running]["art"]) if running >= 0 else -1

# --- input / matcher ---
func _held_word() -> int:
	if player.use_script:
		return script_keys
	return BelmontCommands.held_word(GameInput.held("left"), GameInput.held("right"), GameInput.held("up"), GameInput.held("down"),
		GameInput.held("attack"), GameInput.held("attack2"))

## SK-1b: a column 1 px beyond the body box's facing edge touches a wall (`Player._blocked` with the current low box: full wall cells and solid colliders).
func _wall_ahead() -> bool:
	var p := player
	return p._blocked(int(p.position.x) + (-1 if p.facing < 0 else 1), int(p.position.y))

func _jump_pressed() -> bool:
	if player.use_script:
		var j := script_jump
		script_jump = false
		return j
	return GameInput.just("jump")

## The art is owned (host item callback, category 0xc); a row with "item" false starts without the check (Richter's RB Spin Kick, 0x8337c8b0).
func owned(row: Dictionary) -> bool:
	if not bool(row.get("item", true)):
		return true
	return save != null and save.count(ITEM_BASE + int(row["art"])) > 0

## MP cost: the item record's o22, else the row's own number.
func cost_of(row: Dictionary) -> float:
	var d := ItemDef.of(ITEM_BASE + int(row["art"]))
	if d != null and d.row.has("o22"):
		return float(d.row["o22"])
	return float(row["cost"])

func affordable(row: Dictionary) -> bool:
	return player.mp_available() >= cost_of(row)

## The DLL's room checks of 0x8313cce0: controlled, on the floor, room to stand, MP; the lash / throw states may be cut (the update is called from them).
## A row with "air" may also start in the air (Richter: the jump / fall updates try it) unless its "air_flag" was used since the last ground contact; not
## during the dive kick or an air lash / throw (overlay 0x19). "ground" false = air only; only a "slide_jump" row starts in a slide.
func can_start(row: Dictionary) -> bool:
	var p := player
	if p.dead or p.hurt_t > 0.0 or p.knock or p.air == Player.Air.KICK:
		return false
	if p.slide_t >= 0.0 and String(row.get("trigger", "command")) != "slide_jump":
		return false
	if not p.on_ground:
		if not bool(row.get("air", false)) or air_flags.has(String(row.get("air_flag", ""))):
			return false
		if (p.attack != null and p.attack.attacking) or (p.soul != null and p.soul.casting):
			return false
	elif not bool(row.get("ground", true)):
		return false
	if not p.can_stand():
		return false
	return affordable(row)

# The first row whose own button trigger fired this frame ("rb", "lb_air", "slide_jump"), -1 for none. Inputs are only read when a row needs them.
func _trigger() -> int:
	var p := player
	for k in table.size():
		match String(table[k].get("trigger", "command")):
			"rb":
				if _rb_pressed():
					return k
			"lb_air":
				if _lb_pressed() and not p.on_ground:
					return k
			"slide_jump":
				if p.slide_t >= 0.0 and p.slide_t <= float(table[k].get("slide_window", 0.5)) and _jump_pressed():
					return k
	return -1

func _rb_pressed() -> bool:
	if player.use_script:
		var r := script_rb
		script_rb = false
		return r
	return InputMap.has_action("guardian") and GameInput.just("guardian")

func _lb_pressed() -> bool:
	if player.use_script:
		var r := script_lb
		script_lb = false
		return r
	return InputMap.has_action("backdash") and GameInput.just("backdash")

## X, Y or B pressed this frame (a request ends Richter's Somersault / Sliding Kick into the fall with that attack, 0x833730c0 / 0x83372b78).
func _attack_pressed() -> bool:
	if player.use_script:
		var r := script_attack
		script_attack = false
		return r
	for a in ["attack", "attack2", "soul"]:
		if InputMap.has_action(a) and GameInput.just(a):
			return true
	return false

# A triggered or buffered art that may start over the running one ("cut_by": "rb" = the RB row, "command" = a matched command art).
func _cut_in(trig: int) -> int:
	var cut: Array = table[running].get("cut_by", [])
	if cut.is_empty():
		return -1
	if trig >= 0 and String(table[trig].get("trigger", "")) in cut and can_start(table[trig]):
		return trig
	if pending >= 0 and "command" in cut and can_start(table[pending]):
		return pending
	return -1

## The Sliding Kick tries nothing (Spin Kick, command arts, attack request, Somersault) without room to stand (0x83372b78).
func _tries_open() -> bool:
	return not (running >= 0 and String(table[running]["kind"]) == "dropkick" and not player.can_stand())

## Jump button held (the Sliding Kick's jump-held byte upkeep).
func _jump_held() -> bool:
	if player.use_script:
		return player.script_in.y > 0.5
	return GameInput.held("jump")

func _skill_update(dt: float) -> bool:
	if player.on_ground:
		air_flags.clear()   # posture 0 / 1 clears the once-per-air flags every frame (0x83371358)
	var trig := -1
	if player.dead:
		commands.clear()
		pending = -1
	else:
		commands.feed(_held_word(), dt)
		var k := commands.pick(table, player.facing, owned, affordable)
		if k >= 0:
			pending = k
			pending_t = BUFFER_TIME
			commands.clear()   # the host clears the history when it hands over the action (0x82449a40)
		trig = _trigger()
	if running >= 0 and (player.hurt_t > 0.0 or player.knock or player.dead):
		_abort()   # the hurt dispatch of every art Update (0x8337ba00 / 0x8313bd08): a hit / death takes the state over
	if running >= 0:
		var c := _cut_in(trig) if _tries_open() else -1
		if c >= 0:
			_enter(c)
			return true
		return _run(dt)
	if trig >= 0 and (inner == null or not inner.busy()) and owned(table[trig]) and can_start(table[trig]):
		_enter(trig)   # a button art changes state at once (no buffer)
		return true
	if pending >= 0:
		pending_t -= dt
		if pending_t <= 0.0:
			pending = -1
		elif (inner == null or not inner.busy()) and can_start(table[pending]):
			_enter(pending)
			return true
	return inner != null and inner.update(dt)

# --- states ---
func _enter(k: int) -> void:
	var row: Dictionary = table[k]
	var p := player
	pending = -1
	if p.attack != null and p.attack.attacking:
		p.attack.cancel()
	if p.soul != null and p.soul.casting:
		p.soul.cancel()
	p.spend_mp(cost_of(row))
	var flag := String(row.get("sets_flag", ""))
	if flag != "" and (not bool(row.get("flag_air_only", false)) or not p.on_ground):
		air_flags[flag] = true
	running = k
	t = 0.0
	phase = 0
	phase_t = 0.0
	switched = false
	hit_landed = false
	no_invuln = false
	jump_hold = true
	touched = false
	_end_anim_done = false
	_dust_stop()
	hit_done.clear()
	p.slide_t = -1.0
	p.dash_t = -1.0
	p.land = 0
	p.turn_t = 0.0
	p.crouching = false
	p.air_mvx = 0.0
	p.air_ax = 0.0
	vx = 0.0
	vy = 0.0
	decel = 0.0
	grav = Player.GRAVITY
	var f := float(p.facing)
	match String(row["kind"]):
		"knee":   # airborne at once (air rising mode), forward speed braked by ax
			vx = float(row["speed"]) * f
			decel = absf(float(row["accel"]))
			vy = float(row["vy"])
			grav = float(row["gravity"])
			p.on_ground = false
		"roll":
			vx = float(row["speed"]) * f
			decel = absf(float(row["accel"]))
		"rise":
			vy = float(row["vy"])
			grav = float(row["gravity"])
			p.on_ground = false
		"dash":   # a level dash braked toward 0, no gravity (also in the air)
			vx = float(row["speed"]) * f
			decel = absf(float(row["accel"]))
			grav = 0.0
		"flip", "dropkick":   # airborne hop (the flip's speed is negative = backward), braked toward 0
			vx = float(row["speed"]) * f
			decel = absf(float(row["accel"]))
			vy = float(row["vy"])
			grav = float(row["gravity"])
			p.on_ground = false
	p.vel = Vector2(vx, vy)
	if int(row["se"]) >= 0:
		Player.attack_se(self, int(row["se"]), p.position)
	if bool(row.get("trail", true)):
		_trail_on()
	elif trail != null:
		trail.stop()
	if int(row.get("enter_dust", 0)) > 0:
		_dust(int(row["enter_dust"]))
	if int(row.get("voice", 0)) > 0:   # voice variant the Enter writes (Richter's Tackle: 0x1e = VX_RIC_WAZA11, 0x8337cc88)
		SePlayer.voice(int(row["voice"]), p.position, p)
	_anim(int(row["anim"]))
	if String(row["kind"]) == "knee" and p.spr != null:   # the kick plays once and holds its last frame (the loop replayed its first frames, V 2026-10-28)
		p.spr.sprite_frames.set_animation_loop("a%03d" % p.def.opd_of(int(row["anim"])), false)
	anim_s = _anim_seconds(int(row["anim"]))

## Length of a body anim (DLL id) in seconds, INF when the sprite has no such anim.
func _anim_seconds(dll_id: int) -> float:
	var f: SpriteFrames = player.spr.sprite_frames if player.spr != null else null
	var n := "a%03d" % player.def.opd_of(dll_id)
	if f == null or not f.has_animation(n):
		return INF
	var ticks := 0.0
	for i in f.get_frame_count(n):
		ticks += f.get_frame_duration(n, i)
	return maxf(ticks - 1.0, 0.0) / OpdLoader.TICK_RATE

func _anim(dll_id: int) -> void:
	player._play("a%03d" % player.def.opd_of(dll_id), true)
	player._place_sprite()

func _run(dt: float) -> bool:
	var row: Dictionary = table[running]
	var p := player
	t += dt
	phase_t += dt
	var done := false
	var landed := false
	var land_dust := 0
	match String(row["kind"]):
		"knee":
			if not switched and (hit_landed or not hit_done.is_empty()) and bool(row.get("back_on_hit", false)):   # the host hit flag (vt+0x1d8 = obj+0x27c), once: the backward hop; never a jump press
				switched = true
				vx = float(row["back_speed"]) * p.facing
				decel = absf(float(row["back_accel"]))
				vy = float(row["back_vy"])
				grav = float(row["back_gravity"])
			landed = _step(dt)
			if landed:
				touched = true
				var la := int(row.get("land_anim", ANIM_LAND))   # Jonathan: anim 2; Richter's Spin Kick keeps the kick pose
				if la >= 0:
					_anim(la)
				if absf(vx) > LAND_KEEP_ABOVE:
					vx *= LAND_KEEP
				grav = 0.0
				_dust(0, 2, 0.03, 0.7)   # touch-down dust {0, 2, 0.03, 0.7, 1}
				Player.attack_se(self, p.art_landing_se(), p.position)   # landing SE 0x8337ce10(0): LAND_4 in water, else LAND_1 (floor kind obj+0x2d8)
			elif touched and not p.on_ground:
				_finish(true)   # floor lost after the touch-down (0x8337bb50): the fall, air jump not spent
				return false
			vx = move_toward(vx, 0.0, decel * dt)
			done = vx == 0.0
			if not done and String(row.get("anim_end", "")) == "end" and t >= anim_s:
				done = true   # Danger Knee anim end (0x83132ed8): the end rule
			if not done and String(row.get("anim_end", "")) == "kick" and t >= anim_s and not _end_anim_done:
				_end_anim_done = true   # Spin Kick anim end (0x833736e0): on the floor the stand pose (anim 2) and the brake goes on, in the air the end
				if p.on_ground:
					_anim(int(row.get("end_anim", ANIM_LAND)))
				else:
					done = true
		"dash":
			if bool(row.get("attack_cut", false)) and _attack_pressed():   # Julius's Omnia Vanitas: an X / Y / B request -> that attack (0x832e2888 -> 0x17)
				_finish()
				return false
			if row.has("turn_at") and not switched and t >= float(row["turn_at"]):
				switched = true
				p.facing = -p.facing   # Omnia Vanitas turns round at 0.2 s; the dash goes on the same way
			if phase == 0 and t >= float(row["phase_time"]):   # after the phase time: brake x accel_mult, invulnerability over (the row's window)
				phase = 1
				decel *= float(row.get("accel_mult", 1.0))
			_step(dt)
			vx = move_toward(vx, 0.0, decel * dt)
			if row.has("end_time"):
				done = t >= float(row["end_time"])   # fixed end -> idle (Omnia Vanitas 0.8 s)
			else:
				done = t >= anim_s   # the anim end -> idle (Tackle)
			if bool(row.get("fall_after_phase", true)) and phase == 1 and not p.on_ground:
				done = true   # Tackle: no floor after 0.5 s -> fall
		"flip", "dropkick":
			var room := p.can_stand()
			if room and _attack_pressed():   # an X / Y / B request: fall 0xf, and the request runs this same frame
				_finish(true)
				return false
			# SK-1b: the second Somersault condition is a wall touching the facing side (obj+0x44 == 1, host 0x82455ad0), whatever the jump byte / hit flag say
			if String(row["kind"]) == "dropkick" and row.has("jump_to") and room and ((jump_hold and (hit_landed or not hit_done.is_empty())) or _wall_ahead()):
				var to := int(row["jump_to"])   # the Somersault at half speed, no invulnerability (0x83372f50 with the previous state 0x28)
				var half := float(table[to].get("half", 0.5))
				_enter(to)
				vx *= half
				decel *= half
				no_invuln = true
				p.vel = Vector2(vx, vy)
				return true
			if String(row["kind"]) == "dropkick" and jump_hold and not _jump_held():
				jump_hold = false   # the first update without the jump button clears the byte for good
			landed = _step(dt)
			vx = move_toward(vx, 0.0, decel * dt)
			done = landed or (t >= anim_s and not p.on_ground and room)
			if landed:
				Player.attack_se(self, p.art_landing_se(), p.position)
				land_dust = int(row.get("land_dust", 0))
		"strike":
			if phase == 0 and t >= float(row["windup"]):   # wind-up over (anim end, INFERRED): the dash
				phase = 1
				phase_t = 0.0
				vx = float(row["speed"]) * p.facing
				p.body_hidden = true   # SS-H1: DLL obj+0x2c = 1 from the dash start (0x831336fc): no draw, no damage
				if int(row.get("dash_se", -1)) >= 0:
					Player.attack_se(self, int(row["dash_se"]), p.position)   # SE 0x20 at the first started update (the dash start)
			elif phase == 1 and phase_t >= float(row["dash_time"]):
				phase = 2
				p.body_hidden = false   # 0x83133548: obj+0x2c = 0 with anim 0xe2
				_anim(int(row["anim2"]))
				_dust(2)   # event 0xc param 2: kind 2, 4 puffs every 0.03 s
			if phase == 2:
				vx = move_toward(vx, 0.0, absf(float(row["accel"])) * dt)
			_step(dt)
			done = phase >= 1 and t >= float(row["windup"]) + float(row["total"])
		"roll":
			if phase == 0 and t >= float(row["phase_time"]):
				phase = 1
				decel = 0.0   # 0.3337 s: invulnerability over, ax = 0 (coasts)
			_step(dt)
			vx = move_toward(vx, 0.0, decel * dt)
			done = t >= (anim_s if anim_s != INF else float(row.get("anim_len", 27.0 / OpdLoader.TICK_RATE)))   # anim end (0x831332f8) -> idle
		"rise":
			_step(dt)
			done = vy >= 0.0   # the apex, or a ceiling (the step zeroes vy)
	if not done and not p.on_ground and String(row["kind"]) in ["roll", "strike"]:
		done = true   # the floor is gone: fall
	p.vel = Vector2(vx, vy)
	p._place_sprite()
	_trail_record()
	_hits()
	if done:
		_finish()
		if landed and String(row["kind"]) == "dropkick" and not p.can_stand():
			p.crouching = true   # touch-down without room to stand: the crouch (state 8) instead of idle (0x83372ea8)
		if land_dust > 0:
			_dust(land_dust, 2, 0.0, 0.7)   # after the state change: the emitter outlives the art (0x83372ea8 then the push)
			dust = null
	return true

# One physics step of the art: 1 px horizontal steps (slopes up to 2 px), floor / ceiling checks as Player's own air code. Returns true on touch-down.
func _step(dt: float) -> bool:
	var p := player
	var x := int(floor(p.fx))
	var y := int(floor(p.fy))
	var target := p.fx + vx * dt
	while int(floor(target)) != x:
		var nx := x + (1 if target > x else -1)
		if not p._blocked(nx, y):
			x = nx
		elif p.on_ground and not p._blocked(nx, y - 1):
			x = nx; y -= 1
		elif p.on_ground and not p._blocked(nx, y - 2):
			x = nx; y -= 2
		else:
			target = x
			vx = 0.0
			break
	var landed := false
	if p.on_ground:
		var drop := 0
		while drop < 3 and not p._floor_below(x, y, true):
			y += 1
			drop += 1
		if not p._floor_below(x, y, true):
			p.on_ground = false   # walked off a ledge
			vy = 0.0
		else:
			vy = 0.0
	if not p.on_ground:
		var ty := p.fy + vy * dt
		vy = minf(vy + grav * dt, Player.MAX_FALL)
		var ny := y
		while int(floor(ty)) != ny:
			if ty > ny:
				ny += 1
				if p._floor_below(x, ny, true):
					p.on_ground = true
					ty = ny
					vy = 0.0
					landed = true
					break
			else:
				if p._blocked(x, ny - 1):
					vy = 0.0
					ty = ny
					break
				ny -= 1
		y = ny
		p.fy = ty
	else:
		p.fy = float(y)
	p.fx = target
	p.position = Vector2(x, y)
	return landed

## Event 1 off + dust faded: the DLL state ends without a new art (hurt, death).
func _abort() -> void:
	running = -1
	pending = -1
	player.body_hidden = false   # the DLL state-change reset clears obj+0x2c
	if trail != null:
		trail.stop()
	_dust_stop()

## End of the art. `no_spend`: the exit does not spend the air jump (attack request, floor lost after a touch-down); otherwise a row with
## "spend_air_jump" sets obj+0x256 when it ends in the air (Tackle, Uppercut, Spin Kick, Danger Knee).
func _finish(no_spend := false) -> void:
	var p := player
	var row: Dictionary = table[running] if running >= 0 else {}
	running = -1
	p.body_hidden = false   # the DLL state-change reset clears obj+0x2c
	if trail != null:
		trail.stop()   # event 1 off
	_dust_stop()
	p.vel = Vector2.ZERO
	if p.on_ground:
		p.vel.y = 0.0
	else:
		if bool(row.get("spend_air_jump", false)) and not no_spend:
			p.air_jump_used = true   # obj+0x256 = (obj+0x2d4 == 0): no unlimited air jumps in Godot
		p.vel.y = maxf(vy, 0.0)
		p.gravity = Player.GRAVITY
		p._air(Player.Air.FALL)   # 0xf
	p.cur_anim = ""
	p._place_sprite()

# --- shared player effect events (EFFECTS.md "Player DLL effect events") ---

## Event 1 on: the body afterimage trail (life 0.4, scale 1.0, interval 0.1; tint 0x0000ff00 = ghosts fade toward blue).
func _trail_on() -> void:
	if not TRAIL_ENABLED or player.spr == null:
		return
	if trail == null:
		trail = AfterimageTrail.new()
		trail.top_level = true
		trail.z_index = -1
		trail.tint_blue = true
		trail.colour = Color(1, 1, 1, 1)   # +0x68 = -1
		trail.material = player.spr.material
		player.add_child(trail)
	trail.start(0.4, 1.0, 0.1)

## One body sample per update (0x82464ee0): the player sprite's current frame, mirror and position.
func _trail_record() -> void:
	var p := player
	if trail == null or not trail.shown or p.spr == null or p.spr.sprite_frames == null:
		return
	if p.dead or p.invis_fade >= 1.0:   # BA-T1 record gate 0x82464e20: no samples while dead or fully invisible (sprite +0x4c = the Cape of Invisibility fade == 1.0)
		return
	var tex := p.spr.sprite_frames.get_frame_texture(p.spr.animation, p.spr.frame)
	if tex != null:
		trail.set_frame_source(tex, p.spr.position, p.spr.flip_h, false)
		trail.record_frame(p.global_position, 0.0)

## Event 0xc: a dust emitter at the feet.
func _dust(kind: int, count := 5, interval := 0.04, alpha := 0.7) -> void:
	_dust_stop()
	dust = PlayerDust.spawn(player, kind, count, interval, alpha)

func _dust_stop() -> void:
	if dust != null and is_instance_valid(dust):
		dust.stop()
	dust = null
