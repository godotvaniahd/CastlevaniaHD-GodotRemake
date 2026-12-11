# Buer spark: the ribbon particle of the emitter 0x822cba88 (class 0x82236468, vtable 0x821e0f78; motion / draw in combat/ribbon_spark.gd, read 2026-11-09).
# Exe parameter block: cone 0.349 rad (0x821dfcb4), speed 500 +- 50 (0x821cbb08 / 0x821c4524), life 0.1 +- 0.05 (0x821037d8 / 0x821bfa40), 2 strips per emission,
# 2 emissions per second, at most 4, 5 segments, sample step 1/60, colours 0xffff80ff -> 0xc54000ff, no tile collision. The emitter object is freed once no strip
# is left (update 0x82236be8 returns "strips remain"), so the 0.5 s gap before a second emission never happens: one burst of two strips per emitter call (CONFIRMED
# 2026-11-17, EFFECTS.md ribbon free rule; the second burst would be 0.5 s later).
class_name BuerSpark extends RibbonSpark

const SPREAD := 0.3490658700466156
const SPEED := 500.0
const SPEED_VAR := 50.0
const LIFE := 0.1
const LIFE_VAR := 0.05

# The render layer of the two strips of one emitter call: 5 (in front of the foreground tiles), or 2 (behind them) when rand(0, 10) > 4: rand(lo, hi) = lo + r mod (hi - lo),
# so 0..9 and 5 of 10 are > 4 = 50 % (0x825c08c8, CONFIRMED 2026-12-11; PS3-buer-2).
static func roll_layer(r: RandomNumberGenerator) -> int:
	return 2 if r.randi_range(0, 9) > 4 else 5

# One strip (the enemy calls it twice per emitter call, both with the same layer; the ribbon ctor 0x82236468 sets the depth 65535).
static func spawn(parent: Node, at: Vector2, d: Vector2, r: RandomNumberGenerator, layer := 5) -> BuerSpark:
	return RibbonSpark.spawn_strip(parent, at, d, SPREAD, SPEED, SPEED_VAR, LIFE, LIFE_VAR, r, BuerSpark, DrawOrder.layer_depth(layer, 65535.0)) as BuerSpark
