# Headless test: godot --headless --path godot --script res://tests/coop/skeleton_sprite_sync_test.gd
# V 2026-11-29 (co-op, Richter): the skeleton was drawn sunk into the floor on its own screen and stayed Richter on the other console.
# 1. skl_pl frames keep their offsets (pivot at standing y2 minus 18): the visible bottom of the rest frame sits on the feet for every character.
# 2. The remap comes from the character's own animmap (Richter's walk anim -> skl_pl walk).
# 3. A remote copy follows the PLAYER packet's skeleton bit (NetSession.STATUS_SKELETON): skl_pl sprite on, character sprite back on revive;
#    the copy's bone throw does not read this console's pad.
extends SceneTree
var th := TestHarness.new(self)

func _mk(def_path: String) -> Player:
	var p := Player.new()
	p.def = load(def_path) as CharacterDef
	root.add_child(p)
	p.process_mode = Node.PROCESS_MODE_DISABLED   # no stage here
	return p

func _feet_gap(p: Player) -> float:   # visible bottom of the shown frame minus the feet (0 = on the floor)
	var tex := p.spr.sprite_frames.get_frame_texture(p.spr.animation, p.spr.frame)
	var used := tex.get_image().get_used_rect()
	return p.spr.position.y + used.end.y

func _initialize() -> void:
	var pre := [_mk("res://characters/soma/soma.tres"), _mk("res://characters/richter/richter.tres")]
	var ric := _mk("res://characters/richter/richter.tres")
	var me := _mk("res://characters/soma/soma.tres")
	var copy := _mk("res://characters/richter/richter.tres")
	await process_frame   # Player._ready loads the character sprite
	for path in ["res://characters/soma/soma.tres", "res://characters/richter/richter.tres"]:
		var p: Player = pre[0] if path.contains("soma") else pre[1]
		SkeletonForm.become(p)
		p.spr.animation = &"a%03d" % SkeletonForm.A_REST
		p.spr.frame = 0
		p._place_sprite()
		var g := _feet_gap(p)
		th.check("%s skeleton rest frame bottom on the feet (|gap| <= 2)" % p.def.key, absf(g) <= 2.0, str(g))
		# 0x82449f80: the skeleton sheet looks to the left, so its mirror byte is the other way round than the character's
		var flips := []
		for f in [1, -1]:
			p.facing = f
			p._place_sprite()
			flips.append(p.spr.flip_h)
		th.check_eq("%s skeleton looks where it goes: mirrored to the right, plain to the left" % p.def.key, flips, [true, false])
		p.facing = 1
		for pair in [[9, 0], [0x14, 8], [0x17, 7], [0x1c, 6], [0x20, 6], [0x22, 6], [0x49, 5], [0, 2]]:
			p._play_dll(pair[0])
			var expected := StringName("a%03d" % pair[1])
			th.check_eq("%s skeleton DLL %x sprite and loop" % [p.def.key, pair[0]], [p.spr.animation, p.spr.sprite_frames.get_animation_loop(expected)], [expected, pair[0] != 0x49])
		p._play_dll(9)
		p.spr.frame = 0
		p._place_sprite()
		# skl_pl frame 0, pivot (69,77), top (51,50), hurt box (64,59,8,37).
		th.check_eq("%s skeleton draw and collision use standing bottom minus 18" % p.def.key, [p.spr.position.y, p.body_rect().position.y - p.position.y, p.body_rect().size.y], [-46.0, -37.0, 37.0])
		th.check_near("%s skeleton throw length uses 50 ticks minus endpoint" % p.def.key, p._dll_len(0x49), 49.0 / p.spr.sprite_frames.get_animation_speed(&"a005"), 0.00001)
	var m: Array = CharacterDef.animmap().get("Richter", {}).get("map", [])
	var walk_opd := "a%03d" % int(m[9][0]) if m.size() > 9 and m[9] != null else ""
	var remap := SkeletonForm.remap_for(ric.spr.sprite_frames, "Richter")
	th.check("Richter DLL anim 9 (walk) -> skl_pl walk", walk_opd != "" and remap.get(walk_opd, "") == "a%03d" % SkeletonForm.A_WALK, "%s -> %s" % [walk_opd, remap.get(walk_opd, "")])
	# copy over the network
	copy.use_script = true
	var own_frames := copy.spr.sprite_frames
	var ns := NetSession.new()
	ns.players = [me, copy]
	ns.local_slot = 0
	var rest := "a%03d" % SkeletonForm.A_REST
	var msg := [NetSession.PLAYER, 1, 100.0, 200.0, rest, 0, 1, 80.0, 100.0, false, 10.0, 10.0, NetSession.STATUS_SKELETON | NetSession.STATUS_GROUND]
	ns._apply_player(msg)
	th.check("skeleton bit: copy becomes a skeleton", SkeletonForm.is_skeleton(copy))
	th.check("copy draws skl_pl", own_frames != null and copy.spr.sprite_frames != own_frames and String(copy.spr.animation) == rest)
	th.check("copy keeps the sent HP (80), not the skeleton's 100", copy.hp == 80.0, str(copy.hp))
	var t = copy.get_meta("skel_throw", null)
	th.check("copy's bone throw reads no pad", t != null and not t.is_physics_processing())
	msg[12] = NetSession.STATUS_GROUND
	msg[4] = "a000"
	msg[7] = 300.0; msg[8] = 300.0
	ns._apply_player(msg)
	th.check("bit cleared: copy revived with its own sprite", not SkeletonForm.is_skeleton(copy) and copy.spr.sprite_frames == own_frames)
	th.check("revived copy HP from the packet", copy.hp == 300.0, str(copy.hp))
	th.finish()
