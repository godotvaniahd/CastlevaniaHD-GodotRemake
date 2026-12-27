# Soma's Merman soul (dispatcher 0x82488ae8 case 0x22 -> holder ctor 0x824f6388, the same holder class as the enemy spit,
# docs/enemies/fm68.md "Shot (spit)"). CONFIRMED: holder at cast pos + (+-12, -15) (0x821bf80c 12, 0x821f8a70 15), interval
# multiplier +0x184 = 2.0 -> one shot every 0.12 * 2 = 0.24 s from the first update; shot = EnemyMermanShot (vx +-300 -> 500)
# with box half-height 1 + 0.2 * +0x9e, +0x9e = level - 1; damage 0x82533878 category 0 id 0x22 (SomaSouls.soul_damage).
# Release (2026-10-23): the Soma DLL pushes the Merman cast (local index 0x22, and 0x1c) at the soul-cast state Enter (0x830a15d8 /
# 0x830a1ff0) with release mode 1 (0x830ab720) and anim 0xdf = p_soma OPD 78 (59 ticks, not looping); the host releases mode-1 shots when
# the DLL state changes (0x8244ce88 tail, +0xa08 / +0xa40), i.e. at the end of the 59-tick cast. HOLD = 59/60 s -> shots on frames 1, 16,
# 31, 46 = 4 shots at every level (the holder has no level term: CONFIRMED; the state ending at the anim end is INFERRED from the shared
# attack overlay). While held the player-owned holder follows Soma's cast point (0x824f66c0 -> 0x82448730), kept at the (+-12, -15) offset.
# Godot: SomaSoulAttack's cast state sets hold = -1 and calls release() when the cast ends or is cut (back-dash, hurt, landing in the air
# variant), so a cut cast spits fewer shots. HOLD is only the stand-alone fallback.
class_name SomaSoulMerman extends Node2D
const OFFSET := Vector2(12, -15)
const INTERVAL := 0.24
const HOLD := 59.0 / 60.0   # p_soma anim 78 (DLL 0xdf), 60 ticks/s

var hold := HOLD            # < 0: no own timeout (released by the cast)
var offset := OFFSET        # holder offset from the cast point (Charlotte's Splash Needle: (30, -5), CHARLOTTE.md 3b)
var interval := INTERVAL    # shot interval = 0.12 s x the multiplier +0x184 (Soma 2.0, Charlotte 1.0)
var shot_cue := 0x9b        # SE id played per shot (Function_82599310(0x9b) in 0x824f66c0, SO-G9d); -1 = none
var facing := 1
var level := 1
var power := 0.0
var timer := 0.0
var age := 0.0
var dead := false
var spawned: Array = []        # shots added to the world
var on_shot: Callable = Callable()   # on_shot(shot): the attack node tracks it
var follow: Callable = Callable()    # -> Soma's cast point (player-owned holder follows it)
var rng := RandomNumberGenerator.new()
var stage_hit: StageHit = null       # the water shots end on a solid tile (shot slot +0x6c = 0x8249c280)
var glow: EnemyMermanHolder = null   # SO-G9d: the enemy holder's look (round water glow); after the release it swells / fades, then the holder goes
const CAP := 20.0                     # the holder is removed after 20 s if never released

func setup_soul(p_level: int, p_facing: int, dmg: float) -> void:
	level = p_level
	facing = p_facing
	power = dmg

func step(dt: float) -> void:
	if dead:
		return
	if follow.is_valid():
		var o: Vector2 = follow.call()
		position = o + Vector2(offset.x * facing, offset.y)
	age += dt
	if (hold >= 0.0 and age > hold) or age > CAP:
		release()
		return
	timer -= dt
	if timer < 0.0:
		timer = interval
		if shot_cue >= 0:
			Player.attack_se(self, shot_cue, position)
		_droplet()
		var s := SoulWater.new()
		if stage_hit != null:
			s.is_solid = stage_hit.point
		s.half_h = 1.0 + 0.2 * (level - 1)
		s.launch(position, facing, power, rng)
		s.power = power
		spawned.append(s)
		if on_shot.is_valid():
			on_shot.call(s)

func _ready() -> void:
	glow = EnemyMermanHolder.new()
	add_child(glow)

# The 0xcc-byte blob every shot starts (0x824970a0): drift (+-frand(2, 5), frand(0, 1)), scale 0.7, fade after 0.1 s, colour 0x4080ffff.
func _droplet() -> void:
	var par := get_parent()
	if par != null:
		var b := AttackFx.blob(par, position, Vector2(rng.randf_range(2.0, 5.0) * facing, rng.randf_range(0.0, 1.0)), Vector2(0.7, 0.7), Color(0.25, 0.5, 1.0), 0.1, 255.0)
		if b != null:
			b.z_index = DrawOrder.layer_depth(3, 15065.536)   # made without an emitter (0x824f66c0)

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func release() -> void:   # host vt+0x5c on the DLL state / anim change: the holder stops spitting and goes
	if dead:
		return
	dead = true
	if is_instance_valid(glow):   # holder vt+0x5c: it swells (s += 1.5 dt) and fades (alpha -= 3 dt), then goes
		glow.release()
		glow.tree_exited.connect(queue_free)
	else:
		queue_free()

## Blocked-state end (hurt / knock / dead during the cast, base vt+0x58 `0x8249c270`): freed next frame with no swell / fade and no more shots (SO-P5-4).
func host_blocked() -> void:
	if dead:
		return
	dead = true
	if is_instance_valid(glow):
		glow.queue_free()
		glow = null
	queue_free()

func remove() -> void:
	pass   # the holder itself does not hit

func hit_rects() -> Array:
	return []

# One water shot of the soul: EnemyMermanShot with the level-scaled box height.
class SoulWater extends EnemyMermanShot:
	var half_h := 1.0
	var power := 0.0
	func hit_rects() -> Array:
		if not harmful or dead:
			return []
		var h := BOX_K * scale_f
		return [Rect2(position - Vector2(h, half_h), Vector2(2 * h, 2 * half_h))]
	# Wall contact: the base class (no room trace: only the holder's ctor 0x824f6388 sets +0x15e).
	func on_hit(_e) -> void:   # CC-SO-3 (0x821ed440 +0x94 = 0x8249c280): an enemy, a guard region or a candle removes it the frame it hits
		remove()
	func remove() -> void:   # the first enemy / guard / tile contact removes the shot (0x8249c280); it does not pass through
		if dead:
			return
		dead = true
		harmful = false
		visible = false
		queue_free()
