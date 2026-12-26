# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/gimmick_sweep.gd -- <stage> <char 1..11> [hard]
# The player is put to every gimmick of the stage in turn (enemies dead), walks through it both ways, presses up, down, interact, attack and jump there, and
# must be able to walk and jump again afterwards.  On Hard the Iron Maiden kills (max HP, ironMaiden.md): that ends a run. A page or prompt that takes the input is closed. Prints BAD with the gimmick when he cannot.
extends SceneTree
var p: Player
var so: StageObjects
var hit: StageHit

func _init() -> void:
	SePlayer.enabled = false
	GameInput.setup()
	await process_frame
	var a := OS.get_cmdline_user_args()
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	SaveData.sel_char = int(a[1])
	l.build(host, a[0], [{"char": int(a[1]), "color": 0}], 0, "hard" in a)
	so = l.objs
	hit = so.hit
	p = so.players[0]
	for i in 240: await physics_frame
	p.damage.stage_over = true   # nothing hurts him here
	p.damage.died.connect(func() -> void:
		print("DIED at ", p.position, " hp ", p.hp)
		print_stack())
	var list := so.get_children().filter(func(c: Node) -> bool: return c is Node2D and c.get_script() != null and not c is EnemyBase and c != p and (c.get_script() as Script).resource_path.contains("/gimmicks/") and not (c.get_script() as Script).resource_path.contains("candle"))
	for g: Node in list.filter(func(c: Node) -> bool: return c is GimmickChest and c.type == 4):   # the boss chest ends the stage
		list.erase(g)
		g.queue_free()
	print("GIMMICKS ", list.size())
	var n := 0
	var bad := 0
	for g: Variant in list:
		if not is_instance_valid(g) or g is GimmickBreakWall: continue   # (put inside a wall he stays there)
		if GameInput.stage_lock:
			print("BAD the stage ended (result %d, hp %.0f) before " % [l.session.result, p.hp], g.get_script().resource_path.get_file())
			break
		n += 1
		l.session.hud.elapsed = 0.0
		var nm: String = g.get_script().resource_path.get_file().get_basename()
		var at: Vector2 = g.position
		_kill()
		if not _put(at) and not _put(at + Vector2(0, -48)) and not _put(at + Vector2(40, 0)) and not _put(at + Vector2(-40, 0)): continue
		for i in 20: await physics_frame
		for act: String in ["right", "left", "up", "interact", "down", "attack", "jump", "interact", "left", "right"]:
			Input.action_press(act)
			for i in 24: await physics_frame
			Input.action_release(act)
			for i in 12: await physics_frame
		_kill()
		for i in 240: await physics_frame
		if GameInput.menu_mode != 0:
			for f in so.find_children("*", "GimmickFountain", true, false):
				if f.menu_open:
					if f.grimoire != null: f.grimoire.queue_free()
					f.close_menu()
			for i in 60: await physics_frame
		var why := await _free()
		if why != "":
			bad += 1
			print("BAD %s at %s: %s; player %s state %d anim %s ground %s visible %s alpha %.2f held %s menu %d stone %s" % [nm, at, why, p.position, p.exe_state, p.cur_anim, p.on_ground, p.is_visible_in_tree(),
				p.modulate.a, p.held_by, GameInput.menu_mode, p.stone])
		p.hp = p.max_hp
	print("SWEPT %s char %s: %d gimmicks, %d bad" % [a[0], a[1], n, bad])
	quit()

func _kill() -> void:
	for e in so.all_enemies():
		if is_instance_valid(e) and not e.removed and e.hp > 0.0: e.hp = 1.0; e.receive_hit(9999.0)
	p.hp = p.max_hp

func _put(q: Vector2) -> bool:
	for dy: int in [0, 16, 32]:
		var y := int(q.y) - dy
		if not hit.solid(int(q.x), y - 2) and not hit.solid(int(q.x), y - 40):
			p.fx = q.x; p.fy = y; p.position = Vector2(q.x, y).floor()
			return true
	return false

func _free() -> String:   # "" = he walks (either way) and is seen
	for round in 5:
		for i in 12:
			if not p.stone: break
			Input.action_press("down")
			for k in 3: await physics_frame
			Input.action_release("down")
			for k in 3: await physics_frame
		var x0 := p.position.x
		for dir: String in ["right", "left", "right"]:
			Input.action_press(dir)
			if round > 0: Input.action_press("jump")   # out of a notch in the floor
			for i in 30: await physics_frame
			Input.action_release(dir)
			Input.action_release("jump")
			if absf(p.position.x - x0) > 10.0 and p.is_visible_in_tree() and p.modulate.a > 0.99 and p.held_by == null: return ""
			for i in 10: await physics_frame
		for i in 60: await physics_frame
	return "does not walk" if p.is_visible_in_tree() and p.modulate.a > 0.99 else "not visible"
