# Xbox TU2: append823c4c40, room traversal823c5098, Dullahan82307780,
# player body room8244ac10..54. Cases distinguish room order from kind order.
extends SceneTree
var th := TestHarness.new(self)
class Dullahan extends EnemyDullahan:
	var body: Array = []
	var heads: Array = []
	var blade_regions: Array = []
	func _body_rects() -> Array: return body
	func _head_rect() -> Array: return heads
	func sword_shapes() -> Array: return blade_regions
class Stage extends StageObjects:
	var enemy: EnemyDullahan
	func all_enemies() -> Array: return [enemy]

func _init() -> void:
	call_deferred("_run")

func quad(r: Rect2) -> HitQuad:
	return HitQuad.new(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))

func _run() -> void:
	SePlayer.enabled = false
	var h := StageHit.new()
	h.w = 16; h.h = 8; h.data.resize(h.w * h.h * 2)
	for y in h.h:
		for x in h.w: h.data[(y * h.w + x) * 2] = 1 + x / 4
	h.hit2 = {1: [2], 2: [1], 3: [], 4: [2, 1]}
	var m := Dullahan.new()
	m.hp = 1000; m.atk = 20; m.touched = true
	var a := Rect2(40, 30, 24, 30) # centre52 ->room1
	var b := Rect2(88, 30, 24, 30) # centre100 ->room2
	var query := Rect2(32, 20, 100, 60)
	m.body = [a]; m.heads = [a]; m.blade_regions = [quad(a)]
	var selected := m.native_contact_region(query, Vector2(50, 64), h)
	th.check("same-room body precedes head and global sword", selected.flags == 0x40020019)
	m.heads = [b]
	selected = m.native_contact_region(query, Vector2(80, 64), h)
	th.check("head in query room precedes body in neighbor", selected.flags == 0x40000009)
	selected = m.native_contact_region(query, Vector2(50, 64), h)
	th.check("body in query room precedes head in neighbor", selected.flags == 0x40020019)
	selected = m.native_contact_region(query, Vector2(220, 64), h)
	th.check("authored neighbor order2 then1 precedes registration kind", selected.flags == 0x40000009)
	m.body = [Rect2(140, 30, 24, 30)]; m.heads = []
	selected = m.native_contact_region(Rect2(32, 20, 160, 60), Vector2(80, 64), h)
	th.check("unsearched body room is skipped for global sword", selected.flags == 0x40020081)
	m.body = []; m.heads = [a]; m.blade_regions = [quad(b)]
	selected = m.native_contact_region(query, Vector2(80, 64), h)
	th.check("neighbor head precedes sword even if sword geometry is in query room", selected.flags == 0x40000009)
	m.body = [a]; m.heads = [b]
	selected = m.native_contact_region(Rect2(60, 20, 80, 60), Vector2(-0.5, 64), h)
	th.check("floored feet room0 falls back to body centre room", selected.flags == 0x40000009)
	selected = m.native_contact_region(query, Vector2.ZERO, null)
	th.check("no-room-data compatibility keeps registration order", selected.flags == 0x40020019)
	# Actual PlayerDamage must not discard the actor before testing its regions.
	var p := Player.new()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(p)
	p.position = Vector2(65, 64); p.fx = 65; p.fy = 64; p.on_ground = true
	m.position = Vector2(240, 64) # actor room4 is outside query room2's scope.
	m.body = [a]; m.heads = [Rect2(62, 30, 8, 30)]; m.blade_regions = [quad(p.body_rect())]
	var stage := Stage.new(); stage.enemy = m; stage.hit = h
	root.add_child(stage)
	var damage := PlayerDamage.new(); p.add_child(damage); damage.setup(p, stage); p.damage = damage
	var hp := p.hp
	damage._physics_process(1.0 / 60.0)
	th.check("real player query uses region rooms instead of actor room", p.hp < hp and m.contact_flags() == 0x40000009)
	th.check("selected head retains ordinary non-strong hit reaction", damage.hit_type in [1, 2])
	var after := p.hp
	damage._physics_process(1.0 / 60.0)
	th.check("existing hurt response prevents an immediate second hit", p.hp == after)
	m.position = Vector2.ZERO; m.target = p; m.touched = false
	p.position = Vector2(0, 124)
	m._touch_test()
	th.check("native sensor reaches y90 below the skeleton origin", m.touched)
	m.touched = false; p.position = Vector2(0, -70)
	m._touch_test()
	th.check("native sensor excludes the old extra area above y-60", not m.touched)
	p.free(); stage.free(); m.spr.free(); m.free()
	await process_frame
	th.finish()
