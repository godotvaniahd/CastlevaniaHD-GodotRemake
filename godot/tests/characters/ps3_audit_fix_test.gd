# Headless test: godot --headless --path godot --script res://tests/characters/ps3_audit_fix_test.gd
# PS3 audit (M8/04) character fixes: PS3-julius-1 (GetLandAttackAnime 0x832e1650), PS3-soma-1 (GetUseVoiceID 0x830a15a8), PS3-soma-2 (GetWeaponPaletteOffsetInterval 0x830a1210).
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	await _julius_landing()
	await _soma_voice()
	await _soma_palette()
	await _other_palettes()
	await _animation_modes()
	th.finish()

func _hit() -> StageHit:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	return h

func _player(ch: int) -> Player:
	var kit := CharacterRegistry.kit(ch)
	var world := Node2D.new()
	root.add_child(world)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = _hit()
	p.use_script = true
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	world.add_child(p)
	kit.build(p, null, SaveData.new())
	return p

func _julius_landing() -> void:
	var p := _player(4)
	await physics_frame
	var a := p.attack as JuliusAttack
	th.check_eq("PS3-julius-1: Julius attack is a JuliusAttack", a != null, true)
	th.check_eq("PS3-julius-1: 0xbd -> 0xbb, 0xc3 -> 0xc1, 0xc4 -> 0xc2", [a.land_anim_for(0xbd), a.land_anim_for(0xc3), a.land_anim_for(0xc4)], [0xbb, 0xc1, 0xc2])
	th.check_eq("PS3-julius-1: 0x4b / 0x4c give 0 (no conversion)", [a.land_anim_for(0x4b), a.land_anim_for(0x4c)], [0, 0])
	for st in [7, 8]:
		a.stroke = st
		th.check_eq("PS3-julius-1: stroke %d lands normally (swing cut, no stand swing)" % st, a._landing_cuts_swing(), true)
	for st in [2, 5, 6]:
		a.attacking = true
		a.air = true
		a.stroke = st
		th.check_eq("PS3-julius-1: stroke %d is not cut" % st, [a.locks_movement, a._landing_cuts_swing()], [true, false])
		a._land_as_stand_swing()
		var want: int = a._opd(JuliusAttack.LAND_ANIM[JuliusAttack.STROKE_ANIM[st]])
		th.check_eq("PS3-julius-1: stroke %d converts to a stand swing" % st, [a.attacking, a.air, a.body_ids[0]], [true, false, want])
		a.cancel()
	p.get_parent().queue_free()
	await physics_frame

func _use_voices(p: Player, local_row: int) -> Array:
	var id := ItemCatalog.THRESHOLDS[ItemDef.KIND_USE - 1] + local_row
	SePlayer.played.clear()
	UseItem.apply_effect(p, ItemDef.of(id))
	return SePlayer.played.filter(func(c): return String(c).begins_with("VX_SOM_ETC"))   # Amanita also poisons: its own cues are not the use voice

func _soma_voice() -> void:
	SePlayer.enabled = false
	var p := _player(1)
	await physics_frame
	th.check_eq("PS3-soma-1: Amanita (row 0x3b) plays VX_SOM_ETC2", _use_voices(p, 0x3b), ["VX_SOM_ETC2"])
	th.check_eq("PS3-soma-1: Beef Curry (row 0x3c) plays VX_SOM_ETC1", _use_voices(p, 0x3c), ["VX_SOM_ETC1"])
	th.check_eq("PS3-soma-1: other use-items (row 0, 0x3a) are silent", [_use_voices(p, 0), _use_voices(p, 0x3a)], [[], []])
	p.get_parent().queue_free()
	await physics_frame

func _soma_palette() -> void:
	var p := _player(1)
	await physics_frame
	var a := p.attack as SomaAttack
	var knuckle := ItemDef.of(ItemCatalog.THRESHOLDS[ItemDef.KIND_WEAPON - 1] + 0x33)
	th.check_eq("PS3-soma-2: row 0x33 is a knuckle weapon", knuckle != null and knuckle.item_name == "Mach Punch", true)
	p.set_variant(3)
	_check_weapon(a, knuckle, 3)
	_check_weapon(a, ItemDef.of(ItemCatalog.THRESHOLDS[ItemDef.KIND_WEAPON - 1] + 0x0c), 0)
	p.get_parent().queue_free()
	await physics_frame

## A new swing picks a row once, and keeps it across frame updates.
func _check_weapon(a: CharacterAttack, item: ItemDef, row: int) -> void:
	a.set_weapon(item)
	a._start()
	var material := a.spr.material as ShaderMaterial
	var offsets: Array = []
	for i: int in 4:
		a.tick = i
		a._show()
		offsets.append(material.get_shader_parameter("palette_offset") if material != null else 0)
	th.check_eq(item.item_name + " keeps its palette", offsets, [row, row, row, row])
	a.cancel()

func _other_palettes() -> void:
	var p := _player(7)
	await physics_frame
	var other := _player(7)
	await physics_frame
	other.set_variant(3)
	other.attack._start()
	for colour: int in CharacterDef.COLOURS:
		p.set_variant(colour)
		_check_weapon(p.attack, ItemDef.of(CharlotteAttack.BOOK_ID), 2 * colour)
	var other_material := other.attack.spr.material as ShaderMaterial
	th.check_eq("other player's book keeps its colour", other_material.get_shader_parameter("palette_offset"), 6)
	other.get_parent().queue_free()
	p.get_parent().queue_free()
	await physics_frame
	p = _player(2)
	await physics_frame
	p.set_variant(3)
	var rows: Dictionary = {12: 7, 6: 14, 25: 28, 47: 0}
	for index: int in rows:
		_check_weapon(p.attack, ItemDef.of(ItemCatalog.THRESHOLDS[ItemDef.KIND_WEAPON - 1] + index), rows[index])
	p.get_parent().queue_free()
	await physics_frame

func _animation_modes() -> void:
	for ch: int in [1, 2]:
		var p := _player(ch)
		await physics_frame
		p.on_ground = false
		p.fy = 250.0
		p.position.y = p.fy
		p.air = Player.Air.KICK
		for horizontal: float in [0.0, 1.0]:
			p.kick_vx = horizontal
			p._physics_process(Player.DT)
			var kick_id: int = 0x2d if horizontal == 0.0 else 0x2e
			var name: String = "a%03d" % p.def.opd_of(kick_id)
			th.check_eq(p.def.key + " kick holds " + name, [String(p.spr.animation), p.spr.sprite_frames.get_animation_loop(name)], [name, false])
		var mismatches: Array[int] = []
		var table: Array = CharacterDef.animmap()[p.def.key].map
		for id: int in table.size():
			var opd := p.def.opd_of(id)
			if opd < 0:
				continue
			p._play_dll(id)
			var n := "a%03d" % opd
			if p.spr.animation != n or p.spr.sprite_frames.get_animation_loop(n) != (p.def.mode_of(id) == 2):
				mismatches.append(id)
		th.check_eq(p.def.key + " DLL loop modes", mismatches, [])
		p.get_parent().queue_free()
		await physics_frame
