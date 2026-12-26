# Tool: random menu input through the whole game from the title: menus, shop, Grimoire, compendiums, settings, lobby, online pages, stage with pause menu.
# APPDATA=<empty dir> godot --headless --fixed-fps 60 --path godot --script res://tests/tools/menu_fuzz.gd -- <seconds> <seed> [rich]
# Always run it with its own APPDATA: it saves, buys and changes settings. The server address is set to a dead local port, so nothing leaves the machine.
# Judged by the engine output (SCRIPT ERROR / ERROR lines), by the printed list of screens reached and by BAD lines (a screen that reacts to nothing for 60 s,
# nodes that pile up). "rich": the save owns 9 of everything and money. "empty", "full", "lost" or
# "broke": an odd save, made again at every jump, and mostly Shop and Grimoire (_odd_save). A stage ends by itself after 4 to 14 s (cleared, time over or
# death, so the results pages come) and is left for the main menu after 50 s, the online pages after 12 s. Exit leads to the title here. Every 20 to 45 s the run
# goes to another page as another character.
extends SceneTree
const W := {"menu_up": 9, "menu_down": 14, "menu_left": 7, "menu_right": 9, "menu_ok": 24, "menu_cancel": 9, "menu_x": 4, "menu_y": 4, "menu_lb": 3, "menu_rb": 3,
	"menu_lt": 2, "menu_rt": 2}

func _init() -> void:
	SePlayer.enabled = false
	OnlineConfig._args_done = true
	OnlineConfig.server_url = "http://127.0.0.1:9"
	var a := OS.get_cmdline_user_args()
	var secs := float(a[0]) if a.size() > 0 else 60.0
	seed(int(a[1]) if a.size() > 1 else 1)
	change_scene_to_file("res://main/game_view.tscn")
	for i in 10: await process_frame
	if "rich" in a:
		var sv := SaveData.current()
		for i in SaveData.ITEM_COUNT:
			if ItemDef.of(i) != null: sv.set_count(i, 9)
		sv.set_gold(9999999)
	var flow: Node = GameView.current.view.get_child(0)
	for k in ["empty", "full", "lost", "broke"]:
		if k in a: odd = k
	_odd_save(a)
	var pool := []
	for k in W:
		for i in W[k]: pool.append(k)
	var seen := {}
	var stage_t := 0.0
	var last_sig := ""
	var same_t := 0.0
	var peak := 0
	var jump_t := 30.0
	var end_at := 0.0
	var t := 0.0
	while t < secs:
		var act: String = pool.pick_random()
		var keys := InputMap.action_get_events(act).filter(func(x: InputEvent) -> bool: return x is InputEventKey and (x.physical_keycode != KEY_ESCAPE or flow.current_name != "stage"))
		var ev: InputEventKey = keys.pick_random().duplicate()   # Esc in a stage quits a debug build
		if flow.current_name == "stage" and randf() < 0.12:
			ev = InputEventKey.new()
			ev.physical_keycode = KEY_ENTER   # pause
		ev.keycode = ev.physical_keycode
		ev.pressed = true
		Input.parse_input_event(ev)
		var n := randi_range(2, 6) if randf() < 0.93 else randi_range(35, 70)   # now and then held into the repeat
		for i in n: await process_frame
		ev = ev.duplicate()
		ev.pressed = false
		Input.parse_input_event(ev)
		var w := randi_range(2, 14) if randf() < 0.9 else 70
		for i in w: await process_frame
		var d := float(n + w) / 60.0
		t += d
		var sig: String = flow.current_name
		if flow.current is MainMenu and (flow.current as MainMenu).exit_game.is_connected(flow.quit_game):   # Exit goes to the title here
			(flow.current as MainMenu).exit_game.disconnect(flow.quit_game)
			(flow.current as MainMenu).exit_game.connect(flow.to_title)
		var top: Node = flow.current if flow.current != null and is_instance_valid(flow.current) else flow.stage
		if top != null and is_instance_valid(top):
			for c: Node in [top] + top.find_children("*", "", true, false):
				var s: Script = c.get_script()
				if s != null and (s.resource_path.contains("/ui/") or s.resource_path.contains("/main/")):
					var k := s.resource_path.get_file().get_basename()
					seen[k] = float(seen.get(k, 0.0)) + d
					sig += "|" + k
			sig += str(_state(top))
		same_t = same_t + d if sig == last_sig else 0.0
		if same_t > 60.0 and flow.current_name != "stage":
			print("BAD nothing changes for 60 s in ", flow.current_name, " ", sig.left(300))
			print("STATE ", _vars(flow.current))
			same_t = 0.0
			flow.go("main_menu")
		last_sig = sig
		peak = maxi(peak, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		stage_t = stage_t + d if flow.current_name == "stage" or flow.current_name.begins_with("online") else 0.0
		if stage_t == 0.0:
			end_at = randf_range(4.0, 14.0)
		elif flow.current_name == "stage" and end_at > 0.0 and stage_t > end_at:   # the stage ends: cleared, time over, or the player dies
			end_at = -1.0
			var ses: Array = flow.stage.find_children("*", "StageSession", true, false)
			if not ses.is_empty():
				var how := randi_range(0, 3)
				print("ENDS ", SaveData.sel_chapter, " ", ["clear", "clear", "time over", "death"][how])
				if how < 2: ses[0].end(1)
				elif how == 2: ses[0].end(-1)
				else: ses[0].local_player().damage.take_hit(99999.0, ses[0].local_player().position.x + 20.0)
		if stage_t > (50.0 if flow.current_name == "stage" else 12.0):
			flow.go("main_menu")
		jump_t -= d
		if jump_t <= 0.0:   # enter somewhere else, as another character
			jump_t = randf_range(25.0, 70.0)
			SaveData.sel_chapter = randi_range(1, 6)
			SaveData.sel_hard = randf() < 0.3
			for i in 30: await process_frame
			SaveData.sel_char = randi_range(1, 11)
			_odd_save(a)
			flow.go((["main_menu", "lobby", "help", "help", "stage", "stage", "ending"] if odd == "" else ["lobby", "lobby", "lobby", "lobby", "stage", "help"]).pick_random())
			if odd != "" and flow.current is SoloLobby:   # straight into the pages that read the items
				for i in 60: await process_frame
				if flow.current is SoloLobby and flow.current.mode == SoloLobby.Mode.LOBBY: flow.current.call(["_open_shop", "_open_grimoire"].pick_random())
	print("END ", t)
	print("SEEN ", ", ".join(seen.keys().map(func(k: String) -> String: return "%s %d" % [k, seen[k]])))
	print("NODES peak ", peak, " end ", int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), " in ", flow.current_name)
	quit()

func _vars(n: Node) -> String:
	var out := []
	for p in n.get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_INT, TYPE_BOOL, TYPE_STRING, TYPE_FLOAT, TYPE_OBJECT]:
			out.append("%s=%s" % [p.name, str(n.get(p.name)).left(40)])
	return ", ".join(out)

var odd := ""

# "empty": nothing owned, equip words cleared; "full": 9 of everything, 99999999 G; "lost": equipped things no longer owned, unknown ids and sort bytes in the
# words; "broke": 1 to 60 G and single copies.
func _odd_save(_a: PackedStringArray) -> void:
	if odd == "": return
	var sv := SaveData.current()
	for i in SaveData.ITEM_COUNT:
		if ItemDef.of(i) == null: continue
		sv.set_count(i, {"empty": 0, "full": 9, "lost": randi_range(0, 1) * randi_range(0, 9), "broke": randi_range(0, 1)}[odd])
	sv.set_gold({"empty": 0, "full": 99999999, "lost": randi_range(0, 99999999), "broke": randi_range(1, 60)}[odd])
	sv.set_cleared(6, false)
	for c in range(1, 12):
		for slot in 15:
			if odd == "empty": sv.set_equip(c, slot, 0)
			elif odd == "lost": sv.set_equip(c, slot, [0, randi_range(1, SaveData.ITEM_COUNT - 1), randi_range(1, 9999), sv.equip(c, slot)].pick_random())
			if odd == "lost": sv.set_sort_choice(c, slot, randi_range(0, 255))

# Cheap fingerprint: every int / bool / String member of the screen and its scripted children
func _state(n: Node) -> int:
	var out := []
	for c: Node in [n] + n.find_children("*", "", true, false):
		if c.get_script() == null: continue
		for p in c.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.type in [TYPE_INT, TYPE_BOOL, TYPE_STRING]:
				out.append(c.get(p.name))
	return hash(out)
