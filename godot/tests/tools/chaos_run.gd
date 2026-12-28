# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/chaos_run.gd -- 00_00 [seconds] [char id] [seed] [hard] [gear] [boss] [survival]
# One stage, one character with random input, put to a random open spot near an enemy every 4 s, all levers pulled now and then. The run is judged by its log
# (SCRIPT ERROR / ERROR lines) and by the checks printed as BAD: an enemy with a NaN / far away position, a walker inside solid ground for 2 s, too many nodes.
# "gear": every 8 s each of the 15 equipment slots gets a random item the character may wear (weapons, armour, souls, spells, use items), put on as the Grimoire does it.
# "survival": the Survival arena (stage 00_00 with its own set: food, 180 s clock; Gergoth x10 on Hard), two more players of other characters with their own random moves.
# "boss": always put near a boss of the stage (woken by a hit after 3 s); from 60 % of the time on every boss has 1 HP left and is hit once a second, so the death, the chest and the time after it run too.
# Environment ZLOG=1: at the end every kind of drawn world node whose layers add up (own z and an ancestor's z both 30 or more) or that lies at 56 or above, damage numbers left out;
# ZBOX=1: per object class the largest gap (px) between its hit boxes and its picture. ZHITCH=12: every frame over 12 ms and what was made in it. ZCUE=1: the names of all cues started and the scripts of all nodes that were in the tree. ZSND=1: sound on; looping sounds that still run after the aftermath and did not at the start. ZLOG also: what is meant for the front but lies lower, and characters or shots behind the scenery.
extends SceneTree

func _init() -> void:
	SePlayer.enabled = OS.get_environment("ZSND") != ""
	var heard := {}
	var seen := {}
	if OS.get_environment("ZHITCH") != "":
		_watch_frames(float(OS.get_environment("ZHITCH")))
	if OS.get_environment("ZCUE") != "":
		process_frame.connect(func() -> void:
			for q: String in SePlayer.played: heard[q] = true)
		node_added.connect(func(n: Node) -> void:
			var sc: Script = n.get_script()
			while sc != null:
				seen[sc.resource_path.trim_prefix("res://")] = true
				sc = sc.get_base_script())
	GameInput.setup()
	await process_frame
	var a := OS.get_cmdline_user_args()
	var id: String = a[0]
	var secs := float(a[1]) if a.size() > 1 else 60.0
	var ch := maxi(int(a[2]), 1) if a.size() > 2 else 1   # 1 = Soma .. 11
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a[3]) if a.size() > 3 else 1
	var host := Node2D.new()
	root.add_child(host)
	var l := StageLoader.new()
	var team := [{"char": ch, "color": 0}]
	if "survival" in a:
		StageSession.play_mode = StageSession.MODE_SURVIVAL
		for k in 2: team.append({"char": 1 + (ch + 3 * k + 2) % 11, "color": k + 1})
	l.build(host, id, team, 0, "hard" in a)
	var so: StageObjects = l.objs
	var hit: StageHit = so.hit
	var p: Player = so.players[0]
	var mates: Array = so.players.slice(1)
	for m: Player in mates: m.use_script = true
	var gear := "gear" in a
	var by_slot := {}   # slot -> ids the character may put there
	if gear:
		var sv := SaveData.current()
		SaveData.sel_char = ch
		for i in SaveData.ITEM_COUNT:
			if ItemDef.of(i) != null: sv.set_count(i, 9)
		sv.init_all_characters()   # as the main menu does; without it every character fires its start item only
		DebugInventory.model = DebugInventoryModel.for_save(sv, ch)
		host.add_child(DebugInventory.create(p.soul.soul_slots(), p))
		for slot in 15:
			by_slot[slot] = range(SaveData.ITEM_COUNT).filter(func(i: int) -> bool: return ItemDef.of(i) != null and DebugInventory.model.slot_refusal(i, slot) == "")
		print("GEAR ", by_slot.values().map(func(v: Array) -> int: return v.size()))
	for i in 200: await physics_frame
	_start = _scalars(p)
	var acts := InputMap.get_actions().filter(func(n: StringName) -> bool: return not String(n).begins_with("ui_") and not String(n).begins_with("menu_"))
	var boss_run := "boss" in a
	var seen_states := []
	var held := {}
	var stuck := {}
	var said := {}
	var nodes0 := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var peak := nodes0
	var loops0 := _loops_now()
	var zlog := OS.get_environment("ZLOG") != ""
	var zbox := OS.get_environment("ZBOX") != ""
	var t := 0
	while t < int(secs * 60.0):
		t += 1
		if t % 6 == 0:
			for k in 2:
				var n: StringName = acts[rng.randi() % acts.size()]
				if held.has(n) or rng.randf() < 0.4:
					Input.action_release(n); held.erase(n)
				else:
					Input.action_press(n); held[n] = true
		if t % 20 == 0:
			for m: Player in mates:
				if not is_instance_valid(m): continue
				m.script_in = Vector3(rng.randi_range(-1, 1), float(rng.randf() < 0.3), float(rng.randf() < 0.2))
				if m.attack != null and rng.randf() < 0.4: m.attack.request(0)
				if m.soul != null and rng.randf() < 0.2: m.soul.request(rng.randi_range(0, 3))
		if boss_run:
			for b in so.bosses:
				if not is_instance_valid(b) or b.removed: continue
				if b is EnemyDracula:   # the controller: his current form fights
					if t == 600: print("DRAC started %s phase %d at %s, player %s, active %s" % [b.started, b.phase, b.position, p.position, b.get("active")])
					b = b._current()
				var st := "%s%s" % [b.get_script().resource_path.get_file().trim_suffix(".gd").right(5) if b.get_script().resource_path.contains("dracula_form") else "", b.get("state")]
				if st not in seen_states: seen_states.append(st)
				if t == 180:
					b.set("aggro", true)
					b.receive_hit(1.0)
				if t > int(secs * 36.0) and t % 60 == 0:
					b.hp = minf(b.hp, 1.0)
					b.receive_hit(50.0)
		if t % 240 == 0:
			var es := so.all_enemies().filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.removed and (not boss_run or e in so.bosses))
			if es.is_empty(): es = mates.filter(func(m: Variant) -> bool: return is_instance_valid(m))   # Survival on Normal has no enemies
			if not es.is_empty() and is_instance_valid(p) and not p.dead:
				var e: Node2D = es[rng.randi() % es.size()]
				for tries in 30:
					var q := e.position + Vector2(rng.randf_range(-160, 160), rng.randf_range(-90, 10))
					if not hit.solid(int(q.x), int(q.y)) and not hit.solid(int(q.x), int(q.y) - 40):
						p.fx = q.x; p.fy = q.y; p.position = q.floor()
						break
			if is_instance_valid(p):
				p.hp = p.max_hp
				if gear: p.mp = p.max_mp   # spells and souls keep firing
		if gear and t % 480 == 1:
			var worn := []
			for slot in 15:
				var ids: Array = by_slot[slot]
				if not ids.is_empty():
					var pick: int = ids[rng.randi() % ids.size()]
					if DebugInventory.model.equip_slot(pick, slot): worn.append(pick)
			DebugInventory.resync()
			print("WEARS %d %s" % [t, worn])
		if t % 700 == 0:
			for c in so.get_children():
				if c is LeverSwitch and rng.randf() < 0.5: c.message()
		await physics_frame
		if zlog and t % 3 == 0: _zscan(so)
		if zbox and t % 2 == 0: _boxscan(so)
		if t % 60 == 0 and GameInput.menu_mode != 0: _close_pages(so)   # else a page opened by chance keeps the input off for the rest of the run
		if t % 30 == 0:
			peak = maxf(peak, Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
			for q: Variant in so.players:
				if is_instance_valid(q) and (not q.position.is_finite() or q.position.x < -100 or q.position.y < -100 or q.position.x > hit.w * 16 + 100 or q.position.y > hit.h * 16 + 100) and not said.has(q):
					said[q] = true; print("BAD far player ", q.def.key, " ", q.position)
			for e in so.all_enemies():
				if not is_instance_valid(e) or e.removed: continue
				if e is EnemyLastBomb and e.state <= EnemyLastBomb.S_READY: continue   # unlaunched: invisible, no box, drifts on as in the original (LastBomb.md case 1)
				var nm: String = e.get_script().resource_path.get_file()
				if not e.position.is_finite() or e.position.x < -400 or e.position.y < -400 or e.position.x > hit.w * 16 + 400 or e.position.y > hit.h * 16 + 400:
					if not said.has(nm): said[nm] = true; print("BAD far ", nm, " ", e.position, " state ", e.get("state"))
				if e.get("exe_terrain") != null and e.exe_terrain.registered and e.hp > 0.0:
					var tr: EnemyTerrain = e.exe_terrain   # the middle of the body: between the head and foot probes (a flyer's point is its centre), else 12 px above the feet
					var pt: Vector2 = e.position + e.exe_pt + ((tr.feet[0] + tr.heads[0]) * 0.5 if tr.n_feet > 0 and tr.n_heads > 0 else Vector2(0, -12))
					stuck[e] = stuck.get(e, 0) + 1 if hit.tile_px(int(pt.x), int(pt.y)) == 3 else 0
					if stuck[e] == 4:
						print("BAD in the ground ", nm, " ", e.position, " state ", e.get("state"))
						for c in so.get_children():   # a flesh block: does the enemy touch it at all?
							if c is GimmickCell and c.hurt_rect().has_point(pt): print("CELL type %d state %s broken %s rect %s, touched by %d of %d boxes" % [c.type, c.state, c.broken, c.hurt_rect(), e.contact_boxes().filter(func(b: Variant) -> bool: return HitCheck.overlap(b, c.hurt_rect())).size(), e.contact_boxes().size()])
	for k in _zhi: print("ZHI ", k)
	for k in _gap: print("GAP %d %s %s" % [_gap[k][0], k, _gap[k][1]])
	for n in held: Input.action_release(n)
	await _aftermath(so, hit)
	if SePlayer.enabled:
		var now := _loops_now()
		for c in now:
			if now[c] > int(loops0.get(c, 0)): print("LOOP %s: %d still running (%d at the start)" % [c, now[c], loops0.get(c, 0)])
	if boss_run: print("BOSS %s left %d, stage done %s, states %s" % [so.bosses.map(func(b: Variant) -> String: return b.get_script().resource_path.get_file() if is_instance_valid(b) else "gone"), so.bosses.filter(func(b: Variant) -> bool: return is_instance_valid(b) and not b.removed).size(), so.boss_flag, seen_states])
	if OS.get_environment("ZCUE") != "":
		print("CUES " + " ".join(heard.keys()))
		print("SEEN " + " ".join(seen.keys()))
	print("DONE %s char %d: %d s, enemies left %d, nodes %d -> peak %d" % [id, ch, int(secs), so.all_enemies().filter(func(e: Variant) -> bool: return is_instance_valid(e) and not e.removed).size(), nodes0, peak])
	quit()

# looping sounds that play now: cue -> how many
# ZHITCH=<ms>: every frame that takes longer, with the scripts of the nodes that entered the tree in it (summed up at the end by the first script)
var _born := {}
var _last_us := 0
func _watch_frames(limit: float) -> void:
	node_added.connect(func(n: Node) -> void:
		var sc: Script = n.get_script()
		if sc != null: _born[sc.resource_path.get_file()] = _born.get(sc.resource_path.get_file(), 0) + 1)
	process_frame.connect(func() -> void:
		var now := Time.get_ticks_usec()
		if _last_us > 0 and (now - _last_us) / 1000.0 > limit:
			print("HITCH %.0f ms frame %d: %s" % [(now - _last_us) / 1000.0, Engine.get_process_frames(), str(_born).left(230)])
		_last_us = now
		_born.clear())

func _loops_now() -> Dictionary:
	var out := {}
	for e in SePlayer._active:
		if SePlayer._live(e) and e.node.stream is AudioStreamOggVorbis and e.node.stream.loop: out[e.cue] = out.get(e.cue, 0) + 1
	return out

var _gap := {}

## The drawn sprites under `n` in stage coordinates.
func _pictures(n: Node, out: Array) -> void:
	if n is CanvasItem and (not (n as CanvasItem).visible or (n as CanvasItem).modulate.a < 0.02): return
	if n is Sprite2D and n.texture != null: out.append(n.get_global_transform() * n.get_rect())
	elif n is AnimatedSprite2D and n.sprite_frames != null and n.sprite_frames.has_animation(n.animation):
		var tx: Texture2D = n.sprite_frames.get_frame_texture(n.animation, n.frame)
		if tx != null: out.append(n.get_global_transform() * Rect2(n.offset - (tx.get_size() * 0.5 if n.centered else Vector2.ZERO), tx.get_size()))
	for c in n.get_children(): _pictures(c, out)

func _boxscan(top: Node) -> void:
	for n in top.get_children():
		if not n is Node2D or n is Player or not n.has_method("hit_rects") or n.is_queued_for_deletion() or not n.visible: continue
		var pics := []
		_pictures(n, pics)
		if pics.is_empty(): continue
		for h in n.hit_rects():
			var b: Rect2 = h if h is Rect2 else (Rect2(h.center - Vector2(h.radius, h.radius), Vector2(h.radius, h.radius) * 2.0) if h is HitCircle else Rect2())
			if b.size == Vector2.ZERO: continue
			var best := INF
			for q: Rect2 in pics:
				var dx := maxf(maxf(q.position.x - b.end.x, b.position.x - q.end.x), 0.0)
				var dy := maxf(maxf(q.position.y - b.end.y, b.position.y - q.end.y), 0.0)
				best = minf(best, maxf(dx, dy))
			var nm: String = n.get_script().resource_path.get_file()
			if best > _gap.get(nm, [0.0])[0]: _gap[nm] = [best, "box %s picture %s state %s" % [b, pics[0], n.get("state")]]

var _zhi := {}

func _scenery(n: Node, top: Node) -> bool:
	while n != null and n != top:
		var sc: String = n.get_script().resource_path if n.get_script() != null else ""
		if sc.begins_with("res://gimmicks/") or sc.begins_with("res://stage/"): return true
		n = n.get_parent()
	return false

func _zscan(top: Node) -> void:
	var st: Array = top.get_children()
	while not st.is_empty():
		var n: Node = st.pop_back()
		if n is CanvasLayer or n is DamageNumber or not n is CanvasItem or not (n as CanvasItem).visible:
			continue
		st.append_array(n.get_children())
		var z := 0
		var high := 0
		var c: Node = n
		while c is CanvasItem:
			z += c.z_index
			if c.z_index >= 30: high += 1
			if not c.z_as_relative: break
			c = c.get_parent()
		if high < 2 and z < 56 and not (high == 1 and z < 29) and z > -1100: continue   # meant for the front layer, but under a node of a lower one; behind the scenery's band
		if z <= -1100 and _scenery(n, top): continue
		if not ((n is Sprite2D and n.texture != null) or n is AnimatedSprite2D or n.has_method("_draw")): continue
		var who := []
		c = n
		while c != null and c != top and who.size() < 4:
			who.append((c.get_script().resource_path.get_file() if c.get_script() != null else c.get_class()) + ("" if c.z_index == 0 else ":%d" % c.z_index) if c is CanvasItem else c.get_class())
			c = c.get_parent()
		_zhi["%d %s" % [z, " < ".join(who)]] = true

var _start := {}   # the player's plain values before the chaos

func _scalars(p: Node) -> Dictionary:
	var out := {}
	for c: Node in [p] + p.get_children():
		if c.get_script() == null: continue
		for q in c.get_property_list():
			if q.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and q.type in [TYPE_INT, TYPE_BOOL, TYPE_FLOAT, TYPE_STRING, TYPE_OBJECT, TYPE_NIL]:
				out[("" if c == p else c.get_script().resource_path.get_file().get_basename() + ".") + q.name] = c.get(q.name)
	return out

func _close_pages(so: StageObjects) -> void:   # the fountain's pages, closed as B does (this tool works no menu)
	for f in so.find_children("*", "GimmickFountain", true, false):
		if f.menu_open:
			if f.grimoire != null: f.grimoire.queue_free()
			f.close_menu()

# When it is over: every enemy dies in the middle of what it does, nobody presses anything for 15 s; then the player must stand there as usual, walk both
# ways and jump. Finds poses, holds, speeds and looks that outlive their cause.
func _aftermath(so: StageObjects, hit: StageHit) -> void:
	var p: Player = so.players[0]
	if not is_instance_valid(p) or p.dead or GameInput.stage_lock:
		print("AFTER skipped (dead or stage over)")
		return
	for i in 900:
		if i % 30 == 0:
			if is_instance_valid(p): p.hp = p.max_hp
			for e in so.all_enemies():   # also those the zones bring back
				if is_instance_valid(e) and not e.removed and e.hp > 0.0:
					e.hp = 1.0
					e.receive_hit(9999.0)
		await physics_frame
	if p.dead or GameInput.stage_lock:
		print("AFTER skipped (dead or stage over)")
		return
	for i in 12:   # stone has no timer: ten presses break it
		Input.action_press("down")
		for k in 3: await physics_frame
		Input.action_release("down")
		for k in 3: await physics_frame
	for i in 60: await physics_frame
	if GameInput.menu_mode != 0:   # random input opened the fountain's page (this tool works no menu): closed as B does
		_close_pages(so)
		for i in 60: await physics_frame
		if GameInput.menu_mode != 0: print("BAD the input stays off: menu mode ", GameInput.menu_mode)
	for i in 600:   # he may still be falling down a shaft (the tower whose floors Gergoth broke)
		if (p.on_ground and p.held_by == null) or p.dead: break   # nor inside an iron maiden
		await physics_frame
	for m in so.iron_maidens:   # a walk-in trap that takes him again and again: the checks below would run inside it (seed 1268)
		if m.position.distance_to(p.position) < 160.0 and not p.dead:
			print("AFTER moved from an iron maiden at ", m.position)
			var at := so.start_point(0)
			p.fx = at.x; p.fy = at.y; p.position = at
			for i in 60: await physics_frame
			break
	var info := "%s at %s state %d ground %s visible %s alpha %.2f modulate %s held %s possessed %s ailments %s" % [p.def.key, p.position, p.exe_state, p.on_ground, p.visible, p.modulate.a,
		p.modulate, p.held_by, p.possessed_by, p.ailments.has if p.ailments != null else []]
	if p.damage != null: p.damage.post_inv = 60.0   # a touch now would swallow the key press (0.2 s flinch, seed 9409)
	for i in 30: await physics_frame
	var bad := []
	if not p.on_ground: bad.append("not on the ground")
	if not p.is_visible_in_tree() or p.modulate.a < 0.99: bad.append("not visible")
	if p.held_by != null or p.possessed_by != null: bad.append("held")
	if Engine.time_scale != 1.0: bad.append("time %.2f" % Engine.time_scale)
	var span := 0.0
	for dir: String in ["right", "left", "right"]:
		var x0 := p.position.x
		Input.action_press(dir)
		for i in 45:
			await physics_frame
			span = maxf(span, absf(p.position.x - x0))
		Input.action_release(dir)
		for i in 20: await physics_frame
	if span < 24.0: bad.append("does not walk (%.1f px)" % span)
	for i in 40: await physics_frame
	var y0 := p.position.y
	var up := 0.0
	Input.action_press("jump")
	for i in 40:
		await physics_frame
		up = maxf(up, y0 - p.position.y)
	Input.action_release("jump")
	var roof := range(1, 7).any(func(k: int) -> bool: return hit.solid(int(p.position.x) - 10, int(p.position.y) - 16 * k) or hit.solid(int(p.position.x) + 10, int(p.position.y) - 16 * k))
	if up < 8.0 and not roof: bad.append("does not jump (%.1f px)" % up)
	if not bad.is_empty():   # what is different from the start
		var now := _scalars(p)
		print("DIFF ", ", ".join(now.keys().filter(func(k: String) -> bool: return str(now[k]) != str(_start.get(k))).map(func(k: String) -> String: return "%s %s -> %s" % [k, _start.get(k), now[k]])))
	print("AFTER ok " if bad.is_empty() else "BAD after: %s; " % ", ".join(bad), info)
