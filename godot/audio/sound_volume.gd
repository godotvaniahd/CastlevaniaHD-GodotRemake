# Sound Settings volumes (save B+0x1c Music, B+0x1d SFX, B+0x1e Voices, 0..100; docs/menus/sound-settings.md). The exe sets an XACT category
# volume = clamp(v x 0.01, 0, 1) x 2.0 (0x823df8a0); our mix is the authored gain at the default 100, so the setting is applied relative
# to 100: 20 log10(v / 100) dB, silent at 0. Groups: 0 Music (every BGM cue), 1 SFX (se.json cues), 2 Voices (cues with `voice`).
## Category order confirmed by the PS3 sound menu and category table (docs/menus/sound-settings.md).
class_name SoundVolume
enum Group { MUSIC, SFX, VOICE }
const SILENT_DB := -80.0

static func level(g: int) -> int:
	var s: SaveData = SaveData._current
	if s == null:
		return 100
	return clampi(int(s.block[SaveData.O_VOLUMES + g]), 0, 100)

static func offset_db(g: int) -> float:
	var v := level(g)
	return SILENT_DB if v <= 0 else 20.0 * log(v / 100.0) / log(10.0)

## re-applies the music level to the playing BGM at once (the slider moves it live, 0x823f0158)
static func apply(tree: SceneTree) -> void:
	if tree == null:
		return
	for b in tree.get_nodes_in_group("bgm"):
		b.volume_db = b._level()
