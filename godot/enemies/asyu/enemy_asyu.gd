# Astarte (`asyu`, boss of 00_04 = chapter 7; vtable 0x821e1cd8, factory 0x8225fab0; docs/enemies/asyu.md). Built from the exe: Think 0x82260cc8 over the
# state functions 0x82262378..0x82265d68, picker 0x82261f98, charm catch 0x82262dc0, boxes 0x82267720, draw 0x82260ff0, aux update 0x82260368.
# Two OPD parts: body anim n and the cape layer ("mant", alpha 0x80) anim n + 1, both at the object point (feet).
# BUILT: wait / idle / intro, the picker (30 % charm, else swing A / swing B / leap by the last move), walk with the wall / ledge probe, turn, charm (wave,
# 7 + 3 hearts, Hard 13 + 7: grow, 80 px burst, pause, fly back, burst past her x), the held player (input replaced like the Imp's possession; charm
# effect 0x82266a00) with dance / laugh / one chase attack, leap with triangle bolts, swing A (lunge), swing B (sand whirl, sweep box), the cape's two
# layer passes (Stage C1), the death chain (die2 kirakira, top-down wipe + statue reveal, strips 0x82266de8 into the statue, wall break into frame 2's
# 34 cells with chips 0x822673d0 + smoke, release table 0x821dd7a8), boxes, hit voice, sounds.
# NOT BUILT / INFERRED (roadmap, docs/enemies/asyu.md): the held player's charmed look and DLL events 0x5e / 0x5f / 0x46 / 0x47, the charm input
# controller 0x8225e028 in co-op (solo: input 0), whirl timing details, online paths.
class_name EnemyAsyu extends EnemyBase

# Boss music (docs/stages/00_04.md fix 1, AUDIO.md "Boss BGM switch"): the intro state 0x822625d0 calls 0x82599f08(0) on its first frame (boss cue), the death entry
# 0x82265008 sets the sound manager stop byte [0x8291d9d0]+0x24 = 1 (the boss music fades out). BgmPlayer.watch connects both.
signal boss_fight_started
signal boss_music_stop

# DLC EnemyParam01.dat record 0 (tools/enemyparam_dlc.mjs; the base file has no row): HP 3000, ATK 70, DEF 20, EXP 3000.
const STATS := {"name": "asyu", "display_name": "Astarte", "hp": 3000, "record": {
	"index": 52, "name": "asyu", "o00": 0, "o02": 49, "o04": 0, "o06": 3000, "o08": 0, "o0a": 0, "o0c": 0, "o0e": 70, "o10": 0, "o12": 20, "o14": 0, "o16": 20,
	"o18": 0, "o1a": 3000, "o1c": 0, "o1e": 0, "o20": 0, "o22": 0, "o24": 6, "o26": 0, "o28": 0, "o2a": 0, "o2c": 0, "o2e": -1, "o30": 75, "o32": -50,
	"o34": 75, "o36": 50, "o38": 50, "o3a": 50, "o3c": -50, "o3e": 50, "o40": 0, "o42": 0, "o44": 0, "o46": 0, "o48": 20, "o4a": 0, "o4c": 1, "o4e": 52}}

enum {S_WAIT, S_IDLE0, S_DELAY, S_INTRO, S_HUB, S_WALK, S_TURN, S_CH1, S_CH2, S_CH3, S_CH4, S_GRAB1, S_GRAB2, S_LEAP1, S_LEAP2, S_AIR, S_FALL, S_LAND,
	S_SWA1, S_SWA2, S_LUNGE, S_SWA_BACK, S_SWB1, S_SWB2, S_SWB3, S_SWB4, S_SWB5, S_D0, S_D1, S_D2, S_D3, S_D4}
# moves (picker +0xf430): 0 idle, 2 hub, 3 delay, 4 walk, 5 turn, 6 charm, 7 leap, 8 swing A, 9 swing B
const MOVE_STATE := {0: S_IDLE0, 2: S_HUB, 3: S_DELAY, 4: S_WALK, 5: S_TURN, 6: S_CH1, 7: S_LEAP1, 8: S_SWA1, 9: S_SWB1}

const WALK := 64.0                # 0x821d6c94
const LUNGE_V := 160.0            # 0x828f6034
const LUNGE_T := 0.5              # 0x82264a28 (decay to 0 over 0.5 s: decel 320 = 0x8291f444)
const RISE_G := 300.0             # 0x8291f43c
const FALL_G := 192.0             # 0x8291f440
const LEAP_VY := -240.0           # 0x828f602c
const LEAP_D := 150.0             # 0x821c4468
const HOLD_EXTRA := 5.96          # 0x828f6024
const VOICE_CAUGHT := 0x5e        # Player::PlayVoice at the catch 0x82262ee0 (cue TEMP_01)
const VOICE_RELEASED := 0x5f      # at the release 0x82263140 (cue TEMP_02)
const VOICE_CHARLOTTE_ONE := 0x46   # CharlotteVoice 0x82263858: one held player
const VOICE_CHARLOTTE_MANY := 0x47  # more than one
const SWEEP_LEN := 64.0
const SWEEP_Y0 := -44.0
const SWEEP_Y1 := -32.0
const WALL_Z := DrawOrder.STAGE_FG - 10   # wall objects: layer 2 (BG), depth 15000 / 15000.001: in front of the bg atlas, behind the fg tiles (15065.536)
const KIRA_ACC := Vector2(0, -300)        # 0x821d82c0
const KIRA_LIFE := 0.7
const STRIP_ROW_A := [[-5.0, -20.0, 0.2], [0.0, -25.0, 0.4], [10.0, -20.0, 0.5], [7.0, -10.0, 0.75], [10.0, -5.0, 1.0]]   # 0x821dd850 {a, b, thr}
const STRIP_ROW_B := [[0.0, -10.0, 0.2], [30.0, -30.0, 0.7], [0.0, -20.0, 1.0]]                                         # 0x821dd88c
const RELEASE := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 32, 33, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31]   # 0x821dd7a8
const BREAK_FRAME := 2                    # "wall hahen": the cracked wall, 34 cells

var param := 0                    # set.dat param (vt+0x4c 0x82261910): (& 0xf) x 10 s hold, 0 = 15 s
var players: Array = []           # stage players (charm targets)
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var on_start: Callable = Callable()   # boss intro (event 5)
var spr2 := StepSprite.new()   # cape layer
var wall0 := Sprite2D.new()
var wall1 := Sprite2D.new()
var ent := true                   # +0xf428
var t := 0.0                      # +0xf40c
var prev_state := S_WAIT          # +0xf424
var next_state := -1              # +0xf42c
var after_walk := -1              # +0xf464
var after_turn := -1              # +0xf468
var walk_time := 0.0              # +0xf460
var walk_t := 0.0                 # +0xf45c
var directed := false             # +0xf490
var last_move := 0                # +0xf430
var caught := false               # +0xf475
var held: Array = []              # [{p, timer}]
var hold_s := 15.0                # +0xf48c
var wave: Dictionary = {}         # charm wave {pos, side}
var tgt: Node2D = null            # +0xf414
var tri_t := 0.0                  # +0xf4a0
var tri_count := 0
var _home := Vector2.ZERO        # where Init placed the wall objects (they stay there while she moves)
var _w0 := Vector2.ZERO
var _w1 := Vector2.ZERO
var started := false
var _sweep := false
var _decel := 0.0                 # +0xf49c
var _lunge_t := 0.0
var _chips: Array = []            # wall chips 0x822673d0 {n, v, spin, smoke}
var _chip_t := 0.0                # die2 kirakira clock
var _shards: Array = []           # frame-2 cells {n, c, v, spin, go, stop}
var _rel_i := 0                   # next entry of RELEASE
var _rel_t := 0.0
var _fade_t := 0.0                # D4 clock after the 34th cell
var cape0 := Sprite2D.new()       # cape layer-0 cells, behind the body (depth 9999.999)
var cape1 := Sprite2D.new()       # cape layer-1 cells, in front of the body (depth 10000.001)
var _cape_cache := {}             # frame id -> [layer 0 texture, layer 1 texture]
var _gb: Sprite2D = null          # death grid: body
var _gc: Sprite2D = null          # death grid: cape (all cells)
var _gb_pos := Vector2.ZERO
var _gc_pos := Vector2.ZERO
var _reveal := 0.0                # +0xf4c0
var _strip_acc := 0.0             # +0xf4bc
var _ia := 0                      # +0xf4c8
var _ib := 0                      # +0xf4cc
var _strips: Array = []           # {n, t}
var _wall_pt := Vector2.ZERO      # the wall object's point (her point from 5.5 s)
var _release_q: Array = []        # hearts waiting for the wave's release timer: [{list, iv, t}]
var _whirl_q: Array = []          # whirl pieces waiting for the spawner (one per 0.1 s)
var _whirl_t := 0.0
var _marks: Dictionary = {}       # held player -> charm effect (AsyuCharm, 0x82266a00)

func _init() -> void:
	art_dir = -1
	boss = true
	target_ui_offset = Vector2(0.0, -64.0)   # ctor 0x8225f954 (0x821f8ad0 / 0x821f8ed0): the Target label arrow 64 px above her
	exe_terrain = EnemyTerrain.new()   # BT-6a: Init probes (register_frame_box in _init_state), base collision after Think; the mover 0x82316cc8 is uncapped (BT-0)
	exe_terrain.uncapped = true

func _se(cue: String) -> void:
	SePlayer.play_cue(cue, position)

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	var j: Dictionary = enemy_json.duplicate()
	j["stats"] = STATS
	super.setup(dir, j, p_target, is_hard)
	hold_s = 15.0 if (param & 0xf) == 0 else float(param & 0xf) * 10.0
	spr2.sprite_frames = sf
	spr2.material = spr.material
	spr2.centered = false
	spr2.modulate.a = 128.0 / 255.0   # Init vt+0x8c(0xffffff80) on part 1
	spr2.z_index = -1
	add_child(spr2)
	spr2.frame_changed.connect(_place_cape)   # with the step: placed in the own process it would show each new picture at the old one's offset
	for c in [cape0, cape1]:
		c.centered = false
		c.material = spr.material
		c.modulate.a = 128.0 / 255.0
		add_child(c)
	cape0.z_index = -1
	cape1.z_index = 1
	for w in [wall0, wall1]:
		w.centered = false
		w.material = spr.material
		w.z_as_relative = false
		add_child(w)
	wall0.z_index = WALL_Z
	wall1.z_index = WALL_Z + 1
	_wall_sprite(wall0, 0)
	_wall_sprite(wall1, 1)
	wall1.visible = false   # `+0xf43c` hidden until the death shows it
	pair(6, true)

func _hold_walls() -> void:
	wall0.position = _w0 + (_home - position)
	wall1.position = _w1 + (_home - position)

func _wall_sprite(s: Sprite2D, frame: int) -> void:
	var f = sf.get_meta("frames")[frame]
	s.texture = OpdLoader.held("%s/%s" % [asset_dir, f.png])
	s.offset = Vector2.ZERO
	s.position = Vector2(f.ox, f.oy)

func _pivot_x() -> float:   # the part sprites flip about the frame origin (no body-box pivot)
	return 0.0

func pair(n: int, loop := true, speed := 1.0) -> void:   # Function_82261F40: anim n on part 0, n + 1 on part 1
	play(n, loop, speed)
	var nn := "a%03d" % (n + 1)
	if spr2.animation != nn or not spr2.is_playing():
		sf.set_animation_loop(nn, loop)
		spr2.speed_scale = speed
		spr2.play(nn)
	_place_cape()

func _place_cape() -> void:
	if spr2.sprite_frames == null or not sf.get_meta("offsets").has(spr2.animation):
		return
	var arr = sf.get_meta("offsets")[spr2.animation]
	if spr2.frame < arr.size():
		SpriteFlip.place(spr2, arr[spr2.frame] + origin_shift, facing != art_dir, 0.0)
	_cape_layers()

# Draw 0x82260ff0 (Stage C1): outside swing B 3 / 4 the cape goes through part vt+0xd8 twice: pass 0 = its layer-0 cells at 9999.999 (behind the body),
# pass 1 = its layer-1 cells at 10000.001 (in front), each pass one composite at alpha 0x80 (opd2godot --layer-split bakes NNN_l0 / NNN_l1). In swing B 3 / 4
# the cape is drawn normally, all cells behind the body (per-cell alpha in the exe; here the flattened frame at alpha 0x80: overlapping cells blend once, ~99 %).
func _cape_layers() -> void:
	if state >= S_D2:
		spr2.visible = false
		cape0.visible = false
		cape1.visible = false
		return
	var whole := state == S_SWB3 or state == S_SWB4
	spr2.visible = whole and spr.visible
	var tx := [null, null] if whole else _cape_tex(spr2)
	for k in 2:
		var c: Sprite2D = cape0 if k == 0 else cape1
		c.texture = tx[k]
		c.visible = tx[k] != null and spr.visible
		c.position = spr2.position
		c.flip_h = spr2.flip_h

func _cape_tex(a: AnimatedSprite2D) -> Array:
	if a.sprite_frames == null or not sf.has_meta("steps") or not sf.get_meta("steps").has(a.animation):
		return [null, null]
	var steps = sf.get_meta("steps")[a.animation]
	if a.frame >= steps.size():
		return [null, null]
	var fid := int(steps[a.frame])
	if _cape_cache.has(fid):
		return _cape_cache[fid]
	var f = sf.get_meta("frames")[fid]
	var out := [null, null]
	if f.png != null:
		var l0 := "%s/frames/%03d_l0.png" % [asset_dir, fid]
		if ResourceLoader.exists(l0):
			out = [OpdLoader.held(l0), OpdLoader.held("%s/frames/%03d_l1.png" % [asset_dir, fid])]
		else:   # one layer only: the whole frame goes to that pass (layer 1 -> front, anything else -> back)
			var front := true
			for pt in f.get("parts", []):
				if pt.size() < 5 or int(pt[4]) != 1:
					front = false
			var tex := OpdLoader.held("%s/%s" % [asset_dir, f.png])
			out = [null, tex] if front and not f.get("parts", []).is_empty() else [tex, null]
	_cape_cache[fid] = out
	return out

func _go(s: int) -> void:
	prev_state = state
	state = s
	t = 0.0
	ent = true
	exe_terrain.gravity_on = s != S_AIR and s != S_FALL   # +0x11d: 0 only from the leap launch (0x822640bc) to the landing; every other state entry writes 1

func _same_area(p: Vector2) -> bool:   # 0x823c3150 room byte equal; her room = 0x822667b0 = the room at (x, y - 16); without a stage map every point is the same room
	if not room_at.is_valid():
		return true
	return room_at.call(p) == room_at.call(position + Vector2(0, -16))

## vt+0x30 0x82261958 -> 0x822619c8 (asyu.md "Hit and damage", read 2026-11-15): a hit counts only when the attacking player (the owner of a shot / summon,
## 0x82248c48) stands in her room (room at the player's body centre 0x82448730 == room at her (x, y - 16)); else the hit is swallowed.
func hittable_by(attacker: Node2D) -> bool:
	if not is_instance_valid(attacker):
		return false
	return _same_area(_pt_of(attacker))

func _free_players() -> Array:
	var out := []
	var src: Array = players if not players.is_empty() else ([target] if target != null else [])
	for p in src:
		if is_instance_valid(p) and not bool(p.get("dead")) and p.get("possessed_by") == null:
			out.append(p)
	return out

## 0x82266630 (PS3 IsMaleExistInRoom): the first player entry that is not female (DLL vt+0x248), not held (+0x93c) and stands in her room (the room at its body centre
## equals the room at (x, y - 16)); the charm move 6 is only ever picked while one exists. No dead test (the exe has none).
func _male_in_room() -> Node:
	var src: Array = players if not players.is_empty() else ([target] if target != null else [])
	for p in src:
		if is_instance_valid(p) and not immune(p) and p.possessed_by == null and _same_area(_pt_of(p)):
			return p
	return null

func _pick_target() -> void:   # 0x82266820: a random free player on her area
	var c := []
	for p in _free_players():
		if _same_area(_pt_of(p)):
			c.append(p)
	tgt = c[rng.randi() % c.size()] if not c.is_empty() else null

func _target_pt() -> Vector2:   # 0x822661c0: the target's point, else her own
	return _pt_of(tgt) if tgt != null and is_instance_valid(tgt) else position

func _same_target_area() -> bool:   # 0x82266250
	return _same_area(_target_pt())

func _behind(pt: Vector2) -> bool:   # not 0x82266318: the target is not in front
	return not (float(facing) * (pt.x - position.x) > 0.0)

func immune(p: Node) -> bool:   # vt+0x248 true (Charlotte-type): cannot be caught
	return p.get("def") != null and bool(p.def.slide_se2)

func catchable(p: Node) -> bool:   # 0x82262ee0 preconditions: not female (vt+0x248), not dead (vt+0x9c), not skeleton (vt+0xa8), not already held (PS3 audit: names confirmed)
	return not removed and hp > 0.0 and is_instance_valid(p) and not bool(p.get("dead")) and p.get("possessed_by") == null and p.get("held_by") == null \
		and not immune(p) and not SkeletonForm.is_skeleton(p) and not petrified and HitCheck.grab_safe(p)

func catch_player(p: Node) -> void:   # 0x82262dc0 -> 0x82262ee0
	if not catchable(p):
		return
	SePlayer.voice(VOICE_CAUGHT, p.position, p)   # 0x82262ee0 end: Player::PlayVoice(0x5e)
	p.possessed_by = self
	p.forced_dir = 0
	held.append({"p": p, "timer": hold_s + HOLD_EXTRA})
	caught = true
	_mark(p)

func _mark(p: Node) -> void:   # 0x82262ee0: the charm effect 0x82266a00 (the input controller 0x8225e028 has nothing to drive in solo: input 0)
	var m := AsyuCharm.make(p, hold_s + HOLD_EXTRA)
	var par := get_parent() if get_parent() != null else p
	par.add_child(m)
	_marks[p] = m

func _unmark(p) -> void:
	var m = _marks.get(p)
	if m != null and is_instance_valid(m):
		m.queue_free()
	_marks.erase(p)

func let_go(p: Node) -> void:
	for i in range(held.size() - 1, -1, -1):
		if held[i].p == p:
			held.remove_at(i)
			_release(p)

func release_all() -> void:   # 0x82263490
	for h in held:
		_release(h.p)
	held.clear()

## 0x82265008 first frame (PS3 TaskDeadBack -> SetPlayerVoice): the killer (+0xf41c; the target stands in) says FINISH1 / FINISH2 = 0x10 | the random bit.
func finish_voice() -> void:
	if target != null and is_instance_valid(target):
		SePlayer.voice(0x10 | (rng.randi() & 1), target.position, target)

## 0x82263858 (PS3 CharlotteVoice), after grab 1's 1.33 s: the first player whose character is Charlotte (DLL vt+0x240 == 7), not a skeleton and in her room says
## 0x46 when one player is held, 0x47 when more (nothing when none); the routine returns after that first Charlotte.
func charlotte_voice() -> void:
	var src: Array = players if not players.is_empty() else ([target] if target != null else [])
	for p in src:
		if not is_instance_valid(p) or p.def == null or SePlayer._key(p.def) != "Charlotte" or SkeletonForm.is_skeleton(p) or not _same_area(_pt_of(p)):
			continue
		if held.size() == 1:
			SePlayer.voice(VOICE_CHARLOTTE_ONE, p.position, p)
		elif held.size() > 1:
			SePlayer.voice(VOICE_CHARLOTTE_MANY, p.position, p)
		return

func _release(p) -> void:
	if is_instance_valid(p):
		if p.get("possessed_by") == self:
			p.possessed_by = null
			p.forced_dir = 0
	_unmark(p)

func _exit_tree() -> void:
	release_all()

func _held_update(dt: float) -> void:   # 0x82263140: timer, the hold ends when it runs out or the player is gone (0x5f when it runs out, or the player is dead / a skeleton)
	var i := held.size() - 1
	while i >= 0:
		var h = held[i]
		h.timer -= dt
		var here: bool = is_instance_valid(h.p)
		var busy: bool = here and (bool(h.p.get("dead")) or SkeletonForm.is_skeleton(h.p))   # vt+0x9c IsDead / vt+0xa8 IsSkeleton
		if h.timer <= 0.0 or not here or busy or removed or petrified:
			if here and (h.timer <= 0.0 or busy):
				SePlayer.voice(VOICE_RELEASED, h.p.position, h.p)   # Player::PlayVoice(0x5f)
			_release(h.p)
			held.remove_at(i)
		i -= 1

func _init_state() -> void:   # Init 0x8225ff18: frame 0x2b box 0 (bottom - 1) -> 0x82243b90, idle anim 6, the wall objects on their own floor search; the body drop is the base first-frame drop (EXE_DROP)
	register_frame_box(0x2b, 0, -1)
	var f0 = sf.get_meta("frames")[0]
	_home = position   # the wall objects stand on their own floor search (5 px) from the set.dat point; the body keeps the base drop
	if is_solid.is_valid():
		_home.y = BodyProbe.drop_to_floor(is_solid, position, 5, 5)
	_w0 = Vector2(float(f0.ox), float(f0.oy) + 2.0)
	var f1 = sf.get_meta("frames")[1]
	_w1 = Vector2(float(f1.ox) + 6.0 * facing, float(f1.oy) - 20.0)
	_hold_walls()
	pair(6, true)

# ---- boxes (0x82267720): box 0 = hurt + contact (0x40000009), box 1 = contact only (0x40000001), the swing's sweep box 0x40020001 contact only
func hurt_boxes() -> Array:
	return boxes().slice(0, 1)

func contact_boxes() -> Array:
	var out := boxes()
	if _sweep:
		var x0 := position.x if facing > 0 else position.x - SWEEP_LEN
		out.append(Rect2(x0, position.y + SWEEP_Y0, SWEEP_LEN, SWEEP_Y1 - SWEEP_Y0))
	return out

func contact_flags() -> int:
	return 0x40020009 if _sweep else 0x40000009

func _on_hit_alive() -> void:   # vt+0x84 0x82260dd0: hub / delay / walk, one hit in ten plays the damage voice
	if state in [S_HUB, S_DELAY, S_WALK] and rng.randi() % 10 == 0 and hp > 0.0:
		_se("VX_ASH_DAM")

func _on_death() -> void:   # vt+0x88 0x82260eb0 -> request 0x82260f50
	release_all()
	_sweep = false
	vel = Vector2.ZERO
	if state < S_D0:
		_go(S_D0)

# ---- Think (0x82260cc8) -> aux update (hearts, whirl) -> state
func _think(dt: float) -> void:
	_held_update(dt)
	_wave_update(dt)
	_whirl_update(dt)
	match state:
		S_WAIT: _s_wait()
		S_IDLE0: _s_idle0()
		S_DELAY: _s_delay(dt)
		S_INTRO: _s_intro(dt)
		S_HUB: _s_hub()
		S_WALK: _s_walk(dt)
		S_TURN: _s_turn(dt)
		S_CH1, S_CH2, S_CH3, S_CH4, S_GRAB1, S_GRAB2: _s_charm(dt)
		S_LEAP1, S_LEAP2, S_AIR, S_FALL, S_LAND: _s_leap(dt)
		S_SWA1, S_SWA2, S_LUNGE, S_SWA_BACK: _s_swing_a(dt)
		S_SWB1, S_SWB2, S_SWB3, S_SWB4, S_SWB5: _s_swing_b(dt)
		_: _s_death(dt)
	_place_cape()
	_hold_walls()

func _wt(d: float, limit: float) -> bool:   # `if limit <= timer: switch else timer += dt`
	if limit <= t:
		return true
	t += d
	return false

func _s_wait() -> void:   # 0x82262378: visible = a player in her room (or within 400 px without a stage map)
	for p in _free_players():
		if (room_at.is_valid() and _same_area(_pt_of(p))) or (not room_at.is_valid() and _pt_of(p).distance_to(position) < 400.0):
			vel = Vector2.ZERO
			_go(S_IDLE0)
			return

func _s_idle0() -> void:   # 0x822624b8
	if ent:
		pair(6, true)
		vel.x = 0.0
		ent = false
	_pick_target()
	if tgt != null and _same_target_area():
		next_state = S_INTRO
		_go(S_DELAY)

func _s_delay(dt: float) -> void:   # 0x82262798
	if ent:
		if prev_state != S_IDLE0:
			pair(10, true)
		vel.x = 0.0
		ent = false
	if _wt(dt, 1.0):
		var n := next_state
		next_state = -1
		t = 0.0
		ent = true
		prev_state = S_DELAY
		state = n

func _s_intro(dt: float) -> void:   # 0x822625d0
	if ent:
		boss_fight_started.emit()   # 0x82599f08(0): the boss cue
		pair(8, true)
		started = true
		if on_start.is_valid():
			on_start.call()
		vel.x = 0.0
		ent = false
	if _wt(dt, 1.05):
		_go(S_HUB)

func _s_hub() -> void:   # 0x822626c8
	if ent:
		pair(10, true)
		vel.x = 0.0
		ent = false
	_pick_target()
	if tgt != null and _same_target_area():
		_pick()

# Picker 0x82261f98 (CONFIRMED structure; floats from the PE)
func _pick() -> void:
	var move := 0
	var far := false
	var turn := false
	var did_charm := false
	var male := _male_in_room() if last_move != 6 else null   # 0x82266630: a non-female, not held player in her room (PS3 IsMaleExistInRoom)
	if male != null and rng.randi() % 100 <= 29:
		move = 6
		turn = _behind(_pt_of(male))   # 0x822663c8 takes the id that 0x82266630 found, not the target
		did_charm = true
	if not did_charm:
		var pt: Vector2
		if tgt != null and _same_target_area():
			pt = _pt_of(tgt)
		else:
			pt = position + Vector2(rng.randf_range(-128.0, 128.0), 0.0)
		var dx := absf(pt.x - position.x)
		var stop := 0.0
		match rng.randi() % 3:
			0:
				if last_move == 9:
					move = 8
					stop = 40.0
				else:
					move = 9
					stop = 180.0
			1:
				if last_move != 8:
					move = 8
					stop = 40.0
				else:
					move = 7
					stop = 50.0
			_:
				if last_move == 7:
					move = 9
					stop = 180.0
				else:
					move = 7
					stop = 50.0
		far = stop < dx
		turn = _behind(pt)
	last_move = move
	var q: int = MOVE_STATE[move]
	if far:
		after_walk = q
		q = S_WALK
	if turn:
		after_turn = q
		q = S_TURN
	next_state = q
	_go(S_DELAY)

func _blocked_ahead() -> bool:   # 0x822664a0: a 16 px ray ahead at y - 10 hits, or the 16 px ray down at x + facing x 16 finds no ground
	if not is_solid.is_valid():
		return false
	var f := float(facing)
	for i in range(1, 17):
		if is_solid.call(Vector2(position.x + f * i, position.y - 10.0)):
			return true
	var gx := position.x + f * 16.0
	for k in range(0, 16):
		if is_solid.call(Vector2(gx, position.y - 10.0 + k)):
			return false
	return true

func _s_walk(dt: float) -> void:   # 0x82262878
	if ent:
		pair(12, true)
		vel.x = float(facing) * WALK
		if not directed:
			walk_time = rng.randf_range(0.5, 1.5)
		if prev_state != S_TURN:
			walk_t = 0.0
		ent = false
	if walk_time <= walk_t:
		walk_t = 0.0
		vel.x = 0.0
		var n := after_walk
		after_walk = -1
		_go(n if n >= 0 else S_HUB)
		return
	walk_t += dt
	if _blocked_ahead():
		after_turn = S_WALK
		_go(S_TURN)

func _s_turn(dt: float) -> void:   # 0x82262a30
	if ent:
		pair(14, false)
		vel.x = 0.0
		ent = false
	if t >= 0.56:
		pair(10, true)
		facing = -facing
		var n := after_turn
		after_turn = -1
		_go(n if n >= 0 else S_HUB)
	else:
		t += dt

var _chm := AsyuCharmStates.new(self)   # M10 P4: asyu_charm_states.gd
func _emit(s: Node) -> void:
	_chm._emit(s)
func _s_charm(dt: float) -> void:
	_chm._s_charm(dt)
func _wave_start() -> void:
	_chm._wave_start()
func _wave_update(dt: float) -> void:
	_chm._wave_update(dt)

var _fans: Array = []
var _mv := AsyuMoves.new(self)   # M10 P4: asyu_moves.gd
func _grounded() -> bool:
	return _mv._grounded()
func _land() -> void:
	_mv._land()
func _s_leap(dt: float) -> void:
	_mv._s_leap(dt)
func _s_swing_a(dt: float) -> void:
	_mv._s_swing_a(dt)
func _s_swing_b(dt: float) -> void:
	_mv._s_swing_b(dt)
func _whirl_update(dt: float) -> void:
	_mv._whirl_update(dt)

var _dth := AsyuDeath.new(self)   # M10 P4: asyu_death.gd
func _crop(g: Sprite2D, base: Vector2, k0: float, k1: float) -> void:
	_dth._crop(g, base, k0, k1)
func _local(world: Vector2) -> Vector2:
	return _dth._local(world)
func _s_death(dt: float) -> void:
	_dth._s_death(dt)
func _strip() -> void:
	_dth._strip()
func _wipe() -> void:
	_dth._wipe()


func _reset() -> void:
	release_all()
	state = S_WAIT
	ent = true
	exe_terrain.gravity_on = true
	_sweep = false
	spr.visible = true
	spr2.visible = true
	for arr in [_shards, _chips, _strips]:
		for s in arr:
			if is_instance_valid(s.n):
				s.n.queue_free()
		arr.clear()
	for g in [_gb, _gc]:
		if g != null and is_instance_valid(g):
			g.queue_free()
	_gb = null
	_gc = null
	wall0.visible = true
	wall1.visible = false
	wall1.region_enabled = false
	pair(6, true)

# EnemyAimPoint (AIM-2, aux 0x82260368 via 0x821f8d20): own aim point P + (0, -32) every update.
func aim_point() -> Vector2:
	return position + Vector2(0.0, -32.0)

## The extra sweep rectangle and strong hit flag share one host latch.
func net_extra() -> Array:
	return [_sweep, net_part(spr2), origin_shift]

func net_apply_extra(a: Array) -> void:
	_sweep = bool(a[0])
	net_apply_part(spr2, a[1])
	origin_shift = a[2]
	_place_sprite()
	_place_cape()
	_cape_layers()
