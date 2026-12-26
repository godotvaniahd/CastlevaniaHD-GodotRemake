# Stage-side menu controller (child of the stage, solo): Start opens the PauseMenu, Back the PhraseWheel, both only while the local
# player's menu mode is 0 (the menu cannot open while it is non-zero, 0x82448160). Also the solo give-up combo (0x8247c050):
# buttons 7, 8, 13-16 = LB, RB, A, B, X, Y held together for 1.0 s set the time penalty to the full limit, so the run fails at once.
# (Button names CONFIRMED by the controller map, M3/00 Q35; keyboard / pad actions below are ours.) The stage keeps running throughout.
class_name StageMenu extends Node
signal exit_requested        # pause Exit Game confirmed: stage result -3 (no Results, no records, no save), back to the title
const COMBO_ACTIONS := ["backdash", "guardian", "jump", "soul", "attack", "attack2"]   # LB RB A B X Y
const COMBO_TIME := 1.0
var player: Node2D = null
var hud: Hud = null
var pause: PauseMenu = null
var wheel: PhraseWheel = null
var combo_t := 0.0
var gave_up := false
var pen_broken := false   # A late row was chosen during this stage.
var multiplayer_pen := false
var ended := false        # the stage result is set: a pause opened from now on closes itself (0x825ab6a8)

func setup(p: Node2D, h: Hud, network_members: int = 1) -> void:
	player = p
	hud = h
	# Snapshot once at stage creation, even if a member leaves before the next pause.
	multiplayer_pen = network_members > 1

func open_pause() -> PauseMenu:
	if GameInput.menu_mode != 0:
		return null
	if SkeletonForm.is_skeleton(player):   # a skeleton cannot open the menu (COOP.md "Skeleton moves", M5/09)
		return null
	pause = PauseMenu.new()
	pause.multiplayer_pen = multiplayer_pen
	pause.pen_broken = pen_broken
	pause.stage_over = ended
	pause.late_row_chosen.connect(func(): pen_broken = true)
	pause.exit_game.connect(func(): exit_requested.emit())
	add_child(pause)
	return pause

# the stage result is set (0x82479998 state 10 clears the play phase flag): the pause closes itself (0x825ab6a8)
func stage_ended() -> void:
	ended = true
	if pause != null and is_instance_valid(pause) and pause.state != PauseMenu.State.CLOSING:
		pause.close()

func open_phrases() -> PhraseWheel:
	if GameInput.menu_mode != 0:
		return null
	wheel = PhraseWheel.new()
	wheel.chosen.connect(say)
	add_child(wheel)
	return wheel

# event 0x113: text in the player's speech bubble + the voice clip
func say(i: int) -> void:
	if player != null and player.is_inside_tree():
		PhraseBubble.show_for(player, PhraseWheel.TEXTS[i])
	SePlayer.play_cue(PhraseWheel.voice_cue(i), player.position if player != null else null)
	if player is Player:
		player.phrase_said.emit(i)

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"):
		if open_pause() != null:
			get_viewport().set_input_as_handled()
	elif e.is_action_pressed("phrases"):
		if open_phrases() != null:
			get_viewport().set_input_as_handled()

func combo_held() -> bool:
	for a in COMBO_ACTIONS:
		if not Input.is_action_pressed(a):
			return false
	return true

func _process(dt: float) -> void:
	step_combo(dt, combo_held())

func step_combo(dt: float, held: bool) -> void:
	if gave_up:
		return
	combo_t = combo_t + dt if held else 0.0
	if combo_t >= COMBO_TIME and hud != null:
		gave_up = true
		hud.penalty_true = hud.time_limit
