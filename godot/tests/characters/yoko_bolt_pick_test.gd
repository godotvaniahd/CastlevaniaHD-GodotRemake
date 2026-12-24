# Headless test: godot --headless --path godot --script res://tests/characters/yoko_bolt_pick_test.gd
# HL-T1 Holy Lightning's target (docs/attacks/spell/holy-lightning.md "Target pick"; exe 0x82543ea8 / 0x82544108 / 0x82533fa0 / 0x825455f0): 16 px circles against the nearest
# point of each hurt box, first region of a circle only, launch room, a breakable enemy shot stands for the enemy that fired it, aim point, first steered update.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const AT := Vector2(800, 400)

class Foe extends Node2D:
	var removed := false
	var hp := 10.0
	var half := Vector2(4, 4)
	var off := Vector2.ZERO
	func _init(at: Vector2, w := 8.0) -> void:
		position = at
		half.x = w * 0.5
	func hurt_boxes() -> Array: return [Rect2(position + off - half, half * 2.0)]

class Shell extends Node2D:
	var dead := false
	var harmful := true
	func hurt_rect() -> Rect2: return Rect2(position - Vector2(4, 4), Vector2(8, 8))
	func take_player_hit(_p: float, _f: int, _at: Vector2, _k: bool) -> void: pass

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

# Rooms: 1 left of x 816, 2 from there on, each in the other's .hit2 list.
func _rooms() -> StageHit:
	var h := StageHit.new()
	h.w = 100; h.h = 60
	h.data.resize(h.w * h.h * 2)
	for ty in h.h:
		for tx in h.w:
			h.data[(ty * h.w + tx) * 2] = 1 if tx < 51 else 2
	h.hit2 = {1: [2], 2: [1]}
	return h

func _bolt(foes: Array, hit: StageHit = null, launch := -1, at := AT) -> YokoShot:
	var b := YokoShot.new()
	b.setup_spirit(2, 1, 5.0, at, 2, 0)
	b.targets_fn = func() -> Array: return foes
	b.stage_hit = hit
	root.add_child(b)
	b.set_physics_process(false)
	b.position = at
	b.visible = true
	b.state = 2
	b.t = 0.25
	b.room0 = launch
	b.launch_room = launch
	return b

func _picked(foes: Array, hit: StageHit = null, launch := -1, at := AT, shells: Array = []) -> Node2D:
	for f in foes:
		if f.get_parent() == null: root.add_child(f)
	var b := _bolt(foes, hit, launch, at)
	if "shots_fn" in b: b.shots_fn = func() -> Array: return shells
	for i in 3: b._physics_process(DT)
	var r: Node2D = b.target
	b.queue_free()
	return r

func _run() -> void:
	await physics_frame
	var big := Foe.new(AT + Vector2(280, 0), 60.0)
	th.check_eq("a 60 px box centred 280 px away (edge 250) is picked", _picked([big]), big)
	big.position = AT + Vector2(290, 0)
	th.check_eq("... centred at 290 (edge 260) it is not", _picked([big]), null)
	var a := Foe.new(AT + Vector2(34, 0))   # edge 30
	var b := Foe.new(AT + Vector2(-21, 0))   # edge 17
	th.check_eq("edges 30 and 17 meet the same circle (k = 2): the first of the list", _picked([a, b]), a)
	b.position = AT + Vector2(-19, 0)   # edge 15
	th.check_eq("edge 15 meets circle 1 alone", _picked([a, b]), b)
	# rooms
	var hit := _rooms()
	var e2 := Foe.new(Vector2(844, 400))
	var e1 := Foe.new(Vector2(700, 400))
	th.check_eq("launched in room 1: the farther enemy of room 1, not the near one of room 2", _picked([e2, e1], hit, 1), e1)
	th.check_eq("only an enemy of the other room: none", _picked([e2], hit, 1), null)
	e2.position.x = 860.0
	th.check_eq("the bolt has crossed into room 2: its enemy is every circle's first candidate and hides the one of the launch room", _picked([e2, e1], hit, 1, Vector2(824, 400)), null)
	# a breakable shot of an enemy that is itself out of reach
	var so := StageObjects.new()
	var shooter := Foe.new(AT + Vector2(600, 0))
	root.add_child(shooter)
	var shell := Shell.new()
	shell.position = AT + Vector2(50, 0)
	root.add_child(shell)
	so.track_shot(shell, shooter)
	th.check_eq("a breakable enemy shot is the nearest region: the enemy that fired it", _picked([big], null, -1, AT, [shell]), shooter)
	shell.dead = true
	th.check_eq("... a broken one is no region", _picked([big], null, -1, AT, [shell]), null)
	so.free()
	# aim point: x of the position, y of the box
	var o := Foe.new(AT + Vector2(100, 0))
	o.off = Vector2(20, -10)
	var ba := _bolt([o])
	th.check_eq("aim point = position x, box centre y", ba._target_point(o), Vector2(900, 390))
	ba.free()
	# timing and strength: heading 30 deg, a target always level with the bolt
	var f := Foe.new(AT)
	root.add_child(f)
	var bt := _bolt([f])
	bt.t = 0.2 - 2.5 * DT
	bt.theta = deg_to_rad(30.0)
	var heads: Array = []
	for i in 5:
		f.position = bt.position + Vector2(150, 0)
		bt._physics_process(DT)
		heads.append(snappedf(rad_to_deg(bt.theta), 0.1))
	th.check_eq("t passes 0.2 s on update 3 (N): 30 deg up to N + 1, 27.1 deg after N + 2", heads, [30.0, 30.0, 30.0, 30.0, 27.1])
	f.hp = 0.0
	var before: float = bt.theta
	for i in 3:
		bt._physics_process(DT)
	th.check("a target that dies in flight is still followed", bt.theta < before, "%.3f -> %.3f" % [before, bt.theta])
	bt.queue_free()
	th.check_eq("a dying enemy is not picked", _picked([f]), null)
	th.finish()
