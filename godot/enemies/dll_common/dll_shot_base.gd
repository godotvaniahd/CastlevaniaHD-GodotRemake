class_name DllShotBase extends Node2D
## Shared part of the DLC shot objects (dll_shot_*.gd): the state every shot carries and the three helpers that were copied per class.
## Only what was byte-identical lives here; each shot keeps its own exe-shaped Update / hit slots.

var harmful := true           # hit box on (+0x208)
var dead := false
var hit: StageHit = null      # stage tiles for the shell's tile test (null in unit tests: the subclass's is_solid)
var fx: AnimatedSprite2D = null   # optional second part (flame / pop), classes that have one
var _fx_mirror := false

func box_local() -> Rect2:   # the current frame box 0 relative to the shot; every class overrides it
	return Rect2()

func box_rect() -> Rect2:   # the box in stage coordinates
	var b := box_local()
	return Rect2(position + b.position, b.size)

# Host shell (class 0x821ea188) tile test = the base update 0x824823a0 (+0xb4 = 0) at the object point (probe offset 0) + the contact check 0x82482ac0
# (+0x15e / +0x160 = 0): t = tile(p); t == 0 -> contact only with a room box (floor / right-edge probes; Godot: StageHit.mover_solid); a water tile without
# bits 3 -> none; half-cell bits 0x30 without slope bits -> none; else the shell's vt+0x6c 0x82490b28 calls DLL vt+0x38(t) (read 2026-11-15, DLC_ENEMIES.md
# "Shot hit slots"). Returns true when vt+0x38 is reached.
func _shell_tile_hit(p: Vector2) -> bool:
	if hit == null:
		var f = get("is_solid")
		return f is Callable and f.is_valid() and f.call(p)
	var x := int(p.x)
	var y := int(p.y)
	var t := hit.tile_px(x, y) & 0xff
	if t == 0:
		return hit.floor_ofs(x, y, false, true) != 0 or hit.edge_r(x, y, true) != 0
	if hit.is_water(x, y) and (t & 3) == 0:
		return false
	if (t & 0xc0) == 0 and (t & 0x30) != 0:
		return false
	return true

## Host shell update 0x82490310, after the DLL update: DLL vt+0x544 (byte +0x2f5, 1 from every shot DLL's ctor, never cleared) -> |v| at most 600 px/s
## (v2 > 360000 -> unit(v) x 600), falling shots too. The frame's move already used the previous v.
const SHELL_SPEED_MAX := 600.0
static func shell_cap(v: Vector2) -> Vector2:
	return v.limit_length(SHELL_SPEED_MAX)

## The way out of a tile along a contact normal n (screen space): the DLLs add the probe push +0x234..+0x240 to the point where a burst starts.
func surface_point(p: Vector2, n: Vector2) -> Vector2:
	var q := p
	for i in 16:
		if not _shell_tile_hit(q):
			return q
		q += n
	return p

func _remove() -> void:
	dead = true
	harmful = false
	queue_free()

func _place_fx() -> void:
	if fx != null and fx.sprite_frames != null:
		SpriteFlip.place(fx, fx.sprite_frames.get_meta("offsets")[fx.animation][fx.frame], _fx_mirror, 0.0)

## Host contact normal `0x82483d08` (DLC_ENEMIES.md "Shell frame order, tile test and contact normal", listing read 2026-11-22): x right, y UP (a floor gives (0, +1), a ceiling
## (0, -1)). W (wall) starts TRUE, so a shot moving straight up / down (|u.x| <= 1e-5, dx = 0) gets (1, 0). The StageHit branch is `BelmontShot.normal_at` (same routine, SO-P8-6).
func host_normal(p: Vector2, v: Vector2) -> Vector2:
	if hit != null:
		return BelmontShot.normal_at(hit, p, v)
	## Without a StageHit (unit tests, shots whose owner passes only `is_solid`) the edge / floor pushes are not available: INFERRED stand-in = the axis that clears
	## when stepped back 4 px (the other axis blocked) is the moving one; otherwise the larger velocity component.
	var f = get("is_solid")
	if not (f is Callable and f.is_valid()):
		return Vector2(0, 1)
	var sx := signf(v.x)
	var sy := signf(v.y)
	var x_back_clear: bool = sx != 0.0 and not f.call(p - Vector2(sx * 4.0, 0.0))
	var y_back_clear: bool = sy != 0.0 and not f.call(p - Vector2(0.0, sy * 4.0))
	var is_wall: bool = absf(v.x) > absf(v.y)
	if x_back_clear and not y_back_clear:
		is_wall = true
	elif y_back_clear and not x_back_clear:
		is_wall = false
	if is_wall:
		return Vector2(-signf(v.x), 0.0)
	return Vector2(0, 1) if sy > 0.0 else Vector2(0, -1)
