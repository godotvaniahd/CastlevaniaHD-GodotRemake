# The one stage builder (roadmap M5/29): any set.dat stage, any number of players. Solo = one spec, online = one spec per roster slot
# (net/net_session.gd attaches to the result). Nothing here knows a concrete level: art, hit map, objects and enemies all come from the stage id
# (stage/stage_objects.gd reads the baked set.dat), the players from `specs`. What a console does with the result (results flow, pause menu,
# records, debug tools, BGM) stays in main.gd.
#   specs[i] = {"char": character id, "color": palette variant}; `local` = the slot this console controls: it gets the save, the kit, the
#   camera and the HUD's first gauge; the other slots are copies fed by the net (no input, no kit, physics switched off by NetSession.attach).
class_name StageLoader extends RefCounted

const AtlasMip := preload("res://stage/stage_atlas_mip.gd")

var hit: StageHit
var players: Array = []
var objs: StageObjects
var session: StageSession
var hud: Hud
var cam: PlayerCamera
var kit: CharacterKit
var local_player: Player
var bg: Sprite2D
var spawn := Vector2.ZERO
var spawn_rule := ""

static func stage_dir(stage_id: String) -> String:
	return "res://assets/" + ("stage00" if stage_id == "00_00" else "stage" + stage_id) + "/stage" + stage_id

# Builds the stage under `host` (children are added to it). `hard` is passed to the object loader (enemy hard flags).
func build(host: Node2D, stage_id: String, specs: Array, local := 0, hard := false) -> void:
	GameInput.menu_mode = 1   # every player is created locked (+0x94c = 1: 0x82479998 state 3, 0x8247b9d0); StageObjects.begin_stage unlocks when the intro has ended
	if StageSession.survival():   # Survival always uses stage index 0 = stage00_00 (0x82593438, SURVIVAL.md "Arena"); its set file comes from StageObjects.load_data
		stage_id = "00_00"
	OpdLoader.keep_for(stage_id)
	var dir := stage_dir(stage_id)
	hit = StageHit.load_bin(dir + "_hit.bin")
	if ResourceLoader.exists(dir + "_far.png"):   # static backdrop (layer 0 SRN2D_STATICBG, 0x82593360): sky, moon, silhouettes; V 2026-10-24
		# Screen-fixed backdrop, the read rule (0x82593788 + 0x824739e8, CONFIRMED): the WHOLE texture inset by half a texel (u0 = 1 / (2 w), z = 1) on one
		# screen-sized quad, no scroll, no parallax. Full read: docs/STAGES.md "Far backdrop". Test: tests/stage/far_backdrop_test.gd.
		var far_layer := CanvasLayer.new()
		far_layer.layer = -10   # behind the world canvas (layer 0), above the clear colour
		var far := TextureRect.new()
		var far_tex := load(dir + "_far.png") as Texture2D
		var inset := AtlasTexture.new()   # the half-texel inset of the UV window (F1)
		inset.atlas = far_tex
		inset.region = Rect2(0.5, 0.5, far_tex.get_width() - 1, far_tex.get_height() - 1)
		far.texture = inset
		far.set_anchors_preset(Control.PRESET_FULL_RECT)
		far.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		far.stretch_mode = TextureRect.STRETCH_SCALE
		far_layer.add_child(far)
		host.add_child(far_layer)
	bg = Sprite2D.new()
	bg.texture = load(dir + "_bg.png")
	bg.centered = false
	bg.z_index = DrawOrder.STAGE_BG   # draw order: formats/draw_order.gd, docs/STAGES.md "Draw order"
	host.add_child(bg)
	AtlasMip.attach(bg, dir + "_bg_m1.png")
	for i in specs.size():
		var p := Player.new()
		p.def = CharacterRegistry.kit(int(specs[i].char)).player_def()   # characters/common/character_registry.gd, ARCHITECTURE.md
		p.z_index = DrawOrder.PLAYER
		p.hit = hit
		if i == local:
			p.save = SaveData.current()   # gold and items of the local player live in the save
		else:
			p.use_script = true            # a copy: no input (online, its console sends the state)
		host.add_child(p)
		players.append(p)
	local_player = players[local]
	objs = StageObjects.new()   # set.dat candles, boss doors, start points, zombie zones (stage_objects.gd)
	host.add_child(objs)
	objs.setup(hit, stage_id, players, hard)
	var water := func(pt: Vector2) -> bool:   # the in-water flag (player.gd WATER_*): the sluiceWater type 8 colliders
		for w in objs.waters:
			if w.is_water(pt): return true
		return hit.is_water(int(floor(pt.x)), int(floor(pt.y)))   # tile bit 0x08 (0x823c2340; the probe is the body-box centre, player.gd)
	for p in players:
		p.in_water_at = water
		p.water_rects = objs.water_volumes
	kit = CharacterRegistry.kit(int(specs[local].char))
	kit.build(local_player, objs, SaveData.current())   # weapon swing, B-button casts, RB skill (the character's *_kit.gd); a copy never has one
	GimmickBreakWall.reveal_check = local_player.soul.reveals_walls   # e.g. Soma's Peeping Eye soul equipped (0x8237ba10)
	for p in players:
		var pd := PlayerDamage.new()   # enemy contact / bone damage (player_damage.gd); NetSession.attach switches a copy's off
		p.add_child(pd)
		pd.setup(p, objs)
		p.damage = pd
	PlayerAilments.local = local_player.ailments   # Grimoire status text
	var fg := Sprite2D.new()   # wall / floor tile atlas (has alpha): BG layer, behind enemies and the players (STAGES.md "Draw order")
	fg.texture = load(dir + "_fg.png")
	fg.centered = false
	fg.z_index = DrawOrder.STAGE_FG
	host.add_child(fg)
	AtlasMip.attach(fg, dir + "_fg_m1.png")
	for i in players.size():
		var sp := spawn_of(i)
		var p: Player = players[i]
		p.fx = sp.x
		p.fy = sp.y
		p.position = sp
		p.on_ground = true
		p.facing = objs.start_facing(i)   # flag 1 = right, flag 0 = left (0x8245c990, stage doc 00_00 fix 3)
		if i == local:
			spawn = sp
	PlayerCamera.load_save(SaveData.current())   # Camera Settings slots / transition (MN-camera-settings-4)
	cam = PlayerCamera.new()
	local_player.add_child(cam)
	cam.setup(Vector2(bg.texture.get_width(), bg.texture.get_height()))
	if objs.focus_enemy != null and is_instance_valid(objs.focus_enemy):   # 0x82478cd8: the boss first (vt+0x7c point + hold), then the player
		var fo: Array = objs.focus_enemy.camera_focus()
		cam.start_intro(fo[0], fo[1])
		host.add_child(TargetLabel.create(cam, objs.focus_enemy))   # 0x825b2fa8: the boss Target label (puppet.md PT3)
	var hud_list: Array = players.slice(local, local + 1) + players.slice(0, local) + players.slice(local + 1)   # the HUD draws its first player as the local one
	hud = Hud.create(hud_list, StageSession.survival())   # hud.gd (docs/HUD.md); Survival: 180 s clock
	host.add_child(hud)
	host.add_child(MapGauges.create(hud_list))   # the bars over the players in Full Screen (0x825b0d38)
	session = StageSession.new()   # scores + death / clear / results flow (stage_session.gd)
	session.stage_id = stage_id
	session.local_slot = local
	host.add_child(session)
	session.setup(players, objs, hud)
	session.souls = local_player.soul.soul_slots()   # soul drops on kill go to the soul slot model; null = no soul orbs (Alucard, V 2026-10-25)
	session.save = SaveData.current()   # per-character kills and play time
	objs.localize_gimmicks()
	if players.size() >= 2:
		for c in chests():   # the blue chest rule (Water of Life for the opener only) needs the co-op flag
			c.coop = true

# This stage's chests in creation order (the same on every console: they come from set.dat): the online chest messages index this list.
func chests() -> Array:
	return objs.get_tree().get_nodes_in_group("chests").filter(func(c): return objs.is_ancestor_of(c))

# Start point of a slot: that slot's set.dat start point, else slot 0's (the exe has one start point per player slot).
func spawn_of(slot: int) -> Vector2:
	var sp := objs.start_point(slot)
	if sp == Vector2.INF:
		sp = objs.start_point(0)
	if sp != Vector2.INF:
		var px := int(sp.x)
		var y0 := int(sp.y)
		for py in range(y0, hit.h * 16):   # the exe puts the player at the raw point and lets it fall (0x8245c990): straight down to the first floor (00_07 slots 2 / 3 fall 33 px)
			if hit.type_at(px >> 4, (py - 1) >> 4) == 0 and hit.type_at(px >> 4, py >> 4) != 0:
				spawn_rule = "set.dat start point"
				return Vector2(px, py)
	spawn_rule = "floor search from tile 28,136"
	return _find_spawn(28, 136)

func _find_spawn(tx: int, ty0: int) -> Vector2:   # first floor tile (solid under empty) at / below ty0
	for ty in range(ty0, hit.h - 1):
		if hit.type_at(tx, ty) == 0 and hit.type_at(tx, ty + 1) == 3:
			return Vector2(tx * 16 + 8, (ty + 1) * 16)
	return Vector2(tx * 16, ty0 * 16)
