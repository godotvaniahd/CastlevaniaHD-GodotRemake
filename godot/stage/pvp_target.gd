# Survival PvP (docs/SURVIVAL.md "Player vs player damage"; roadmap M5/28 step 8): another player's body as a target of this console's own player attacks.
# The exe lets player-owned attack regions meet other players' body regions in Survival (hit masks 0xc -> 0xf, the pair test refuses the attacker's own and linked
# regions) and judges every hit on the VICTIM's console (0x8244bf10: a player-owned attack on a player is ignored unless the mode is Survival; a remote copy takes no
# damage). Godot's attacks walk `StageObjects.all_enemies()` for their targets, so each remote copy gets one of these (EnemyBase duck type: hurt boxes = the copy's body
# box, 1 HP, no contact damage, no AI); `receive_hit` does not apply damage, it hands the hit to the net (PVP_HIT) and the victim's console applies it
# (Pvp.victim_hit). A console's own player has no target of this kind: never your own attacks.
class_name PvpTarget extends EnemyBase
var player: Node2D = null       # the remote copy this target stands for
var slot := -1
var hit_from := Vector2.INF     # HitCheck.mark_attack: the attacking region centre of the coming hit
var hit_knock := 0.0
var send_hit: Callable = Callable()   # (victim_slot, power, flags, src_x) -> void (NetSession)
static var last_hit_point := Vector2.INF   # contact point of the hit being sent (the attack region centre HitCheck.mark_attack stored); NetSession._pvp_send puts it in PVP_HIT (the exe reports the hit point 0x8244c950)

static func create(p: Node2D, p_slot: int, p_send: Callable) -> PvpTarget:
	var t := PvpTarget.new()
	# This proxy skips EnemyBase.setup, which normally parents the sprite.
	t.spr.visible = false
	t.spr.set_physics_process(false)
	t.add_child(t.spr)
	t.player = p
	t.slot = p_slot
	t.send_hit = p_send
	t.set_meta("pvp_slot", p_slot)
	t.hp = 1.0
	t.max_hp = 1.0
	t.visible = true
	t.active = true
	return t

func _ready() -> void:
	set_physics_process(true)

func _physics_process(_dt: float) -> void:   # no AI: stand where the copy stands
	if is_instance_valid(player):
		position = player.position
		removed = false
		visible = true
		hp = 1.0

func _live() -> bool:
	return is_instance_valid(player) and player.get("dead") != true

func hittable() -> bool:   # a dead / absent player is not a target (the down state has no body region, 0x8244bb88)
	return _live()

func hurt_boxes() -> Array:
	if not _live():
		return []
	return [player.body_rect()]

func hurt_shapes() -> Array:
	return hurt_boxes()

func contact_boxes() -> Array:
	return []

func contact_damage(_r: Rect2, _d: float, _m: float, _h: float, _res: Array = [], _fl := 0x40000009) -> float:
	return 0.0

# vt+0x30: the attacker's own console found its attack box on the copy. The damage is the victim's console's business (0x8244bf10); nothing happens here.
func receive_hit(power: float, flags := 0, _dragon_helm: Array = [], _berserker: Array = []) -> float:
	if not _live() or not send_hit.is_valid():
		return 0.0
	var src_x := float(hit_attacker.position.x) if hit_attacker != null else position.x
	last_hit_point = hit_from if hit_from != Vector2.INF else Vector2.INF
	send_hit.call(slot, power, flags, src_x)
	last_hit_point = Vector2.INF
	return 0.0
