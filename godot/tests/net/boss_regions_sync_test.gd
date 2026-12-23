## Exercise each boss's guest hit consumers with isolated serialized snapshots.
extends SceneTree

var th := TestHarness.new(self)

func _init() -> void:
	await th.setup()
	_puppet()
	_menace()
	_astarte()
	_brauner()
	_death()
	_region()
	_beel()
	_retro()
	_ryu()
	_zones()
	_summons()
	for e in root.get_children():
		if e is EnemyBase:
			e.queue_free()
	await process_frame
	th.finish()

func _make(script: Script, folder: String, dlc := "") -> EnemyBase:
	var e: EnemyBase = script.new()
	root.add_child(e)
	var dir := "res://assets/enemies/" + folder if dlc.is_empty() else "res://assets/enemies_dlc/" + folder
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json")) if dlc.is_empty() else {"stats": StageObjects._dlc_stats(dlc)}
	e.setup(dir, data)
	e.set_physics_process(false)
	return e

func _sync(h: EnemyBase, c: EnemyBase) -> void:
	c.puppet = true
	c._first = false
	c.apply_snapshot(bytes_to_var(var_to_bytes(h.net_snapshot())))

## Shot ids are distinct from Beelzebub's reusable logical fly slots.
func _summons() -> void:
	var stream := NetVisuals.new()
	var fly := DllShotPsBeelFly.make({"word8": 3})
	var copy := DllShotPsBeelFly.make({"word8": 3})
	root.add_child(fly)
	root.add_child(copy)
	stream.apply_shot_vars(copy, stream.shot_vars(fly, 1, true))
	fly.box_on = true
	fly.dir = -1.0
	fly.scale_f = 1.0
	fly._place()
	stream.apply_shot_vars(copy, stream.shot_vars(fly, 1, false))
	th.check("fly finishes growing with matching hit and hurt regions", not fly.hit_rects().is_empty() and copy.hit_rects() == fly.hit_rects() and copy.hurt_rect() == fly.hurt_rect())
	fly._pop(false)
	stream.apply_shot_vars(copy, stream.shot_vars(fly, 1, false))
	th.check("popping fly retires both regions", not copy.harmful and copy.hit_rects().is_empty() and not copy.hurt_rect().has_area())
	stream.forget_shot(1)
	fly.queue_free()
	copy.queue_free()
	var human := DllShotRegionHuman.make({})
	var guest := DllShotRegionHuman.make({})
	root.add_child(human)
	root.add_child(guest)
	stream.apply_shot_vars(guest, stream.shot_vars(human, 2, true))
	human._die()
	stream.apply_shot_vars(guest, stream.shot_vars(human, 2, false))
	th.check("Legion summon stops contact while fading", not guest.harmful and guest.hit_rects().is_empty())
	human.queue_free()
	guest.queue_free()

func _zones() -> void:
	var h: EnemyMedusaHead = _make(EnemyMedusaHead, "medusa")
	var c: EnemyMedusaHead = _make(EnemyMedusaHead, "medusa")
	h.play(1, true)
	h.state = EnemyMedusaHead.S_FLY
	h.visible = true
	h.spr.visible = true
	h.alpha_v = 255.0
	h.stone = true
	_sync(h, c)
	th.check("stone head registers contact after fade", not h.boxes().is_empty() and c.boxes() == h.boxes() and c.contact_flags() == h.contact_flags())
	var zone_data := {"x0": -50, "y0": -50, "x1": 50, "y1": 50, "spawnLimit": 0, "pool": 1}
	var driver := MedusaZone.add_to(root, zone_data, [c], [h], true)
	var before := c.position
	driver._physics_process(0.016)
	th.check("guest zone cannot relocate a live head", c.position == before and not driver.active)
	driver.queue_free()
	h.state = EnemyMedusaHead.S_GONE
	h.hp = 0.0
	h.visible = false
	_sync(h, c)
	h.state = EnemyMedusaHead.S_FLY
	h.hp = h.max_hp
	h.visible = true
	h.stone = false
	h.alpha_v = EnemyMedusaHead.BOX_ALPHA - 1
	_sync(h, c)
	th.check("recycled plain head is harmless during fade", c.boxes().is_empty() and c.contact_flags() == h.contact_flags() and c.alpha_v == h.alpha_v)
	h.alpha_v = EnemyMedusaHead.BOX_ALPHA
	_sync(h, c)
	th.check("reused head hits at the exact threshold", not c.boxes().is_empty() and c.boxes() == h.boxes())
	var retro: EnemyDllFcMeduhead = _make(EnemyDllFcMeduhead, "02/dll_fcmeduhead/fcmeduhead", "DLL_FCmeduhead")
	var guest: EnemyDllFcMeduhead = _make(EnemyDllFcMeduhead, "02/dll_fcmeduhead/fcmeduhead", "DLL_FCmeduhead")
	retro.state = EnemyDllFcMeduhead.S_FLY
	retro.play(0, true)
	retro.spr.visible = true
	retro.flags = EnemyDllFcMeduhead.FLAGS_BODY
	retro._set_off(31.0)
	_sync(retro, guest)
	th.check("retro head weaves with petrifying contact", not retro.hurt_boxes().is_empty() and guest.hurt_boxes() == retro.hurt_boxes() and guest.contact_flags() == retro.contact_flags())
	retro.state = EnemyDllFcMeduhead.S_OUT
	retro.flags = EnemyDllFcMeduhead.FLAGS_HIDDEN
	_sync(retro, guest)
	th.check("retro head blink drops contact", guest.contact_flags() == retro.contact_flags() and guest.hurt_boxes().is_empty())
	var stage := StageObjects.new()
	root.add_child(stage)
	var zone := StageObjects.Zone.new()
	zone.z = zone_data
	var mum: EnemyMum = _make(EnemyMum, "mum")
	mum.puppet = true
	mum.killed = true
	zone.members.append(mum)
	zone.waits[mum] = 0.5
	stage.zones.append(zone)
	stage._physics_process(0.016)
	th.check("guest never counts down a kill-based respawn", zone.waits[mum] == 0.5)
	stage.queue_free()

func _puppet() -> void:
	var h: EnemyPuppet = _make(EnemyPuppet, "boss_puppet")
	var c: EnemyPuppet = _make(EnemyPuppet, "boss_puppet")
	h.state = EnemyPuppet.S_SWITCH
	h.sub = 1
	h.sw_limb = 2
	h.decision = -1
	h.hand_ang[2] = 0.6
	h.arms[2][2].play("a007")
	h._draw_limbs()
	_sync(h, c)
	th.check("turned doll weak region", h.weak_active() and c.weak_active() and h._weak_rect().has_area() and c._weak_rect().is_equal_approx(h._weak_rect()))
	h.decision = 1
	_sync(h, c)
	th.check("doll decision retires weak region", not c.weak_active())

func _menace() -> void:
	var h: EnemyMenace = _make(EnemyMenace, "last")
	var c: EnemyMenace = _make(EnemyMenace, "last")
	h._ensure_init()
	h.state = EnemyMenace.S_READY
	h.standing = true
	h.window = EnemyMenace.J_FOOT_A
	h.weak_broken[1] = true
	_sync(h, c)
	th.check("standing Menace foot and broken face", c.standing and c.weak_broken[1] and c._contact_power(13) == h._contact_power(13) and c.hurt_boxes().size() == h.hurt_boxes().size())
	h.window = 0
	h.standing = false
	_sync(h, c)
	th.check("Menace closes foot window", not c.standing and c.window == 0)

func _astarte() -> void:
	var h: EnemyAsyu = _make(EnemyAsyu, "boss_asyu")
	var c: EnemyAsyu = _make(EnemyAsyu, "boss_asyu")
	h._sweep = true
	_sync(h, c)
	th.check("Astarte strong sweep", c.contact_flags() == h.contact_flags() and c.contact_boxes() == h.contact_boxes())
	h._sweep = false
	_sync(h, c)
	th.check("sweep retracts", c.contact_boxes() == h.contact_boxes())

func _brauner() -> void:
	var h: EnemyBrauner = _make(EnemyBrauner, "brau00")
	var c: EnemyBrauner = _make(EnemyBrauner, "brau00")
	h.state = EnemyBrauner.S_DEATH
	h.sub = 2
	h._show_pic()
	_sync(h, c)
	th.check("Brauner ends vulnerability with painting visible", not c.hittable() and c.pic.visible)

func _death() -> void:
	var h: EnemyDeath = _make(EnemyDeath, "boss_sgami00")
	var c: EnemyDeath = _make(EnemyDeath, "boss_sgami00")
	h.phase = 2
	h.contact_on = false
	h.slam_on = true
	h.slam_pt = Vector2(400, 200)
	var r := Rect2(395, 170, 10, 10)
	_sync(h, c)
	var damage := h.contact_damage(r, 0, 0, 100)
	th.check("Death slam reaches guest without body contact", damage > 0 and c.contact_damage(r, 0, 0, 100) == damage and c.contact_flags() == h.contact_flags() and c.phase == h.phase and not c.contact_on)
	h.slam_on = false
	_sync(h, c)
	th.check("slam expires", c.contact_damage(r, 0, 0, 100) == 0)

func _region() -> void:
	var h: EnemyDllRegion = _make(EnemyDllRegion, "04/dll_region/region", "DLL_Region")
	var c: EnemyDllRegion = _make(EnemyDllRegion, "04/dll_region/region", "DLL_Region")
	h.pal_idx = 2
	h.regions_dead = 0x101
	h.p_mass[0].visible = false
	h.p_core.visible = true
	h.room_lock = true
	_sync(h, c)
	th.check("Legion palette", c.pal_idx == h.pal_idx)
	th.check("Legion shell break exposes core in order", c.boxes() == h.boxes() and c.p_core.visible and not c.p_mass[0].visible and c.room_lock)

func _beel() -> void:
	var h: EnemyDllPsBeel = _make(EnemyDllPsBeel, "01/dll_psbeel/bel", "DLL_PsBeel")
	var c: EnemyDllPsBeel = _make(EnemyDllPsBeel, "01/dll_psbeel/bel", "DLL_PsBeel")
	h._ensure_init()
	h.L[2].rec_dead = true
	h.L[3].off = Vector2(150, 25)
	h.L[4].gone = true
	h.L[4].node.visible = false
	_sync(h, c)
	th.check("Beelzebub chain anchor", c.chains[0].node.position == h.chains[0].node.position)
	th.check("Beelzebub dropped and moving limbs", c.boxes() == h.boxes() and not c.L[4].node.visible and c.L[3].node.position == h.L[3].off)

func _retro() -> void:
	var h: EnemyDllFcDracula = _make(EnemyDllFcDracula, "02/dll_fcdracula/fcdracula", "DLL_FcDracula")
	var c: EnemyDllFcDracula = _make(EnemyDllFcDracula, "02/dll_fcdracula/fcdracula", "DLL_FcDracula")
	h.form = 1
	h.head_off = Vector2(12, -30)
	h._mode("head", 2)
	_sync(h, c)
	th.check("retro Dracula head target", not h.boxes().is_empty() and c.boxes() == h.boxes())
	h.form = 2
	h._mode("demon", 2)
	h.play(7, true)
	h.contact_scale = 2.0
	_sync(h, c)
	th.check("retro Dracula demon replaces head", c.form == 2 and c.contact_scale == h.contact_scale and c.boxes() == h.boxes())

func _ryu() -> void:
	var h: EnemyDllRyukotsu = _make(EnemyDllRyukotsu, "03/dll_ryukotsu/ryukotsu", "DLL_Ryukotsu")
	var c: EnemyDllRyukotsu = _make(EnemyDllRyukotsu, "03/dll_ryukotsu/ryukotsu", "DLL_Ryukotsu")
	h.play(4, true)
	h._push_regions()
	_sync(h, c)
	th.check("Ryukotsu extra attack regions", not h.regions.is_empty() and c.regions == h.regions)
	h.regions.clear()
	_sync(h, c)
	th.check("Ryukotsu retires attack regions", c.regions.is_empty())
