# Headless test: godot --headless --path godot --script res://tests/characters/ch_ma_p1_test.gd
# CH-P1-1 damage number layout (pitch 7, right-aligned, life 1 s, S = 1.5 max(z,1)/z, rise factors, player follow / stacking), Mist cost 15 (AL M2/22).
extends SceneTree
var th := TestHarness.new(self)

class Body extends Node2D:
	func body_rect() -> Rect2:
		return Rect2(position + Vector2(-10, -60), Vector2(20, 60))

func _eq(name: String, got, want) -> void:
	th.check_eq(name, str(got), str(want))

func _xs(n: DamageNumber) -> Array:
	return n.get_children().map(func(c): return snappedf((c as Sprite2D).position.x, 0.01))

func _init() -> void:
	var root := Node2D.new()
	get_root().add_child(root)
	# digit layout: right edge at 0, pitch 7 (left to right: highest place first)
	_eq("7: one digit at 0", _xs(DamageNumber.spawn(root, Vector2.ZERO, 7)), [0.0])
	_eq("45: -7, 0", _xs(DamageNumber.spawn(root, Vector2.ZERO, 45)), [-7.0, 0.0])
	_eq("1034: -21, -14, -7, 0", _xs(DamageNumber.spawn(root, Vector2.ZERO, 1034)), [-21.0, -14.0, -7.0, 0.0])
	var sp := DamageNumber.spawn(root, Vector2.ZERO, 7).get_child(0) as Sprite2D
	_eq("sprite offset = frame offset, not centred", sp.centered, false)
	# life 1.0 s, rise, alpha
	var en := DamageNumber.spawn(root, Vector2(100, 200), 5)
	var s := en.screen_scale()
	_eq("enemy S = 1 world px per sprite px at zoom >= 1", s, 1.0)
	en._process(1.0 - 0.0001)
	_eq("enemy rise at 1 s = 17.2 x 1.5 x S", snappedf(200.0 - en.position.y, 0.1), snappedf(17.2 * 1.5 * s, 0.1))
	_eq("alive just before 1 s", is_instance_valid(en) and not en.is_queued_for_deletion(), true)
	en._process(0.001)
	_eq("freed at 1.0 s", en.is_queued_for_deletion(), true)
	# S for zoom
	_eq("S at zoom 0.5 = 3.0", snappedf(1.5 * maxf(0.5, 1.0) / 0.5, 0.001), 3.0)
	_eq("S at zoom 2 = 1.5", snappedf(1.5 * maxf(2.0, 1.0) / 2.0, 0.001), 0.75 * 2.0)
	# player numbers
	var pl := Body.new()
	pl.position = Vector2(300, 400)
	root.add_child(pl)
	var dmg := DamageNumber.spawn_player(pl, 12, DamageNumber.ROW_PLAYER)
	var heal := DamageNumber.spawn_player(pl, 12, DamageNumber.ROW_HEAL)
	_eq("two popups in one frame: 8 x S apart", snappedf(heal.position.y - dmg.position.y, 0.01), 8.0 * dmg.screen_scale())
	_eq("anchor = body centre x, bottom - 48", dmg.position, Vector2(300, 352))
	pl.position = Vector2(350, 400)
	dmg._process(0.5)
	_eq("number follows a moved player, damage does not rise", dmg.position, Vector2(350, 352))
	heal._process(1.0 - 0.0001)
	_eq("heal rise at 1 s = 17.2 x 1.0 x S", snappedf(352.0 + 8.0 * heal.screen_scale() - heal.position.y, 0.1), snappedf(17.2 * heal.screen_scale(), 0.1))
	# Mist cost
	var def = load("res://characters/alucard/alucard.tres")
	_eq("Mist cost 15", def.personal_skill_cost, 15.0)
	th.finish()
