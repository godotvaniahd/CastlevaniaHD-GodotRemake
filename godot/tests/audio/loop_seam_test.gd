# Loops without a gap: every ogg ends with 2048 pad samples (tools/convert_audio.mjs), so a stream that loops at the end of the file is silent there
# (43 ms in the music, 93 ms in the effects). Which cues loop at all = the loop count of their XACT play event (docs/AUDIO.md "Which cues loop").
extends SceneTree
var th := TestHarness.new(self)

func _longest_silence(s: AudioStreamOggVorbis, from: float, secs: float) -> float:
	var pb := s.instantiate_playback()
	pb.start(from)
	var run := 0
	var best := 0
	for k in int(secs * AudioServer.get_mix_rate() / 1024.0):
		for v in pb.mix_audio(1.0, 1024):
			run = run + 1 if absf(v.x) < 0.0005 else 0
			best = maxi(best, run)
	return best / AudioServer.get_mix_rate()

func _init() -> void:
	await process_frame
	SePlayer.enabled = true
	SePlayer.play_cue("SE_HIT_NL")   # makes the host
	for k in 3: await process_frame
	for c in ["SE_GM_K_HAGURUMA_TOWER_LOOP", "SE_GM_IWA_KOROGARU", "SE_GM_TORROKO_RUN", "SE_BS_GEGOS_NORMALBEAM", "SE_SW_BIBLE"]:
		var h := SePlayer.play_loop_cue(c)
		var s := h.stream as AudioStreamOggVorbis if h != null else null
		th.check("%s loops" % c, s != null and s.loop)
		if s != null:
			var len := s.get_length()
			var gap := _longest_silence(s, maxf(len - 0.4, 0.0), 1.0)
			th.check("  without the pad's silence (%.3f s)" % gap, gap < 0.05)
		SePlayer.stop(h)
	# 0x82591d70 once a second (0x8252cc90): Soma's vacuum follows him, position and distance level
	var vac := SomaSoulPersephone.new()
	root.add_child(vac)
	vac.set_physics_process(false)
	vac.position = SePlayer.listener
	vac._se(true)
	var near_db: float = vac.loop_se.volume_db
	vac.position = SePlayer.listener + Vector2(3000, 0)
	vac._se_follow(0.5)
	var early: bool = vac.loop_se.volume_db == near_db
	vac._se_follow(0.6)
	th.check("held sound: place and level refreshed once a second", early and vac.loop_se.global_position == vac.position and vac.loop_se.volume_db < near_db - 1.0, "%.1f -> %.1f dB" % [near_db, vac.loop_se.volume_db])
	vac.free()
	var once := SePlayer.play_loop_cue("SE_SW_CROSS")
	th.check("SE_SW_CROSS plays once (its event has loop count 0)", once != null and not (once.stream as AudioStreamOggVorbis).loop)
	SePlayer.stop(once)
	SePlayer.enabled = false
	for c in ["BGM_1_1", "BGM_001"]:
		var s := StageBgm.stream(c)
		if s == null:
			continue
		var rate := float(StageBgm._json("res://assets/audio/bgm.json")[c].rate)
		var end := s.beat_count * 60.0 / s.bpm if s.bpm > 0.0 else s.get_length()
		th.check("%s loops at the end of its samples, not of the file" % c, s.loop and absf(s.get_length() - end - 2048.0 / rate) < 0.0005)
	var bj: Dictionary = StageBgm._json("res://assets/audio/bgm.json")
	th.check("title and DLC music have their own level", bj.is_empty() or (bj.has("BGM_001") and bj.values().all(func(v) -> bool: return v.has("db"))))
	var cues: Dictionary = SePlayer._load()["cues"]
	th.check("DLC voices carry the category gain of the base characters' (cue -12.09 dB + category chain)", ["VX_YOK_ATK1", "VX_MAR_ATK1", "VX_JUL_ATK1", "VX_RIC_ATK1"].all(func(c: String) -> bool: return not cues.has(c) or absf(float(cues[c].db) - -7.7) < 0.1))
	var roll := StageBgm.stream("BGM_007")
	th.check("the staff roll music plays once", roll == null or not roll.loop)
	th.finish()
