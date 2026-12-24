# cellController (00_02, 58 objects; create 0x82388048, ctor 0x823880a0, vtable 0x821e5e60, Init 0x82388330, Update 0x82388720, message 0x82389308, online receive 0x82389878;
# docs/gimmicks/cellController.md "RE"). Spawns the p1 x p2 grid of cells of type p0 (gimmick_cell.gd) and sways. No draw, no box, not breakable.
# - Init: cell size 32 / 64 / 128 for p0 % 3 = 0 / 1 / 2; (x, y) rounded to the 16 px grid (remainder < 9 down, else up); cell (i, j) centre = (x0 + i size + size / 2, y0 + j size + size / 2);
#   controller rect = (x0 - 4, y0) .. (x0 + p1 size + 4, y0 + p2 size).
# - Update: clock += dt; the sway is a CONE VECTOR (read 2026-11-16, cellController.md "Sway vector"): a = (pi / 6) cos(pi / 2 t), b = (pi / 6) sin(pi / 2 t), vector = the z axis turned
#   by (a about x, b about y) = (cos a sin b, -sin a, cos a cos b) (lane order / signs strong INFERRED: XNA RollPitchYaw quaternion read; the last VMX step library-matched), 30 deg half angle, one circle
#   per 4 s. A light direction handed to the type 3..5 cells each frame.
# - Hit relay (0x205 to the cells, packed events, 0x210 online batches): offline the Godot cells run their own hit check; online relay_hit / net_recv (bottom of the file).
# The sway vector is the light vector (MaterialParams[0]) of the type 3..5 cells' dchd_normalmap shader (decoded from the PS3 RSX microcode, docs/gimmicks/viscera.md "Shader").
class_name GimmickCellController extends Node2D

const NET_VARS := ["all_broken", "all_dead"]   # online: the sway clock and the frame number are each console's own
var type := 0                  # +0x11c
var cols := 0
var rows := 0
var cell_size := 32
var origin := Vector2.ZERO     # (x0, y0)
var rect := Rect2()            # +0x108..+0x114
var clock := 0.0               # +0x134
var sway_angle := PI / 6.0     # a (about x)
var sway_b := 0.0              # b (about y)
var sway_vec := Vector3(0.0, -sin(PI / 6.0), cos(PI / 6.0))   # +0x124 / +0x128 / +0x12c
var cells: Array = []
var shared_mat: ShaderMaterial = null   # types 3..5: one normal-map material for every cell of the grid (they all take the same light vector)
var light_frame := -1                   # the physics frame the material's light_dir was last set in
var all_broken := false          # +0x120: every cell is broken -> Update (sway, hit relay) is skipped from then on
var all_dead := false            # +0x121: every cell's burst has finished -> the controller ends itself (object word +0xe = 0)

static func snap16(v: int) -> int:   # remainder < 9 down, else up
	var r := v % 16
	return v - r if r < 9 else v - r + 16

static func add_to(so: Node, o: Dictionary) -> GimmickCellController:
	var p: Array = o.params
	var g := GimmickCellController.new()
	g.type = int(p[0])
	g.cols = int(p[1])
	g.rows = int(p[2])
	g.cell_size = [32, 64, 128][g.type % 3]
	g.origin = Vector2(snap16(int(o.x)), snap16(int(o.y)))
	g.position = g.origin
	g.rect = Rect2(g.origin.x - 4.0, g.origin.y, g.cols * g.cell_size + 8.0, g.rows * g.cell_size)
	so.add_child(g)
	for j in g.rows:
		for i in g.cols:
			var c := GimmickCell.add_to(so, g.origin + Vector2(i * g.cell_size + g.cell_size * 0.5, j * g.cell_size + g.cell_size * 0.5), g.type, g)
			g.cells.append(c)
	return g

func step(dt: float) -> void:   # 0x82388720 (sway)
	if all_broken:
		return
	clock += dt
	sway_angle = sin(PI * 0.5 * clock + 1.5 * PI) * (-PI / 6.0)   # (pi / 6) cos(pi / 2 t)
	sway_b = sin(PI * 0.5 * clock + PI) * (-PI / 6.0)             # (pi / 6) sin(pi / 2 t)
	sway_vec = Vector3(cos(sway_angle) * sin(sway_b), -sin(sway_angle), cos(sway_angle) * cos(sway_b))
	_end_rule()

# End rule (tail of Update, cellController.md fix 5): scan the cells; all broken (+0x2858) latches +0x120, all dead (+0x2859, the burst finished) latches +0x121 and the controller
# frees itself. A Godot cell frees itself when its burst ends (the exe's handle then no longer resolves and is skipped): a freed cell counts as broken + dead here, so the last
# cell's burst still ends the controller (read: the exe's dead cell releases itself and the scan skips it = counts as dead).
func _end_rule() -> void:
	var b := true
	var d := true
	for c in cells:
		if not is_instance_valid(c):
			continue
		b = b and c.broken
		d = d and c.dead
	if b:
		all_broken = true
	if d:
		all_dead = true
		queue_free()

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

# ---- online (cellController.md fix 6): handler 0x82389308 packs a 0x205 into one 32-bit event word, the 0x210 batch carries the words, the receiver rebuilds a quantized
# direction and delivers 0x205 to the cell. Here one word per world event (the exe packs up to 60 per message; layout M5/30, INFERRED) through StageObjects.net_send.
const STRONG_FLAG := 205.0   # [0x821dfe5c]: a longer impulse sets the strength flag (enemy-side knock)

static func event_word(cell_index: int, impulse: Vector2) -> int:   # bits 31..16 cell index, byte 1 direction (sign + 2-bit |component x 100| >> 5 per axis), byte 0 strength flag
	var d := impulse.normalized()
	var b := 0
	if d.x < 0.0:
		b |= 1
	b |= ((int(absf(d.x) * 100.0) & 0xff) >> 5) << 1
	if d.y < 0.0:
		b |= 16
	b |= ((int(absf(d.y) * 100.0) & 0xff) >> 5) << 5
	return ((cell_index & 0xffff) << 16) | (b << 8) | (1 if impulse.length() > STRONG_FLAG else 0)

static func word_impulse(word: int) -> Vector2:   # the receiver: small integer direction, normalized, x 200 (flag 0) or x 600 (flag 1)
	var b := (word >> 8) & 0xff
	var x := float((b >> 1) & 7) * (-1.0 if (b & 1) != 0 else 1.0)
	var y := float((b >> 5) & 7) * (-1.0 if (b & 16) != 0 else 1.0)
	return Vector2(x, y).normalized() * (GimmickCell.KNOCK_CAP if (word & 1) != 0 else GimmickCell.PLAYER_STRENGTH)

func relay_hit(cell: GimmickCell, impulse: Vector2) -> void:   # 0x205 from a cell (online): queue the event word, the break comes back through net_recv
	var so := get_parent() as StageObjects
	var i := cells.find(cell)
	if so == null or i < 0:
		cell.message_impulse(impulse)
		return
	so.net_send(self, event_word(i, impulse))

func net_recv(word: int, _slot: int) -> void:   # 0x210 word -> 0x205 to the cell (first writer wins: a broken cell ignores it)
	var i := (word >> 16) & 0xffff
	if i < cells.size() and is_instance_valid(cells[i]):
		cells[i].message_impulse(word_impulse(word))
