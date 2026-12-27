# turnFloor (vtable 0x821e77a8, Init 0x823aaf48, Update 0x823ab2a0, Draw 0x823ab400, message 0x823ab500), docs/gimmicks/turnFloor.md. Exe 0.0.2.4, CONFIRMED unless tagged.
# A one-way plank (room-object kind 1) rect (x - 16, y) .. (x + 16, y + 8), floor on while not turning. set.dat p0 (f32) = delay in s when > 0, else 0.15.
# States: 0 load, 1 idle, 2 delay (a contact message 0x204 = someone stood on it since the last update starts it; leaving does not cancel),
# 3 turning (floor off, SE 0xf6 at the turn start, anim "woody0" = 50 ticks = 0.833 s; the floor returns when the anim ends). A player still on it re-arms it.
# Draw: p_yuka0 frame 0 (32 x 16, origin (-16, 0)) idle, woody0 while turning; depth 5065.536 (behind enemies and players). Not breakable (rule 9: no region at all).
# 0x204 senders (read 2026-11-15, STAGES.md "Room-object contact 0x204"): only standing local players (the player move step 0x82457b80), no enemy: StageMover._riding is FAITHFUL. Gaps: remote players (M5); the plank collides as the 8 px mover rect.
class_name GimmickTurnFloor extends StageMover
const DIR := "res://assets/gimmicks/yuka0"
const SE_TURN := 0xf6
const DEFAULT_DELAY := 0.15      # 0x821c448c
const STEPS := [0, 8, 7, 6, 5, 9, 4, 3, 2, 1, 0, 8, 0, 1]          # anim 0 "woody0" frames
const DURS := [4, 4, 4, 4, 4, 4, 4, 4, 4, 3, 2, 3, 3, 3]           # ticks per step, sum 50
const TURN_TICKS := 50.0

var delay := DEFAULT_DELAY       # +0xf4
var state := 1
var clock := 0.0                 # +0xe8
var turning := false             # +0xf8
var floor_on := true             # +0xfb
var harmful := false
var dead := false
var spr: AnimatedSprite2D = null
var frames: SpriteFrames = null

static func add_to(so: Node, o: Dictionary) -> GimmickTurnFloor:
	var f := GimmickTurnFloor.new()
	var d := GimmickPendulum._f32(o.params[0]) if o.params.size() > 0 else 0.0
	f.delay = d if d > 0.0 else DEFAULT_DELAY
	f.position = Vector2(int(o.x), int(o.y))
	f.w = 32.0
	f.h = 8.0
	f.solid = false   # one-way
	f.z_index = DrawOrder.layer_depth(3, 5065.536)   # 0x823ab3b8: layer 3, behind enemies / players
	f.build()
	so.add_child(f)
	if so.hit:
		so.hit.movers.append(f)
	so.movers.append(f)
	return f

func build() -> void:
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	frames = OpdLoader.load_object(DIR)
	spr = StepSprite.new()
	spr.sprite_frames = frames
	spr.material = OpdLoader.make_material(DIR)
	spr.centered = false
	spr.animation = &"a000"
	spr.speed_scale = 0.0
	add_child(spr)
	_show(0)

func _show(step: int) -> void:
	if spr == null:
		return
	spr.frame = step
	spr.position = frames.get_meta("offsets")[spr.animation][step]

func rect() -> Rect2:
	return Rect2(position.x - 16.0, position.y, 32.0, 8.0)

func active() -> bool:
	return floor_on and visible

func update(dt: float, players: Array) -> void:   # called by StageObjects each frame
	step_state(dt, not players.filter(_riding).is_empty())

func step_state(dt: float, contact: bool) -> void:   # 0x823ab2a0
	match state:
		1:
			if contact and delay > 0.0:
				clock = 0.0
				state = 2
		2:
			clock += dt
			if clock >= delay:
				clock = 0.0
				turning = true
				floor_on = false
				state = 3
				SePlayer.play(SE_TURN, position)
		3:
			clock += dt * 60.0   # anim ticks
			if clock >= TURN_TICKS:
				clock = 0.0
				turning = false
				floor_on = true
				state = 1
				_show(0)
			else:
				var t := clock
				for i in DURS.size():
					if t < DURS[i]:
						_show(i)
						break
					t -= DURS[i]
