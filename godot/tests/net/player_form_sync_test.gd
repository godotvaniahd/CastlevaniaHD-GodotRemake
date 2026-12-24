# Headless test: godot --headless --path godot --script res://tests/net/player_form_sync_test.gd
# Remote copies through death, skeleton form and a Water of Life revive on three consoles (docs/roadmap/M5/36 A4). One client revives the other, so the
# use and every state change pass through the host. Expected values come from the exe:
#   0x82452f48: the Cape of Invisibility fade is 0 while the player is dead (vt+0x9c) or a skeleton (vt+0xa8).
#   0x82464e20: no body trail while a skeleton. 0x825aacd8: the comrade panel ring shows for a dead player or a skeleton.
#   0x824626f0 / 0x82462834: a copy's Water of Life flag follows its owner, only the target's console revives, SE 0x187 plays at the user.
extends SceneTree
var th := TestHarness.new(self)
var port := 25260
const KEYS := ["anim", "facing", "visible", "modulate", "rotation", "draw_offset", "palette", "invis", "skeleton", "dead", "down", "low", "ailments"]
const TARGET := 1   # Alucard on the first client: ability bit 2, so he has the body trail
const USER := 2     # the second client

## Records the panel's draw calls through the production _draw_panel.
class PanelHud extends Hud:
	var drawn: Array = []
	func _region(_c: Node2D, tex: Texture2D, _pos: Vector2, _src: Rect2, _mod := Color.WHITE) -> void:
		drawn.append(tex)
	func _bar(_c: Node2D, _x0: float, _y0: float, _y1: float, _width: float, _maxv: float, _cur: float, _lag: float, _top: Color, _bot: Color, _lagc: Color) -> void:
		pass
	func _draw_held_icon(_c: Node2D, _at: Vector2, _size: float) -> void:
		drawn.append("water")

func _panel(p: Player) -> Array:   # [ring, held item] of p's comrade panel
	var h := PanelHud.new()
	h.players = [p, p]
	h._g = [Hud._Gauge.new(), Hud._Gauge.new()]
	h._draw_panel(null, 1, 0)
	var out := [h._t("membergauge03") in h.drawn, "water" in h.drawn]
	h.free()
	return out

func _diff(own: Player, copy: Player) -> Dictionary:
	var a := own.visual_state()
	var b := copy.visual_state()
	var out := {}
	for k in KEYS:
		if a[k] != b[k]:
			out[k] = [a[k], b[k]]
	return out

func _palette(p: Player) -> Variant:
	var m := p.spr.material as ShaderMaterial
	return m.get_shader_parameter("palette") if m != null else null

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H")]
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 3, "hard": false, "chapter": 1}, port)
	for id: int in [CharacterRegistry.ALUCARD, CharacterRegistry.JONATHAN]:
		var c := th.net_node("C%d" % id)
		c.char_id = id
		c.join_lobby("127.0.0.1", port)
		t.append(c)
		await th.wait_until(func(): return t[0].roster.size() == t.size() and c.in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var ld := []
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 3})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_00", specs, n.local_slot)
		for p: Player in l.players:
			p.set_variant(3)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	var seen: Array = ld.map(func(l): return l.players[TARGET])     # the target as each console has it
	var users: Array = ld.map(func(l): return l.players[USER])
	var own: Player = seen[TARGET]
	var user: Player = users[USER]
	await th.step(30)
	var body_mats: Array = seen.map(func(p): return p.spr.material)
	th.check("alive: no ring, no held item", seen.all(func(p): return _panel(p) == [false, false]), str(seen.map(_panel)))

	# The Cape is up when the player dies.
	own.equip_stat = own.equip_stat.duplicate()
	own.equip_stat[0x23] = 1
	th.check("Cape: every console shows the full fade", await th.wait_for(func(): return seen.all(func(p): return p.invis_fade == 1.0 and p._invis_mat != null), 180), str(seen.map(func(p): return p.invis_fade)))
	own.hp = 0.0
	own.die(0)
	th.check("dead: every copy follows", await th.wait_for(func(): return seen.all(func(p): return p.dead), 60))
	await th.step(6)
	th.check_eq("dead: the Cape fade is 0 on every console", seen.map(func(p): return p.invis_fade), [0.0, 0.0, 0.0])
	th.check("dead: the ring shows on every console", seen.all(func(p): return _panel(p)[0]))

	th.check("skeleton on every console", await th.wait_for(func(): return seen.all(func(p): return SkeletonForm.is_skeleton(p) and not p.dead), 360))
	await th.step(45)   # past the 0.4 s trail life
	var bones: Variant = OpdLoader.make_material(SkeletonForm.SKL_DIR).get_shader_parameter("palette")
	th.check_eq("skeleton: drawn with its own palette on every console", seen.map(func(p): return _palette(p) == bones), [true, true, true])
	th.check_eq("skeleton: no Cape look", seen.map(func(p): return [p.invis_fade, p._invis_mat]), [[0.0, null], [0.0, null], [0.0, null]])
	th.check_eq("skeleton: no body trail", seen.map(func(p): return p.body_trail != null and p.body_trail.shown), [false, false, false])
	th.check_eq("skeleton: ring, no held item", seen.map(_panel), [[true, false], [true, false], [true, false]])
	th.check("skeleton: copies match the owner", seen.all(func(p): return _diff(own, p).is_empty()), str(seen.map(func(p): return _diff(own, p))))

	# A client holds the Water of Life and revives the other client.
	th.check("a player takes the Water of Life", CoopDeath.pick_up(user, CoopDeath.WATER_ID))
	th.check("held item: icon on every console", await th.wait_for(func(): return users.all(func(p): return _panel(p) == [false, true]), 60), str(users.map(_panel)))
	user.set_physics_process(false)
	user.position = own.position + Vector2(10, 0)
	user.fx = user.position.x
	user.fy = user.position.y
	var death: CoopDeath = ld[USER].session.coop_death
	th.check("the skeleton copy is in range", await th.wait_for(func(): return death.water_target(USER) == TARGET, 60))
	SePlayer.played.clear()
	death.use_water(USER, TARGET)
	th.check("revived on every console", await th.wait_for(func(): return seen.all(func(p): return not SkeletonForm.is_skeleton(p)), 120))
	await th.step(20)
	th.check_eq("the use sound plays once on each console", SePlayer.played.count("SE_PL_REVIBE"), 3)
	# 0x8244e798: the user says voice 0x61 at the press, the revived player voice 0x5d 1.0 s after (DLL cue tables: REVIV_TO, REVIV_FROM)
	th.check_eq("the user speaks at once, on every console", [SePlayer.played.count("VX_JON_REVIV_TO"), SePlayer.played.count("VX_ALC_REVIV_FROM")], [3, 0])
	th.check("the revived player answers, on every console", await th.wait_for(func(): return SePlayer.played.count("VX_ALC_REVIV_FROM") == 3, 90), str(SePlayer.played))
	th.check_eq("the held item is gone on every console", users.map(func(p): return SkeletonForm.holds_water(p)), [false, false, false])
	th.check("revived: full HP on every console", own.max_hp != SkeletonForm.SKL_HP and seen.all(func(p): return p.hp == own.max_hp and p.max_hp == own.max_hp), str(seen.map(func(p): return [p.hp, p.max_hp])))
	th.check("revived: ring gone", seen.all(func(p): return not _panel(p)[0]))

	# The equipment comes back with the character. Without the Cape the body must return to its original material.
	own.equip_stat = own.equip_stat.duplicate()
	own.equip_stat.erase(0x23)
	await th.wait_for(func(): return seen.all(func(p): return p.invis_fade == 0.0), 120)
	await th.step(6)
	th.check_eq("revived: the character's material on every console", range(3).map(func(i): return seen[i].spr.material == body_mats[i]), [true, true, true])
	th.check("revived: the body trail runs again", await th.wait_for(func(): return seen.all(func(p): return p.body_trail != null and p.body_trail.shown), 60))
	th.check("revived: copies match the owner", await th.wait_for(func(): return seen.all(func(p): return _diff(own, p).is_empty()), 60), str(seen.map(func(p): return _diff(own, p))))
	for n in t:
		n.shutdown()
	th.finish()
