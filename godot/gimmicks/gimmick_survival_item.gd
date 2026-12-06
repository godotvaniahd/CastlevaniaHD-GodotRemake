# survivalItem (Survival sets only; create 0x823a74c0, vtable 0x821e75d8, load 0x823a75d8, init 0x823a7670, spawn step 0x823a76c8, update 0x823a7750, message 0x823a78f8,
# net message 0x823a7920; docs/gimmicks/survivalItem.md "Known so far"). An invisible food spawner: no draw, no box, no sound (slot +0x24 is the empty stub); what the
# player sees and touches is the normal item pickup (flags 1 = never expires).
# - Params: p0 item (setItem packing 0x821d4878[p0 >> 16] + (p0 & 0xffff)), p1 first delay (f32 s), p2 respawn delay (f32 s); +0xec = p1 > 0 ? p1 : p2; position
#   (x, snapFloor(x, y, 64)).
# - Init: p1 <= 0 -> spawn at once. Update: state 0 -> 1; state 1 with no item out: timer += dt, the take flags are cleared at 0.5 x +0xec, timer >= +0xec -> spawn;
#   with an item out: a take (message 0x217 from the pickup) -> +0xec = p2, no item out, timer 0, and p2 <= 0 -> the spawner removes itself.
# Online take = 0x20f -> kind 6 {object id, host byte, 0, 0}, receive only while an item is out (built: `so.act` "take" / `net_take`).
# NOT BUILT: the Survival Item Score (o12 x 10, SURVIVAL.md) which belongs to the Survival mode.
class_name GimmickSurvivalItem extends Node2D

var item_id := 0                # +0xf0
var first_delay := 0.0          # p1
var respawn := 0.0              # p2
var period := 0.0               # +0xec
var timer := 0.0
var state := 0
var pickup: Pickup = null       # +0xfc (null = -1)
var so: Node = null
var spawned := 0
var taken := 0
var remote_taken := 0           # takes by another console (net type 6)
var sent := false               # +0x102: the take message went out (cleared again at half the delay)
var gone := false               # the spawner turned itself off (+0xe = 0, +0x16 = 1)
var started := false            # stage_start() called: the base inactive bit vt+0x50 cleared
var init_done := false          # Init ran (its p1 <= 0 spawn request is not gated)

static func add_to(so_: Node, o: Dictionary) -> GimmickSurvivalItem:
	var g := GimmickSurvivalItem.new()
	var p: Array = o.params
	g.item_id = GimmickCandleRebirth.item_of(int(p[0]))
	# the set.json params are raw u32 bit patterns that GDScript parses as floats: decode through int() (the real data path; a float stays a float in GimmickLight.f32)
	g.first_delay = GimmickLight.f32(int(p[1])) if p.size() > 1 else 0.0
	g.respawn = GimmickLight.f32(int(p[2])) if p.size() > 2 else 0.0
	g.period = g.first_delay if g.first_delay > 0.0 else g.respawn
	var x := int(o.x)
	var y := int(o.y)
	if so_.get("hit") != null:
		y = so_.snap_floor(x, y)
	g.position = Vector2(x, y)
	g.so = so_
	so_.add_child(g)
	if so_.has_method("on_stage_start"):
		so_.on_stage_start(g.stage_start)   # Update state 0 waits for vt+0x50
	else:
		g.stage_start()                     # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50
	started = true

func _spawn() -> void:   # 0x823a76c8: the pickup spawner (flags 1: never expires)
	var pk := Pickup.new()
	pk.id = item_id
	pk.persistent = true
	pk.position = position
	pk.players = so.players
	pk.hit = so.get("hit")
	pk.local_only_of = so   # online each console keeps its own copy and only its own player takes it (0x82374ed0)
	so.add_child(pk)
	pk.collected.connect(_on_collected)
	pickup = pk
	spawned += 1

func _on_collected(_pk, _player) -> void:   # message 0x217 from the pickup (local take, +0x100)
	if pickup == null:
		return
	taken += 1
	pickup = null
	_start_respawn()
	var na = so.get("net_act") if so != null else null
	if na is Callable and (na as Callable).is_valid() and not sent:   # 0x823a7948: online and +0x102 clear -> set it, send gimmick message 0x20f once
		sent = true
		so.act(self, "take")
	if respawn <= 0.0:
		gone = true
		queue_free()

# Remote take (net type 6, vt+0x74 0x823a7920 sets +0x101 / +0x102; the next update sends 0x218 to the pickup = remove it): while an item is out the local copy
# is removed and the respawn timer p2 starts. The taker's own echo finds no item out and does nothing.
func net_take() -> void:
	if pickup == null:
		return
	sent = true
	if is_instance_valid(pickup):
		pickup.done = true
		pickup.queue_free()
	pickup = null
	remote_taken += 1
	_start_respawn()
	if respawn <= 0.0:
		gone = true
		queue_free()

func _start_respawn() -> void:   # after a take: +0xec = p2, no item out, timer 0
	period = respawn
	timer = 0.0

func _physics_process(dt: float) -> void:
	dt = minf(dt, Player.DT_MAX)
	match state:
		0:   # waits for the base inactive bit (vt+0x50) to clear, then state 1, timer 0
			if not init_done:   # Init: p1 <= 0 asks for a spawn at once (the spawn step is not gated by vt+0x50)
				init_done = true
				if first_delay <= 0.0:
					_spawn()
			if started:
				state = 1
				timer = 0.0
		1:
			if pickup == null:
				timer += dt
				if timer >= 0.5 * period:
					sent = false   # the take flags +0x100..+0x102 are cleared at half the delay (0x82103838)
				if timer >= period:
					_spawn()
					timer = 0.0
