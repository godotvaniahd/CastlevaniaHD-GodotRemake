class_name DraculaForm3Aux extends RefCounted
# Split out of DraculaForm3 (M10 P4, pure move): the code below is the enemy's own, with member access through `own`.

var own: DraculaForm3

func _init(p_g: DraculaForm3) -> void:
	own = p_g

# ---- aux 0x82283288: the latches spawn the shots
func _spawn(n: Node) -> void:
	if own.spawn_shot.is_valid():
		own.spawn_shot.call(n)
	elif own.get_parent() != null:
		own.get_parent().add_child(n)

## The 256 px placement ray (latch +0xf731, death sub 3 0x8224ecc8(73)): the floor point under p, null on a miss (the exe writes nothing).
func _floor_below(p: Vector2) -> Variant:
	if own.hit == null:
		return null
	return BodyProbe.exe_place_hit(own.hit, p, 256.0)

func _local_female() -> bool:   # the charm / hearts have power 0 when the local player (0x8245cce8) is a female character
	var lp: Node2D = own.players[0] if not own.players.is_empty() and is_instance_valid(own.players[0]) else own.target
	return lp != null and "def" in lp and lp.def != null and bool(lp.def.slide_se2) and not SkeletonForm.is_skeleton(lp)   # 0x824c5540

func _bodies() -> Array:   # the players' body points in the room (the web's target list 0x82448730)
	var out := []
	for p in own._plist():
		if not bool(p.get("dead")) and own._in_room(own._pt_of(p)):
			out.append(own._pt_of(p))
	return out

func _can_grab(p: Node2D) -> bool:   # 0x824c6240: female, living, not held (+0x93c), not dying, with DRA3 alive
	if p == null or not is_instance_valid(p) or bool(p.get("dead")) or own.hp <= 0.0 or own.state == own.S_DEATH:
		return false
	if p == own.charm_target and own._held():
		return false
	if p.get("possessed_by") != null or SkeletonForm.is_skeleton(p) or not HitCheck.grab_safe(p):
		return false
	return "def" in p and p.def != null and bool(p.def.slide_se2)

## The union objects' power (0x82533878, RE pass 6): the object's base p is DRA3's own ATK (the enemy branch returns the owner's ATK, not the unionset attack): p' = p + (p / 64 + 0.25) x ATK = 144 at ATK 64, 416 at the Hard ATK 128.
func union_power(p: float) -> float:
	return p + (p / 64.0 + 0.25) * own.atk

func _aux() -> void:
	if own.latch == "":
		return
	var l := own.latch
	own.latch = ""
	match l:
		"web":
			if own.web != null and is_instance_valid(own.web):   # an older web (handle +0xf6c4) is removed
				own.web.end()
			own.web = DraculaWeb.new()
			own.web.boss = own
			own.web.atk = own.atk * 1.25
			own.web.place(own.position, [own.claw_tip[0], own.claw_tip[1], own.claw_tip[2]])
			own.web.targets = _bodies
			own.web.spawn_shot = own.spawn_shot
			_spawn(own.web)
		"charm":
			var c := DraculaCharm.new()
			c.boss = own
			c.atk = 0.0 if _local_female() else own.atk
			c.position = own.position
			c.start_angle = own.rng.randf_range(0.0, PI / 2.0)
			c.players = own._plist
			c.grab_ok = _can_grab
			c.room_at = own.room_at
			c.spawn_shot = own.spawn_shot
			c.grab.connect(own._on_grab)
			own.charm_shot = c
			_spawn(c)
		"megiddo":
			var m := DraculaMegiddo.new()
			m.boss = own
			m.atk = union_power(own.atk)   # Megiddo: p = DRA3 ATK (0x82533878 enemy branch, RE pass 6)
			var fp: Variant = _floor_below(own.position)
			m.floor_pt = own.position if fp == null else fp   # a miss: P itself
			_spawn(m)
		"s8":
			var f8 := DraculaRayFan.new()
			f8.boss = own
			f8.atk = union_power(own.atk)   # p' = p + (p / 64 + 0.25) x ATK with the fan base power p = ATK (CONFIRMED, RE pass 5: 0x82481d60)
			f8.position = own.position + Vector2(0, -8)
			f8.is_solid = own.is_solid
			f8.room_at = own.room_at
			f8.spawn_shot = own.spawn_shot
			_spawn(f8)
		"fire":
			own._circle(1.0, Color.WHITE, 2)   # S9 normal latch +0xf733 (the two cast fireballs)
			for kind in [0, 2]:
				var f := DraculaCastFireball.new()
				f.boss = own
				f.position = own.position
				f.kind = kind
				f.dirv = Vector2(0.0, 1.0)
				f.atk = own.atk * 1.25
				f.is_solid = own.is_solid
				f.spawn_shot = own.spawn_shot
				_spawn(f)
			if own.hard:
				own._circle(1.0, Color.WHITE, 0)   # S9 Hard latch +0xf734 (Thor's Hammers)
				var wx = _row_wall()
				if wx != null:   # the controller is made only when the tile ray hits (pass 4)
					var c2 := DraculaPillarCtl.new()
					c2.boss = own
					c2.base = Vector2(float(wx) + 24.0, own.position.y - 64.0)
					c2.s = 1.0
					c2.type = 2
					c2.atk = own.atk * 1.25
					c2.is_solid = own.is_solid
					c2.room_at = own.room_at
					c2.spawn_shot = own.spawn_shot
					_spawn(c2)
				for k in 2:   # two Thor's Hammer union objects (kinds 0 / 1), delay 1.5 s
					var th := DraculaThor.new()
					th.boss = own
					th.kind = k
					th.sgn = -1.0 if k == 1 else 1.0
					th.position = own.position + Vector2(0, -16)
					th.atk = union_power(own.atk)   # p = DRA3 ATK; the hammer object then deals 1.2 x this
					th.is_solid = own.is_solid
					th.spawn_shot = own.spawn_shot
					_spawn(th)
		"six":
			for i in 3:   # S7 Hard: x = 96 + 32 i and 544 - 32 i, y = 400, floor-snapped, life 0.5 s, extra warning 0.5 s
				for x in [96.0 + 32.0 * float(i), 544.0 - 32.0 * float(i)]:
					var d := DraculaPillarCtl.DraculaPillar.new()
					d.boss = own
					d.base_pt = Vector2(x, 400.0)
					d.atk = own.atk * 1.25
					d.is_solid = own.is_solid
					d.life_max = 0.5
					d.extra_delay = 0.5
					_spawn(d)
					d.start()
		"pillar":
			own._circle(1.0, Color.WHITE, 2)   # S10 each hunting pillar
			if own.hunt_pt != null:   # the point saved at the queue (+0xf6e4), not the target's position now
				var d2 := DraculaPillarCtl.DraculaPillar.new()
				d2.boss = own
				d2.base_pt = own.hunt_pt
				d2.atk = own.atk * 1.25
				d2.is_solid = own.is_solid
				d2.life_max = 0.5
				_spawn(d2)
				d2.start()

## S9 Hard row: a tile ray from P + (0, -64) leftwards to x = 0; the wall x it hits (null = no hit, no controller)
func _row_wall() -> Variant:
	if own.hit == null:
		return null
	var o := own.position + Vector2(0, -64)
	var oi := Vector2(int(o.x), int(o.y))
	var h := own.hit.ray_cast(oi, Vector2(0, oi.y), 3, true)
	if h == Vector2.INF:
		return null
	return h.x + own.hit.edge_l(int(h.x), int(h.y), true)   # the first free column right of the wall cell

