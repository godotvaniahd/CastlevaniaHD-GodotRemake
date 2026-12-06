# Native 0x82305a40 case 1 preserves +0xf464 (head angle); updates +0xf468 latch instead.
extends SceneTree
var th := TestHarness.new(self)
func _init() -> void:
	var m := EnemyDullahan.new()
	var jp := JntPlayer.new()
	jp.wx.resize(16); jp.wy.resize(16); jp.wa.resize(16)
	for i in 16: jp.sprites.append(Sprite2D.new())
	m.jp = jp; m.head = {"anim": -1, "done": false}; m.hstate = m.H_HAND
	for facing in [-1, 1]:
		m.facing = facing; jp.flip = facing > 0
		for angle in [-1.2, 0.7]:
			jp.sprites[m.HAND].rotation = angle
			m.head_angle = 0.0
			m._head(0.0)
			th.check("held head stays upright while hand turns, facing %s angle %s" % [facing, angle], m.head_angle == 0.0, str(m.head_angle))
		m.head_angle = 0.25
		m._head(0.0)
		th.check("held state preserves stored head angle, facing %s" % facing, m.head_angle == 0.25)
	# Native joint draw 0x823d01a0 stores -joint_angle in sprite +0x38.
	# Head state 1 latches head_angle - hand_sprite_angle; states 2..4 add
	# that latch to the new hand_sprite_angle (0x82305a40).
	m._opd_anims = [{"steps": [{"frame": 0, "dur": 10}]}, {"steps": [{"frame": 0, "dur": 10}]}]
	var part := Sprite2D.new()
	jp.frames = [{"tex": GradientTexture2D.new(), "ox": -4, "oy": -4, "w": 8, "h": 8}]
	m.head.spr = part
	for facing in [-1, 1]:
		var sign := -float(facing)
		m.facing = facing; jp.flip = facing > 0; m.hstate = m.H_HAND
		m.head_angle = 0.2 * sign
		jp.sprites[m.HAND].rotation = 0.6 * sign
		m._head(0.0)
		for state in [m.H_GRAB, m.H_HOLD, m.H_READY]:
			m.hstate = state
			jp.sprites[m.HAND].rotation = 1.1 * sign
			m._head(0.0)
			th.check_near("head state %d retains hand-relative angle, facing %d" % [state, facing], m.head_angle, -0.3 * sign, 0.00001)
		m.head.cur = 0
		m._pdraw(m.head, Vector2.ZERO, m.head_angle, facing > 0, 255)
		th.check_near("native head angle converts to Godot draw rotation, facing %d" % facing, part.rotation, 0.3 * sign, 0.00001)
	part.free()
	for s in jp.sprites: s.free()
	jp.free(); m.spr.free(); m.free()
	th.finish()
