# switch (set.dat class, init 0x823a7b80, vtable 0x821e7658): the RT lever that drives elevator / drawBridge / sluice children.
# Decoded (exe 0.0.2.4, CONFIRMED unless tagged): init x = +0xec, y = snapFloor(x, y, 0x40) +0xf0; p0 -> +0xe8 (sprite set:
# p0 != 0 frame 1 "sw00_off", else 7 "sw01_off"), p1 -> +0xe9 one-shot (use flag cleared after the first throw), p2 -> +0xea = +0xfc
# start position; p3, p4 != 0 -> use box x +-p3, y - p4 .. y (+0xfd).
# Update vt+0x1c 0x823a7e18 (state +0xe4): 0 setup -> 1 wait for the stage start (vt+0x50, StageObjects.on_stage_start) -> 2 idle: requested (+0xfc) != current (+0xea) -> sound 0xe6,
# state 3; 3 throw: t*5 >= 1 (0.2 s) -> current = !current, send 0x20a(byte current) to every child (0x823a82d0), state 4;
# 4: 0.1 s -> 2. Messages (0x823a8158): 0x209 -> requested = !current (RT use), 0x20a -> requested = byte; one request per frame.
# vt+0x10 0x823a7d70: in state 2 with a box, a player inside it posts message 0x106 (INFERRED: the RT prompt); RT then sends 0x209
# (INFERRED, same RT path as the chest).
# Draw (0x823a8048, checklist run 1): base = still frame 0 (sw00_stage) for both sets, depth 5000; lever = still frame 1 (p0 != 0) or 7, depth 5000 + 65.536 x 0.5 = 5032.768,
# ROTATED about the sprite origin by the angle +0xf8 = progress x -pi/2 (progress reversed when it was on; -pi/2 on, 0 off); layer 3. On screen -pi/2 of the y-up render
# space is a quarter turn clockwise (Godot rotation +pi/2): INFERRED sign. SE 0xe6 at the start of each throw.
class_name LeverSwitch extends Node2D
signal toggled(on: bool)
const DIR := "res://assets/gimmicks/switch"
var p0 := true
var one_shot := false
var usable := true
var locks := 0               # lock count +0x84 (0x20b +1 / 0x20c -1, base 0x82372830 / 0x823728a8; bit 4 of +0x80 while > 0): no prompt, no pull; messages still apply
var current := false        # +0xea
var requested := false      # +0xfc
var half_w := 0
var box_h := 0
var state := 1               # +0xe4: 1 waits for the stage start (vt+0x50), 2 idle, 3 throw, 4 settle
var t := 0.0
var players: Array = []
var so: Node = null          # the stage objects: online, a press is a world event (StageObjects.act) so every console applies it
var use_pressed: Callable = Callable()   # test hook: () -> bool; default = Input "interact" just pressed
var base_spr: Sprite2D = null
var lever_spr: Sprite2D = null
var _sf: Dictionary = {}
var prompt: ActionPrompt = null
const PROMPT := "Move lever"                  # text cat 12 idx 33
const SE_THROW := 0xe6                        # SE_GM_SWITCH_KIRIKAE
var lever_pivot: Node2D = null                # the lever rotates about the object origin (x, y)

static func add_to(so: Node, o: Dictionary) -> LeverSwitch:
	var s := LeverSwitch.new()
	var p: Array = o.params
	s.p0 = int(p[0]) != 0 if p.size() > 0 else true
	s.one_shot = int(p[1]) != 0 if p.size() > 1 else false
	s.current = int(p[2]) != 0 if p.size() > 2 else false
	s.requested = s.current
	if p.size() > 4 and int(p[3]) != 0 and int(p[4]) != 0:
		s.half_w = int(p[3]); s.box_h = int(p[4])
	var x := int(o.x)
	s.position = Vector2(x, so.snap_floor(x, int(o.y)) if so.hit else int(o.y))
	s.players = so.players
	s.so = so
	so.add_child(s)
	s.build()
	if so.has_method("on_stage_start"):
		so.on_stage_start(s.stage_start)   # Update state 1 waits for vt+0x50
	else:
		s.stage_start()                     # a test parent without the hook: started at once
	return s

func stage_start() -> void:   # 0x8247c3b0: state 1 -> 2 (idle: prompt, pulls and queued requests from now on)
	if state == 1:
		state = 2

func build() -> void:
	prompt = ActionPrompt.new(PROMPT)
	prompt.visible = false
	add_child(prompt)
	if not FileAccess.file_exists(DIR + "/object.json"):
		return
	_sf = JSON.parse_string(FileAccess.get_file_as_string(DIR + "/object.json"))
	var mat := OpdLoader.make_material(DIR)
	z_index = DrawOrder.layer_depth(3, 5000.0)   # base depth [0x82923664] = 5000, lever 5032.768: layer 3, the enemy-low band (children draw in order: lever over the base)
	base_spr = _frame_sprite(0, mat, self)
	lever_pivot = Node2D.new()
	add_child(lever_pivot)
	lever_spr = _frame_sprite(1 if p0 else 7, mat, lever_pivot)
	_draw_lever()

func _frame_sprite(i: int, mat: Material, parent: Node) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.material = mat
	parent.add_child(s)
	_set_frame(s, i)
	return s

func _set_frame(s: Sprite2D, i: int) -> void:
	var f: Dictionary = _sf.frames[i]
	s.texture = load(DIR + "/" + f.png)
	s.position = Vector2(f.ox, f.oy)

# The lever angle +0xf8 (exe sign, y-up render space): state 3 = progress x -pi/2, reversed when the lever was on; otherwise -pi/2 on, 0 off.
func angle() -> float:
	if state == 3:
		var prog := clampf(t * 5.0, 0.0, 1.0)
		return -PI / 2.0 * ((1.0 - prog) if current else prog)
	return -PI / 2.0 if current else 0.0

func _draw_lever() -> void:
	if lever_pivot != null:
		lever_pivot.rotation = -angle()   # screen: a quarter turn clockwise when on (sign INFERRED)

func use_rect() -> Rect2:
	return Rect2(position.x - half_w, position.y - box_h, half_w * 2, box_h)

# 0x82372980 -> 0x825ffa78: the point tested is the player's body centre (0x82448730), not the feet; all four edges count.
# Shared by the other users of that routine (warp mirror, ceiling guillotine, iron maiden, searchSwitch).
static func centre_in(r: Rect2, p: Node2D) -> bool:
	var c: Vector2 = p.body_rect().get_center()
	return c.x >= r.position.x and c.x <= r.end.x and c.y >= r.position.y and c.y <= r.end.y

func _in_box(p: Node2D) -> bool:
	if not is_instance_valid(p) or p.get("dead"):
		return false
	return centre_in(use_rect(), p)

func lock() -> void:   # 0x20b
	locks += 1

func unlock() -> void:   # 0x20c
	locks = maxi(locks - 1, 0)

func message(on = null) -> void:   # 0x209 (null) / 0x20a (byte)
	requested = (not current) if on == null else bool(on)

func _player_in_box() -> bool:
	if half_w == 0:
		return false
	for p in players:
		if _in_box(p):
			return true
	return false

func _net_on() -> bool:
	return so != null and so.net_act.is_valid()

func _local_in_box() -> bool:   # online only the local player's own press counts (the others press on their consoles)
	return _prompt_player() != null

# The player the prompt hangs over: the local one online, else the first one inside the use box.
func _prompt_player() -> Node2D:
	if half_w == 0:
		return null
	if _net_on():
		var lp: Node2D = so.local_player()
		if lp != null and _in_box(lp):
			return lp
		return null
	for p in players:
		if _in_box(p):
			return p
	return null

# vt+0x10 0x823a7d70 posts 0x106 in state 2 with a player in the box; the player's handler 0x82460b38 -> 0x824617a8 builds the prompt object with
# text id 0xc0021 = cat 12 idx 33 "Move lever" (CONFIRMED by the same table: 0xc0023 of the book prompt 0x108 = idx 35 "Open book").
func _update_prompt() -> void:
	if prompt == null:
		return
	var p: Node2D = _prompt_player() if (usable and state == 2 and locks == 0) else null
	if p != null and ActionPrompt.claim(p, ActionPrompt.KIND_LEVER, self):
		prompt.show_to(p)
	else:
		prompt.visible = false
		ActionPrompt.release_all(self)

func _act() -> void:
	if _net_on():
		so.act(self, "press")
	else:
		message()

func _pressed() -> bool:
	if use_pressed.is_valid():
		return use_pressed.call()
	return InputMap.has_action("interact") and GameInput.just("interact")

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	_update_prompt()
	match state:
		2:
			if usable and locks == 0 and _local_in_box() and (prompt == null or prompt.can_confirm()) and _pressed():
				_act()
			if requested != current:
				if one_shot:
					usable = false
				state = 3
				t = 0.0
				SePlayer.play(SE_THROW, global_position)   # sound 0xe6 at the start of the throw
				_draw_lever()
		3:
			t += dt
			_draw_lever()
			if t * 5.0 >= 1.0:
				current = not current
				toggled.emit(current)
				state = 4
				t = 0.0
				_draw_lever()
		4:
			t += dt
			if t * 10.0 >= 1.0:
				t = 0.0
				state = 2
