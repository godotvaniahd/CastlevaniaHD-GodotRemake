# Headless test: godot --headless --path godot --script res://tests/enemies/shot_layer_test.gd
# Enemy shots are drawn in front of the players: layer 5 (0x82485f88(this, 5)) or layer 3 at depth 24934 / 25000 (base ctor 0x82481d60), players 15000.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	_go.call_deferred()

func _z(what: String, o: Node2D, want: int) -> void:
	root.add_child(o)
	o.set_physics_process(false)
	th.check("%s: z %d" % [what, want], o.z_index == want and o.z_index > DrawOrder.PLAYER, str(o.z_index))

func _go() -> void:
	SePlayer.enabled = false
	_z("Fire Demon flame shot 0x824ca6a0 / 0x824caa68", EnemyFlameShot.launch(Vector2.ZERO, 1, 1.0), DrawOrder.FRONT)
	_z("Harpy featherblade 0x824d6f60", EnemyFeatherblade.make(Vector2.ZERO, 0.0, 0, 3, 1.0, 1.0), DrawOrder.FRONT)
	_z("Sea Demon fang 0x82503880", SeaDemonFang.launch(Vector2.ZERO, Vector2(50, 50), 1.0), DrawOrder.FRONT)
	_z("Thunder Demon bolt 0x824fd7c0", ThunderDemonBolt.launch(Vector2.ZERO, 1, 1.0), DrawOrder.FRONT)
	_z("Creature cannonball 0x824cc688, depth 25000", EnemyCreatureBall.launch(Vector2.ZERO, Vector2.RIGHT, 1.0), DrawOrder.EFFECT_ORTHO)
	_z("Harpy knife 0x824d78e0, depth 25000", EnemyHarpyKnife.make(Vector2.ZERO, Vector2(1, 1), 1.0), DrawOrder.EFFECT_ORTHO)
	_z("Disc Armor disc, base depth 24934", DiscArmorDisc.make(Vector2.ZERO, false, 1.0, "res://assets/enemies/disk00", null), DrawOrder.SHOT)
	_z("spray particle 0x8249aff8", EnemySpray.SprayParticle.new(), DrawOrder.FRONT)
	_z("Creature bolt 0x824cd6f0", EnemyCreatureBolt.make(Vector2.ZERO, 1, 1.0), DrawOrder.FRONT)
	# layers read 2026-12-27 (Init of each class: vt+0xb0 / 0x82485f88 layer, vt+0x78 depth; start-up depth globals 10000 / 25000)
	_z("Brauner ink 0x824a24b8, layer 5 depth 25065", BraunerInk.new(), DrawOrder.FRONT + 1)
	_z("Peeping whirl of Astarte 0x82500ea8, layer 5 depth 25000", AsyuWhirl.make(Vector2.ZERO, Vector2.RIGHT, 1.0), DrawOrder.FRONT)
	_z("Astarte's triangle 0x82502290, layer 5 depth 25000", AsyuTriangle.make(Vector2.ZERO, 1, 1.0), DrawOrder.FRONT)
	_z("Witch's Energy Flow 0x82507e80, layer 5 depth 25000", EnemyEnergyFlow.make_enemy(1, 1.0, Vector2.ZERO, func() -> Array: return []), DrawOrder.FRONT)
	_z("Imp's Sickle Moon 0x824dee50, layer 5 depth 25000", EnemySickleMoon.make_enemy(Vector2.ZERO, Vector2.RIGHT, 1.0, null), DrawOrder.FRONT)
	_z("Gunman's muzzle flash 0x824efa88, base depth 24934", EnemyGunmanBullet.make(Vector2.ZERO, 1, 1.0), DrawOrder.SHOT)
	_z("Puppet Master's doll 0x824b9ea0, layer 5 depth 26638 (in front of all his parts)", PuppetDoll.make("res://assets/enemies/boss_puppet", Vector2.ZERO, null, 1.0), DrawOrder.DEBRIS - 1)
	_z("Death's shared scythe 0x824eff68, layer 5 depth 25065 (in front of him)", DeathScythe.make(2, Vector2.ZERO, Vector2.RIGHT, false, 1.0, null), DrawOrder.FRONT + 6)
	# layer 3, depth 10000 - 0.001 + id x 0.001: the enemy band, behind the players
	var seed_ball := EnemySeedBall.new()
	root.add_child(seed_ball)
	th.check("Man-eating Plant's seed ball 0x824fa8e8: enemy band, behind the players", seed_ball.z_index == DrawOrder.ENEMY, str(seed_ball.z_index))
	var rib := FileAccess.get_file_as_string("res://enemies/mum/mum_ribbon.gd")
	th.check("Mummy's ribbon 0x824ecdd8: enemy band, behind the players", rib.contains("r.z_index = DrawOrder.ENEMY"))
	th.finish()
