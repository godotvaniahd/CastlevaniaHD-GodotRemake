class_name PlayerLook extends RefCounted
## Cape of Invisibility fade / optcam look (BA-T1, CI-1) and the body afterimage trail (DLL effect event 1), moved out of player.gd (M10 P4).
## The fields (invis_fade, body_trail, _invis_mat, ...) stay on Player; Player keeps forwarders for _invis_step and _body_trail_step.

var own: Player

func _init(o: Player) -> void:
	own = o

func _invis_step(dt: float) -> void:
	if own.dead or SkeletonForm.is_skeleton(own):   # 0x82452f48: vt+0x9c (dead) or vt+0xa8 (skeleton) sets +0x6c to 0 at once
		own.invis_fade = 0.0
		_invis_look()
		return
	own.invis_fade = move_toward(own.invis_fade, 1.0 if int(own.equip_stat.get(0x23, 0)) > 0 else 0.0, Player.INVIS_RATE * dt)
	_invis_look()
## CI-1 (EQUIPMENT_EFFECTS.md "Cape of Invisibility"): while the fade is above 0 the body is drawn with the optcam shader (amount = fade, power 0.5, normal blend); at 0 the plain material returns.
## The optcam path has no palette colour offset (the shader decoded from the exe has none), so the colour variant is not shown while it is up.
func _invis_look() -> void:
	if own.spr == null:
		return
	if own.invis_fade > 0.0:
		if own._invis_mat == null:
			own._plain_body_mat = own.spr.material
			own._invis_mat = Optcam.material(own._plain_body_mat, 0.0, 0.5)
			own.spr.material = own._invis_mat
		own._invis_mat.set_shader_parameter("amount", clampf(own.invis_fade, 0.0, 1.0))
	elif own._invis_mat != null:
		own.spr.material = own._plain_body_mat
		own._invis_mat = null
		own._plain_body_mat = null
func _body_trail_step() -> void:
	if own.invis_fade >= 1.0:
		own._trail_cape_off = true
	elif own.invis_fade <= 0.0:
		own._trail_cape_off = false
	if own._trail_cape_off and own.body_trail != null and own.body_trail.shown:
		own.body_trail.stop()
	if own._trail_cape_off:
		return
	if own.def == null or own.def.ability_mask & 2 == 0 or not Player.body_trail_enabled or own.spr == null or own.spr.sprite_frames == null or not own._sprite_placed:
		return
	if own.body_trail == null:
		own.body_trail = AfterimageTrail.new()
		own.body_trail.top_level = true
		own.body_trail.z_index = -1
		own.body_trail.tint_blue = true
		own.body_trail.colour = Color(1, 1, 1, 1)   # +0x68 = -1
		own.body_trail.material = own._plain_body_mat if own._plain_body_mat != null else own.spr.material   # CI-1: never the optcam body material (its quad is set per frame for the body only)
		own.add_child(own.body_trail)
		own.body_trail.start(0.4, 1.0, 0.1)
	if own.dead or SkeletonForm.is_skeleton(own):   # the death Enter pushes event 1 off (dllSoma 0x830a93b0, dllAlucard 0x8301a9b8); gate 0x82464e20: vt+0xa8 (skeleton)
		if own.body_trail.shown:
			own.body_trail.stop()
		return
	if not own.body_trail.shown:
		own.body_trail.start(0.4, 1.0, 0.1)
	var tex := own.spr.sprite_frames.get_frame_texture(own.spr.animation, own.spr.frame)
	if tex != null:
		own.body_trail.set_frame_source(tex, own.spr.position, own.spr.flip_h, false)
		own.body_trail.record_frame(own.global_position, 0.0)
