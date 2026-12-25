## Heaven's Sword afterimage (HS-B1 (a), docs/attacks/cast-object/heavens-sword.md): a world copy of P_ARSW01 anim 5 played from its first frame with its own clock, at the sword's
## position and rotation, palette row `palette`, alpha 1 - t / 0.7, freed at 0.7 s. Not tied to the sword.
class_name AlucardSwordGhost extends Node2D

const LIFE := 0.7
var part := AlucardArPart.new()
var t := 0.0

static func make(at: Vector2, rot: float, facing: int, palette: int) -> AlucardSwordGhost:
	var g := AlucardSwordGhost.new()
	g.position = at
	g.z_index = DrawOrder.WEAPON - 1   # behind the players
	g.part.play(g, "arsw01", 5, facing)
	if g.part.sprite != null:
		g.part.sprite.rotation = rot
		if g.part.sprite.material is ShaderMaterial:
			(g.part.sprite.material as ShaderMaterial).shader = OpdLoader.SHADERS[OpdLoader.BLEND_ADD]   # 0x82582e70: +0x5b = 1
			(g.part.sprite.material as ShaderMaterial).set_shader_parameter("palette_offset", palette)
	return g

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	t += dt
	part.advance(dt)
	if t >= LIFE:
		queue_free()
		return
	if part.sprite != null:
		part.sprite.modulate.a = 1.0 - t / LIFE
