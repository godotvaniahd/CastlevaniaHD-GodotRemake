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

## 1 = loops, 0 = plays once, whatever the frame table says: for sprites that share a table (FxSprite). -1 = the table's flag.
var own_loop := -1:
	set(v):
		own_loop = v
		_walk.own_loop = v

func _init() -> void:
	process_physics_priority = 1000
	_walk = PlayerBodyAnim.new(self)

## The anim start 0x8225cec0 with mode 2: `n` from its end down to its first frame. (The engine's own `play_backwards` does not work here: the step below only knows `backwards`.)
func play_from_end(n: StringName) -> void:
	stop()
	play(n)
	backwards = true
	_walk.to_end(n)

## The one-shot clip has run to its end. The clock ends one tick before the last picture is over (0x823d3330), so the engine's play() does not see a finished clip: the step starts it from
## the first picture.
var ended := false
var _ended_anim := &""
var _ended_frame := -1

# The current frame's duration and the anim's rate, looked up once per frame shown. Duration 0 = no short cut: the last frame (the native clock ends one tick
# before the total, inside it) or a last frame shorter than that tick.
var _cs: SpriteFrames = null
var _ca := &""
var _cf := -1
var _cd := 0.0
var _cr := 0.0
func _look_up(f: int) -> void:
	_cs = sprite_frames
	_ca = animation
	_cf = f
	_cd = 0.0
	if not _cs.has_animation(_ca):
		return
	var last := _cs.get_frame_count(_ca) - 1
	if f < last and _cs.get_frame_duration(_ca, last) >= 1.0:
		_cd = _cs.get_frame_duration(_ca, f)
		_cr = _cs.get_animation_speed(_ca)

func _physics_process(dt: float) -> void:
	if is_processing_internal():
		set_process_internal(false)   # a `play` since the last step switched the engine advance back on
	if not is_playing() or sprite_frames == null:
		return
	if ended:   # playing again after its end
		ended = false
		if animation == _ended_anim and frame == _ended_frame and not backwards:
			set_frame_and_progress(0, 0.0)
	var f0 := frame
	# The step stays inside the current frame (nearly always): the same arithmetic as the walk, without walking the frame list (M6/01: ~200 of these per stage).
	if f0 != _cf or animation != _ca or sprite_frames != _cs:
		_look_up(f0)
	if _cd > 0.0 and speed_scale > 0.0 and not backwards:
		var c := _cd * frame_progress + minf(dt, Player.DT_MAX) * _cr * speed_scale
		if c < _cd - PlayerBodyAnim.EPS:
			frame_progress = c / _cd
			_walk.completed = false
			return
	var p0 := frame_progress
	_walk.playing = true
	_walk.step(minf(dt, Player.DT_MAX))
	if not _walk.playing:   # a non-looping anim reached its end: the engine stopped on the last frame
		pause()
		ended = true
		_ended_anim = animation
		_ended_frame = frame
		animation_finished.emit()
	elif (frame > f0 or (frame == f0 and frame_progress > p0)) if backwards else (frame < f0 or (frame == f0 and frame_progress < p0)):   # the clock jumped against its direction
		animation_looped.emit()
