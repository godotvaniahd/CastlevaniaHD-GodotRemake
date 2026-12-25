# Native 0x82307780 registers pts8 indices phase, phase+2, ... then toggles
# phase. 0x82302190 queries those body regions in reflection mode before the head.
extends SceneTree
var th := TestHarness.new(self)

class QuietDullahan extends EnemyDullahan:
	func _hit_feedback(_damage: float, _flags: int) -> void:
		pass
	func _bounds() -> Rect2:
		return Rect2(-8, -64, 16, 64) # Synthetic skeleton has no anchor poses.

func _init() -> void:
	SePlayer.enabled = false
	var p := Player.new()
	var a := SomaAttack.new()
	a.player = p
	a.hand_defs[0] = ItemDef.of(78)   # Hrunting, weaponset row 27
	a._load_hand(0)
	a.attacking = true
	var attack_boxes: Array = []
	for tick in 100:
		a.tick = float(tick)
		attack_boxes = a.boxes()
		if not attack_boxes.is_empty(): break
	th.check("uses a real Hrunting attack frame", a.hand_defs[0].item_name == "Hrunting" and not attack_boxes.is_empty())
	if attack_boxes.is_empty():
		quit(1)
		return
	var at: Vector2 = attack_boxes[0].get_center()
	var m := QuietDullahan.new()
	var jp := JntPlayer.new()
	jp.sk = {"joints": [{"flipX": false, "flipY": false}, {"flipX": false, "flipY": false}], "points8": []}
	jp.wx = PackedFloat32Array([at.x + 500, at.x])
	jp.wy = PackedFloat32Array([at.y + 500, at.y])
	jp.wa = PackedInt32Array([0, 0]); jp.cur_a = PackedInt32Array([0, 0])
	for i in 9: jp.sk.points8.append([0, 0, 0, 8, 8, i % 2, 3, 0])
	jp.frames = [{"boxes": [{"x": -4, "y": -4, "w": 8, "h": 8}]}]
	m.jp = jp; m.head = {"cur": 0}; m.head_pos = at
	m.state = m.S_IDLE; m.hstate = m.H_ROAM; m.touched = true
	m.hp = 1000; m.max_hp = 1000; m.def = 0
	m.resist.fill(100)
	a.enemies = [m]
	var old_body: Array = jp.sk.points8.map(func(r): return m._pts_box(r))
	th.check("old all-body registration intercepted this head overlap", HitCheck.first_hurt(attack_boxes, old_body + m._head_rect()) < old_body.size())
	m._register_body_phase()
	th.check("first registration selects five even records", m._body_rects().size() == 5 and m._body_region_phase == 0)
	var first := m.hurt_shapes()
	th.check("reading hitboxes does not change the registered phase", m.hurt_shapes() == first and m._body_region_phase == 0)
	var before := m.hp
	var rehit := {}
	a.hit_targets(attack_boxes, {}, a.power(), a.flags, rehit, a.rehit_time)
	th.check("unregistered odd armor cannot swallow Hrunting's head hit", m.hp < before, "%s -> %s" % [before, m.hp])
	var after := m.hp
	a.hit_targets(attack_boxes, {}, a.power(), a.flags, rehit, a.rehit_time)
	th.check("repeat-hit cooldown still rejects another immediate hit", m.hp == after)
	m._register_body_phase()
	th.check("next registration selects four odd records", m._body_rects().size() == 4 and m._body_region_phase == 1)
	a.hit_targets(attack_boxes, {}, a.power(), a.flags, {}, a.rehit_time)
	th.check("armor reflection does not swallow the independent head query", m.hp < after)
	m._register_body_phase()
	th.check("registration returns to even records", m._body_rects().size() == 5 and m._body_region_phase == 0)
	m.touched = false
	var next := m._next_body_region_phase
	m._register_body_phase()
	th.check("pre-touch branch does not advance the body phase", m._next_body_region_phase == next)
	jp.free(); m.spr.free(); m.free(); a.spr.free(); a.free(); p.spr.free(); p.free()
	th.finish()
