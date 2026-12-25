# Headless test: godot --headless --path godot --script res://tests/stage/shot_tile_type_test.gd
# The base shot step 0x824823a0 -> 0x82482ac0 asks the tile at the shot's own probe point (+0x34); the whole cell counts, a jump-through floor (type 1) and a slope cell
# too; the classes that let the types 1 and 8 pass test the byte themselves. A room change alone is no contact. docs/attacks/shared/subweapon-shot.md section 8.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
const EDGE := 640.0   # left edge of the cell under test (column 40)

## Row 10 (y 160..175) of air; `type` in column 40, `room_b` = room id from column 40 on.
func _grid(type: int, room_b := 5, from := 40) -> StageHit:
	var sh := StageHit.new()
	sh.w = 90
	sh.h = 40
	sh.data.resize(sh.w * sh.h * 2)
	for y in sh.h:
		for x in sh.w:
			sh.data[(y * sh.w + x) * 2] = room_b if x >= from else 5
	sh.data[(10 * sh.w + 40) * 2 + 1] = type
	return sh

func _t(h: StageHit, x: int, y: int) -> int:
	return h.call("shot_type", x, y) if h.has_method("shot_type") else BelmontShot.contact_type(h, Vector2(x, y))

## Runs `s` until `over` says so (at most `frames`); returns the x it had then, INF = it never did.
func _run(s: Node2D, hit: StageHit, over: Callable, frames := 400) -> float:
	var w := Node2D.new()
	root.add_child(w)
	CharacterSpells.wire_stage(s, hit)
	if "room_at" in s:
		s.room_at = hit.room_px
	w.add_child(s)
	s.set_physics_process(false)
	var x := INF
	for i in frames:
		if s.has_method("step"):
			s.step(DT)
		else:
			s._physics_process(DT)
		if over.call(s):
			x = s.position.x
			break
		if s.is_queued_for_deletion() or s.position.x > EDGE + 200.0:
			break
	w.queue_free()
	return x

func _fireball() -> Node2D:
	var s := CharlotteFireball.new()
	s.setup_spell(1, 5.0, Vector2(500, 0))
	s.position = Vector2(500, 164)   # upper half of the cell
	return s

func _low(s: Node2D) -> Node2D:
	s.position.y = 174.0
	return s

func _flame() -> Node2D:
	var s := CharlotteFlameShot.make(1, 5.0, Vector2(500, 0))
	s.position = Vector2(500, 174)
	return s

func _needle() -> Node2D:
	var s := CharlotteIceNeedle.new()
	s.dir = 1
	s.position = Vector2(500, 174)
	s.state = 2
	s.vx = CharlotteIceNeedle.FLY_V
	return s

func _feather() -> Node2D:
	var s: Node2D = CharlotteFeatherblades.make_cast(1, 5.0, Vector2(500, 0), 0)[0]
	s.position = Vector2(500, 174)
	return s

func _water() -> Node2D:
	var s := EnemyMermanShot.new()
	s.launch(Vector2(500, 174), 1, 5.0, RandomNumberGenerator.new())
	s.position = Vector2(500, 174)
	return s

func _gunman() -> Node2D:
	var s := SomaSoulGunman.new()
	s.setup_soul(1, 1, 5.0)
	s.position = Vector2(450, 174)
	return s

func _scythe() -> Node2D:
	var s := CharlotteDeathscythe.new()
	s.position = Vector2(600, 174)
	s.heading = Vector2.RIGHT
	return s

func _harpy() -> Node2D:
	var s := EnemyHarpyKnife.make(Vector2(500, 174), Vector2.RIGHT, 5.0)
	s.room = 5
	return s

func _inferno() -> Node2D:
	var s := AlucardDarkInferno.new()
	s.position = Vector2(500, 170)
	return s

func _drac_fire() -> Node2D:
	var s := DraculaHellfire.DraculaFireball.new()
	s.boss = root
	s.start = Vector2(500, 170)
	s.count = 1
	return s

func _init() -> void:
	await th.setup()
	SePlayer.enabled = false
	var one := _grid(1)
	var slope := _grid(0x41)
	var wall := _grid(3)
	th.check_eq("contact byte: jump-through floor, lower half", _t(one, 645, 174), 1)
	th.check_eq("contact byte: half cell (0x21) is none", _t(_grid(0x21), 645, 174), 0)
	th.check("contact byte: a slope cell counts whole", _t(slope, 641, 161) == 0x41 and _t(slope, 655, 175) == 0x41)
	var ended := func(s: Node2D) -> bool: return s.dead or ("state" in s and s.state == 2)
	# the plain classes end on a jump-through floor
	th.check("Fireball bursts on a jump-through floor", absf(_run(_low(_fireball()), one, ended) - EDGE) < 8.0)
	th.check("Fireball: the empty half of a slope cell counts too", absf(_run(_fireball(), slope, ended) - EDGE) < 8.0)
	var x := _run(_flame(), one, func(s: Node2D) -> bool: return s.ended)
	th.check("Flame Shot ends 10 px before the cell", x < EDGE - 3.0 and x > EDGE - 11.0, str(x))
	x = _run(_water(), one, func(s: Node2D) -> bool: return s.dead)
	th.check("Merman water ends at a wall, 10 px ahead", x < EDGE - 1.0 and x > EDGE - 11.0, str(x))
	var bolt := func(s: Node2D) -> bool: return s.state == 3
	# the classes with their own filter pass the floor and end at a wall
	th.check("Ice Needle passes a jump-through floor", _run(_needle(), one, bolt) == INF)
	x = _run(_needle(), wall, bolt)
	th.check("Ice Needle shatters 25 px before a wall", x < EDGE - 11.0 and x > EDGE - 26.0, str(x))
	var fading := func(s: Node2D) -> bool: return s.fading and s.age < CharlotteFeatherblades.LIFE
	th.check("Feather Blade passes a jump-through floor", _run(_feather(), one, fading, 50) == INF)
	x = _run(_feather(), wall, fading, 50)
	th.check("Feather Blade fades 10 px before a wall", x < EDGE - 4.0 and x > EDGE - 11.0, str(x))
	th.check("Gunman soul bullet passes a jump-through floor", _run(_gunman(), one, bolt) == INF)
	th.check("Gunman soul bullet stops at a wall of its own room", _run(_gunman(), wall, bolt) < EDGE + 24.0)
	# scythes of a player vanish at a wall whose far side is another room
	var scythe_wall := _grid(3, 0, 41)
	th.check("Deathscythe ends at a wall", _run(_scythe(), scythe_wall, bolt, 200) < EDGE + 4.0)
	# a door is no wall
	var door := _grid(0, 7)
	var door_wall := _grid(3, 7)
	th.check("Harpy knife flies through a door", _run(_harpy(), door, bolt) == INF)
	th.check("Harpy knife bounces off a wall at the room edge", _run(_harpy(), door_wall, bolt) < EDGE)
	th.check("Dark Inferno flies through a door", _run(_inferno(), door, func(s: Node2D) -> bool: return s.state == 3 and s.t < 1.0, 100) == INF)
	th.check("Dracula's Hellfire flies through a door", _run(_drac_fire(), door, func(s: Node2D) -> bool: return s.dead) == INF)
	th.check("Dracula's Hellfire bursts at a wall at the room edge", _run(_drac_fire(), door_wall, func(s: Node2D) -> bool: return s.dead) < EDGE + 8.0)
	# Une lands on a jump-through floor
	var u := SomaSoulUne.new()
	u.setup_soul(1, 1, 5.0)
	u.position = Vector2(645, 100)
	u.vel = Vector2.ZERO
	th.check("Une takes root on a jump-through floor", _run(u, one, func(s: Node2D) -> bool: return s.state == 1) != INF)
	# seeds do not burst at a door
	var seed := EnemyDemonseed.new()
	seed.position = Vector2(620, 170)
	seed.vel = Vector2(15, 0)
	th.check("Demonseed flies through a door", _run(seed, door, func(s: Node2D) -> bool: return s.dead) == INF)
	# a shot that flies through walls shows the wall effect once, and flies on
	var f := SomaSoulSpittle.Flame.new()
	f.position = Vector2(620, 170)
	f.vel = Vector2(60, 0)
	f.life = 2.0
	f.set_meta("hit_flags", 0x80000102)
	th.check("Spittle flame flies on through a wall", _run(f, wall, func(s: Node2D) -> bool: return s.dead, 60) == INF and f.has_meta("wall_fx"))
	# the soul's own pictures
	var sp := SomaSoulSpittle.new()
	sp.setup_soul(1, 1, 5.0)
	root.add_child(sp)
	th.check("Spittle Bone soul: the statue (p_es00 frame 0), its flame animated", sp.get("spr") != null and sp.get("spr").texture == load("res://assets/fx/skill/es/es00/frames/000.png"))
	th.finish()
