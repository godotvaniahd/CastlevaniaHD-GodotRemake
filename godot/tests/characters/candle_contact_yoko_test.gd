# Headless test: godot --headless --path godot --script res://tests/characters/candle_contact_yoko_test.gd
# CC-YO-1 / CC-YO-2 (docs/characters/yoko.md): Blue Splash bounces off the candle it breaks; Holy Flames do nothing; a Holy Lightning bolt flies on.
extends SceneTree
var th := TestHarness.new(self)

class FakeCandle extends Node2D:
	var broken := false
	func hurt_rect() -> Rect2: return Rect2(100, 100, 16, 32)
	func take_hit(_p: float, _by) -> void: broken = true

## The same target can expose a body or a guard, or be placed in the breakable shot list.
class ContactTarget extends Node2D:
	var removed: bool = false
	var hp: float = 100.0
	var guarded: bool = false
	var hits: int = 0
	func hurt_rect() -> Rect2: return Rect2(80, 80, 80, 80)
	func hurt_boxes() -> Array: return [hurt_rect()]
	func guard_boxes() -> Array: return hurt_boxes() if guarded else []
	func receive_hit(power: float, _flags: int) -> float:
		hits += 1
		return power
	func take_player_hit(_power: float, _flags: int, _origin: Vector2) -> void:
		hits += 1

func _check_bolt_contacts(world: Node2D, flight: int) -> void:
	var spells: CharacterSpells = CharacterSpells.new()
	var stage: StageObjects = StageObjects.new()
	spells.stage = stage
	var bolt: YokoShot = YokoShot.new()
	world.add_child(bolt)
	bolt.setup_spirit(2, 1, 5.0, Vector2(100, 120), 4, 0)
	bolt.state = flight
	bolt.scl = 1.0
	bolt.position = Vector2(100, 120)
	bolt.visible = true
	spells.shots = [bolt]
	var body: ContactTarget = ContactTarget.new()
	var shot: ContactTarget = ContactTarget.new()
	var guard: ContactTarget = ContactTarget.new()
	guard.guarded = true
	spells.enemies = [body]
	stage.bones = [shot]
	spells._physics_process(0.0)
	th.check_eq("bolt %d hits body and breakable shot without stopping" % flight,
			[body.hits, shot.hits, bolt.state], [1, 1, flight])
	spells.enemies = [guard]
	spells._physics_process(0.0)
	th.check_eq("bolt %d stops on guard and loses its box" % flight,
			[guard.hits, bolt.state, bolt.hit_rects()], [1, 4, []])
	for node: Node in [body, shot, guard, stage, spells, bolt]:
		node.free()

func _init() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var box := [Rect2(104, 110, 8, 8)]
	var sp := CharacterSpells.new()
	for row in 3:
		var s := YokoShot.new()
		s.setup_spirit(row, 1, 5.0, Vector2(100, 120), 4, 0)
		world.add_child(s)
		var st0: int = s.state
		var v0: Vector2 = s.vel if "vel" in s else Vector2.ZERO
		var c := FakeCandle.new()
		if row == 2:
			s.state = 2
			st0 = s.state
		sp.break_candles(s, box, [c])
		match row:
			0:
				th.check_eq("CC-YO-1 Holy Flames: nothing", [c.broken, s.state == st0, s.dead], [true, true, false])
			1:
				th.check_eq("CC-YO-1 Blue Splash blade: the candle breaks, no crash", c.broken, true)
			2:
				th.check_eq("CC-YO-2 Holy Lightning bolt flies on (state and velocity kept)", [c.broken, s.state == st0, s.vel == v0, s.dead], [true, true, true, false])
	# Blue Splash in state 4 (flying) bounces: same reaction as on an enemy
	var b := YokoShot.new()
	b.setup_spirit(1, 1, 5.0, Vector2(100, 120), 4, 0)
	world.add_child(b)
	b.state = 4
	CharacterSpells.candle_contact(b, FakeCandle.new())
	th.check_eq("CC-YO-1 Blue Splash state 4 -> bounce state", b.state != 4, true)
	_check_bolt_contacts(world, 2)
	_check_bolt_contacts(world, 3)
	th.finish()
