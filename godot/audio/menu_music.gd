# Menu music manager of the book (exe state machine 0x82419970, select 0x82419f08, docs/menus/shared-widgets.md section 9; CONFIRMED unless tagged).
# `select(group)` per page: group 0 = BGM_002 (main menu, solo lobby), 1 = BGM_003 (online pages), 2 = BGM_004 (Help & Options outside a stage),
# 3 = BGM_007 (staff roll). The same cue as the current one is not restarted (the exe compares the {bank group, cue id} pair); a new one fades the old cue out over
# 1000 ms, waits until it is silent, then starts. `stop(ms)` = request 2 (stop with a fade of `ms`). One manager per book: SceneFlow owns it and screens reach it
# through `MenuMusic.active` (no manager = tests of single pages: nothing plays). The cue plays on a BgmPlayer (loop points of bgm.json).
class_name MenuMusic extends Node
const CUES := ["BGM_002", "BGM_003", "BGM_004", "BGM_007"]   # table 0x821d05e0 by group
const FADE_DEFAULT_MS := 1000
static var active: MenuMusic = null   # the book's manager (set by SceneFlow)
var group := -1            # +0x53c
var cue := ""              # current cue ("" = none)
var _pending := ""         # a cue waiting for the old one to go silent
var _player: BgmPlayer = null
var _fade_t := 0.0
var _fade_len := 0.0
var _fading := false
var _level_db := 0.0

func _enter_tree() -> void:
	active = self

func _exit_tree() -> void:
	if active == self:
		active = null

static func select_group(g: int) -> void:
	if active != null:
		active.select(g)

static func stop_all(ms: int) -> void:
	if active != null:
		active.stop(ms)

func select(g: int) -> void:
	var c: String = CUES[g]
	group = g
	if c == cue and (_player != null or _pending == c):
		return   # same pair: no restart
	cue = c
	_pending = c
	if _player != null and not _fading:
		_begin_fade(FADE_DEFAULT_MS)
	elif _player == null:
		_start_pending()

func stop(ms: int) -> void:
	cue = ""
	_pending = ""
	if _player != null:
		_begin_fade(ms)

# no cue is sounding (the exe's "slot 1 silent": the staff roll waits for it before it starts its list)
func silent() -> bool:
	return _player == null

func playing_cue() -> String:
	return cue if _player != null and not _fading else ""

func _begin_fade(ms: int) -> void:
	_fading = true
	_fade_t = 0.0
	_fade_len = float(ms) * 0.001
	_level_db = _player.volume_db

func _start_pending() -> void:
	if _pending == "":
		return
	_player = BgmPlayer.create("")
	add_child(_player)
	_player.play_named(_pending)
	_pending = ""
	if _player.stream == null:   # asset absent (--no-audio rebuild): silent, nothing to fade
		_player.queue_free()
		_player = null

func _process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	if not _fading or _player == null:
		return
	_fade_t += dt
	var f := clampf(_fade_t / maxf(_fade_len, 0.001), 0.0, 1.0)
	_player.volume_db = lerpf(_level_db, -80.0, f)
	if f >= 1.0:
		_player.stop()
		_player.queue_free()
		_player = null
		_fading = false
		_start_pending()
