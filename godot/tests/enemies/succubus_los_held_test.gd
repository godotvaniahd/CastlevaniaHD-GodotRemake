# Headless test: godot --headless --path godot --script res://tests/enemies/succubus_los_held_test.gd   (docs/enemies/sakyu.md)
# The stage line probe 0x823c37d0 (StageHit.ray_hit), the Succubus line of sight 0x8234b430 (rooms, eye point +0xf37c = (0, -21)) and
# the held player state 0x20 (anim 0xfc, a hit plays 0x32 for 0.2 s, no flinch, no input).
extends SceneTree
var th := TestHarness.new(self)

func _stage() -> StageHit:
	var h := StageHit.new()
	h.w = 60; h.h = 30
	h.data.resize(h.w * h.h * 2)
	for ty in h.h:
		for tx in h.w:
			h.data[(ty * h.w + tx) * 2] = 1 if tx < 30 else 2   # room 1 left, room 2 right
	for tx in h.w:
		h.data[((20) * h.w + tx) * 2 + 1] = 3   # floor row at y 320..335
	for ty in range(10, 20):
		h.data[(ty * h.w + 40) * 2 + 1] = 3     # wall column x 640..655, y 160..319
	h.data[(12 * h.w + 10) * 2 + 1] = 1         # one-way ledge tile at (160..175, 192..207)
	for ty in range(16, 20):
		h.data[(ty * h.w + 33) * 2 + 1] = 3     # low wall x 528..543, y 256..319
	return h

func _init() -> void:
	SePlayer.enabled = false
	var h := _stage()
	# --- ray ---
	th.check("ray: open air, no hit", not h.ray_hit(Vector2(560, 250), Vector2(620, 280)))
	th.check("ray: through the wall column hits", h.ray_hit(Vector2(500, 250), Vector2(700, 280)))
	th.check("ray: into the floor row hits", h.ray_hit(Vector2(100, 300), Vector2(130, 330)))
	th.check("ray: a one-way tile counts for mode 3", h.ray_hit(Vector2(100, 200), Vector2(200, 200)))
	th.check("ray: mode 2 ignores the floor-only tile", not h.ray_hit(Vector2(100, 200), Vector2(200, 200), 2))
	th.check("ray: a steep line grazing the wall top misses", not h.ray_hit(Vector2(600, 100), Vector2(700, 150)))
	th.check("ray: vertical line into the floor hits", h.ray_hit(Vector2(300, 280), Vector2(300, 330)))
	# --- Succubus line of sight ---
	var t := Node2D.new()
	root.add_child(t)
	var s := EnemySuccubus.new()
	s.position = Vector2(440, 320)   # room 1 (tiles x < 30)
	s.facing = 1
	s.hit = h
	root.add_child(s)
	s.setup("res://assets/enemies/sakyu", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/sakyu/enemy.json")), t)
	t.position = Vector2(300, 320)   # same room (1)
	th.check("los: same room", s._los())
	t.position = Vector2(700, 320)   # room 2 behind the wall column
	th.check("los: other room behind a wall: blocked", not s._los())
	t.position = Vector2(620, 140)   # room 2, the line from her eye (440, 299) to (620, 119.5) stays left of the wall
	th.check("los: other room, clear line: seen", s._los())
	# a held-off Succubus in the wait state does not wake for a player she cannot see
	s.position = Vector2(470, 320)   # room 1; the player 130 px away in room 2 behind the low wall
	t.position = Vector2(600, 320)
	for i in 2: await physics_frame   # Init runs on its first physics frame
	s._go(EnemySuccubus.WAIT, 1)
	for i in 5: await physics_frame
	th.check("wait: no wake through a wall", s.state == EnemySuccubus.WAIT, str(s.state))
	s.queue_free()
	# --- held player state 0x20 ---
	var p := Player.new()
	p.hit = h
	p.use_script = true
	p.fx = 200.0; p.fy = 320.0; p.on_ground = true
	root.add_child(p)
	var pd := PlayerDamage.new()
	p.add_child(pd)
	pd.setup(p, StageObjects.new())
	p.damage = pd
	await physics_frame
	var holder := Node2D.new()
	root.add_child(holder)
	p.held_by = holder
	p.vel = Vector2(100, -50)
	await physics_frame
	await physics_frame
	var a_hold := "#a%03d" % p.def.opd_of(0xfc)
	th.check("held: anim 0xfc, no motion", p.cur_anim == a_hold and p.vel == Vector2.ZERO, "%s %s" % [p.cur_anim, p.vel])
	var x0 := p.fx
	p.script_in = Vector3(1, 1, 0)   # walk + jump input is ignored
	for i in 10: await physics_frame
	th.check("held: input ignored", p.fx == x0 and p.on_ground, str(p.fx - x0))
	var hp0 := p.hp
	p.damage.take_hit(10.0, 260.0)
	await physics_frame
	th.check("held: a hit plays anim 0x32, no flinch", p.cur_anim == "#a%03d" % p.def.opd_of(0x32) and p.hurt_t == 0.0 and p.hp < hp0, "%s %s" % [p.cur_anim, p.hurt_t])
	for i in 15: await physics_frame
	th.check("held: back to 0xfc after 0.2 s", p.cur_anim == a_hold, p.cur_anim)
	p.held_by = null
	p.script_in = Vector3.ZERO
	for i in 5: await physics_frame
	th.check("released: back to authored idle", p.cur_anim == "#a%03d" % p.def.opd_of(Player.A_IDLE), p.cur_anim)
	for child in root.get_children():
		child.queue_free()
	await process_frame
	await process_frame
	th.finish()
