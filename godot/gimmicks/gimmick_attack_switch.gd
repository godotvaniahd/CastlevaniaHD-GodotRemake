# attackSwitch (class 51, create 0x823b8bb8, vtable 0x821e7db0, init 0x823b8ce8, update 0x823b8e88), docs/gimmicks/attackSwitch.md.
# Invisible sensor: rect centred on (x, y), size p0 x p0 (p0 = 0 or > 128 -> 48; stage 00_02: 56). Each frame in state 1 it queries player attack
# boxes (collision channel 0, same test as the candles); a hit with a non-negative record +0x18 sends message 0x209 to its parent (stage 00_02:
# the `hammer` object, index 2), then state 2 for the hitting region's re-hit time (hit record +0x1c, passed by the attack as `next_rehit` right before
# take_hit; 0.5 s when <= 0) and re-arms; the damage is not tested (power-0 hits count). The message goes to the parent (vt+0x70 = +0xe0, settled).
# Hooked like the candles (take_hit / hurt_rect on StageObjects.candles).
class_name GimmickAttackSwitch extends Node2D
signal triggered       # message 0x209 to the parent
const COOLDOWN := 0.5     # state 1: re-hit time <= 0 -> 0.5 s
var size := 48.0
var cool := 0.0
var next_flags := 0     # the hitting region's element flags and the contact point, for the hit effect
var hit_at := Vector2.INF
var next_rehit := 0.0   # the hitting region's re-hit time (record +0x1c), set by the attack right before take_hit; 0 = none
var broken := false    # never: the candle list interface expects it

static func add_to(so: Node, o: Dictionary) -> GimmickAttackSwitch:
	var s := GimmickAttackSwitch.new()
	var p0 := int(o.params[0]) if o.params.size() > 0 else 0
	s.size = 48.0 if p0 == 0 or p0 > 128 else float(p0)
	s.position = Vector2(int(o.x), int(o.y))
	so.add_child(s)
	so.candles.append(s)
	so.movers.append(s)
	return s

func hurt_rect() -> Rect2:
	var h := float(int(size) >> 1)
	return Rect2(position - Vector2(h, h), Vector2(h * 2.0, h * 2.0))

func take_hit(_damage: float, _by: Node2D = null) -> bool:   # state 1 (0x823b8e88): the power is not tested
	if cool > 0.0:
		return false
	cool = next_rehit if next_rehit > 0.0 else COOLDOWN
	next_rehit = 0.0
	HitSpark.on_object(self, hit_at if hit_at.is_finite() else position, next_flags)   # 0x82228d38 before the message
	hit_at = Vector2.INF
	next_flags = 0
	triggered.emit()
	return true

func update(dt: float, _players: Array) -> void:
	cool = maxf(0.0, cool - dt)
