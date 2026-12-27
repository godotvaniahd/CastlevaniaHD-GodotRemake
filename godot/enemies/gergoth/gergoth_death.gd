class_name GergothDeath extends RefCounted
## Gergoth death (vt+0x88 0x82290f48, state 11 0x82294a98), moved out of enemy_gergoth.gd (M10 P4). death_n / _shots stay on EnemyGergoth.

var own: EnemyGergoth

func _init(o: EnemyGergoth) -> void:
	own = o

# vt+0x88 0x82290f48: dies at once unless he is turning (state 1) or falling (state 13); then +0xf3c0 is set and the next state change is the death.
func _on_death() -> void:
	if own.state == EnemyGergoth.S_TURN or own.state == EnemyGergoth.S_FALL:
		own.death_pending = true
		return
	own._on_death_now()

# Shots at the death (CONFIRMED 2026-11-13, docs "Closing pass 4"): the laser beam is stopped into its 1 s fade (0x824e16e0; it keeps hurting
# while it shrinks and follows the head, _death_step). Tongues and the horizontal beam continue independently.
# A held horizontal beam still follows the mouth through its own callback.
func _on_death_now() -> void:
	own.vel = Vector2.ZERO
	var keep: Array = []
	for sh in own._shots:
		if not is_instance_valid(sh):
			continue
		if sh is EnemyGergothBeam:
			sh.stop()
			keep.append(sh)
	own._shots = keep
	own.death_n = 0
	own._enter(EnemyGergoth.S_DEATH)
	own._sound(EnemyGergoth.SE_OUT_BLOOD)   # sub 0 of 0x82294a98: anim 0x19 once, blood sound 0x14d and the cry cue
	own._sound(EnemyGergoth.SE_CRYOUT)
	own.boss_music_stop.emit()   # [0x8291d9d0]+0x24 = 1
	var cue := 0x10 | (own.rng.randi() & 1)
	if own.target != null:
		SePlayer.voice(cue, own.target.position, own.target)   # the local player's FINISH voice (0x82453960); target stands in for the local player
	own.player_voice.emit(cue)

# State 11 sub 1 (0x82294a98): at anim step 2 dust + 0x145 + rumble; when the anim ends (once) dust + 0x14f + rumble, and the enemy is
# finished. The body stays in its last pose and the held companion can continue following the mouth.
func _death_step() -> void:
	own.death_n += 1
	var jok := own.jp != null and not own.jp.wx.is_empty()
	if jok:   # head of 0x82294a98: every update the laser beam is aimed along joint 10 -> joint 15, its start = mouth + 40 d0
		var d0 := (own.jp.joint_pos(15) - own.jp.joint_pos(10)).normalized()
		for sh in own._shots:
			if is_instance_valid(sh) and sh is EnemyGergothBeam and not sh.dead:
				sh.position = own._mouth() + d0 * EnemyGergoth.DEATH_BEAM_K
				sh.dir = d0
	if own.sub == 0 and own.death_n % EnemyGergoth.DEATH_BLOOD_EVERY == 0 and own.get_parent() != null:   # +0xf478: the mouth bleeds until the thud
		var bl := BloodEffect.emitter(own.get_parent(), own._mouth(), 6.0, 300.0, -PI / 2.0, 0.3141593, 200.0)   # 0x822287d8: r 6, 0.1 s, 100, 300, -pi/2 +- 0.1 pi, accel 200
		if bl != null:
			bl.z_index = DrawOrder.EFFECT_ORTHO   # layer 3, depth 65535 (0x82294a98 asks for no layer)
	var dust_at := own.position + (own.jp.joint_pos(EnemyGergoth.DEATH_DUST_JOINT) if jok else Vector2.ZERO)
	if own.sub == 0 and own.jp.step >= EnemyGergoth.DEATH_THUD_STEP:
		own.sub = 1
		own._dust3(dust_at)
		own._sound(EnemyGergoth.SE_CHAKUTI)
		own._rumble(EnemyGergoth.DEATH_SHAKE, EnemyGergoth.Rumble.RIGHT)
	if own.sub == 1 and own.anim_finished():   # once (+0xf449): the body stays in the last pose (no removal in the exe)
		own.sub = 2
		own._dust3(dust_at)
		own._sound(EnemyGergoth.SE_OUT_TAORERU)
		own._rumble(EnemyGergoth.DEATH_END_SHAKE, EnemyGergoth.Rumble.RIGHT)
		own.finished = true
