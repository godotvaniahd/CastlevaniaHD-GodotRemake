# Headless test: godot --headless --path godot --script res://tests/combat/fx_spark_test.gd
# The p_com00 effect made by ctor 0x8222d4d0 (PS3-ent-1, docs/EFFECTS.md): additive material, anim by the type table {0, 1, 2, 3, 4, 5, 10, 11}, palette row 0.
# FxSprite.spark is the one place; every family below spawns through it (source scan: no `FxSprite.spawn(.., 0, ..)` left in its script), co-op streams its material.
extends SceneTree
var th := TestHarness.new(self)

# scripts whose effect the exe makes with 0x8222d4d0 (docs/enemies/*.md, EFFECTS.md): each must call spark and no longer spawn a normal-blend anim 0 / type-table anim
const FAMILIES := [
	"enemies/treant/enemy_treant.gd", "enemies/eye/enemy_eye.gd", "enemies/ectoplasm/enemy_ectoplasm.gd", "enemies/skeleton_gunman/enemy_skeleton_gunman.gd",
	"enemies/ghost/enemy_ghost.gd", "enemies/une/enemy_une.gd", "enemies/fleaman/enemy_fleaman.gd", "characters/soma/attacks/souls/soma_soul_fleaman.gd", "enemies/malachi/enemy_evil.gd",
	"enemies/axe_knight/enemy_axe_knight.gd", "enemies/brauner/brauner_stone.gd", "enemies/dead_warrior/enemy_dead_warrior.gd", "enemies/death/death_scythe.gd",
	"enemies/disc_armor/enemy_disc_armor.gd", "enemies/imp/enemy_imp.gd", "enemies/lerajie/enemy_lerajie.gd", "enemies/man_eating_plant/enemy_seed_ball.gd",
	"enemies/merman/enemy_merman.gd", "enemies/skeleton/enemy_bone.gd", "enemies/skeleton/enemy_skeleton.gd", "enemies/sniper/enemy_sniper.gd",
	"enemies/yorick/enemy_yorick_skull.gd", "enemies/gurkha_master/enemy_gurkha_master.gd", "enemies/bone_pillar/enemy_fireball.gd", "enemies/medusa_head/enemy_medusa_head.gd",
	"enemies/dracula/dracula_hellfire.gd", "enemies/puppet/puppet_fx.gd", "stage/stage_candle.gd", "characters/charlotte/attacks/charlotte_demonseed.gd",
	"characters/soma/attacks/souls/soma_soul_une.gd"]

func _init() -> void:
	var h := Node2D.new()
	root.add_child(h)
	var want := [0, 1, 2, 3, 4, 5, 10, 11]
	var add_shader: Shader = OpdLoader.SHADERS[OpdLoader.BLEND_ADD]
	var ok := true
	var made: Array[FxSprite] = []
	for t in 8:
		var s := FxSprite.spark(h, t, Vector2.ZERO)
		made.append(s)
		ok = ok and s != null and s.animation == StringName("a%03d" % want[t]) and s.material is ShaderMaterial and (s.material as ShaderMaterial).shader == add_shader
	th.check("spark: types 0..7 -> anims {0, 1, 2, 3, 4, 5, 10, 11}, additive shader", ok)
	var sm: ShaderMaterial = made[0].material
	var po: Variant = sm.get_shader_parameter("palette_offset")
	th.check("spark: palette row 0 (no shift)", (po == null or int(po) == 0))
	var norm := FxSprite.spawn(h, 0, Vector2.ZERO)
	th.check("spawn / smoke stay normal blend (0x8222de38 chunks, 0x8222dd18 smoke)", (norm.material as ShaderMaterial).shader != add_shader and (FxSprite.smoke(h, Vector2.ZERO, 1.0, 1.0, 1.0, 0.0).material as ShaderMaterial).shader != add_shader)
	var lay := FxSprite.spark(h, 0, Vector2.ZERO, 5, 5)
	th.check("spark: layer 5 -> FRONT depth 0, palette row 5 (own material)", lay.z_index == DrawOrder.layer_depth(5, 0.0) and int((lay.material as ShaderMaterial).get_shader_parameter("palette_offset")) == 5 and made[0].material == FxSprite.spark(h, 0, Vector2.ZERO).material)
	# co-op: the VIS stream carries a spark's material by shader path + parameters; a mirror gets the additive shader
	var nv := NetVisuals.new()
	var mats := []
	var idx: int = nv._mat_index(made[0].material, mats)
	th.check("co-op: the spark's material crosses (additive shader path)", idx >= 0 and String(mats[idx][1]) == add_shader.resource_path, str(mats))
	var anim_free := await th.wait_until(func(): return h.get_children().filter(func(c): return c is FxSprite).is_empty(), 600)
	th.check("sparks free themselves", anim_free)
	var sp := EnemyWitchSparkle.make(Vector2.ZERO, Vector2.ZERO, RandomNumberGenerator.new())
	h.add_child(sp)
	th.check("PS3-majo-1: the broom sparkle is additive", sp.spr != null and (sp.spr.material as ShaderMaterial).shader == add_shader)
	var med := FileAccess.get_file_as_string("res://enemies/medusa_head/enemy_medusa_head.gd")
	th.check("PS3-medusa-1: the death spark is made in render layer 5", med.contains("FxSprite.spark(par, 0, position, 5)"))
	th.check("Dracula's magic circle 0x8228d3d0 is p_com00 anim 2 (+0x66), the 5 is the layer", FileAccess.get_file_as_string("res://enemies/dracula/dracula_form3.gd").contains("FxSprite.spawn(par, 2, position)"))
	for f in FAMILIES:
		var src := FileAccess.get_file_as_string("res://" + f)
		var left := src.contains("FxSprite.spawn(par, 0,") or src.contains("FxSprite.spawn(parent, 0,") or src.contains("FxSprite.spawn(get_parent(), 0,") or src.contains("AttackFx.fx_sprite(get_parent(), 0,") or src.contains("AttackFx.fx_sprite(par, 0,")
		th.check("%s: spawns through spark" % f, ["FxSprite.spark(", "AttackFx.spark(", "FxSprite.spark_back(", "AttackFx.spark_back("].any(src.contains) and not left)
	th.finish()
