# The learning roll 0x823ca1e8(item id, random word, LCK): Charlotte's absorbed spells (0x8244b838) and Shanoa's glyphs (docs/enemies/maze.md).
# Succeeds when word % 10000 < BASE[rarity] (x 5 for a glyph, item kind 9) + 10 x int(LCK); rarity = the item row's rarity word (0x823c9ed8), at most 5.
class_name LearnRoll
const BASE := [15, 1500, 1200, 800, 200, 50]   # 0x821d4924
const KIND_GLYPH := 9

static func succeeds(id: int, word: int, lck: float) -> bool:
	var d := ItemDef.of(id)
	if d == null:
		return false
	var r := clampi(int(d.row.get(ItemCompendiumData.RARITY_COL.get(d.kind, ""), 0)), 0, 5)
	return word % 10000 < BASE[r] * (5 if d.kind == KIND_GLYPH else 1) + 10 * int(lck)
