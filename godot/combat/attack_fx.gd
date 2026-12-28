# Effects a player's attack spawns (M5/34 "VIS gaps"). Same calls as HitSpark.spawn / FxSprite.spawn / FxSprite.spawn_from / FxBlob.spawn, plus a tag
# (INFERRED, ours: the exe's online layout is M5/30) that tells NetVisuals "this effect belongs to a player's attack, show it on the other consoles".
# Effects of enemies stay untagged (they are the host's own business). Offline the tag is one meta entry.
class_name AttackFx extends RefCounted
const META := "net_fx"
## muted() > 0 while a recorded attack object (owner side) or a replayed copy runs (net/replay_scope.gd): the effects it makes are not tagged for the VIS stream, because every console's
## own copy of the object makes them (docs/SURVIVAL.md: the double-spark fix).
const MUTE := "attack_fx_muted"   # Engine meta (one count for every console of the process)

static func muted() -> int:
	return int(Engine.get_meta(MUTE, 0))

static func mute(delta: int) -> void:
	Engine.set_meta(MUTE, maxi(muted() + delta, 0))

static func tag(n: Node) -> Node:
	if n != null and muted() <= 0:
		n.set_meta(META, true)
	return n

static func hit_spark(parent: Node, pos: Vector2, flags := 0) -> HitSpark:
	return tag(HitSpark.spawn(parent, pos, flags)) as HitSpark

## 0x82228d38(at, 0x20, 0, mode 1): a flying weapon stopped by a wall or a guard. The generic spark in palette row 0xd5 and SE 0x2a, both at `at`. `n` = the attack object (whose sound it is).
static func stop_spark(n: Node, parent: Node, at: Vector2) -> HitSpark:
	Player.attack_se(n, 0x2a, at)
	return tag(HitSpark.spawn_hit(parent, at, 0)) as HitSpark

static func fx_sprite(parent: Node, anim: int, at: Vector2, loop := false) -> FxSprite:
	return tag(FxSprite.spawn(parent, anim, at, loop)) as FxSprite

static func spark(parent: Node, type: int, at: Vector2) -> FxSprite:   # the 0x8222d4d0 effect (additive), FxSprite.spark
	return tag(FxSprite.spark(parent, type, at)) as FxSprite

static func spark_back(parent: Node, type: int, at: Vector2) -> FxSprite:   # FxSprite.spark_back
	return tag(FxSprite.spark_back(parent, type, at)) as FxSprite

static func fx_sprite_from(parent: Node, frames: SpriteFrames, mat: Material, anim: int, at: Vector2, loop := false, start_s := 0.0) -> FxSprite:
	return tag(FxSprite.spawn_from(parent, frames, mat, anim, at, loop, start_s)) as FxSprite

static func blob(parent: Node, at: Vector2, drift: Vector2, damping: Vector2, col: Color, fade_start: float, start_alpha := FxBlob.ALPHA, rises := true) -> FxBlob:
	return tag(FxBlob.spawn(parent, at, drift, damping, col, fade_start, start_alpha, rises)) as FxBlob

static func fire_trail(parent: Node, at: Vector2) -> FxBurst:   # FxBlob.fire_trail with tagged blobs
	return FxBlob.fire_trail(parent, at, true)
