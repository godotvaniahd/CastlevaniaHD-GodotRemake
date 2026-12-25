# Render layer of the enemy bodies: the Init of these classes gives every part vt+0xb0(5) = layer 5 (SRN2D_FRONT, scan of all enemy routines), so they are drawn in front of the players
# (layer 3, depth 15000). Every other enemy stays in layer 3 at depth 10000 + index, behind them.
extends SceneTree

const FRONT := {"armc02": "0x822c7fe0", "eye": "0x822cc198", "fu_he": "0x822cfc88", "harpy": "0x822d2b40", "amala": "0x822ed3f0", "imp": "0x8232a210", "maze": "0x82331670",
	"oferia": "0x823403b0", "sf_bor": "0x823526e8", "syoku": "0x8235a178", "medusa": "0x822d8c68"}
const BEHIND := ["minoHD", "ya_skl", "axe_am", "pros", "mimi00", "cyupa", "succ", "evil", "mum", "zombi"]
var th := TestHarness.new(self)

func _init() -> void:
	SePlayer.enabled = false
	create_timer(60.0).timeout.connect(func() -> void: print("FAIL watchdog"); quit(1))
	await process_frame
	for n: String in FRONT:
		var e := _make(n)
		if e != null:
			th.check("%s (Init %s): in front of the players" % [n, FRONT[n]], e.z_index == DrawOrder.FRONT, str(e.z_index))
			e.free()
	for n: String in BEHIND:
		var e := _make(n)
		if e != null:
			th.check("%s: behind the players" % n, e.z_index < DrawOrder.PLAYER, str(e.z_index))
			e.free()
	var m := _make("puppet")
	var low := 1000
	var high := -1000
	for c in m.get_children():
		if c is Sprite2D or c is AnimatedSprite2D:
			low = mini(low, DrawOrder.effective_z(c))
			high = maxi(high, DrawOrder.effective_z(c))
	th.check("Puppet Master (Init 0x822ace58): every part in front of the players and their shots, below the hit effects", low > DrawOrder.EFFECT_ORTHO and high < DrawOrder.DEBRIS, "%d..%d" % [low, high])
	m.free()
	th.finish()

func _make(n: String) -> EnemyBase:
	var cls = StageObjects.STATIC_CLASSES.get(n, null)
	if cls == null:
		cls = StageObjects.CLASSES.get(n, null)
	if cls == null:
		th.check(n + " has a class", false)
		return null
	var e: EnemyBase = cls.new()
	var d: String = StageObjects._enemy_dir(StageObjects.SPRITE_OF.get(n, n))
	root.add_child(e)
	e.set_physics_process(false)
	e.set_process(false)
	e.setup(d, JSON.parse_string(FileAccess.get_file_as_string(d + "/enemy.json")), null, false)
	e._ensure_init()
	return e
