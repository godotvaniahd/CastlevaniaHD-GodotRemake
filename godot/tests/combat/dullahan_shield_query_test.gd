# Xbox TU2 shield8244b558 room0, query823c5098; Dullahan event2
# 823028a0/82246df0 returns without consuming its attacking region.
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
class Shield extends Node:
	var rect := Rect2(48, 30, 48, 30)
	func guard_rect() -> Rect2: return rect

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	SePlayer.enabled = false
	var h := StageHit.new()
	h.w = 16; h.h = 8; h.data.resize(h.w * h.h * 2)
	for y in h.h:
		for x in h.w: h.data[(y * h.w + x) * 2] = 1 + x / 4
	h.hit2 = {1: [], 2: [1], 3: [], 4: []}
	var p := Player.new(); p.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(p)
	p.position = Vector2(50, 64); p.fx = 50; p.fy = 64; p.on_ground = true
	var shield := Shield.new(); p.add_child(shield); p.guard_shield = shield
	var m := Dullahan.new(); m.hp = 1000; m.atk = 20; m.touched = true
	m.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(m)
	m.position = Vector2(240, 64) # actor room4 must not discard a region in room2.
	m.body = [Rect2(48, 30, 8, 30)] # room1
	m.heads = [Rect2(68, 30, 8, 30)] # room2
	var stage := Stage.new(); stage.hit = h; stage.enemy = m; root.add_child(stage)
	var damage := PlayerDamage.new(); p.add_child(damage); damage.setup(p, stage); p.damage = damage
	th.check("shield queries region rooms even when actor is outside scope", damage._guard_query())
	th.check("shield uses its centre room rather than player feet room", m.contact_flags() == 0x40000009)
	m.hit = h
	var parts := m.weapon_query_parts([shield.rect], 2)
	th.check("weapon query scope runs from enemy regions toward attack room", parts.armor == -1 and parts.head == 1)
	parts = m.weapon_query_parts([shield.rect], 0)
	th.check("globally registered weapon can reach both independent queries", parts.armor == 0 and parts.head == 1)
	m._armor_feedback(Vector2(80, 50))
	var effects: Array = root.get_children().filter(func(n): return n is GuardText or n is FxSprite)
	th.check("native armor feedback creates guard text and guard spark", effects.size() == 2)
	th.check("armor effects share the actual contact point", effects.size() == 2 and effects.all(func(n): return n.position == Vector2(80, 50)))
	for effect in effects: effect.free()
	m.atk = 0.0
	th.check("zero attack power does not remove an eligible guard contact", damage._guard_query())
	m.atk = 20.0
	var before := p.hp
	damage._physics_process(1.0 / 60.0)
	th.check("shield query does not consume Dullahan body attack", p.hp < before)
	th.check("body query independently uses feet room1", m.contact_flags() == 0x40020019)
	m.body = []; m.heads = []
	var r := shield.rect
	m.blade_regions = [HitQuad.new(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]))]
	th.check("shield can query globally registered sword", damage._guard_query() and m.contact_flags() == 0x40020081)
	th.check("Dullahan sword is not deleted by shield event2", m.blade_regions.size() == 1)
	m.blade_regions = []
	th.check("empty contact list does not block", not damage._guard_query())
	p.free(); stage.free(); m.spr.free(); m.free()
	await process_frame
	th.finish()
