# Boss "Target" label (docs/CAMERA.md "Boss Target label"; exe draw 0x825b2fa8 = PS3 Surface::Target::onDraw, texture data/menu/target.dds).
# 256 x 128 px quad (1080-line design space, scaled to the window like the HUD) at (sx - 128, sy - 128) on screen layer 7 (y down), so its
# bottom centre (the arrow tip) sits on the focus enemy's screen point = exe +0x58 + TargetUIOffset +0x8c (EnemyBase.target_ui_point(): each
# boss class sets its own offset, e.g. Puppet (0, -53.4), Death / Astarte (0, -64)). Shown from the stage intro start to its end, or while the
# camera is in Full Screen mode; hidden once the enemy is killed / removed / freed and while the tree is paused.
class_name TargetLabel extends CanvasLayer
const W := 256.0; const H := 128.0; const DESIGN_H := 1080.0
const ROW_ENGLISH := 1    # rows: 0 Japanese, 1 English, 2 French, 3 German, 4 Italian, 5 Spanish (0x82931b84); other languages 1
var cam: PlayerCamera = null
var enemy: EnemyBase = null
var row := ROW_ENGLISH
var spr: Sprite2D = null

static func create(p_cam: PlayerCamera, p_enemy: EnemyBase) -> TargetLabel:
	var t := TargetLabel.new()
	t.cam = p_cam
	t.enemy = p_enemy
	t.layer = 45
	t.spr = Sprite2D.new()
	t.spr.texture = load("res://assets/ui/menu/target.png")
	t.spr.centered = false
	t.spr.region_enabled = true
	t.spr.region_rect = Rect2(0, ROW_ENGLISH * H, W, H)
	t.spr.visible = false
	t.add_child(t.spr)
	return t

func enemy_alive() -> bool:
	return enemy != null and is_instance_valid(enemy) and not enemy.killed and not enemy.removed

func want_visible() -> bool:
	if cam == null or not is_instance_valid(cam) or not enemy_alive():
		return false
	if get_tree() != null and get_tree().paused:
		return false
	return cam.intro_state != 6 or cam.fit

func screen_point() -> Vector2:   # world -> viewport px (0x82472f08; camera top-left anchored, zoom z)
	return (enemy.target_ui_point() - cam.global_position) * cam.zoom.x

func _process(_dt: float) -> void:
	var on := want_visible()
	spr.visible = on
	if not on:
		return
	var s := get_viewport().get_visible_rect().size.y / DESIGN_H
	spr.scale = Vector2(s, s)
	spr.position = screen_point() - Vector2(W * 0.5, H) * s
