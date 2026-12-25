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
	th.finish()
