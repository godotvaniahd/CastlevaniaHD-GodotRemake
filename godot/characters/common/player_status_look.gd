class_name PlayerStatusLook extends StatusLook
## The status look on a player: type 1 (poison) / 2 (curse), life 1.5 s; PlayerAilments creates the next one whenever the previous is gone and an ailment look is on.
## It is a child of the player (freed with it) and frees itself when the ailment look goes away (status 4) or the player dies.
## The same object is the glow of a heal (0x824530c0, handle +0x9e4): type 0 (HP) 00ff00, type 3 (MP) 0000ff, one life; a further heal while it runs starts the fade-in again
## from the present strength and takes the new colour (+0x48, +0x74).
const LIFE := 1.5                         # +0x78 (DAT_821c67c8)
const HEAL_HP := 0
const HEAL_MP := 3

var player                                # owner (Player)
var heal := false                         # the glow of a heal: does not depend on an ailment

static func spawn(p, look_type: int) -> PlayerStatusLook:
	var l := PlayerStatusLook.new()
	l.player = p
	l.type = look_type
	p.add_child(l)
	return l

## The number over the player and the glow of a heal (0x8244e268 / 0x8244e3c8 with flag 1): every positive HP heal, and the MP of a used item.
static func healed(p: Node, amount: int, mp := false) -> void:
	if amount < 1 or not p.has_method("body_rect") or p.get_parent() == null:
		return
	DamageNumber.spawn_player(p, amount, DamageNumber.ROW_MP if mp else DamageNumber.ROW_HEAL)
	if not p is Player or p.dead or p.stone or p.spr == null or SkeletonForm.is_skeleton(p) or int(p.equip_stat.get(0x23, 0)) > 0:   # gate 0x82453440
		return
	for c in p.get_children():
		if c is PlayerStatusLook and c.heal and not c.is_queued_for_deletion():
			c.restart(HEAL_MP if mp else HEAL_HP)
			return
	spawn(p, HEAL_MP if mp else HEAL_HP).heal = true

func _ready() -> void:
	material = flat_material(player.spr.material)

func _process(dt: float) -> void:
	advance(dt)
	queue_redraw()

## One update (0x8222cbe8). Returns false once the object has ended (it frees itself).
func advance(dt: float) -> bool:
	var pa = player.ailments if player != null and is_instance_valid(player) else null
	if pa == null or (pa.status == 4 and not heal) or player.dead or player.stone:   # owner or ailment gone
		queue_free()
		return false
	if not step(dt):
		queue_free()
		return false
	return true

func _draw() -> void:
	var spr: AnimatedSprite2D = player.spr
	if spr == null or not spr.visible or spr.sprite_frames == null:
		return
	var tex := spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	if tex == null:
		return
	draw_copy(tex, spr.position, spr.flip_h)
