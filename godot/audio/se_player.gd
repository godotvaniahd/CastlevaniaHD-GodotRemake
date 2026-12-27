# Sound effects by game sound id (docs/AUDIO.md "Sound effects in Godot").
# Data: res://assets/audio/se.json {ids: {"<id>": cue}, cues: {cue: {files, db}}} + res://assets/audio/se/*.ogg (tools/se2godot.mjs).
# The game plays sounds by id through 0x82250ad8(id, x, y) / 0x82599310(id, pos) -> name slot -> XACT cue; a cue with several
# waves picks one at random (XSB variation, AUDIO.md). Missing assets (--no-audio rebuild) = silent, no error.
# Level = XACT gain + Sound Settings + the XGS CameraMode distance curves; XACT cue / category instance limits are applied (AUDIO.md "Distance curves", "Instance limits").
class_name SePlayer
extends RefCounted

# Enemy hit handler 0x82246df0 -> effect table 0x821de560 {element mask, effect type, sound id}, first match wins (ENEMY_AI.md).
const HIT_TABLE := [[0x1000, "SE_HIT_DARK"], [0x800, "SE_HIT_LIGHT"], [0x400, "SE_HIT_ELECT"], [0x200, "SE_HIT_ICE"],
	[0x100, "SE_HIT_FLAME"], [0x20, "SE_HIT_SLASH"], [0x80, "SE_HIT_SPEAR"], [0x40, "SE_HIT_NN"]]
const HIT_DEFAULT := "SE_HIT_NL"   # id 0x2a, no element bit
const MAX_VOICES := 16
## 3D sound (exe 0x82591d70, called by the positional plays 0x825993a0 / 0x82599458; AUDIO.md "Distance curves"): distance d = |source - listener| with a per-mode
## depth z added (sqrt(dx^2 + dy^2 + z^2), z = 100 / 500 / 1000 / 2000 / 2000 for CameraMode 7..11, stack table at 0x82591df0..), capped at 100000 (0x82104568);
## the cue-instance variable of the current mode = d, the other four = 0 (0x821030c4); every sound with an RPC list carries all 5 curves, summed in dB.
const CAM_DEPTH := [100.0, 500.0, 1000.0, 2000.0, 2000.0]
const DIST_MAX := 100000.0
const VAR_MAX := 5000.0   # XGS variable max of CameraMode_01..05
const RPC_FLOOR_DB := -96.0
const CAM_MODE_INIT := 9   # sound init 0x825910d4 stores 9 (Big) before the first SetMode

# Soma voice variants: the DLL writes a variant number into the host (obj+0x320, Function_830AC380 / 830AC3D8) and the host plays the voice.
# Variant -> cue by the bank's cue names (1..6 attack ATK1..6, 7..10 hurt DAM1..4, 0xb / 0xc OUT1/2): CONFIRMED by each DLL's cue-name table (vt+0x450:
# dllSoma 0x83092b48, dllJonathan 0x83122b68; 2026-11-01, docs/characters/jonathan.md routines table).
# 0xd..0xf RECOVER / PROVOC / CONDITION (same tables); 0x1e..0x29 WAZA11..22 = Soma's bullet soul cast voices (vt+0x45c(3, soul), SomaSoulAttack.CAST_VOICE).
const VOICE_SOMA := {1: "VX_SOM_ATK1", 2: "VX_SOM_ATK2", 3: "VX_SOM_ATK3", 4: "VX_SOM_ATK4", 5: "VX_SOM_ATK5", 6: "VX_SOM_ATK6",
	7: "VX_SOM_DAM1", 8: "VX_SOM_DAM2", 9: "VX_SOM_DAM3", 10: "VX_SOM_DAM4"}
const VOICE_DEATH := ["VX_SOM_OUT1", "VX_SOM_OUT2"]
# Voice cue prefix per character key (CharacterDef.key). Alucard's DLL runs the same voice routines as Soma's (dllAlucard 0x8301d9e8 / 0x8301da40 =
# Soma 0x830ac380 / 0x830ac3d8; hurt 0x8301df78 = 0x830a8938: 7/8/9, 10, CONFIRMED), his bank VX_ALUCARD names the default costume cues VX_ALC_* (INFERRED: the
# colour banks VX_ALC1_..6_ are the costume variants).
# Jonathan: the DLL's cue-name table (vt+0x450, dllJonathan 0x83122b68, CONFIRMED) names VX_JON_ATK1..4 (5 / 6 empty), DAM1..4, OUT1/2 for variants 1..0xc.
# Charlotte: bank \data\sound\VX_CHARLOTTE (vt+0x448 0x831c1498), cue-name table vt+0x450 0x831b2bf0 (0x72 entries, CONFIRMED 2026-11-01): VX_CHA_ATK1..4 (5 / 6
# empty), DAM1..4, OUT1/2, RECOVER, PROVOC, CONDITION (characters/charlotte.md 9).
# Maria: bank \data\sound\VX_MARIA (DLC pack 12, vt+0x448 0x83491480), cue-name table vt+0x450 0x83482a08 (CONFIRMED 2026-11-01): VX_MAR_ATK1..4, DAM1..4,
# OUT1/2, RECOVER, PROVOC, CONDITION (characters/maria.md 9).
# Richter: bank \data\sound\VX_RICHTER (DLC pack 13, vt+0x448 0x83371660), cue-name table vt+0x450 0x83362ae0 (CONFIRMED 2026-11-01): VX_RIC_ATK1..4 (5 / 6 empty),
# DAM1..4, OUT1/2, RECOVER, PROVOC, CONDITION, FINISH1/2, WAZA01..14 (characters/richter.md 9).
# Julius: bank \data\sound\VX_JULIUS (DLC pack 11 = dlcpk/06, vt+0x448 0x832e1688), cue-name table vt+0x450 0x832d2b58 (CONFIRMED 2026-11-02): the Richter pattern with
# VX_JUL_ prefix plus ETC1..3 (0x46..0x48); his Omnia Vanitas Enter writes 0x48 = VX_JUL_ETC3 (characters/julius.md 9).
const VOICE_PREFIX := {"Soma": "VX_SOM_", "Alucard": "VX_ALC_", "Jonathan": "VX_JON_", "Charlotte": "VX_CHA_", "Yoko": "VX_YOK_", "Maria": "VX_MAR_", "Shanoa": "VX_SHA_", "Richter": "VX_RIC_", "Julius": "VX_JUL_"}
## Characters without a voice bank: the DLL's bank path vt+0x448 returns 0 and its cue-name table vt+0x450 is all 0 (dllFuma
## `0x83649da8` / table `0x836325f0`, 0x72 null entries; package 16 ships no VX file; characters/fuma.md 9). Every voice is silent.
const NO_VOICE := ["Fuma"]
## Characters whose DLL cue-name table is not the ATK / DAM / OUT pattern: variant -> cue, every other variant silent.
## Simon: bank \data\sound\VX_CIMON (DLC pack 15, vt+0x448 0x835b1358), table vt+0x450 0x835a2650 (0x72 entries, CONFIRMED 2026-11-01): only
## variants 6..0xb name a cue, all VX_CIM_DAM (the bank's VX_CIM_ATK is never named); 0xc (second death voice) is empty (characters/simon.md 9).
const VOICE_TABLE := {"Simon": {6: "VX_CIM_DAM", 7: "VX_CIM_DAM", 8: "VX_CIM_DAM", 9: "VX_CIM_DAM", 10: "VX_CIM_DAM", 0xb: "VX_CIM_DAM"}}
const VOICE_SUFFIX := {1: "ATK1", 2: "ATK2", 3: "ATK3", 4: "ATK4", 5: "ATK5", 6: "ATK6", 7: "DAM1", 8: "DAM2", 9: "DAM3", 10: "DAM4",
	0xd: "RECOVER", 0xe: "PROVOC", 0xf: "CONDITION", 0x10: "FINISH1", 0x11: "FINISH2", 0x1e: "WAZA11", 0x1f: "WAZA12", 0x20: "WAZA13", 0x21: "WAZA14", 0x22: "WAZA15",
	0x23: "WAZA16", 0x24: "WAZA17", 0x25: "WAZA18", 0x26: "WAZA19", 0x27: "WAZA20", 0x28: "WAZA21", 0x29: "WAZA22", 0x2a: "WAZA23", 0x2b: "WAZA24", 0x2c: "WAZA25", 0x2d: "WAZA26", 0x2e: "WAZA27", 0x2f: "WAZA28", 0x30: "WAZA29", 0x31: "WAZA30", 0x32: "WAZA31", 0x33: "WAZA32", 0x34: "WAZA33", 0x3c: "WAZA41", 0x46: "ETC1", 0x47: "ETC2", 0x48: "ETC3", 0x49: "ETC4", 0x4a: "ETC5", 0x4b: "ETC6", 0x50: "WARP1", 0x51: "WARP2",
	0x5d: "REVIV_FROM", 0x61: "REVIV_TO",   # Water of Life: the revived player, the one who used it (cue tables read from Jonathan / Richter / Julius)
	0x5e: "TEMP_01", 0x5f: "TEMP_02"}   # Astarte's charm: caught / released (cue tables of the male DLLs, entries 0x5e / 0x5f = <prefix>TEMP_01 / TEMP_02, read from Soma / Jonathan / Richter / Julius 2026-12-12; Simon: empty, in VOICE_TABLE)

static var _data: Dictionary = {}
static var _host: Node = null
static var played: Array = []      # last cues started (tests / debug), newest last
static var played_pos: Array = []  # their positions (null = non-positional), same order as played (tests)
static var enabled := true
static var _loops: Array = []   # looping players handed out by play_loop_cue (stop_loops cuts the ones still alive)
## [0x8291cb80]: the XACT variable index 7..11 (CameraMode_01_Small .. CmaeraMode_05_All) picked by the camera zoom at every SetMode (0x82598bb8)
static var cam_mode := CAM_MODE_INIT
## [0x82930b14]: the listener = the camera's view centre (0x82596e30), world px
static var listener := Vector2.ZERO
## live instances for the XACT cue / category instance limits: {node, cue, cat, pri, seq}
static var _active: Array = []
static var _seq := 0

## 0x82598bb8(zoom): zoom >= 3 -> 7 Small, >= 2 -> 8 Normal, >= 1 -> 9 Big, < 1 -> 10 Huge, or 11 All when options +0x1037 (= save B+0x1f, Play All SFX) is set
static func mode_for_zoom(zoom: float, play_all: bool) -> int:
	if zoom >= 3.0:
		return 7
	if zoom >= 2.0:
		return 8
	if zoom >= 1.0:
		return 9
	return 11 if play_all else 10

## PlayerCamera SetMode hook (the exe calls 0x82598bb8 with the target zoom of every SetMode)
static func set_camera_zoom(zoom: float) -> void:
	var s: SaveData = SaveData._current
	cam_mode = mode_for_zoom(zoom, s != null and int(s.block[SaveData.O_VOLUMES + 3]) != 0)

## one XGS RPC curve at x (linear between points, flat outside: XACT clamps to the end points)
static func curve_db(i: int, x: float) -> float:
	var cv: Array = _load().get("curves", [])
	if i >= cv.size() or (cv[i] as Array).is_empty():
		return 0.0
	var pts: Array = cv[i]
	if x <= float(pts[0][0]):
		return float(pts[0][1])
	for k in range(1, pts.size()):
		var a: Array = pts[k - 1]
		var b: Array = pts[k]
		if x < float(b[0]):
			return lerpf(float(a[1]), float(b[1]), (x - float(a[0])) / (float(b[0]) - float(a[0])))
	return float(pts[-1][1])

## sum of the 5 CameraMode curves for a sound with an RPC list; pos null = no 3D call, every variable stays at its init 0
static func rpc_db(pos = null) -> float:
	var d := 0.0
	if pos is Vector2:
		var z: float = CAM_DEPTH[clampi(cam_mode - 7, 0, 4)]
		d = minf(sqrt((pos - listener).length_squared() + z * z), DIST_MAX)
	var db := 0.0
	for i in 5:
		db += curve_db(i, clampf(d, 0.0, VAR_MAX) if pos is Vector2 and i == cam_mode - 7 else 0.0)
	return maxf(db, RPC_FLOOR_DB)

## final level of a cue in dB: XACT gain (cue volume + category chain) + Sound Settings slider + the distance curves
static func level_db(cue_name: String, pos = null) -> float:
	var c: Dictionary = _load()["cues"].get(cue_name, {})
	var db := float(c.get("db", 0.0)) + SoundVolume.offset_db(SoundVolume.Group.VOICE if c.get("voice", false) else SoundVolume.Group.SFX)
	if c.get("rpc", false):
		db += rpc_db(pos)
	return db

static func _live(e: Dictionary) -> bool:
	return is_instance_valid(e.node) and not e.node.is_queued_for_deletion() and not e.get("dying", false)

## XACT instance limits (AUDIO.md "Instance limits"): the complex cue's own limit (lim, behaviour beh) and its sound category's limit (se.json cats).
## Behaviour 0 = fail to play, 4 = replace the lowest-priority instance (priority byte: 0 highest; ties -> the oldest), the replaced one fades out over the
## cue's / category's fade-out ms and the new one fades in over the fade-in ms. Returns the fade-in seconds (0 = none) or -1.0 when the play fails.
static func _admit(cue_name: String, c: Dictionary) -> float:
	_active = _active.filter(func(e) -> bool: return _live(e))
	var pri := int(c.get("pri", 0))
	var fade_in := 0.0
	var lim := int(c.get("lim", 255))
	if lim < 255:
		var r := _limit(_active.filter(func(e) -> bool: return e.cue == cue_name), lim, int(c.get("beh", 0)), pri, float(c.get("fo", 0)))
		if r < 0.0:
			return -1.0
		if r > 0.0:
			fade_in = float(c.get("fi", 0)) * 0.001
	var cat := int(c.get("cat", -1))
	var k: Dictionary = _load().get("cats", {}).get(str(cat), {})
	if not k.is_empty():
		var r2 := _limit(_active.filter(func(e) -> bool: return e.cat == cat), int(k.lim), int(k.beh), pri, float(k.fo))
		if r2 < 0.0:
			return -1.0
		if r2 > 0.0:
			fade_in = maxf(fade_in, float(k.fi) * 0.001)
	return fade_in

## -1 = fail, 0 = room left, 1 = an instance was replaced
static func _limit(group: Array, lim: int, beh: int, pri: int, fade_out_ms: float) -> float:
	if group.size() < lim:
		return 0.0
	if beh == 0:
		return -1.0
	var victim = null
	for e in group:   # lowest priority = highest byte; ties -> the oldest
		if victim == null or e.pri > victim.pri or (e.pri == victim.pri and e.seq < victim.seq):
			victim = e
	if victim.pri < pri:
		return -1.0   # every live instance outranks the new one
	_fade_out(victim, fade_out_ms * 0.001)
	return 1.0

static func _fade_out(e: Dictionary, sec: float) -> void:
	e["dying"] = true
	var n: Node = e.node
	if sec <= 0.0 or not n.is_inside_tree():
		n.queue_free()
		return
	var tw := n.create_tween()
	tw.tween_property(n, "volume_db", -80.0, sec)
	tw.tween_callback(n.queue_free)

static func _track(n: Node, cue_name: String, c: Dictionary, db: float, fade_in: float) -> void:
	_seq += 1
	var group: int = SoundVolume.Group.VOICE if c.get("voice", false) else SoundVolume.Group.SFX
	var entry: Dictionary = {"node": n, "cue": cue_name, "cat": int(c.get("cat", -1)), "pri": int(c.get("pri", 0)), "seq": _seq,
		"group": group, "base_db": db - SoundVolume.offset_db(group), "progress": 1.0}
	_active.append(entry)
	if fade_in > 0.0:
		_set_fade_progress(0.0, entry)
		n.create_tween().tween_method(_set_fade_progress.bind(entry), 0.0, 1.0, fade_in)

## Keep the authored and distance gains while the slider changes the fade target.
static func _set_fade_progress(progress: float, entry: Dictionary) -> void:
	if not _live(entry):
		return
	entry.progress = progress
	var target: float = entry.base_db + SoundVolume.offset_db(entry.group)
	entry.node.volume_db = lerpf(SoundVolume.SILENT_DB, target, progress)

## A held sound follows its owner: place and distance level (0x82591d70, called once a second by the Medusa Head 0x822d8700, the boss chest 0x823a8f78 and
## Soma's vacuum 0x8252cc90). `h` may be freed or null.
static func move_loop(h: Variant, cue_name: String, pos: Vector2) -> void:
	if h == null or not is_instance_valid(h):
		return
	h.global_position = pos
	for entry: Dictionary in _active:
		if entry.node == h:
			entry.base_db = level_db(cue_name, pos) - SoundVolume.offset_db(entry.group)
			_set_fade_progress(entry.progress, entry)

## Apply a category change to running one-shots and loops without restarting them.
static func apply_volume(group: int) -> void:
	for entry: Dictionary in _active:
		if entry.group == group:
			_set_fade_progress(entry.progress, entry)

## live instances of a cue (tests)
static func active_count(cue_name: String) -> int:
	return _active.filter(func(e) -> bool: return _live(e) and e.cue == cue_name).size()

## 2D player at a world position: our levels already hold the exe's distance curves, so Godot's own falloff is off (attenuation exponent 0 = flat inside
## max_distance); Godot still pans by screen position (the exe pans by direction, scaled by d / 250 / 1250 / 2000 near the centre: not modelled).
static func _player_2d(pos: Vector2) -> AudioStreamPlayer2D:
	var p2 := AudioStreamPlayer2D.new()
	p2.position = pos
	p2.max_distance = DIST_MAX
	p2.attenuation = 0.0
	return p2

static func _load() -> Dictionary:
	if _data.is_empty():
		var p := "res://assets/audio/se.json"
		if FileAccess.file_exists(p):
			var d = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				_data = d
		if _data.is_empty():
			_data = {"ids": {}, "cues": {}}
	return _data

static func cue(id: int) -> String:
	return String(_load()["ids"].get(str(id), ""))

static func hit_cue(flags: int) -> String:
	for e in HIT_TABLE:
		if flags & int(e[0]):
			return e[1]
	return HIT_DEFAULT

# Hurt voice variant (0x830a8938): hit type 1..4 -> random 7/8/9, 5..10 -> 10, others none (0).
static func hurt_variant(hit_type: int) -> int:
	if hit_type >= 1 and hit_type <= 4:
		return 7 + randi() % 3
	return 10 if hit_type >= 5 and hit_type <= 10 else 0

# Plays a voice by variant number (VOICE_SUFFIX under the character's prefix) or by cue name; 0 / unmapped = silent.
# who: the Player (its def.key picks the bank; null = Soma).
static func voice(variant, pos = null, who = null) -> void:
	var c: String = variant if variant is String else voice_cue(int(variant), who)
	play_cue(c, pos)
	if c != "" and who is Node and who.has_signal("sound_made"):   # a Player (the class name would make player.gd and this file depend on each other)
		who.emit_signal("sound_made", c, Vector2.ZERO)

## CharacterDef.key of a def (test stubs may pass a Dictionary).
static func _key(d) -> String:
	return String(d.get("key", "Soma")) if d is Dictionary else String(d.key)

static func voice_prefix(who) -> String:
	var d = who.get("def") if who != null else null
	return VOICE_PREFIX.get(_key(d) if d != null else "Soma", "VX_SOM_")

static func voice_cue(variant: int, who = null) -> String:
	var d = who.get("def") if who != null else null
	if d != null and VOICE_TABLE.has(_key(d)):
		return VOICE_TABLE[_key(d)].get(variant, "")
	if not VOICE_SUFFIX.has(variant):
		return ""
	if d != null and _key(d) in NO_VOICE:
		return ""
	return voice_prefix(who) + VOICE_SUFFIX[variant]

# Art voices: the DLL art Enters write a variant from their own slot vt+0x45c (Richter Tackle 0x1e, Jonathan Uppercut 0x23 / Danger Knee 0x24 / Guard 0x25, Julius 0x48); VOICE_SUFFIX maps the variant (docs/attacks/art/*.md).
static func death_cue(who = null) -> String:
	var d = who.get("def") if who != null else null
	if d != null and _key(d) in NO_VOICE:
		return ""
	var v := 1 + randi() % 2
	if d != null and VOICE_TABLE.has(_key(d)):
		return VOICE_TABLE[_key(d)].get(0xa + v, "")
	return voice_prefix(who) + "OUT" + str(v)

# one random variation of a cue (null when absent)
static func stream(cue_name: String) -> AudioStream:
	var c: Dictionary = _load()["cues"].get(cue_name, {})
	var files: Array = c.get("files", [])
	if files.is_empty():
		return null
	var p := "res://assets/audio/se/%s" % files[randi() % files.size()]
	return load(p) as AudioStream if ResourceLoader.exists(p) else null

# ---- enemy sounds online (docs/NETCODE.md "Enemy sounds"): the host runs every enemy, its NetSession passes on what they play (`relay`).
# enemy_scope > 0: an enemy thinks or takes a hit. A shot runs on its own and calls enemy_play / enemy_loop with itself.
static var relay := Callable()        # host: (cue, position or null, null or the owner of a loop, the loop's player) -> void
static var enemy_scope := 0
static var recent: Array = []         # [cue, position, msec, relayed] of the last SAME_MS: a guest builds shots and replays deaths itself, those must not sound twice
const SAME_MS := 200
const SAME_PX := 96.0

static func enemy_play(node: Node, id: int, pos = null) -> void:
	enemy_play_cue(node, cue(id), pos)

static func enemy_play_cue(node: Node, cue_name: String, pos = null) -> void:
	var mine := _of_enemy(node)
	enemy_scope += 1 if mine else 0
	play_cue(cue_name, pos)
	enemy_scope -= 1 if mine else 0

static func enemy_loop(node: Node, id: int, pos = null) -> AudioStreamPlayer2D:
	return enemy_loop_cue(node, cue(id), pos)

## flat: heard here without a point (0x82599468); the guests' message still carries the point (its loop message has no other form).
static func enemy_loop_cue(node: Node, cue_name: String, pos = null, flat := false) -> AudioStreamPlayer2D:
	var h := play_loop_cue(cue_name, null if flat else pos)
	if relay.is_valid() and _of_enemy(node):
		relay.call(cue_name, pos, node, h)
	return h

static func _of_enemy(node: Node) -> bool:   # not an attack or a union that every console runs itself
	return relay.is_valid() and not AttackReplay.in_replay(node) and not node.has_meta(NetVisuals.LOCAL) and not ("boss" in node and node.boss is Player)

## A guest plays a cue the host sent, unless it has just played it itself. Returns whether it was played.
static func play_relayed(cue_name: String, pos: Variant) -> bool:
	if _same_recent(cue_name, pos, false):
		return false
	recent.append([cue_name, pos, Time.get_ticks_msec(), true])
	_start(cue_name, pos)
	return true

static func _same_recent(cue_name: String, pos: Variant, relayed: bool) -> bool:
	var now := Time.get_ticks_msec()
	recent = recent.filter(func(e: Array) -> bool: return now - int(e[2]) <= SAME_MS)
	return recent.any(func(e: Array) -> bool:
		return e[0] == cue_name and e[3] == relayed and (not e[1] is Vector2 or not pos is Vector2 or (e[1] as Vector2).distance_to(pos) <= SAME_PX))

static func play(id: int, pos = null) -> void:
	play_cue(cue(id), pos)

# pos: Vector2 world position (positional 2D player) or null (non-positional)
static func play_cue(cue_name: String, pos = null) -> void:
	if cue_name == "":
		return
	if enemy_scope > 0 and relay.is_valid():
		relay.call(cue_name, pos, null, null)
	else:
		if _same_recent(cue_name, pos, true):
			return
		recent.append([cue_name, pos, Time.get_ticks_msec(), false])
	_start(cue_name, pos)

static func _start(cue_name: String, pos: Variant) -> void:
	played.append(cue_name)
	played_pos.append(pos)
	if played.size() > 64:
		played.pop_front()
	while played_pos.size() > played.size():   # tests clear `played` alone; keep the two aligned at the newest end
		played_pos.pop_front()
	if not enabled:
		return
	var s := stream(cue_name)
	var host := _get_host()
	if s == null or host == null or host.get_child_count() >= MAX_VOICES:
		return
	var c: Dictionary = _load()["cues"][cue_name]
	var fade_in := _admit(cue_name, c)
	if fade_in < 0.0:
		return
	var db := level_db(cue_name, pos)   # XACT gain + Sound Settings + distance curves
	var pl: Node
	if pos is Vector2:
		pl = _player_2d(pos)
	else:
		pl = AudioStreamPlayer.new()
	pl.stream = s
	pl.volume_db = db
	host.add_child(pl)
	pl.finished.connect(pl.queue_free)
	_track(pl, cue_name, c, db, fade_in)
	pl.play()

# Looping play (x1dr00.md fix list pass 7 item 1: SE_GM_HIBASIRA_FIRE, SE_SW_BIBLE, the other looping cues): returns the player (the handle) or null.
# The wave's loop point comes from se.json cue.loops [[rate, oggLoopStart]] per wave (tools/se2godot.mjs): ogg.loop = true, loop_offset = oggLoopStart / rate.
# A cue without a loop point still plays through once (the handle is returned, no loop).
static func play_loop(id: int, pos = null) -> AudioStreamPlayer2D:
	return play_loop_cue(cue(id), pos)

## Loops `ogg` from `start` (samples) to the end of its samples. tools/convert_audio.mjs pads every ogg with 2048 samples: looping at the end of the file leaves
## a silence there. Godot has no loop end, but a beat count + bpm end the loop at an exact time (one beat = the whole stream; tests/audio/loop_seam_test).
const OGG_PAD := 2048.0
static func set_loop(ogg: AudioStreamOggVorbis, start: float, rate: float) -> void:
	ogg.loop = true
	ogg.loop_offset = start / rate
	var end := ogg.get_length() - OGG_PAD / rate
	if end > ogg.loop_offset:
		ogg.beat_count = 1
		ogg.bpm = 60.0 / end

## A looping copy of a cue's stream for a player the caller owns (its playback_type must be PLAYBACK_TYPE_STREAM), or null without audio.
static func loop_stream(cue_name: String) -> AudioStream:
	var s := stream(cue_name)
	var loops: Array = _load()["cues"].get(cue_name, {}).get("loops", [])
	if s is AudioStreamOggVorbis:
		s = s.duplicate()
		if not loops.is_empty():
			set_loop(s, float(loops[0][1]), float(loops[0][0]))
	return s

static func play_loop_cue(cue_name: String, pos = null) -> AudioStreamPlayer2D:
	if cue_name == "":
		return null
	played.append(cue_name)
	if played.size() > 64:
		played.pop_front()
	var c: Dictionary = _load()["cues"].get(cue_name, {})
	var files: Array = c.get("files", [])
	if not enabled or files.is_empty():
		return null
	var host := _get_host()
	if host == null or host.get_child_count() >= MAX_VOICES:
		return null
	var fade_in := _admit(cue_name, c)
	if fade_in < 0.0:
		return null
	var i := randi() % files.size()
	var p := "res://assets/audio/se/%s" % files[i]
	var s := load(p) as AudioStream if ResourceLoader.exists(p) else null
	if s == null:
		return null
	var loops: Array = c.get("loops", [])
	if i < loops.size() and s is AudioStreamOggVorbis:
		s = (s as AudioStreamOggVorbis).duplicate()
		set_loop(s, float(loops[i][1]), float(loops[i][0]))
	var p2 := _player_2d(pos if pos is Vector2 else Vector2.ZERO)
	p2.stream = s
	if s is AudioStreamOggVorbis and (s as AudioStreamOggVorbis).loop:
		p2.playback_type = AudioServer.PLAYBACK_TYPE_STREAM   # web "Sample" playback ignores loop_offset (BgmPlayer.create)
	if not pos is Vector2:
		p2.panning_strength = 0.0
	p2.volume_db = level_db(cue_name, pos)
	host.add_child(p2)
	p2.finished.connect(p2.queue_free)   # a cue without a loop point ends by itself and gives its voice back
	_track(p2, cue_name, c, p2.volume_db, fade_in)
	p2.play()
	_loops = _loops.filter(func(h) -> bool: return is_instance_valid(h))
	_loops.append(p2)
	return p2

## Stage teardown (main.gd): cut every looping SE still playing. The players live under the root host, so an owner freed with its stage
## (Bible, Gergoth beam, boulder: no _exit_tree stop) would leave its loop playing on the title and holding one of the MAX_VOICES slots.
static func stop_loops() -> void:
	for h in _loops:
		stop(h)
	_loops.clear()

static func stop(handle) -> void:
	if handle != null and is_instance_valid(handle):
		handle.stop()
		handle.queue_free()

static func _get_host() -> Node:
	if is_instance_valid(_host):
		return _host if _host.is_inside_tree() else null   # deferred add pending (first frame)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	_host = Node2D.new()
	_host.name = "SePlayer"
	GameView.host(tree).add_child.call_deferred(_host)   # in the game's own viewport: its camera pans the 2D players
	return null
