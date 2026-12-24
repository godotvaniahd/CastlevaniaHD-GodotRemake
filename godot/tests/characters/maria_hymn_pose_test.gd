# Headless test: godot --headless --path godot --script res://tests/characters/maria_hymn_pose_test.gd
# Hymn's pose 0xde = OPD 37 SING has animmap mode 2 (loop): 5 x 8 ticks and a 50 tick hold = 90 ticks, repeated for the whole 4.727 s state (dllMaria 0x834914d8 / 0x834915d0).
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	var world := Node2D.new()
	root.add_child(world)
	var floor_hit := StageHit.new()
	floor_hit.w = 60; floor_hit.h = 40
	floor_hit.data.resize(floor_hit.w * floor_hit.h * 2)
	for tx in floor_hit.w:
		floor_hit.data[(30 * floor_hit.w + tx) * 2 + 1] = 3
	var kit := CharacterRegistry.kit(CharacterRegistry.MARIA)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = floor_hit
	p.use_script = true
	p.position = Vector2(400, 479); p.fx = 400.0; p.fy = 479.0
	p.on_ground = true
	world.add_child(p)
	kit.build(p, null, SaveData.new())
	for i in 20: await physics_frame
	var sp: MariaSpells = p.soul
	sp.world = world
	p.mp = p.max_mp
	th.check_eq("Hymn accepted on B", [sp.request(MariaSpells.SLOT_B), sp.hymn_cast], [true, true])
	var steps: Array = []   # the pose step at each tick
	var n := 0
	while sp.casting and n < 400:
		await physics_frame
		n += 1
		if sp.casting: steps.append(p.spr.frame)
	th.check("the state lasts 4.727 s (about 284 ticks)", absi(n - 284) <= 3, str(n))
	th.check_eq("the 50 tick hold (step 5) is up at tick 80", steps[80], 5)
	# 90 ticks later the same step again; in between the short steps have run once more
	th.check_eq("ticks 95 .. 130: the loop's steps 0 .. 4 play again", range(95, 130).map(func(i: int) -> int: return steps[i]).reduce(func(a: Array, v: int) -> Array: return a if v in a else a + [v], []), [0, 1, 2, 3, 4])
	th.check_eq("and hold again at tick 170", steps[170], 5)
	th.finish()
