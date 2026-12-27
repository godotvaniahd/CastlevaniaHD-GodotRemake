# Draw order of every object class: Godot z_index bands that mirror the original's render layers and depths.
# Original (docs/STAGES.md "Draw order"): each draw item goes into one of 11 render layers (names at 0x828f55c4,
# SRN2D_STATICBG .. SRN2D_UI_FG, drawn in index order, INFERRED from the names) and, inside a layer, is sorted
# by its float depth (sprite+0x60 -> item+0x19c), ascending, larger depth drawn later = on top (std::sort 0x8261b770
# with a less-than on +0x19c, items drawn in vector order by 0x8261ae30: CONFIRMED).
# All nodes below sit under parents at z 0 (main, StageObjects, Player), so these values are absolute.
class_name DrawOrder

# layer 0 SRN2D_STATICBG: _far.dds backdrop
const STATIC_BG := -2600
# layer 1 SRN2D_BG2: clouds (0x8238b8d8 submits to layer 1)
const BG2 := -2500
# layer 2 SRN2D_BG: stage atlases (0x82593360) and the BG-layer objects
const STAGE_BG := -2100      # _bg.arc, depth 10000
const GEAR_DECO := -2005     # gearobj / gear0: layer 2 (BG band), depths 20000 / 20065.535 / 20131.072 / 20196.608 (runtime globals [0x82922664 / b0 / b4 / 70], read 2026-11-16): in front of the fg tiles (15065.536), behind the candles (20589.824); gear_z() = + 0 .. 3
const STAGE_FG := -2050      # _fg.arc (walls / floors), depth 15065.536
const BG_OBJECT := -2000     # candles: layer obj+0x128 = 2, depth 20589.824 + index*0.001 (in front of the tiles)
# Reserve at least 255 local ranks below ENEMY for the joint format's byte-sized draw list.
# Local joint depth must not cross ENEMY_LOW or the background/gimmick bands.
# layer 3 SRN2D_ORTHO2D: characters, enemies, shots (sprite default layer 3, ctor 0x823d2280)
const ENEMY_BACK := -1000      # enemy parts given a small explicit depth by part vt+0x78 (Moldy Corpse threads 1.1, cap pieces 0.8): first in layer 3
const ENEMY_LOW := -400       # enemy parts at depth 5000 (DLC FuHbsr / FcGuillotine part records): behind the other enemies, in front of the gimmicks
const GIMMICK := -700        # Godot gimmicks without their own value: behind the characters (INFERRED, per-class layers in STAGES.md)
const ENEMY := -20           # enemy sprite parts: depth 10000 + index*0.001 (0x8223f810)
const ENEMY_FIRE := -15      # Bone Pillar fireball: explicit depth 10000 (0x8292b0d0) + 65.536 / + 131.07 (draw 0x824da8e8): in front of the enemy parts, behind the players
const PLAYER := 0            # player sprite: depth 15000 + player slot (0x824476b8)
const WEAPON := 1            # relative to the player: weapon depth = player + 0.1 (0x8246fc70) -> in front of Soma
const SHOT := 5              # shots with flag 0x40000000 (enemy bone, local player): depth 24934.464 (0x82481d60)
const EFFECT_ORTHO := 6      # layer-3 effects at depth 25000: emitter depth global 0x82920c08 (static init 0x827dfb58: 10000 + 3 x 5000), e.g. Moldy Corpse cap smoke
# layer 5 SRN2D_FRONT and above
const BAND_STEP := 131.072   # depth per z step inside the BG layer below the FG tiles
const PICKUP := 27          # money, hearts, items: layer 5, depth 20196.6 + 0.001 x index (0x82374e30): behind the other layer-5 objects (depth 25000)
const FRONT := 30
const DEBRIS := 40           # break pieces (INFERRED FRONT)
const EFFECT := 50           # hit sparks, blood, guard text: layer 5, depth 29934 (0x82228938)
# layer 7
const NUMBERS := 60          # damage numbers: sprite layer 7 (0x825a7524), over every effect of the stage

# Godot z for an exe (render layer, depth) pair, used where a class hands both over as data (DLC part records +0x18 / +0x14, docs/DLC_ENEMIES.md
# "Part record draw fields"). Layer 5+ = FRONT; layer 2 and below = the BG layer; layer 3 / 4 by the depth bands above.
static func layer_depth(layer: int, depth: float) -> int:
	if layer >= 5:
		return FRONT
	if layer <= 2:
		if depth < 10000.0:   # behind _bg.arc (depth 10000): the viscera disc (depth 5000) shows only through the bg picture's hole (V's Xenia capture 2026-12-04)
			return STAGE_BG - 1
		if depth < 15065.536:   # in the BG layer below the FG tiles: DLL_PsBeel's parts (depth 10000 + 131.072 x band, docs/enemies/DLL_PsBeel.md "Draw"): one z per 131.072 of depth, between _bg.arc and _fg.arc
			return STAGE_BG + 1 + clampi(int((depth - 10000.0) / BAND_STEP + 0.0001), 0, 45)
		return BG_OBJECT
	if depth >= 25000.0:
		return EFFECT_ORTHO
	if depth >= 24934.0:
		return SHOT
	if depth > 15000.5:
		return WEAPON + 1
	if depth >= 15000.0:
		return PLAYER
	if depth >= 10060.0:
		return ENEMY_FIRE
	if depth >= 10000.0:
		return ENEMY
	if depth >= 2000.0:
		return ENEMY_LOW
	return ENEMY_BACK

# z of a gear sprite from its exe depth (20000 -> GEAR_DECO, 20065.535 -> +1, 20131.072 -> +2, 20196.608 -> +3)
static func gear_z(depth: float) -> int:
	return GEAR_DECO + clampi(int((depth - 20000.0) / 65.536 + 0.5), 0, 3)

# Effective z of a CanvasItem (walks z_as_relative parents); used by tests.
static func effective_z(n: Node) -> int:
	var z := 0
	while n != null:
		if n is CanvasItem:
			z += n.z_index
			if not n.z_as_relative:
				break
		n = n.get_parent()
	return z
