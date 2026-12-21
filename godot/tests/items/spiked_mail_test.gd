extends SceneTree
var th := TestHarness.new(self)

class Target extends EnemyBase:
	var region := Rect2()
	var hit_knock := -1.0
	var hit_vec := Vector2.INF
	var hit_from := Vector2.INF
	var contacts: Array = []
	func boxes() -> Array:
		return [region]
	func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
		contacts.append([power, flags, hit_knock, hit_vec])
		return super(power, flags, dragon_helm, berserker)

func _target(at: Vector2, resistance: int) -> Target:
	var e := Target.new()
	e.setup("res://assets/enemies/zombi", JSON.parse_string(FileAccess.get_file_as_string("res://assets/enemies/zombi/enemy.json")))
	e.region = Rect2(at - Vector2.ONE, Vector2(2, 2))
	e.max_hp = 200
	e.hp = 200
	e.def = 0
	e.resist.fill(0)
	e.resist[2] = resistance
	root.add_child(e)
	return e

func _init() -> void:
	GameInput.setup()
	var kit := CharacterRegistry.kit(4)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = StageHit.new()
	p.hit.w = 40
	p.hit.h = 40
	p.hit.data.resize(40 * 40 * 2)
	for x in 40:
		p.hit.data[(20 * 40 + x) * 2 + 1] = 3
	p.use_script = true
	p.fx = 320
	p.fy = 320
	p.position = Vector2(320, 320)
	p.on_ground = true
	root.add_child(p)
	kit.build(p, null, SaveData.new())
	await physics_frame
	var a := p.attack as JuliusAttack
	var normal := _target(p.body_rect().get_center(), 0)
	var resistant := _target(p.body_rect().get_center(), 50)
	a.enemies = [normal, resistant]
	await physics_frame
	th.check("no contact attack without mail", normal.contacts.is_empty())
	var initial := p.hp
	var fold := EquipStats.fold([ItemDef.of(551 + 188)])
	p.apply_equip(fold)
	th.check_eq("guardset row 188 supplies stat 32", p.equip_stat.get(32), 20)
	a.knock_speed = 200
	await physics_frame
	th.check_eq("spikes have their own stationary attack", normal.contacts, [[20.0, 0x80000084, 0.0, Vector2.ZERO]])
	th.check_eq("Stab resistance and no damage required on wearer", [normal.hp, resistant.hp, p.hp], [180.0, 190.0, initial])
	for tick in 29: await physics_frame
	th.check_eq("no early repeat", normal.contacts.size(), 1)
	await physics_frame
	th.check_eq("0.5 s expires on step 30 at 60 Hz", normal.contacts.size(), 2)
	p.apply_equip({})
	for tick in 31: await physics_frame
	th.check_eq("unequipping stops contact", normal.contacts.size(), 2)
	p.apply_equip(fold)
	a.swing.begin(p.position + Vector2(-60, -20.5))
	var pivot := p.position - Vector2(0, 40)
	var side := _target(pivot + Vector2(17, 10), 0)
	var below := _target(pivot + Vector2(0, 20), 0)
	a.enemies = [side, below]
	await physics_frame
	th.check_eq("Julius hangs at minus 60 degrees around the grip", [side.hp, below.hp], [180.0, 200.0])
	th.finish()
