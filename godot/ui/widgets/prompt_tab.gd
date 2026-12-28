class_name PromptTab extends Control
## The page-turn tabs LB / RB in the corners of the book are pictures of the page art. On another device (keyboard, PlayStation, Nintendo) this child shows that device's own button in their
## place, as the legends do (ours, DECISIONS.md 2026-12-28). `PromptTab.on(icon, &"menu_lb")` once after the picture was made; the picture's own `visible` keeps working.
var action := &""

static func on(icon: TextureRect, p_action: StringName) -> PromptTab:
	var t := PromptTab.new()
	t.action = p_action
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(t)
	ButtonPrompts.bus.layout_changed.connect(t.refresh)
	t.refresh()
	return t

func own() -> bool:   # the device has a picture of its own for the action
	return ButtonPrompts.layout != ButtonPrompts.Layout.XBOX and ButtonPrompts.glyph(action).texture != null

func refresh() -> void:
	(get_parent() as TextureRect).self_modulate.a = 0.0 if own() else 1.0
	queue_redraw()

func _draw() -> void:
	if own():
		ButtonPrompts.draw_glyph(self, action, Rect2((get_parent() as Control).size * 0.5 - Vector2(16, 16), Vector2(32, 32)), Color.WHITE, true)
