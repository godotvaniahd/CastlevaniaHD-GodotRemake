## Weapon arts (docs/attacks/art/README.md, WA-G1..G3): the command down, down-forward, forward + X / Y with a weapon whose weaponset column o2a is non-zero starts the
## art of weapon skill row o2a - 1 (weaponskillset.json index). Soma's state 0x25 (rows < 6 and 0x12) and Alucard's state 0x27 (rows 6..0x18) differ only in their gate and per-row
## state tables (SOMA_SPEC / ALUCARD_SPEC). Runs on the shared Belmont matcher (BelmontCommands, matcher kind 9 = no owned-item check: the host resolver checks the hand's weapon).
## It is the player's `skill`, wrapping the character's RB skill (Alucard's Mist) as `inner`. Cost = WSKL o22 MP, paid at acceptance; power = hand weapon power x o1c x 0.01 (int);
## re-hit o26 / 59.94; flags = element bits of o0c | 0x20000 when o08 < 0; knock |o08| (`art_snap`), or 0x20000 when o08 != 0 and max(o08, 0) for the weapon hit object (`hit_object_snap`). Row 0x13 (Heaven's Sword) needs the same item in both hands.
class_name WeaponArts extends BelmontArts

const X := BelmontCommands.X
const Y := BelmontCommands.Y
const F := BelmontCommands.FWD
const D := BelmontCommands.DOWN
const ART_REHIT_KIND := 2
const MAX_ROW := 0x18

## Soma state 0x25 (README "Soma state 0x25"): anim = DLL id, rec = recovery DLL id, mode 0 / 1 / 2 (weapon hit object), push = [[time, p4, p5], ..], inv = invulnerable [from, to],
## min = state time before a lost floor ends it, hold = ignore the anim end before this time.
const SOMA_SPEC := {
	0: {"anim": 0x85, "push": [[0.0, 0, 0]]},
	1: {"anim": 0x8b, "push": [[0.0, 0, 1]]},
	2: {"anim": 0x91, "mode": 1, "push": [[0.0, 0, 0]]},
	3: {"anim": 0x8b, "speed": 2.0, "mode": 2, "vx": 100.0, "brake": 300.0, "inv": [0.0, 0.2]},
	4: {"anim": 0x1c, "hop": true, "inv": [0.0, 99.0], "min": 0.6},
	5: {"anim": 0x9d, "rec": 0xa1, "mode": 1, "push": [[0.0, 0, 0]]},
	0x12: {"anim": 0x9d, "rec": 0xa1, "mode": 1, "push": [[0.0, -1, 1]]},
}
## Alucard state 0x27 (README table). "delay" = seconds the object waits after its push (the host's push delay).
const ALUCARD_SPEC := {
	6: {"anim": 2, "inv": [0.0, 99.0], "end": 1.0344, "hide": true, "push": [[0.0, 0, 1]]},
	7: {"anim": 0xd, "push": [[0.0, 0, 0]]},
	8: {"anim": 0x79, "rec": 0x7d, "mode": 1, "anim_hold": 0.7, "push": [[0.0, 0, 1], [0.7, 1, 0]]},
	9: {"anim": 8, "push": [[0.0, -2, 0]]},
	10: {"anim": 0x79, "rec": 0x7d, "mode": 1, "anim_hold": 0.7, "push": [[0.0, 0, 1], [0.7, 1, 0]]},
	11: {"anim": 0xa3, "rec": 0xa7, "loop": true, "end": 2.0, "push": [[0.0, 0, 1]]},
	12: {"anim": 0xa3, "rec": 0xa7, "push": [[0.0167, 0, 0]]},
	13: {"anim": 0xdf, "rec": 0x7d, "mode": 1, "vx": 200.0, "brake": 400.0, "min": 0.5088, "push": [[0.0, -1, 1]], "dust_at": 0.5088},
	14: {"anim": 0x79, "rec": 0x7d, "mode": 1, "push": [[0.0834, 0, 0]]},
	15: {"anim": 0x79, "rec": 0x7d, "push": [[0.0, 0, 0]]},
	16: {"anim": 0x79, "rec": 0x7d, "mode": 2},
	17: {"anim": 0x79, "rec": 0x7d, "mode": 2, "dark_meta": true},
	0x12: {"anim": 0x79, "rec": 0x7d, "mode": 1, "push": [[0.0, -1, 1]]},
	0x13: {"anim": 0xd, "push": [[0.0, 0, 0]]},
	20: {"anim": 0x79, "rec": 0x7d, "mode": 1, "push": [[0.0, 0, 0]]},
	21: {"anim": 0x79, "rec": 0x7d, "mode": 2},
	22: {"anim": 0x79, "rec": 0x7d, "mode": 1, "anim_hold": 0.7, "push": [[0.0, 0, 1], [0.7, 1, 0]]},
	23: {"anim": 0x79, "rec": 0x7d, "mode": 1, "freeze": [0.0834, 1.0834], "push": [[0.0834, 0, 3]], "slot_time": 1.0},
	24: {"anim": 0x79, "rec": 0x7d, "mode": 1, "anim_hold": 0.7, "push": [[0.0, 0, 1], [0.7, 1, 0]]},
}

static var _wskl: Array = []

## Weapon skill record (weaponskillset.json) of an art row.
static func skill_record(row: int) -> Dictionary:
	if _wskl.is_empty():
		var dir := ItemCatalog.json_dir if ItemCatalog.json_dir != "" else ItemCatalog.default_json_dir()
		var p := dir.path_join("weaponskillset.json")
		if FileAccess.file_exists(p):
			var data = JSON.parse_string(FileAccess.get_file_as_string(p))
			if data is Dictionary:
				_wskl = data.get("records", [])
	return _wskl[row] if row >= 0 and row < _wskl.size() else {}

## Art row of an item: o2a - 1, -1 = no art.
static func row_of(d: ItemDef) -> int:
	return int(d.row.get("o2a", 0)) - 1 if d != null and d.kind == ItemDef.KIND_WEAPON else -1

## The DLL gate (vt+0x17c): Soma rows < 6 and 0x12, Alucard 6..0x18.
static func gate(is_alucard: bool, row: int) -> bool:
	if is_alucard:
		return row >= 6 and row <= MAX_ROW
	return row >= 0 and (row < 6 or row == 0x12)

## Power of an art: int(hand weapon power x o1c x 0.01).
static func art_power_of(row: int, hand_power: float) -> float:
	return float(int(hand_power * float(skill_record(row).get("o1c", 0)) * 0.01))

## Hit flags of an art row: element bits of o0c, 0x20000 when o08 < 0.
static func art_flags_of(row: int) -> int:
	var r := skill_record(row)
	var f := 0
	var bits := int(r.get("o0c", 0))
	for i in ItemDef.WEAPON_FLAG_TABLE.size():
		if bits & (1 << i):
			f |= int(ItemDef.WEAPON_FLAG_TABLE[i])
	if int(r.get("o08", 0)) < 0:
		f |= FLAG_KNOCK
	return f

static func art_rehit_of(row: int) -> float:
	return float(skill_record(row).get("o26", 0)) * TargetRehit.FRAME_S

static func art_knock_of(row: int) -> float:
	return absf(float(skill_record(row).get("o08", 0)))

var is_alucard := false
var char_key := "Soma"
var spec_table: Dictionary = SOMA_SPEC
## Row / hand of the command being matched (owned() fills them from the input history) and of the running art.
var cand_row := -1
var cand_hand := 0
var art_row := -1
var art_hand := 0
var spec: Dictionary = {}
var pushed: Array = []
var hold_done := false
var _hop_y0 := 0.0
## Objects of the running art (freed with the art when it is cut short).
var objects: Array = []
## Host attached-object slots 1..4 (WA-G4, art/README.md "Host attached-object slots", `0x8244ce88` / `0x8244ca98`): slot -> {obj, t (slot timer), time (the push's time argument)}.
## Slot 0 = no host end. Slot 1: ends with the push state; slot 3: with the state or when the slot timer reaches the time; slots 2 / 4 end by held ability / anim change
## (no art row uses them: reactions unread, M2/22 "Remaining open RE").
var slots: Dictionary = {}

static func rows() -> Array:
	return [{"art": -1, "state": 0x25, "command": [X | Y, F, D | F, D], "cost": 0.0, "kind": "weapon_art", "anim": 0, "se": -1, "invuln": [0.0, 0.0], "item": false, "trail": false}]

func setup_weapon_arts(p: Player, s: SaveData, inner_skill: CharacterSkill) -> void:
	is_alucard = p.def != null and p.def.key == "Alucard"
	char_key = p.def.key if p.def != null else "Soma"
	spec_table = ALUCARD_SPEC if is_alucard else SOMA_SPEC
	var wrapped := inner_skill if inner_skill != self else null
	setup_arts(p, rows(), s, wrapped)

## The weapon in a hand: its item, the start weapon for an empty hand 1, null for an empty hand 2.
func hand_item(hand: int) -> ItemDef:
	var atk := player.attack
	if atk == null:
		return null
	var d: ItemDef = atk.hand_defs[hand]
	if d == null and hand == 0:
		var start: Dictionary = ItemCatalog.START_EQUIPMENT.get(char_key, {})
		d = ItemDef.of(int(start.get(0, 0))) if start.has(0) else null
	return d

## Hand of the newest button in the input history: X = 0, Y = 1 (-1 = none).
func _history_hand() -> int:
	var i := commands.entries.size() - 1
	while i >= 0:
		var e := commands.entries[i]
		if e & X:
			return 0
		if e & Y:
			return 1
		i -= 1
	return -1

## The host resolver 0x82451cb0: the pressed hand's weapon, its o2a, the DLL gate; Heaven's Sword (0x13) needs the same item in both hands.
func resolve(hand: int) -> int:
	if hand < 0 or player == null or player.attack == null:
		return -1
	var d := hand_item(hand)
	var r := row_of(d)
	if r < 0 or not gate(is_alucard, r):
		return -1
	if r == 0x13:
		var o := hand_item(1 - hand)
		if o == null or o.id != d.id:
			return -1
	return r

func owned(_row: Dictionary) -> bool:
	if pending >= 0:
		return true   # the matched art keeps its row / hand until it starts
	cand_hand = maxi(_history_hand(), 0)
	cand_row = resolve(_history_hand())
	return cand_row >= 0

func cost_of(_row: Dictionary) -> float:
	return float(skill_record(cand_row).get("o22", 0))

func _enter(k: int) -> void:
	art_row = cand_row
	art_hand = cand_hand
	spec = spec_table.get(art_row, {})
	var anim_id := int(spec.get("anim", 0))
	if art_row == 3 and not is_alucard:   # 0x830a33f0: the hand's weapon type 5 (greatsword) plays 0x85, every other row-3 weapon (lances, type 0x12) 0x8b
		var hd := hand_item(art_hand)
		anim_id = 0x85 if hd != null and hd.weapon_type() == 5 else 0x8b
	spec = spec.duplicate()
	spec["anim"] = anim_id
	table[k]["anim"] = anim_id
	hold_done = false
	pushed = []
	for _i in (spec.get("push", []) as Array).size():
		pushed.append(false)
	objects.clear()
	for sl in slots.keys():
		if sl != 2:   # slot 2 (Dark Metamorphosis aura, AL-P4-5) outlives the art
			slots.erase(sl)
	super._enter(k)
	var p := player
	var atk := p.attack
	if spec.has("speed"):
		p.spr.speed_scale = float(spec["speed"])
		anim_s /= float(spec["speed"])
	if bool(spec.get("loop", false)) and p.spr != null:
		p.spr.sprite_frames.set_animation_loop("a%03d" % p.def.opd_of(int(spec["anim"])), true)
	var mode := int(spec.get("mode", 0))
	if mode > 0:
		atk.art_start(art_hand, mode, hit_object_snap(), float(spec.get("speed", 1.0)), false)
	if spec.has("vx"):
		vx = float(spec["vx"]) * p.facing
		decel = float(spec["brake"])
	if bool(spec.get("hop", false)):
		_hop_y0 = p.fy
		grav = 0.0
	if bool(spec.get("hide", false)):
		p.body_hidden = true   # WA-AL06c: no draw and no damage until the state ends
	_dust_done = false
	_updates = 0
	_froze = false
	if bool(spec.get("dark_meta", false)):
		_start_dark_meta()
	_last_sides = _held_word() & (BelmontCommands.LEFT | BelmontCommands.RIGHT)

var _dust_done := false
var _updates := 0   # updates of the running state (param_1[5] of 0x830a3830: the 1st only counts, the row code runs from the 2nd)
var _froze := false

## The art's numbers of an art object for the hit walk (kind 2 = the art re-hit list; 0x82533088 / 0x82533418 category 4).
func art_snap() -> Dictionary:
	var hp := player.attack.hand_power(art_hand)
	return {"kind": ART_REHIT_KIND, "power": art_power_of(art_row, hp), "flags": art_flags_of(art_row), "rehit_time": art_rehit_of(art_row), "knock": art_knock_of(art_row)}

## The same for the weapon hit object in art mode 2 (0x82450fa8): it is flagged for any blow other than 0, and a negative one has no speed.
func hit_object_snap() -> Dictionary:
	var s := art_snap()
	var blow := float(skill_record(art_row).get("o08", 0))
	if blow != 0.0:
		s.flags = int(s.flags) | FLAG_KNOCK
	s.knock = maxf(blow, 0.0)
	return s

func invulnerable() -> bool:
	if running >= 0 and spec.has("inv"):
		var w: Array = spec["inv"]
		return t >= float(w[0]) and t < float(w[1])
	return inner != null and inner.invulnerable()

func _hits() -> void:
	pass   # the art objects and the weapon hit object apply their own boxes (casts / CharacterAttack._art_step)

func _run(dt: float) -> bool:
	var p := player
	t += dt
	_updates += 1
	var done := false
	# pushes
	var pl: Array = spec.get("push", [])
	for i in pl.size():
		if not pushed[i] and t >= float(pl[i][0]):
			pushed[i] = true
			_push(int(pl[i][1]), int(pl[i][2]))
	_tick_slots(dt)
	if spec.has("freeze"):
		var fz: Array = spec["freeze"]
		if not _froze and t >= float(fz[0]):
			_froze = true
			p.spr.speed_scale = 0.0   # the body anim holds (anim hold +0x28) until the flurry's delay is over
			anim_s += float(fz[1]) - float(fz[0])
		elif _froze and p.spr.speed_scale == 0.0 and t >= float(fz[1]):
			p.spr.speed_scale = 1.0
	if bool(spec.get("hop", false)):
		_run_hop(dt)
	else:
		if spec.has("vx") and vx != 0.0:
			vx = move_toward(vx, 0.0, decel * dt)
			_step_x(dt)
		if art_row == 3 and _updates >= 2 and not _dust_done:   # lunge: dust event 0xc kind 1 once, at the start (0x830a3830, outside the vx test)
			_dust_done = true
			_dust(1, 4, 0.04, 0.7)
		if spec.has("dust_at") and not _dust_done and t >= float(spec["dust_at"]):
			_dust_done = true
			_dust(1, 4, 0.04, 0.7)       # row 13: effect 0xc once at 0.5088 s
		if bool(spec.get("loop", false)) and art_row == 11 and _side_pressed():
			done = true                   # Kaiser Knuckle: a fresh press of pad bit 0 / 1 ends it
		p.vel = Vector2.ZERO
	var min_t := float(spec.get("min", 0.0))
	if t >= min_t and not p.on_ground and not bool(spec.get("hop", false)):
		done = true   # floor lost: the fall
	if bool(spec.get("hop", false)) and t > 0.6 and not p.on_ground:
		done = true
	if spec.has("end"):
		done = done or t >= float(spec["end"])
	elif t >= anim_s and (not bool(spec.get("hop", false)) or t > 0.6) and not pushed.has(false):
		done = true   # the anim end (the charge rows hold the last frame until their 0.7 s push: anim fields 0.7, INFERRED as a hold)
	if not done:
		p.vel = Vector2.ZERO
		p._place_sprite()
		return true
	_finish_art()
	return true

var _last_sides := 0

func _side_pressed() -> bool:
	var w := _held_word() & (BelmontCommands.LEFT | BelmontCommands.RIGHT)
	var fresh := w & ~_last_sides
	_last_sides = w
	return fresh != 0

# Row 4: scripted hop. The body does not move: the DRAW offset y = -70 sin(pi x 1.6667 t) (obj+0x2d / +0x30 / +0x34, Player.draw_offset) for 0.6 s, spin from 0.3 s,
# body alpha ramp, anim 0x91 + SE 0x100 after 0.6 s.
func _run_hop(_dt: float) -> void:
	var p := player
	if t <= 0.6:
		p.draw_offset = Vector2(0.0, -70.0 * sin(PI * 1.6667 * t))
		p._place_sprite()
		var a := 0.0
		if t < 0.3:
			a = maxf(0.0, 1.0 - 6.667 * t)
		else:
			a = clampf((t - 0.45) * 6.667, 0.0, 1.0)
		p.spr.modulate.a = a
		if not switched and t >= 0.3:
			switched = true
			_anim(0x93)   # obj+8 = 1: restart from tick 0; animmap mode 0 = play once (no loop)
			p.spr.sprite_frames.set_animation_loop("a%03d" % p.def.opd_of(0x93), false)
			p.spr.speed_scale = 1.5
			p.attack.art_start(art_hand, 2, hit_object_snap(), 1.5, false)   # weapon speed obj+0x1f0 = 1.5 (vt+0x398); the weapon anim never loops
	elif phase == 0:
		# 0x830a3830 t > 0.6: anim 0x91 with obj+7 = obj+8 = 0 (vt+0x370 / vt+0x378): the host 0x82449c30 swaps the OPD anim WITHOUT restarting its
		# clock, so the axe stand swing OPD 54 goes on from the air swing's tick (~27 = the lunge frame 132). Speeds obj+0xc / obj+0x1f0 = 1.0; phase
		# +0x264 and mode +0x288 are not touched, so the weapon object (mode 2, art power) plays on from its own tick at speed 1: the slam
		# (floor-level boxes, ticks 30..52), hidden at its end (59). The state ends at the body anim end (AnimEnd 0x830a3ba8). Gravity stays 0.
		phase = 1
		p.draw_offset = Vector2.ZERO
		p.spr.modulate.a = 1.0
		var ticks := _body_ticks()
		p.spr.speed_scale = 1.0
		_anim(0x91)
		var n := "a%03d" % p.def.opd_of(0x91)
		p.spr.sprite_frames.set_animation_loop(n, false)
		p._seek_ticks(ticks)
		p._place_sprite()
		p.attack.art_speed = 1.0
		p.attack.art_loop = false
		anim_s = t + maxf(0.0, _anim_seconds(0x91) - ticks / OpdLoader.TICK_RATE)
		SePlayer.play(0x100, p.position)

## OPD ticks played so far in the current body anim (frame start + progress).
func _body_ticks() -> float:
	var spr := player.spr
	var f := spr.sprite_frames
	var n := spr.animation
	var out := 0.0
	for i in spr.frame:
		out += f.get_frame_duration(n, i)
	return out + spr.frame_progress * f.get_frame_duration(n, spr.frame)

func _step_x(dt: float) -> void:
	var p := player
	var nx := p.fx + vx * dt
	var x := int(floor(p.fx))
	var target := nx
	while int(floor(target)) != x:
		var next := x + (1 if target > x else -1)
		if not p._blocked(next, int(floor(p.fy))):
			x = next
		else:
			target = x
			vx = 0.0
			break
	p.fx = target
	p.position.x = x

## Pushes the art object of the row: p4 = -1 stands for the weapon's item id, -2 for the host random number (rand % 13).
func _start_dark_meta() -> void:
	var sp = player.soul   # row 17: the factory builds the Dark Metamorphosis class (category 2 row 0: dark magic numbers, not the art row's), a recast fades the old aura
	var old = sp.get("dark_meta") if sp != null else null
	if is_instance_valid(old):
		old.fade_out()
	var aura := AlucardDarkMeta.new()
	player.add_child(aura)
	aura.setup_aura(player)
	if sp != null and "dark_meta" in sp:
		sp.dark_meta = aura
	slots[1] = {"obj": aura, "t": 0.0, "time": 0.0}   # AL-P2-1: row 17 pushes into slot 1 (state end = fade, blocked state = gone)

func _push(p4: int, p5: int) -> void:
	var o := WeaponArtObjects.make(self, art_row, p4, p5)
	if o == null:
		return
	register(o)
	if p5 >= 1 and p5 <= 4:
		attach_slot(p5, o, float(spec.get("slot_time", 0.0)))

## Registers an art object with the weapon walk (WeaponCasts.hits) under the art snapshot and adds it to the world.
func register(o: Node2D) -> void:
	var atk := player.attack
	var snap := art_snap()
	if o.has_meta("rehit_fast"):
		snap["rehit_time"] = float(o.get_meta("rehit_fast"))   # the blades set re-hit +0x114 = 0.01 s at their launch (state 5)
	o.set_meta("snap", snap)
	AttackReplay.record_object(atk, o)   # Survival online: the other consoles replay the art object (before it enters the tree)
	var arr := WeaponCasts.live(atk)
	arr.append(o)
	atk.set_meta("casts", arr)
	objects.append(o)
	var w: Node = player.get_parent() if player.get_parent() != null else atk
	w.add_child(o)

## Slot timers (slot 3: removed when the slot timer reaches the push's time argument; `0x8244ce88`, the timer counts from the push).
func _tick_slots(dt: float) -> void:
	for sl in slots.keys():
		if sl == 2:
			continue   # slot 2 ticks every frame in update() (tick_aura_slot), art or not
		var e: Dictionary = slots[sl]
		e.t += dt
		if sl == 3 and e.time > 0.0 and e.t >= e.time:
			_host_remove(e.obj)
			slots.erase(sl)

## The host's removal of a slot object. State end (object vt+0x5c, `+0x16d`, each class's own reaction, AL-P2-1): `host_remove()` on the class (flurry / sword double / Agni /
## Great Sword group / Masamune freed at once; Indra / Rahab / Laevatain charges ignore it; the Dainslef aura fades). Blocked state (hurt / death, vt+0x58): every class is
## freed the next frame (`host_blocked()` or `finish()`).
func _host_remove(o, blocked := false) -> void:
	if not is_instance_valid(o):
		return
	AttackReplay.record_release(player, o, blocked)   # the copies end their art object the same way
	if blocked:
		if o.has_method("host_blocked"):
			o.host_blocked()
			return
		if o.has_method("finish"):
			o.finish()
			return
	if o.has_method("host_remove"):
		o.host_remove()

## Slots 1..4 only: slot 0 objects have no host end and live by their own rules (AL-P2-1).
func _stop_objects(blocked := false) -> void:
	for sl in slots.keys():
		if sl == 2 and not blocked:
			continue   # slot 2 has its own ends (tick_aura_slot); the blocked state removes it with the others
		_host_remove(slots[sl].obj, blocked)
		slots.erase(sl)

## Pushes an object into host slot 1..4 (`0x8244ca98`): a busy slot first removes the old object (0x82487e28 = host_remove()). Slots 2 and 3 share one timer and one time
## (+0xa4c / +0xa50): a push into either sets both to (0, its time) (a Rapier art cast while the aura lives ends the aura with the flurry).
func attach_slot(slot: int, obj: Node, time: float) -> void:
	if slots.has(slot):
		_host_remove(slots[slot].obj)
	slots[slot] = {"obj": obj, "t": 0.0, "time": time}
	if slot == 2 or slot == 3:
		for sl in [2, 3]:
			if slots.has(sl):
				slots[sl].t = 0.0
				slots[sl].time = time

## Slot 2 (Dark Metamorphosis aura, AL-P4-5; `0x8244ce88`): ends (host_remove) when the slot timer reaches the time, in Mist or while the body is hidden (Alucard Sword art);
## a dead / down / skeleton owner -> host_blocked (gone next frame). Runs every frame, also outside an art.
func tick_aura_slot(dt: float) -> void:
	if not slots.has(2):
		return
	var e: Dictionary = slots[2]
	if not is_instance_valid(e.obj):
		slots.erase(2)
		return
	var p := player
	if p.dead or p.down or SkeletonForm.is_skeleton(p):
		_host_remove(e.obj, true)
		slots.erase(2)
		return
	e.t += dt
	var mist := inner is AlucardMist and (inner as AlucardMist).busy()
	if (e.time > 0.0 and e.t >= e.time) or mist or p.body_hidden:
		_host_remove(e.obj)
		slots.erase(2)

func update(dt: float) -> bool:
	tick_aura_slot(dt)
	return super.update(dt)

func _finish_art() -> void:
	_stop_objects()
	var p := player
	p.draw_offset = Vector2.ZERO
	p.body_hidden = false
	var atk := p.attack
	var rec := int(spec.get("rec", 0))
	atk.art_stop()
	if p.spr != null:
		p.spr.speed_scale = 1.0
		p.spr.modulate.a = 1.0
		p.spr.visible = true
	var on_floor := p.on_ground
	_finish()
	if on_floor and rec != 0 and p.def != null:
		var n := "a%03d" % p.def.opd_of(rec)
		atk.recovery = n
		atk.recovery_crouch = false
		atk.recovery_left = atk._anim_ticks(n)

func _abort() -> void:
	_stop_objects(true)
	var p := player
	if p != null:
		p.draw_offset = Vector2.ZERO
		p.body_hidden = false
	if p != null and p.spr != null:
		p.spr.speed_scale = 1.0
		p.spr.modulate.a = 1.0
		p.spr.visible = true
	if p != null and p.attack != null:
		p.attack.art_stop()
	super._abort()
