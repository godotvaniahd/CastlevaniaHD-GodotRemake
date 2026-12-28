class_name TargetPass extends RefCounted
## The enemies an attack walk tests, read once for many attack objects. A weapon art or a soul can have dozens of objects and a stage over a hundred enemies; asking every enemy for its hurt
## shapes again for every object took 15 ms a frame (Laevatain's lights, Spittle Bone's flames, 2026-12-28). Only valid between `begin` and `end` of one loop over the objects (nothing else moves
## meanwhile) and only until something is struck: `strikes` counts every hit, a new list is read after it. The bounds only answer "far away"; HitCheck decides every hit as before.
static var strikes := 0

var targets: Array = []
var bounds: Array = []     # Rect2 per target, `bounds_of` its hurt shapes
var _open := false
var _at := -1
var _key: Variant = null

func begin() -> void:
	_open = true
	_at = -1

func end() -> void:
	_open = false
	targets = []
	bounds = []

## True inside a pass: `targets` / `bounds` are current. `key` = what the caller's list depends on.
func ready(list: Callable, key: Variant = null) -> bool:
	if not _open:
		return false
	if _at != strikes or _key != key:
		_at = strikes
		_key = key
		targets = list.call()   # new arrays: a walk that is still running keeps its own
		bounds = targets.map(func(e: Variant) -> Rect2: return bounds_of(shapes_of(e)))
	return true

## Hurt shapes of an enemy, none when it is gone or dead.
static func shapes_of(e: Variant) -> Array:
	if not is_instance_valid(e) or e.removed or e.hp <= 0.0:
		return []
	return e.hurt_shapes() if e.has_method("hurt_shapes") else e.hurt_boxes()

## The rectangle around all shapes, 1 px wider on every side. No shapes = far away from everything.
static func bounds_of(shapes: Array) -> Rect2:
	var out := Rect2(INF, INF, 0, 0)
	var first := true
	for x in shapes:
		var b: Rect2 = (x if x is Rect2 else x.bounds()).abs()
		out = b if first else out.merge(b)
		first = false
	return out if first else out.grow(1.0)
