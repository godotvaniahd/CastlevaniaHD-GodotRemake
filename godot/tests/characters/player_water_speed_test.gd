# Headless test: godot --headless --path godot/godot --script res://tests/characters/player_water_speed_test.gd
# In-water uniform slowdown (PS3-sluice-inwater-1, docs/gimmicks/sluice.md): base speed x0.5 scales walk, back-dash and slide.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

func _init() -> void:
	for in_water in [false, true]:
		var k := 0.5 if in_water else 1.0
		var tag := "water" if in_water else "dry"
		var p := _player(in_water)
		await physics_frame
		await physics_frame
		th.check_near("%s base speed" % tag, p.base_speed(), Player.WALK * k, 0.0)
		th.check_near("%s walk speed" % tag, p.walk_speed(), Player.WALK * k * p._boost(1), 0.001)
		p.facing = 1
		p.script_dash = true
		await physics_frame
		th.check_near("%s dash started" % tag, 1.0 if p.dash_t >= 0.0 else 0.0, 1.0, 0.0)
		th.check_near("%s back-dash speed" % tag, p.dash_vx, -Player.DASH_SPEED * Player.WALK * k * p._boost(0x24), 0.001 + 1.0 + Player.DASH_BRAKE * Player.WALK / 60.0)
		p.queue_free()
		p = _player(in_water)
		await physics_frame
		p.facing = 1
		p.script_in = Vector3(0, 0, 1)
		await physics_frame
		p.script_in = Vector3(0, 1, 1)   # crouch + jump = slide
		await physics_frame
		th.check_near("%s slide started" % tag, 1.0 if p.slide_t >= 0.0 else 0.0, 1.0, 0.0)
		th.check_near("%s slide speed" % tag, p.slide_vx, Player.SLIDE_SPEED * Player.WALK * k * p._boost(2), Player.SLIDE_DECEL * Player.WALK / 60.0 + 0.01)
		p.queue_free()
	th.finish()

func _player(in_water: bool) -> Player:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.in_water_at = func(_pt: Vector2) -> bool: return in_water
	root.add_child(p)
	return p
