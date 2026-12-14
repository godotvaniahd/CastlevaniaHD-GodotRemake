# Disc Armor disc sparks (docs/enemies/disk00.md "Effects"): the ribbon emitter 0x824b0438 the thrown disc makes while it sits (class 0x82236468, the same ribbon
# class as the Buer sparks; motion / draw in combat/ribbon_spark.gd, read 2026-11-09). Exe parameter block: position (disc x, disc y + 16), direction (+-1, -0.5)
# (+1 right, -1 when the disc was thrown left), cone 0.3927 rad (pi/2 x 0.25), speed 500 +- 100 (0x821cbb08 / 0x821c4464), life 0.08 +- 0.02 (0x821c5f20 / 0x821c2cb4),
# 4 strips per emission, 30 emissions per second (every 1/30 s), no maximum (0), 5 segments, sample step 1/60, colours 0xffff80ff -> 0xc54000ff. The emission runs
# until the disc leaves the sit (the emitter object is released). Each strip runs itself and frees itself.
class_name DiscArmorSpark extends RibbonSpark

const SPREAD := 0.39269908169872414
const SPEED := 500.0
const SPEED_VAR := 100.0
const LIFE := 0.08
const LIFE_VAR := 0.02
const STRIPS := 4
const COUNT := 1000000            # +0x78 = 0: no limit; the disc stops the emission when it stops sitting
const STEP := 1.0 / 30.0          # 30 emissions per second

## Disc sparks retain the emitter's zero acceleration while the disc is grounded.
func _init() -> void:
	acceleration = Vector2.ZERO

## Return the first strip as the handle for the four-strip emission.
static func spawn(parent: Node, at: Vector2, d: Vector2, r: RandomNumberGenerator) -> DiscArmorSpark:
	var first: DiscArmorSpark = null
	for i in STRIPS:
		var s: DiscArmorSpark = RibbonSpark.spawn_strip(parent, at, d, SPREAD, SPEED, SPEED_VAR, LIFE, LIFE_VAR,
			r, DiscArmorSpark, DrawOrder.layer_depth(3, 65535.0)) as DiscArmorSpark
		if first == null:
			first = s
	return first
