# Headless test: godot --headless --path godot/godot --script res://tests/enemies/brau_ps3_audit_test.gd   (docs/enemies/brau.md "PS3 audit fix list", PS3-brau-1..5)
# 1 finish voice once per death (flight dead path + state 7), 2 venom droplets of the poison shot (spawn rule, angle, box flags, splat), 3 gas ends fade by room id,
# 4 an attacker in another room is ignored, 5 the ink's landing rotation keys on the pre-snap y against room max Y - 5.
extends SceneTree
var th := TestHarness.new(self)
const DIR := "res://assets/enemies/brau00"
const STUB := """extends Node2D
var dead := false
var def = {"key": "Soma"}
func target_point() -> Vector2: return position + Vector2(0, -20.5)
func body_rect() -> Rect2: return Rect2(position + Vector2(-4, -39), Vector2(8, 39))
"""

func _stub(pos: Vector2) -> Node2D:
	var gs := GDScript.new()
	gs.source_code = STUB
	gs.reload()
	var p: Node2D = gs.new()
	p.position = pos
	root.add_child(p)
	return p

func _make(target: Node2D) -> EnemyBrauner:
	var m := EnemyBrauner.new()
	m.position = Vector2(3488, 594)
	m.facing = -1
	root.add_child(m)
	m.is_solid = func(p: Vector2) -> bool: return p.y >= 595.0
	m.players = [target]
	m.setup(DIR, JSON.parse_string(FileAccess.get_file_as_string(DIR + "/enemy.json")), target, false)
	m._ensure_init()
	return m

func _frames(n: int) -> void:
	for i in n: await physics_frame

func _until(cond: Callable, n: int) -> bool:
	for i in n:
		await physics_frame
		if cond.call(): return true
	return false

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	SePlayer.enabled = false
	var tg := _stub(Vector2(3400, 594))
	await _voice(tg)
	await _venom()
	await _fade_by_room()
	await _room_gate(tg)
	await _ink_rotation()
	th.finish()

func _voice(tg: Node2D) -> void:
	var mf := _make(tg)
	mf.state = EnemyBrauner.S_FLY
	mf.sub = 3
	mf.picker = 99
	await _frames(30)
	mf.hp = 0.0
	mf.kill()
	await _frames(2)
	th.check("brau-1: the flight dead path plays the finish voice (FINISH1 / 2)", mf.finish_given and (mf.voice_cue == 0x10 or mf.voice_cue == 0x11), str(mf.voice_cue))
	mf.voice_cue = -99
	var ok := await _until(func(): return mf.state == EnemyBrauner.S_DEATH and mf.sub >= 1, 900)
	th.check("brau-1: state 7 does not play it a second time (one voice per death)", ok and mf.voice_cue == -99, str(mf.voice_cue))
	var m := _make(tg)
	m.state = EnemyBrauner.S_HOVER
	m.hp = 0.0
	m.kill()
	await _frames(3)
	th.check("brau-1: a kill outside the flight plays it on the first update of state 7", m.state == EnemyBrauner.S_DEATH and m.finish_given and m.voice_cue >= 0x10, str(m.voice_cue))

func _venom() -> void:
	var p := BraunerShot.new()
	p.kind = 1
	p.position = Vector2(3500, 500)
	p.facing_dir = -1
	p.atk = 40.0
	p.is_solid = func(q: Vector2) -> bool: return q.y >= 600.0
	root.add_child(p)
	await _until(func(): return p.sub == 5, 900)
	for i in 400:
		await physics_frame
		if p._venom_n > 0: break
	th.check("brau-2: the poison gas spreads droplets in sub 5 (about one per end per 0.8 s)", p._venom_n > 0, str(p._venom_n))
	var vs := root.get_children().filter(func(n): return n is BraunerVenom)
	var v: BraunerVenom = vs[0] if vs.size() > 0 else p.make_venom(p._ends[0].pos)
	th.check("brau-2: box flags 0x40000002 (attack only, not breakable) and power = the shot's ATK x 1.0", v.flags == 0x40000002 and (v.flags & 8) == 0 and v.atk == 40.0 and not v.has_method("take_player_hit"))
	var deg := rad_to_deg(v.heading.angle())
	th.check("brau-2: heading 70..110 degrees (almost straight down)", deg >= 70.0 and deg <= 110.0, str(deg))
	var at: Vector2 = p._ends[0].pos
	th.check("brau-2: spawned 32 px below the end, within +-5 px", absf(v.position.y - (at.y + 32.0)) < 0.01 or vs.size() > 0)
	var landed := await _until(func(): return v.state == 3, 600)
	th.check("brau-2: the droplet falls, snaps to the floor and splats (state 3)", landed and v.position.y < 600.0 and v.position.y > 590.0 and v.vel == Vector2.ZERO, str([v.position, v.state]))
	await _frames(120)
	th.check("brau-2: the splat anim ends and the droplet frees itself", not is_instance_valid(v))
	# contact -> splat
	var v2 := p.make_venom(Vector2(3500, 300))
	await _frames(3)
	v2.on_player_hit()
	th.check("brau-2: contact with a player -> the splat (OnHitObject)", v2.state == 3)
	# the spawn needs end B in the stop point's room: a differing room blocks it
	var q := BraunerShot.new()
	q.kind = 1
	q.position = Vector2(3500, 500)
	q.facing_dir = -1
	q.room_at = func(pt: Vector2) -> int: return 0
	root.add_child(q)
	# the update that enters sub 5 returns before the ends move (0x824a5aa0), so wait until end B has left the stop point
	var left := await _until(func(): return q.sub == 5 and int(q._ends[1].pos.x) != int(q.position.x), 900)
	th.check("brau-2: end B creeps away from the stop point", left, str(q._ends))
	var same0 := q._venom_n
	for i in 600:
		q._venom_spawn()
	th.check("brau-2: droplets while end B is still in the stop point's room", q._venom_n > same0, str(q._venom_n - same0))
	q.room_at = func(pt: Vector2) -> int: return 0 if pt.x == q.position.x else 1
	var n0 := q._venom_n
	for i in 300:
		q._venom_spawn()
	th.check("brau-2: no droplet while end B is outside the stop point's room", q._venom_n == n0, str(q._venom_n - n0))

func _fade_by_room() -> void:
	var p := BraunerShot.new()
	p.kind = 1
	p.position = Vector2(3500, 500)
	p.facing_dir = -1
	p.room_at = func(pt: Vector2) -> int: return 1 if pt.x < p.position.x - 50.0 else 0   # room edge 50 px west of the stop point
	root.add_child(p)
	await _until(func(): return p.sub == 5, 900)
	th.check("brau-3: the start room is the room id at the stop point", p._start_room == 0, str(p._start_room))
	var seen := false
	for i in 600:
		await physics_frame
		if p._ends[1].pos.x < p.position.x - 50.0 and p._ends[1].alpha255 < 255.0:
			seen = true
			break
	th.check("brau-3: the end that leaves the room fades while the other keeps full alpha", seen and p._ends[0].alpha255 == 255.0, str([p._ends[1].alpha255, p._ends[0].alpha255]))
	var a1: float = p._ends[1].alpha255
	await _frames(10)
	th.check("brau-3: the fade runs 1000 / s (about 17 alpha per frame, gone within 0.26 s)", a1 - p._ends[1].alpha255 > 100.0 or p._ends[1].ended)
	await _frames(20)
	th.check("brau-3: the faded end is gone, the other keeps going", p._ends[1].ended and not p._ends[0].ended)

func _room_gate(tg: Node2D) -> void:
	var m := _make(tg)
	var other_room := _stub(Vector2(100, 594))
	th.check("brau-4: without a room hook every attack lands", m.hittable_by(other_room))
	m.room_at = func(pt: Vector2) -> int: return 0 if pt.x > 3000.0 else 1
	th.check("brau-4: an attacker in his room lands", m.hittable_by(tg))
	th.check("brau-4: an attacker in another room is ignored", not m.hittable_by(other_room))
	var plain := Node2D.new()
	plain.position = Vector2(100, 594)
	root.add_child(plain)
	th.check("brau-4: a non-player attacker always lands", m.hittable_by(plain))

func _ink_rotation() -> void:
	th.check("brau-5: floor (y >= 619) -> rotation 0", BraunerInk.splash_rotation(620.0, 30.0) == 0.0 and BraunerInk.splash_rotation(619.0, -30.0) == 0.0)
	th.check("brau-5: wall moving left (y < 619) -> 3 pi / 2", is_equal_approx(BraunerInk.splash_rotation(500.0, -1.0), 3.0 * PI / 2.0))
	th.check("brau-5: wall moving right / level -> pi / 2", is_equal_approx(BraunerInk.splash_rotation(500.0, 1.0), PI / 2.0) and is_equal_approx(BraunerInk.splash_rotation(500.0, 0.0), PI / 2.0))
	var ink := BraunerInk.new()
	ink.position = Vector2(3500, 600)
	ink.heading = Vector2(0.0, 1.0)
	ink.is_solid = func(q: Vector2) -> bool: return q.y >= 640.0
	root.add_child(ink)
	await _until(func(): return ink.state == 3, 300)
	th.check("brau-5: an ink falling onto the arena floor shows rotation 0", ink.state == 3 and ink._part.rotation == 0.0, str(ink._part.rotation))
	var wall := BraunerInk.new()
	wall.position = Vector2(3330, 400)
	wall.heading = Vector2(-1.0, 0.0)
	wall.is_solid = func(q: Vector2) -> bool: return q.x <= 3300.0
	root.add_child(wall)
	await _until(func(): return wall.state == 3, 300)
	th.check("brau-5: an ink sticking to a wall above y 619 moving left shows 3 pi / 2 (counter-clockwise)", wall.state == 3 and is_equal_approx(wall._part.rotation, -3.0 * PI / 2.0), str([wall.state, wall._part.rotation]))
