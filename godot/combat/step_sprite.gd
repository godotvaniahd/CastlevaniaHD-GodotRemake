class_name StepSprite extends AnimatedSprite2D
## An enemy / boss / shot AnimatedSprite2D that advances on the physics step instead of the engine's render-time advance (the exe moves every
## object once per game frame with one dt; see docs/ARCHITECTURE.md "Timing"). The engine `playing` flag stays the truth (`play`, `pause`,
## `stop`, `is_playing` work as on the plain node, so no call site changes); only its advance is replaced: after every `play` the engine
## would tick on the render delta, so the internal process is switched off here and the walk is `PlayerBodyAnim.step` with the clamped
## physics dt. Runs after all other physics nodes (priority), so the frame a logic step reads is the one it left. `animation_looped` /
## `animation_finished` are emitted from the walk, as the engine did.

var _walk: PlayerBodyAnim
## The part play mode +0x4c = 2 (0x823d3330, set by the anim start 0x8225cec0's last argument): the clock runs down; 1 (the default) runs up.
var backwards := false:
	set(v):
		backwards = v
		_walk.backwards = v

func _init() -> void:
	process_physics_priority = 1000
	_walk = PlayerBodyAnim.new(self)

func _physics_process(dt: float) -> void:
	set_process_internal(false)   # a `play` since the last step switched the engine advance back on
	if not is_playing() or sprite_frames == null:
		return
	var f0 := frame
	var p0 := frame_progress
	_walk.playing = true
	_walk.step(minf(dt, Player.DT_MAX))
	if not _walk.playing:   # a non-looping anim reached its end: the engine stopped on the last frame
		pause()
		animation_finished.emit()
	elif frame < f0 or (frame == f0 and frame_progress < p0):
		animation_looped.emit()
