# Headless: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/items/philosophers_stone_test.gd
# Roadmap M1/73 ITEM-1 and ITEM-13. Philosopher's Stone (0x82449240): 50 MP for a Heal zone at level = Stones held, nothing consumed; the Tomahawk's throw sound.
extends SceneTree
var th := TestHarness.new(self)
const STONE := 2383

func _build(id: int, save: SaveData) -> Player:
	var h := StageHit.new()
	h.w = 60
	h.h = 60
	h.data.resize(h.w * h.h * 2)
	var kit := CharacterRegistry.kit(id)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = h
	p.use_script = true
	p.fx = 400
	p.fy = 400
	p.position = Vector2(400, 400)
	root.add_child(p)
	kit.build(p, null, save)
	p.soul.world = Node2D.new()
	root.add_child(p.soul.world)
	p.set_physics_process(false)
	return p

func _hold(save: SaveData, id: int, n: int) -> void:
	save.acquire(id, n - save.count(id))

func _init() -> void:
	create_timer(25.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL watchdog")
		quit(1))
	await th.setup()
	for c in [[8, "Yoko", [2161, 2162, 2163]], [9, "Maria", [2211, 2212, 2213, 2215]]]:
		var who: int = c[0]
		var save := SaveData.new_game()
		SaveData.set_current(save)
		var p := _build(who, save)
		await physics_frame
		p.max_mp = 100.0
		p.max_hp = 300.0
		save.set_equip(who, 14, STONE)
		save.set_use_count(who, 2)
		_hold(save, STONE, 0)
		p.mp = 100.0
		th.check(c[1] + ": none held is refused", not UseItem.use(p, save, who) and p.mp == 100.0)
		_hold(save, STONE, 2)
		save.set_use_count(who, 2)
		p.mp = 49.0
		th.check(c[1] + ": 49 MP is refused", not UseItem.use(p, save, who) and p.mp == 49.0 and p.soul.shots.is_empty())
		p.mp = 50.0
		th.check(c[1] + ": 50 MP is spent on one Heal zone", UseItem.use(p, save, who) and p.mp == 0.0 and p.soul.shots.size() == 1 and p.soul.shots[0] is CharlotteHeal, "%s %s" % [p.mp, p.soul.shots])
		p.mp = 50.0
		UseItem.use(p, save, who)
		th.check(c[1] + ": two uses leave the Stone, the slot and the counts", save.count(STONE) == 2 and save.use_count(who) == 2 and save.equip(who, 14) == STONE)
		for s in p.soul.shots:
			s.free()
		p.soul.shots.clear()
		# strength: d = -30 - 10 x 0.125 x (held - 1) x share of the skill list, then d + (d / 64 + 0.25) x INT
		for held in [1, 9]:
			for full in [false, true]:
				for i in c[2]:
					_hold(save, i, 9 if full else 0)
				_hold(save, STONE, held)
				held = save.count(STONE)
				p.mp = 50.0
				p.hp = 100.0
				UseItem.use(p, save, who)
				var d := -30.0 - 1.25 * float(held - 1) * (1.0 if full else 0.0)
				var want := -(d + (d / 64.0 + 0.25) * p.soul.intel())
				var z: CharlotteHeal = p.soul.shots[0]
				th.check_near("%s: power with %d held, skill list %s" % [c[1], held, "full" if full else "empty"], -z.power, want, 0.001)
				for f in 200:
					if is_instance_valid(z) and not z.dead:
						z._physics_process(1.0 / 60.0)
				th.check_near("  and it heals the user once by that much", p.hp - 100.0, want, 0.001)
				p.soul.shots.clear()
		p.apply_equip({"stat": {0x0f: 30}})
		p.mp = 100.0
		p.hp = 50.0
		th.check(c[1] + ": Astral Ring, 50 HP is refused", not UseItem.use(p, save, who) and p.hp == 50.0)
		p.hp = 51.0
		th.check(c[1] + ": Astral Ring, 51 HP leaves 1 and the MP", UseItem.use(p, save, who) and p.hp == 1.0 and p.mp == 100.0, "%s %s" % [p.hp, p.mp])
		p.set_meta("skeleton", true)
		p.hp = 100.0
		th.check(c[1] + ": a skeleton cannot use it", not UseItem.use(p, save, who) and p.hp == 100.0)
		p.free()
	# --- ITEM-13
	var world := Node2D.new()
	root.add_child(world)
	var pl := TestPlayerStub.new()
	pl.position = Vector2(100, 200)
	world.add_child(pl)
	var a := SomaAttack.new()
	pl.add_child(a)
	a.setup(pl, "", {"o1c": 8, "o1e": 8, "o24": 3}, 5.0, [])
	a.set_weapon(ItemDef.of(51 + 0x47))
	SePlayer.recent.clear()
	a.request()
	th.check_eq("one Tomahawk throw plays sound 411 once", SePlayer.recent.filter(func(r: Array) -> bool: return r[0] == SePlayer.cue(411)).size(), 1)
	th.finish()
