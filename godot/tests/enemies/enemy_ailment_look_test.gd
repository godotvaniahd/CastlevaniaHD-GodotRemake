# Headless test: godot --headless --path godot --script res://tests/enemies/enemy_ailment_look_test.gd
# Looks of an enemy's ailments (docs/ENEMY_AI.md "Ailment looks"): poison / curse = the tinted copy 0x8222c8f8 for the ailment's 30 s, stone = every part held on
# its frame in the greyscale shader and no movement (update 0x82241300 returns before the mover vt+0x74).
extends SceneTree
var th := TestHarness.new(self)
const STONED := ["zombi", "armc02", "axe_am", "amala", "nirus", "fm68", "minoHD", "matan0", "pros", "oferia", "imp", "maze", "grasha", "cyupa", "majo", "sakyu", "buer", "snip0", "frank", "harpy",
	"disk00", "mimi00", "halfh", "spec00"]

func _mk(w: Node, name: String) -> EnemyBase:
	var cls: Dictionary = StageObjects.CLASSES if StageObjects.CLASSES.has(name) else StageObjects.STATIC_CLASSES
	if not cls.has(name):
		return null
	var e: EnemyBase = cls[name].new()
	var dir := "res://assets/enemies/" + str({"minoHD": "mino_hd"}.get(name, name))
	e.position = Vector2(200, 200)
	e.setup(dir, JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")) if FileAccess.file_exists(dir + "/enemy.json") else {})
	w.add_child(e)
	return e

func _looks(e: Node) -> Array:
	return e.get_children().filter(func(c: Node) -> bool: return "corner" in c and "life" in c and not c.is_queued_for_deletion())

func _shown(e: Node) -> Array:
	return e.find_children("*", "", true, false).filter(func(c: Node) -> bool: return (c is Sprite2D or c is AnimatedSprite2D) and c.is_visible_in_tree() and c.material is ShaderMaterial)

func _init() -> void:
	await process_frame
	var w := Node2D.new()
	root.add_child(w)
	# ---- poison, then curse
	var e := _mk(w, "axe_am")
	e.resist = [0, 0, 0, 0, 0, 0, 0, 0, -100, -100, -100]
	e.hp = 1e6
	e.max_hp = 1e6
	await physics_frame
	e.receive_hit(1.0, 0x4000)
	await physics_frame
	th.check_eq("poison: one look", _looks(e).size(), 1)
	if _looks(e).is_empty():
		await _stone(w)
		th.finish()
		return
	var l: Node2D = _looks(e)[0]
	th.check_eq("type 1, life = the 30 s timer", [l.type, l.life], [1, 30.0])
	for i in 60:
		l.advance(0.05)
	th.check_near("fade-in 6 s: half at 3 s", l.f, 0.5, 0.02)
	e.receive_hit(1.0, 0x2000)
	th.check_eq("curse on top: the same object, type 2, clock back to 0", [_looks(e).size(), _looks(e)[0] == l, l.type, l.t], [1, true, 2, 0.0])
	l.advance(0.05)
	th.check_near("the fade-in goes on from the present strength", l.f, 0.5, 0.02)
	th.check("flat colour, additive", (l.material as ShaderMaterial).shader.resource_path.ends_with("palette_sprite_constcolor.gdshader"))
	# corner brightness: k -> k + 1 (top left, bottom left, bottom right, top right), continuous over a step
	l.f = 1.0
	l.corner = 1
	l.step_t = 0.0
	th.check_eq("step start: 192 at k, 16 at its two neighbours", l.corner_alphas().map(func(a: float) -> int: return roundi(a * 255.0)), [16, 192, 16, 0])
	l.step_t = 0.25 * l.rate
	th.check_eq("step end: 192 at k + 1", l.corner_alphas().map(func(a: float) -> int: return roundi(a * 255.0)), [0, 16, 192, 16])
	e.kill()
	th.check_eq("death ends the look at once", _looks(e).size(), 0)
	e.queue_free()
	# ---- a heal by the Witch: type 0 for 1.5 s
	var h := _mk(w, "axe_am")
	await physics_frame
	h.heal_look()
	th.check_eq("heal: type 0, 1.5 s", [_looks(h)[0].type, _looks(h)[0].life], [0, 1.5])
	h.queue_free()
	await _stone(w)
	th.finish()

func _grey(c: Node) -> bool:
	return "grayscale" in (c.material as ShaderMaterial).shader.resource_path

# every class that can be petrified
func _stone(w: Node) -> void:
	for name: String in STONED:
		var s := _mk(w, name)
		if s == null:
			th.check("class " + name, false)
			continue
		for i in 3:
			await physics_frame
		s.vel = Vector2(60, -30)
		s.petrified = true
		s.vel = Vector2(60, -30)
		await physics_frame
		var p0 := s.position
		var parts := _shown(s)
		var fr := parts.map(func(c: Node) -> int: return c.frame)
		for i in 40:
			await physics_frame
		th.check(name + ": stands still", s.position == p0, "%s -> %s" % [p0, s.position])
		th.check_eq(name + ": frames held", parts.map(func(c: Node) -> int: return c.frame), fr)
		var bad := parts.filter(func(c: Node) -> bool: return not _grey(c))
		th.check(name + ": parts grey", bad.is_empty(), str(bad))
		s.petrified = false
		th.check(name + ": colours back", parts.filter(func(c: Node) -> bool: return is_instance_valid(c) and _grey(c)).is_empty())
		s.queue_free()
		await physics_frame
