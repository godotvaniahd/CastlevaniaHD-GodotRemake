# Base for moving gimmick colliders registered in StageHit.movers (stage_hit.gd). Subclasses move `position` in step(dt);
# riders (players standing on the top edge before the move) are carried by the displacement (moveFloor 0x8239c9a0: riders queued by
# message 0x204 and moved with the platform). Box = top-centre anchored w x h (OPD frame boxes of movef00/elev0: x = -w/2, y = 0).
class_name StageMover extends Node2D
var w := 32.0
var h := 16.0
var solid := false          # kind 0x20000003 (true) / 0x20000001 one-way (false)
var enabled := true
var moving_flag := false    # kind word bit 29 (0x20000000, WA-AL09i): moveFloor / moveFloor2, balance pans, furiko bob; read by StageHit.moving_collider_at (Daybreak units end on it)

func rect() -> Rect2:
	return Rect2(position.x - w * 0.5, position.y, w, h)

func solid_kind() -> bool:
	return solid

func active() -> bool:
	return enabled and visible

func _riding(p) -> bool:
	if not ("fx" in p) or not p.on_ground or p.dead:
		return false
	var r := rect()
	var cb: Rect2 = p.col_box() if p.has_method("col_box") else Rect2(-4, -44, 8, 43)   # a stand-in without a collision rect (tests) gets the default body
	return absf(p.fy - r.position.y) < 1.0 and p.fx >= r.position.x + cb.position.x and p.fx < r.end.x + cb.end.x   # body half width 4 (player.gd col_box)

## A platform's sideways push on a player (message 0x205): his own move step runs after it and pushes him out of tiles and solid boxes (0x82458448, 0x82456ef8), so
## he stops at a wall and the platform goes on under him. Whole px, his body box at his feet.
static func carry_x(p, dx: float) -> void:
	if dx == 0.0:
		return
	if not p.has_method("_blocked") or p.get("hit") == null:   # a stand-in without a body
		p.fx += dx
		return
	var x := int(floor(p.fx))
	var y := int(floor(p.fy))
	var to := int(floor(p.fx + dx))
	var s := 1 if dx > 0.0 else -1
	while x != to:
		if p._blocked(x + s, y) and not p._blocked(x, y):
			p.fx = float(x)
			return
		x += s
	p.fx += dx

func step(_dt: float) -> void: pass

func update(dt: float, players: Array) -> void:   # called by StageObjects each frame
	var riders := players.filter(_riding)
	var before := position
	step(dt)
	var d := position - before
	if d == Vector2.ZERO:
		return
	var top := rect().position.y
	for p in riders:
		if d.y != 0.0:   # feet on the surface row: a one-way top is row floor(top) (StageHit.oneway_floor), a solid box's first row inside it is ceil(top) (StageHit.solid); a fractional top (furiko bob) must not leave the feet a row above the box
			p.fy = ceilf(top) if solid_kind() else top
		carry_x(p, d.x)
		p.position = Vector2(int(floor(p.fx)), int(floor(p.fy)))
