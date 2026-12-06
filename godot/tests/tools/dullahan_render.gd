# Debug render (not headless): godot --path godot --script res://tests/tools/dullahan_render.gd -- <out prefix>
# The Dullahan (docs/enemies/dula00.md, checklist step 11): two copies (facing right and left). First every body anim held mid-way and the head /
# turn part anims, then LIVE: wake + head throw and roam, lunge, short lunge, jump stab + ground blades, head attack + ghost head, turn, death (head
# burn, neck / ring flames, 20 pieces) + 5 s. Then a third copy is removed while its blades / ghost / flames are alive: they must free themselves.
# Prints "parts:" (body joints / head / boxes drawn) and "left:" counts; nothing may be left 5 s after.
extends SceneTree
var f := 0
var ms: Array = []
var ps: Array = []
var stage := Node2D.new()
var pre := "user://dullahan"
const FLOOR := 304.0   # a row boundary: the base collision lands on the StageHit floor (BT-6d)
const XS := [300.0, 860.0]
var _t_gone := -1
var _orphan: EnemyDullahan = null
var _orphan_on := false
var _orphan_fx := 0
var _held_anim := -1
var _errors: Array = []

func _world() -> StageHit:
	var h := StageHit.new()
	h.w = 120
	h.h = (int(FLOOR) >> 4) + 8
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		for ty in range(int(FLOOR) >> 4, h.h):
			h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _make(pos: Vector2, facing: int, target: Node2D) -> EnemyDullahan:
	var e := EnemyDullahan.new()
	e.position = pos
	e.facing = facing
	e.hit = _world()
	e.is_solid = e.hit.point
	e.on_se = func(_id: int, _p: Vector2) -> void: pass
	e.spawn_shot = func(s) -> void:
		if s is EnemyGhostChaser:
			s.pre_hit = null   # this flat test map has no rooms, so the shot tile precheck never passes: the ghost dissolves on the plain floor test
		stage.add_child(s)
	stage.add_child(e)
	e.setup("res://assets/enemies/dula00", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/dula00/enemy.json")), target)
	e.seed_stream(1234, ms.size() + 1)
	return e

func _init() -> void:
	SePlayer.enabled = false
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		pre = a[0]
	var bg := ColorRect.new()
	bg.color = Color(0.35, 0.35, 0.4)
	bg.size = Vector2(4000, 4000)
	bg.position = Vector2(-2000, -2000)
	bg.z_index = -4000
	root.add_child(bg)
	root.add_child(stage)
	var fl := ColorRect.new()
	fl.color = Color(0.25, 0.22, 0.2)
	fl.position = Vector2(-400, FLOOR)
	fl.size = Vector2(2400, 200)
	fl.z_index = -100
	stage.add_child(fl)
	var cam := Camera2D.new()
	cam.position = Vector2(580, 200)
	stage.add_child(cam)
	for i in 2:
		var t := Node2D.new()
		t.position = Vector2(XS[i] + (600.0 if i == 0 else -600.0), FLOOR)   # far: stays asleep during the holds
		stage.add_child(t)
		ps.append(t)
		ms.append(_make(Vector2(XS[i], FLOOR), 1 if i == 0 else -1, t))
	print("out: ", ProjectSettings.globalize_path(pre))

func _snap(n: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [pre, n])

# Held body anim: AI frozen, the skeleton clock run to the middle of the anim, the parts drawn.
func _hold(anim: int) -> void:
	for m: EnemyDullahan in ms:
		m.process_mode = Node.PROCESS_MODE_DISABLED
		m._play(anim, true)
		m.motion.apply_request()
		for k in 30:
			m.motion.tick(1.0 / 60.0)
		m._draw_parts()

func _hold_part(anim: int, turn: bool) -> void:
	for m: EnemyDullahan in ms:
		var p: Dictionary = m.turn_spr if turn else m.head
		m.turn_spr.spr.visible = turn
		m.jp.visible = not turn
		m._pplay(p, anim, true)
		m._ptick(p, 0.2)
		m.head_pos = m.position + Vector2(0, -90)
		m.head_flip = m.facing > 0
		m._draw_parts()
		if turn:
			m._pdraw(p, Vector2.ZERO, 0.0, m.facing > 0, 255.0)

func _live() -> void:
	for m: EnemyDullahan in ms:
		m.process_mode = Node.PROCESS_MODE_INHERIT
		m.turn_spr.spr.visible = false
		m.jp.visible = true
		m._reset()

func _parts_report(tag: String) -> void:
	for m: EnemyDullahan in ms:
		var joints := m.jp.sprites.filter(func(s): return s.visible and s.texture != null).size() if m.jp.visible else 0
		print("parts %s facing %d: joints %d head %s boxes hurt %d contact %d sword %d" % [tag, m.facing, joints, m.head.spr.texture != null and m.head.spr.modulate.a > 0.0, m.hurt_boxes().size(), m.contact_boxes().size(), m.sword_shapes().size()])

func _force(s: int, dx: float) -> void:
	for i in 2:
		var m: EnemyDullahan = ms[i]
		ps[i].position = Vector2(m.position.x + dx * m.facing, FLOOR)
		m.state = EnemyDullahan.S_WAIT
		m._go(s)

func _physics_process(_d: float) -> bool:
	f += 1
	var n_anims: int = (ms[0] as EnemyDullahan).jp.sk.anims.size()
	var hold_end := 20 + n_anims * 8
	# every body anim, held mid-way, both facings
	if f >= 20 and f < hold_end:
		var k := (f - 20) / 8
		if (f - 20) % 8 == 0:
			_hold(k)
		if (f - 20) % 8 == 5:
			_snap("anim%02d" % k)
			if k == 9: _parts_report("load_pose")
	# head part anims (0, 1, 4, 6, 16..22) and the whole-body turn sprite (part 1 anim 24)
	var part_list := [0, 1, 4, 6, 16, 17, 18, 19, 20, 21, 22, 24]
	var p0 := hold_end + 10
	if f >= p0 and f < p0 + part_list.size() * 8:
		var k := (f - p0) / 8
		if (f - p0) % 8 == 0:
			_hold_part(part_list[k], part_list[k] == EnemyDullahan.P_TURN)
		if (f - p0) % 8 == 5:
			_snap("part%02d" % part_list[k])
	var t0 := p0 + part_list.size() * 8 + 20
	var rel := f - t0
	match rel:
		0: _live()
		30: _snap("idle"); _parts_report("idle")
		40:
			for i in 2: ps[i].position = Vector2(XS[i] + (160.0 if i == 0 else -160.0), FLOOR)
		100: _snap("throw_wake")
		150: _snap("throw")
		200: _snap("head_toss")
		300: _snap("head_roam"); _parts_report("roam")
		420: _force(EnemyDullahan.S_LUNGE, 140.0)
		450: _snap("lunge_start")
		480: _snap("lunge_thrust"); _parts_report("lunge")
		540: _snap("lunge_end")
		620: _force(EnemyDullahan.S_LUNGE_UP, 140.0)
		660: _snap("lunge_up")
		760: _force(EnemyDullahan.S_JUMP, 140.0)
		780: _snap("jump_takeoff")
		800: _snap("jump_air")
		830: _snap("jump_stuck")
		860: _snap("jump_blades")
		920: _snap("jump_blades2")
		1000: _snap("jump_pull")
		1100: _force(EnemyDullahan.S_HEAD_ATK, 140.0)
		1150: _snap("head_recall")
		1260: _snap("head_open")
		1290: _snap("head_aim")
		1300: _snap("head_spit")
		1330: _snap("ghost_fly")
		1400: _snap("head_rest")
		1500:
			for i in 2: ps[i].position = Vector2(ms[i].position.x - 200.0 * ms[i].facing, FLOOR)
		1540: _snap("turn_pre")
		1570: _snap("turn_sprite")
		1620: _snap("turn_post")
		1800:
			for m in ms: m.kill()
		1820: _snap("death_burn")
		1880: _snap("death_burn2")
		1960: _snap("death_last")
		2040: _snap("death_fade")
	if rel > 2040 and rel < 3000 and rel % 40 == 0:
		_snap("death_%04d" % rel)
	if rel > 1800 and _t_gone < 0 and ms.all(func(m): return m.removed):
		_t_gone = f
		_snap("gone")
	if _t_gone > 0 and f == _t_gone + 300:   # 5 s after both bodies are gone
		_snap("end")
		var left := _leftovers([])
		print("left after death + 5 s: ", left.size(), " ", left, " gone at frame ", _t_gone)
		_orphan_test_start()
	if _orphan_on:
		_orphan_test_step()
		if _orphan_fx < 0:
			return true
	if f > 12000:
		print("TIMEOUT")
		return true
	return false

func _leftovers(skip: Array) -> Array:
	return stage.get_children().filter(func(c): return not (c in skip) and (c is FxSprite or c is FxBurst or c is EnemyGroundBlade or c is EnemyGhostChaser or (c is EnemyDullahan and not c.removed))).map(func(c): return "%s@%s state %s age %s" % [c.get_script().resource_path.get_file() if c.get_script() != null else c.get_class(), c.position, c.get("state"), c.get("age")])

# A third Dullahan made mid-attack (blades running, a ghost head out, death flames burning) is freed outright: its effects must end on their own.
var _ot := 0
func _orphan_test_start() -> void:
	var t := Node2D.new()
	t.position = Vector2(700, FLOOR)
	stage.add_child(t)
	_orphan = _make(Vector2(560, FLOOR), 1, t)
	_orphan_on = true
	_ot = 0

func _orphan_test_step() -> void:
	_ot += 1
	match _ot:
		30:
			_orphan.awake = true
			_orphan.state = EnemyDullahan.S_WAIT
			_orphan._go(EnemyDullahan.S_JUMP)
		140:
			_orphan.state = EnemyDullahan.S_WAIT
			_orphan._go(EnemyDullahan.S_HEAD_ATK)
		340:
			_orphan.kill()
		380:
			var live := stage.get_children().filter(func(c): return c is FxSprite or c is FxBurst or c is EnemyGroundBlade or c is EnemyGhostChaser).size()
			print("orphan effects alive at owner free: ", live)
			_snap("orphan_before_free")
			_orphan.queue_free()
		680:
			_snap("orphan_end")
			var left := _leftovers([])
			print("left 5 s after the owner was freed: ", left.size(), " ", left)
			_orphan_fx = -1
