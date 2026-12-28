## Cast objects of the no-swing rows 0x47 (Tomahawk, WeaponTomahawk) and 0x4c (Nunchakus, WeaponNunchaku): spawn at the press, hit tests every frame.
## Same pattern as WeaponThrown (hooks in a character's CharacterAttack._fire_no_swing and CharacterAttack._physics_process); the live objects sit
## in the meta "casts" of the attack node.
class_name WeaponCasts

const ROWS := [0x47, 0x4c]

static func live(atk: Node) -> Array:
	return atk.get_meta("casts", [])

static func fire(atk: Node) -> void:
	var pl: Node2D = atk.player
	var d: int = pl.facing if "facing" in pl else 1
	var cast: Vector2 = atk._cast_point()
	var o: Node2D
	if atk.weapon_row == 0x47:
		var t := WeaponTomahawk.new()
		t.setup(d)
		t.position = WeaponTomahawk.start_pos(cast, t.dir, "crouching" in pl and pl.crouching)
		if atk.stage != null and atk.stage.hit != null:
			t.terrain = atk.stage.hit
		SePlayer.play(atk.weapon_se, t.position)   # Init 0x8258ebb0: rec+0x2e at the start position (0x82250ad8)
		o = t
	else:
		var n := WeaponNunchaku.new()
		n.setup(d, pl)
		o = n
	o.set_meta("snap", {"kind": atk.kind, "power": atk.power(), "flags": atk.flags, "rehit_time": atk.rehit_time})   # the cast keeps its weapon when the other hand swings
	var arr := live(atk)
	arr.append(o)
	atk.set_meta("casts", arr)
	var w: Node = pl.get_parent() if pl.get_parent() != null else atk
	w.add_child(o)
	if o is WeaponTomahawk:
		AttackReplay.record_cast(atk, ReplayKinds.Cast.TOMAHAWK, o, [o.dir, o.position])
	elif o is WeaponNunchaku:
		AttackReplay.record_cast(atk, ReplayKinds.Cast.NUNCHAKU, o, [o.dir])

# Hook of SomaAttack._physics_process: hit tests of the live objects (shared re-hit list). The Tomahawk is stopped by its first contact (vt+0x90), the Nunchakus pass through.
static func hits(atk: Node) -> void:
	var arr := live(atk).filter(func(o): return is_instance_valid(o) and not o.dead)
	atk.set_meta("casts", arr)
	atk.foe_pass.begin()
	for o in arr:
		var snap: Dictionary = o.get_meta("snap", {})
		var lst: Dictionary = atk.rehit_of(snap.get("kind", atk.kind))
		var before := lst.duplicate()
		var n0: int = o.done.size()
		var done0: Dictionary = o.done.duplicate()
		var guard := WeaponFirearm._guard_contact(atk, o.hit_rects())
		atk._apply_boxes(o.hit_rects(), o.done, snap)
		if atk.stage != null:   # AL-I-1: a candle this object broke now gets the object's message-2 slot (0x823c5098; one call per candle, it stops querying once broken)
			for c in atk.stage.candles:
				if not o.dead and o.done.has(c) and not done0.has(c):
					CharacterSpells.candle_contact(o, c)
		if o.has_method("contacts") and not o.dead:
			o.contacts(atk)   # weapon art objects: guard (+0x90) / enemy body (+0x94) contact callbacks (ArtContact)
		if not o.has_method("struck"):
			continue
		var hit: bool = o.done.size() > n0
		for k in lst:
			if lst[k] > before.get(k, 0.0):
				hit = true
		if hit:
			if o is WeaponTomahawk:
				o.struck(guard)
			else:
				o.struck()
	atk.foe_pass.end()
