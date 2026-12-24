# Headless test: godot --headless --path godot --script res://tests/characters/charlotte_learn_test.gd
# RS-7 (docs/attacks/spell/bound-spells.md, exe 0x8244b838 -> 0x823ca1e8): an absorbed spell is learned when word % 10000 < base(rarity) + 10 x LCK; a failure plays SE 0x17f and
# leaves the caster off the recent list, so its next shot rolls again; after a success the caster's shots are only eaten.
extends SceneTree
var th := TestHarness.new(self)
var bound: CharlotteBound
var p: Player
var save: SaveData

func _init() -> void:
	SePlayer.enabled = false
	_run.call_deferred()

func _shot(id: int, caster: Node) -> Node2D:
	var n := Node2D.new()
	n.set_meta("learn_spell", id)
	n.set_meta("caster", caster)
	n.position = bound.field_rect().get_center()
	return n

func _try(id: int, word: int, caster: Node = null) -> bool:   # learned?
	bound.absorb_cool.clear()
	bound.roll_word = word
	var n: int = save.count(id)
	var c := caster if caster != null else Node2D.new()
	var eaten := bound.absorbs(_shot(id, c))
	if caster == null: c.free()
	return eaten and save.count(id) == n + 1

func _run() -> void:
	await th.setup()
	var world := Node2D.new()
	root.add_child(world)
	var kit := CharacterRegistry.kit(CharacterRegistry.CHARLOTTE)
	p = Player.new()
	p.def = kit.player_def()
	p.use_script = true
	p.position = Vector2(400, 300)
	world.add_child(p)
	p.set_physics_process(false)
	save = SaveData.new()
	kit.build(p, null, save)
	bound = p.skill
	bound.save = save
	bound.active = true
	p.lck = 5.0
	p.lck_bonus = 0.0
	th.check_eq("Fireball (rarity 2, 12 %) with LCK 5: word 1249 learns, 1250 fails", [_try(1869, 1249), _try(1869, 1250)], [true, false])
	th.check_eq("Deathscythe (rarity 5, 0.5 %): 99 / 100", [_try(1877, 99), _try(1877, 100)], [true, false])
	th.check_eq("Heal (rarity 1, 15 %): 1549 / 1550; only the last four digits count", [_try(1863, 1549), _try(1863, 1550), _try(1863, 31549)], [true, false, true])
	p.lck = 0.0
	th.check_eq("LCK 0: Heal 1499 / 1500", [_try(1863, 1499), _try(1863, 1500)], [true, false])
	p.lck_bonus = 10.0
	th.check_eq("LCK from equipment counts: 1599 / 1600", [_try(1863, 1599), _try(1863, 1600)], [true, false])
	var foe := Node2D.new()
	SePlayer.played.clear()
	var a := _try(1869, 9999, foe)
	th.check_eq("a failure: not learned, SE 0x17f, no SE 0x182", [a, SePlayer.cue(0x17f) in SePlayer.played, SePlayer.cue(0x182) in SePlayer.played], [false, true, false])
	th.check_eq("the same caster's next shot rolls again and can teach; the one after that is only eaten", [_try(1869, 0, foe), _try(1869, 0, foe)], [true, false])
	foe.free()
	th.finish()
