# Skeleton form and its revive (docs/COOP.md "Death and skeleton form" / "Revive", roadmap M5/09, M5/10). Static helpers on a Player node;
# the state lives in node meta ("skeleton", "water_of_life", "skel_saved") so the character files stay untouched.
# Become skeleton 0x8244ece0(p, 1): sprite = skl_pl, all equipment stat bonuses cleared (0x82459d78 empty struct -> 0x8245ad10), base max HP = 100 (vt+0x54),
# HP = max = 100. Skeletons cannot use items or open the menu. The character DLL keeps its own states; the host only swaps the sprite: 0x8244a250 maps the
# DLL anim id to a skl_pl anim (below). Revive 0x8244ece0(p, 0): character sprite, base max HP from the character table, equipment rebuilt (0x8245abe8),
# HP = full max; MP unchanged (INFERRED).
# Hooks: StageMenu.open_pause refuses a skeleton. 0x82449c30 zeroes the palette row (sprite +0x54), not the frame offsets: the skl_pl frames keep their
# offsets, loaded with the frame pivot 18 px above standing y2 for every character (V 2026-11-29: Richter skeleton drawn sunk into the floor with zeroed offsets).
# Gap: the skeleton's INT source (Soma def int_stat).
class_name SkeletonForm

const SKL_DIR := "res://assets/players/skl_pl"
const SKL_HP := 100.0          # 0x821c4464
const SKL_OFFSET_Y := 18.0   # Player::GetSkeletonOffsetY, 0x8244a434 subtracts this from standing y2
const A_REST := 2              # A_SKEL_2
const A_WALK := 0              # A_SKEL_0
const A_THROW := 5
const A_JUMP := 6
const A_SLIDE := 7
const A_CROUCH := 8

static func is_skeleton(p: Object) -> bool:
	return p != null and p is Node and p.has_meta("skeleton") and p.get_meta("skeleton") == true

static func holds_water(p: Object) -> bool:
	return p != null and p is Node and p.has_meta("water_of_life") and p.get_meta("water_of_life") == true

# DLL anim id -> skl_pl anim (0x8244a250, CONFIRMED).
static func skl_anim(dll_id: int) -> int:
	if (dll_id >= 0x1c and dll_id <= 0x21) or dll_id == 0x22:
		return A_JUMP
	if dll_id == 0x14 or dll_id == 0x15 or dll_id == 0x26 or dll_id == 0x27:
		return A_CROUCH
	if (dll_id >= 9 and dll_id <= 0xe) or dll_id == 0x11 or dll_id == 0x12:
		return A_WALK
	if dll_id >= 0x17 and dll_id <= 0x1b:
		return A_SLIDE
	if dll_id == 0x49:
		return A_THROW
	return A_REST

# The character's OPD anim name ("aNNN", the names Player plays) -> "a00X" of skl_pl, built from that character's animmap (DLL id -> OPD, key = CharacterDef.key)
# and every anim name of `frames`
# (a name the map does not reach plays A_SKEL_2).
static func remap_for(soma_frames: SpriteFrames, key := "Soma") -> Dictionary:
	var out := {}
	if soma_frames != null:
		for n in soma_frames.get_animation_names():
			out[String(n)] = "a%03d" % A_REST
	var f := FileAccess.open("res://assets/players/animmap.json", FileAccess.READ)
	var m = JSON.parse_string(f.get_as_text()).get(key, {}).get("map", []) if f != null else []
	var seen := {}
	for i in m.size():
		if m[i] == null:
			continue
		var n := "a%03d" % int(m[i][0])
		var target := skl_anim(i)
		if seen.has(n) and seen[n] != A_REST:
			continue   # the first specific mapping of an OPD anim wins; a rest mapping can be overridden
		seen[n] = target
		out[n] = "a%03d" % target
	return out

static func fold_of(p: Node2D) -> Dictionary:   # the equipment fold the player was built with (inverse of Player.apply_equip)
	return {"stat": p.equip_stat, "elem_resist": EquipStats.worn_elem_resist(p._last_fold), "ailment_resist": p.ailments.resist_bonus if p.ailments != null else [0, 0, 0], "def": p.equip_def,
		"bonus": {"CON": p.con_bonus, "MND": p.mnd_bonus, "LCK": p.lck_bonus}}

# 0x8244ece0(p, 1). `world` / `objects` wire the bone throw (shots go to the world, hits against the stage's enemies).
static func become(p: Node2D, world: Node2D = null, objects: StageObjects = null) -> void:
	if is_skeleton(p):
		return
	# 0x82452f48 has cleared the Cape fade by now. A copy can miss those packets, so put the plain body material back before it is saved.
	p.invis_fade = 0.0
	p._look._invis_look()
	var saved := {"max_hp": p.max_hp, "fold": fold_of(p), "attack": p.attack, "soul": p.soul, "frames": p.spr.sprite_frames, "material": p.spr.material,
		"remap": p._remap, "colour_off": p._colour_off, "water": holds_water(p)}
	p.set_meta("skel_saved", saved)
	p.set_meta("skeleton", true)
	p.set_meta("water_of_life", false)   # a skeleton cannot hold one
	if p.ailments != null:   # AIL-3: becoming a skeleton resets the ailments (and apply refuses while one)
		p.ailments.reset()
	p.apply_equip({})                    # bonuses cleared
	p.max_hp = SKL_HP
	p.hp = SKL_HP
	var d: CharacterDef = p.def
	var soma_frames: SpriteFrames = saved.frames
	p._remap = remap_for(soma_frames, d.key if d != null else "Soma")
	p._colour_off = {}
	var standing: Rect2 = d.body_box if d != null else Player.BODY_BOX
	p.spr.sprite_frames = OpdLoader.load_object(SKL_DIR, true, Vector2(0, standing.end.y - SKL_OFFSET_Y))
	p.spr.material = OpdLoader.make_material(SKL_DIR)
	p.cur_anim = ""
	# the weapon swing and the soul cast are replaced by the bone throw (X / Y only)
	for n in [p.attack, p.soul]:
		if n != null:
			n.cancel()
			n.set_physics_process(false)
	p.attack = null
	var t := SkeletonThrow.new()
	p.add_child(t)
	var w: Node2D = world if world != null else (p.get_parent() as Node2D)
	t.setup(p, w, [], null)
	t.stage = objects
	if p.get("use_script") == true:
		t.set_physics_process(false)   # a remote copy: its console throws the bones (GameInput here is this console's pad)
	p.soul = t
	p.set_meta("skel_throw", t)

# 0x8244ece0(p, 0) + the revive 0x8244e608: character sprite back, base max HP, equipment rebuilt, HP = full max, MP unchanged.
static func revive(p: Node2D) -> void:
	if not is_skeleton(p) or not p.has_meta("skel_saved"):
		return
	var s: Dictionary = p.get_meta("skel_saved")
	var t = p.get_meta("skel_throw") if p.has_meta("skel_throw") else null   # a null default counts as "none given" and the engine reports an error
	if t != null and is_instance_valid(t):
		t.cancel()
		p.remove_child(t)
		t.queue_free()
	p.attack = s.attack
	p.soul = s.soul
	for n in [p.attack, p.soul]:
		if n != null:
			n.set_physics_process(true)
	p.spr.sprite_frames = s.frames
	p.spr.material = s.material
	p._remap = s.remap
	p._colour_off = s.colour_off
	p.cur_anim = ""
	p.max_hp = s.max_hp
	p.apply_equip(s.fold)
	p.hp = p.max_hp
	if p.dead:   # revived while it lay in pieces (boss chest)
		p.spr.visible = true
	p.dead = false
	p.down = false
	if p.ailments != null:   # AIL-3
		p.ailments.reset()
	if p.get("skill") is CharlotteBound:   # TR-1: reset 0x8244e5a8
		p.skill.absorb_cool.clear()
	p.set_meta("skeleton", false)
	p.set_meta("water_of_life", false)
	p.remove_meta("skel_saved")
	p.remove_meta("skel_throw")
	p._apply_colour()
