extends SceneTree
var th := TestHarness.new(self)

func _clock_ticks(p: Player) -> float:
	var sf := p.spr.sprite_frames
	var n := p.spr.animation
	var total := 0.0
	for i in p.spr.frame: total += sf.get_frame_duration(n, i)
	return total + p.spr.frame_progress * sf.get_frame_duration(n, p.spr.frame)

func _init() -> void:
	GameInput.setup(); GameInput.menu_mode = 1
	await process_frame
	var checked := 0
	for cid in CharacterRegistry.KITS:
		var kit := CharacterRegistry.kit(cid)
		var p := Player.new()
		p.def = kit.player_def(); p.use_script = true
		root.add_child(p); kit.build(p, null, SaveData.new()); p.set_physics_process(false)
		await process_frame
		var data = JSON.parse_string(FileAccess.get_file_as_string(p.def.sprite_dir + "/object.json"))
		var mapping: Array = CharacterDef.animmap()[p.def.key].map
		var count := 0
		for id in mapping.size():
			if mapping[id] == null: continue
			var opd := int(mapping[id][0])
			var mode := int(mapping[id][1])
			p.cur_anim = ""; p._last_dll_anim_id = -1
			p._play_dll(id)
			var n := "a%03d" % opd
			var label := p.def.key + " id %03x" % id
			th.check_eq(label + ": selects original OPD", p.spr.animation, StringName(n))
			th.check_eq(label + ": original loop mode", p.spr.sprite_frames.get_animation_loop(n), mode == 2)
			th.check_near(label + ": native tick rate", p.spr.sprite_frames.get_animation_speed(n), 60.0, 0.00001)
			var total := 0.0
			for step in data.anims[opd].steps: total += float(step.dur)
			# A zero-duration authored step is a real placeholder in the input data;
			# validate its mapping but do not impose a made-up playback length.
			var has_zero := false
			for step in data.anims[opd].steps: has_zero = has_zero or float(step.dur) == 0.0
			if not has_zero and total > 1.0:
				p.spr.set_frame_and_progress(0, 0.0); p._body.playing = true
				p._body.step((total - 1.0 + 0.0001) / 60.0)
				th.check_eq(label + ": endpoint loop/hold", p._body.playing, mode == 2)
				th.check_near(label + ": original endpoint/period", _clock_ticks(p), 0.0001 if mode == 2 else total - 1.0, 0.001)
			count += 1
		checked += count
		print("AUDIT ", p.def.key, " checked ", count, " mapped animation IDs")
		p.queue_free(); await process_frame
	print("TOTAL mapped animation IDs: ", checked)
	th.finish()
