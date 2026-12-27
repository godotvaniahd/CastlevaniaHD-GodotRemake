# Stage -> BGM cue (default.xex stage table, docs/AUDIO.md "Stage BGM"): res://assets/stage_bgm.json {"00_00": {bgm, boss}}.
# Loop points: res://assets/audio/bgm.json {cue: {rate, loopStart}} (samples on the OGG timeline; the OGG ends at the loop end).
class_name StageBgm
extends RefCounted

static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}

# cue name for a stage id like "00_00"; boss = the boss-fight cue. "" if unknown.
static func cue(stage_id: String, boss := false) -> String:
	var e: Dictionary = _json("res://assets/stage_bgm.json").get(stage_id, {})
	return String(e.get("boss" if boss else "bgm", ""))

# cue for a sound-manager slot sel (0x82599f08): -1 stage, 0 boss, 1 extra (stage record +0x78, 00_08 BGM_3_B3; "" -> the boss cue, AUDIO.md).
# Stage start (0x82593438, MN-sound-settings-7): a non-zero Music Settings slot of the chapter replaces the record's cue (slot 0 stage, 1 boss,
# 2 extra), then the extra falls back to the boss cue when empty. Online, the host selects the chapter and each console reads its own music slots. A hash that is not
# in the music list keeps the record's cue (INFERRED: the page's validation never leaves one).
static func cue_slot(stage_id: String, sel: int) -> String:
	var stage := record_cue(stage_id, 0)
	var boss := record_cue(stage_id, 1)
	var extra := record_cue(stage_id, 2)
	var ch := chapter_of(stage_id)
	if ch >= 1 and ch <= 32:
		var s := SaveData.current()
		stage = _override(s.bgm_slot(ch, 0), stage)
		boss = _override(s.bgm_slot(ch, 1), boss)
		extra = _override(s.bgm_slot(ch, 2), extra)
	if sel < 0:
		return stage
	if sel == 1 and extra != "":
		return extra
	return boss

static func _override(h: int, own: String) -> String:
	if h == 0:
		return own
	var c := MusicList.cue_of(h)
	return c if c != "" else own

# the stage record's own cue for a Music Settings slot: 0 bgm, 1 bossBgm, 2 the third string ("" when empty)
static func record_cue(stage_id: String, slot: int) -> String:
	var e: Dictionary = _json("res://assets/stage_bgm.json").get(stage_id, {})
	return String(e.get(["bgm", "boss", "extra"][clampi(slot, 0, 2)], ""))

# chapter number of a stage id (LevelRegistry), 0 when none
static func chapter_of(stage_id: String) -> int:
	if stage_id == "":
		return 0
	for d in LevelRegistry.all():
		if d.stage_id == stage_id:
			return d.number
	return 0

# boss-room marker point on the stage's 512 x 400 lobby map picture = stage record u32 words 2 / 3 (stages/00_00.md step 11); Vector2.INF when absent.
static func marker(stage_id: String) -> Vector2:
	var m = _json("res://assets/stage_bgm.json").get(stage_id, {}).get("marker", null)
	if m is Array and m.size() == 2:
		return Vector2(float(m[0]), float(m[1]))
	return Vector2.INF

# looping stream for a cue, or null when the audio asset is absent (--no-audio rebuild)
static func stream(cue_name: String) -> AudioStreamOggVorbis:
	var p := "res://assets/audio/%s.ogg" % cue_name
	if cue_name == "" or not ResourceLoader.exists(p):
		return null
	var ogg := load(p) as AudioStreamOggVorbis
	var lp: Dictionary = _json("res://assets/audio/bgm.json").get(cue_name, {})
	ogg.loop = lp.is_empty() or lp.has("loopStart")   # BGM_005..012 (jingles, staff roll) play once: loop count 0 (AUDIO.md "Which cues loop")
	if ogg.loop:
		SePlayer.set_loop(ogg, float(lp.get("loopStart", 0)), float(lp.get("rate", 48000)))
	return ogg

# final XACT gain of a music cue in dB (cue volume + Stage_BGM / Music category chain, docs/AUDIO.md); a cue without an entry: the category only (-3)
static func gain_db(cue_name: String) -> float:
	return float(_json("res://assets/audio/bgm.json").get(cue_name, {}).get("db", -3.0))
