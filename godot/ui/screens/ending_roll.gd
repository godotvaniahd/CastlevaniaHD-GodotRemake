# Staff roll after the chapter 6 clear (pages 0x3e start / 0x3f entries / 0x3e end; docs/menus/ending.md, CONFIRMED unless tagged). A scene of SceneFlow ("ending"):
# Results -> 0x3e start: a riffle page (RifflePage, factor 0.8, SE kind 6 per period) whose ready test is the exe's state machine 0x8241d310 mode 0: music stop (1.0 s fade),
# wait until it is silent, build the credit list (CreditList from credits.json), preload entry 0's pictures, timer to 2.0 s, then menu music group 3 (BGM_007) -> ready;
# the riffle opens entry 0 at its next period end. Each entry is a CreditPage; after the last (or on Start) 0x3e end: a silent riffle, music stop with a 4.0 s fade, on the
# first Normal clear of chapter 6 a 3.0 s fade to black, and after 3.0 s the book closes to the title (`to_title`), otherwise it turns forward to the solo lobby
# (`to_lobby`). The list index (save +0xfb0) is not persisted. No rich presence / gamer-picture award (Xbox only, DECISIONS).
class_name EndingRoll extends Node
signal to_title
signal to_lobby
const START_WAIT := 2.0       # 0x821d8f38: state 5 timer
const END_WAIT := 3.0         # mode 2 state 5 timer (fade length too)
const START_FADE_MS := 1000   # 0x3e start: menu music fade-out
const END_FADE_MS := 4000     # 0x3e end
enum Phase { START, ENTRIES, END, DONE }
var first_clear := false      # save +0xfc9 < 2: the first Normal clear of chapter 6 ends on the title
var japanese := false         # [0x82931b80] == 0: title_m_j instead of title_m_e
var records: Array = []       # credits.json; empty = loaded from the file
var phase := Phase.START
var entries: Array = []
var index := 0
var state := 0                # mode 0 state machine 0x8241d310
var timer := 0.0
var page: Node = null         # the page of the moment
var fade := ColorRect.new()
var fade_layer := CanvasLayer.new()
var ended := false

func _ready() -> void:
	SoloCard.shown = false   # 0x8241c560: 0x82401300(0)
	process_mode = Node.PROCESS_MODE_ALWAYS
	fade_layer.layer = 60
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(fade)
	add_child(fade_layer)
	MenuMusic.stop_all(START_FADE_MS)
	_open_riffle(Callable(self, "start_ready"))

func _open_riffle(ready: Callable, silent := false) -> RifflePage:
	var r := RifflePage.new()
	r.se_on = not silent
	r.ready_test = ready
	r.done.connect(_riffle_done)
	_swap(r)
	return r

# next page linked to the old one first, then the old one is removed (its exit turns nothing back)
func _swap(p: Node) -> void:
	var old := page
	page = p
	add_child(p)
	if old != null:
		remove_child(old)
		old.queue_free()

func _process(dt: float) -> void:
	advance(dt)

func advance(dt: float) -> void:
	match phase:
		Phase.START:
			_start_states(dt)
		Phase.END:
			_end_states(dt)

# 0x8241d310 mode 0: 0/1 music stopped, 2/3 list built, 4 pictures requested, 5 timer to 2.0 s then BGM_007, 6 ready
func _start_states(dt: float) -> void:
	if state <= 1:
		if MenuMusic.active == null or MenuMusic.active.silent():
			state = 2
	if state == 2 or state == 3:
		entries = CreditList.build(records if not records.is_empty() else CreditList.load_records(), japanese)
		state = 5
	if state == 5:
		timer += dt
		if timer >= START_WAIT:
			MenuMusic.select_group(3)   # BGM_007
			state = 6

func start_ready() -> bool:
	return state >= 6

func _riffle_done() -> void:
	if phase == Phase.START:
		phase = Phase.ENTRIES
		index = 0
		_open_entry()
	elif phase == Phase.END:
		_leave()

func _open_entry() -> void:
	var c := CreditPage.new()
	c.entry = entries[index]
	c.index = index
	c.count = entries.size()
	c.finished.connect(_entry_finished)
	c.skipped.connect(_to_end)
	_swap(c)

func _entry_finished() -> void:
	index += 1
	if index < entries.size():
		_open_entry()
	else:
		_to_end()

# 0x3e mode 2: silent riffle that never reports ready; music stop 4.0 s; first clear: fade to black over 3.0 s; leave after 3.0 s
func _to_end() -> void:
	phase = Phase.END
	timer = 0.0
	MenuMusic.stop_all(END_FADE_MS)
	_open_riffle(Callable(self, "never"), true)

func never() -> bool:
	return false

func _end_states(dt: float) -> void:
	timer += dt
	if first_clear:
		fade.color.a = clampf(timer / END_WAIT, 0.0, 1.0)
	if timer > END_WAIT and not ended:
		_leave()

func _leave() -> void:
	if ended:
		return
	ended = true
	phase = Phase.DONE
	if first_clear:
		to_title.emit()
	else:
		to_lobby.emit()
