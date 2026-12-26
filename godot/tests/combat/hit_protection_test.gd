# suite-timeout: 60
# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot/godot --script res://tests/combat/hit_protection_test.gd
# Protection after a hit (docs/COMBAT.md): the victim's re-hit list +0xb34. Every enemy body and shot writes 1.0 s for its attack channel (0x8223fd8c, 0x82482080, clamp 0x8244c4fc),
# counted from the end of the hurt state: flinch 0.2 s + 1.0 s = the 74 / 76 frame minimum of V's Xenia log. Through PlayerDamage's own walk.
extends SceneTree
var th := TestHarness.new(self)
const DT := 1.0 / 60.0
var p: Player
var st: StageObjects
var dmg: PlayerDamage

class Body extends Node2D:
	var hp := 10.0
	var atk := 10.0
	var boss := true
	var removed := false
	var cf := 0x40000009
	func contact_flags() -> int:
		return cf
	func contact_shapes() -> Array:
		return [Rect2(position - Vector2(20, 60), Vector2(40, 60))]
	func contact_damage(rect: Rect2, _d, _m, _h, _r = [], _f = 0) -> float:
		return 10.0 if contact_shapes()[0].intersects(rect) else 0.0

class Shot extends Node2D:
	var harmful := true
	var dead := false
	var atk := 10.0
	var flags := 0x40000002   # every enemy shot: bit 1 (0x82481d60, 0x82533088)
	func hit_rects() -> Array:
		return [Rect2(position - Vector2(20, 60), Vector2(40, 60))]

class QuickShot extends Shot:
	var player_rehit := 0.0667

func _reset() -> void:
	p.hp = p.max_hp
	p.hurt_t = 0.0
	p.knock = false
	p.on_ground = true
	dmg.hit_count = 0
	dmg.post_inv = 0.0
	dmg.rehit_list.clear()
	st.bones = []
	st.static_enemies = []

## Update numbers of the hits in `n` updates.
func _hits(n: int) -> Array:
	var out := []
	for i in n:
		var hp0 := p.hp
		dmg._physics_process(DT)
		p.knock = false
		if p.hp < hp0:
			out.append(i)
			p.hp = p.max_hp
	return out

func _init() -> void:
	await th.setup()
	var world := Node2D.new()
	root.add_child(world)
	p = Player.new()
	p.hit = StageHit.new()
	p.hit.w = 60
	p.hit.h = 60
	p.hit.data.resize(60 * 60 * 2)
	p.use_script = true
	p.fx = 400
	p.fy = 400
	p.position = Vector2(400, 400)
	world.add_child(p)
	p.set_physics_process(false)
	st = StageObjects.new()
	dmg = PlayerDamage.new()
	dmg.setup(p, st)
	p.damage = dmg
	p.add_child(dmg)
	dmg.set_physics_process(false)
	await physics_frame
	var e := Body.new()
	e.position = p.position
	world.add_child(e)
	var s := Shot.new()
	s.position = p.position
	world.add_child(s)
	var gap := func(h: Array) -> int: return int(h[1]) - int(h[0]) if h.size() > 1 else -1
	_reset()
	st.static_enemies = [e]
	var h := _hits(200)
	th.check("standing in an enemy: hit every 0.2 + 1.0 s (72..75 updates)", gap.call(h) >= 72 and gap.call(h) <= 75, str(h))
	_reset()
	st.bones = [s]
	h = _hits(200)
	th.check("standing in an enemy shot: the same gap", gap.call(h) >= 72 and gap.call(h) <= 75, str(h))
	_reset()
	st.bones = [s]
	th.check_eq("the shot hits", _hits(1), [0])
	st.bones = []
	st.static_enemies = [e]
	h = _hits(90)
	th.check("... but does not protect from bodies (channel 1): touched right after the flinch", not h.is_empty() and h[0] >= 11 and h[0] <= 13, str(h))
	# a touched player is still open to a real thrown bone
	_reset()
	st.static_enemies = [e]
	_hits(1)
	st.static_enemies = []
	var bone := EnemyBone.new()
	bone.atk = 10.0
	bone.position = p.position + Vector2(0, -20)
	world.add_child(bone)
	bone.set_physics_process(false)
	st.bones = [bone]
	h = _hits(40)
	th.check("after an enemy's touch a skeleton's bone hits right after the flinch", not h.is_empty() and h[0] >= 11 and h[0] <= 13, str(h))
	st.bones = []
	bone.queue_free()
	# another channel is not blocked: only the flinch
	_reset()
	st.static_enemies = [e]
	_hits(1)
	st.static_enemies = []
	var o := Shot.new()
	o.position = p.position
	o.flags = 0x40000002
	world.add_child(o)
	st.bones = [o]
	h = _hits(40)
	th.check("an attack of channel 2 (flag bit 1) hits right after the flinch", not h.is_empty() and h[0] >= 11 and h[0] <= 13, str(h))
	# the entry is at least 0.25 s
	_reset()
	var q := QuickShot.new()
	q.position = p.position
	world.add_child(q)
	st.bones = [q]
	h = _hits(60)
	th.check("a shot with 0.0667 s still leaves 0.2 + 0.25 s (27..30 updates)", gap.call(h) >= 27 and gap.call(h) <= 30, str(h))
	# a blocked hit writes the entry too, and there is no hurt state to wait for
	_reset()
	p.apply_equip({"stat": {0x1c: 50}})
	dmg.roll_override = 0
	st.static_enemies = [e]
	_hits(1)
	dmg.roll_override = 9999
	h = _hits(90)
	th.check("after a block the enemy cannot touch for 1.0 s (58..61 updates)", not h.is_empty() and h[0] >= 58 and h[0] <= 61, str(h))
	p.apply_equip({})
	# contact never makes the 4th hit inside 1.6 s
	_reset()
	st.static_enemies = [e]
	for i in 600:
		dmg._physics_process(DT)
		p.hp = p.max_hp
		if p.knock:
			break
	th.check("ten seconds inside an enemy: never knocked back", not p.knock and dmg.hit_type <= 2)
	# two players in one boulder: each has a list of his own, the boulder has none
	var rock = load("res://gimmicks/rock_boulder.gd").new()
	rock.harmful = true
	rock.position = p.position + Vector2(0, -20)
	world.add_child(rock)
	rock.set_physics_process(false)
	_reset()
	st.bones = [rock]
	_hits(1)
	if rock.has_method("on_player_hit"):
		rock.on_player_hit()
	th.check("a boulder that hit one player still touches the next one", rock.hits_rect(p.body_rect()))
	st.free()
	th.finish()
