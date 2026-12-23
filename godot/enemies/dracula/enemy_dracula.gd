# Dracula controller (set.dat class `x1dr00`, boss of 00_08; ctor 0x8225d180, factory 0x8225d2b0, vtable 0x821e1ae8, Load 0x8225d300, driver 0x8225d988, chain monitor 0x8225dae8;
# docs/enemies/x1dr00.md "Controller"). Built 2026-11-10 (Sonnet) from the Opus spec.
# It creates the three forms (form 1 `x1dr00`, form 2 `x1dr01`, form 3 `DRA3`), starts form 1 1.0 s after it wakes and chains them: form 1's handover byte starts form 2, form 2's starts
# form 3, the controller dies with the last form (`finished` = form 3's +0x1d3). The forms are separate EnemyBase objects with their own EnemyParam rows (800 / 1500 / 1200 HP, boss
# multipliers each); this controller is the one registered enemy: hits, boxes and contact damage go to the CURRENT form (the exe forwards the host damage `+0x240` to the current form's
# HP; INFERRED: each form's own DEF / resists apply). The "bar" (hp / max_hp) is the sum of the forms. The forms are siblings in the stage, freed with the controller.
class_name EnemyDracula extends EnemyBase

signal boss_fight_started
signal boss_music_stop
signal boss_music_extra   # form 2 morph: 0x82599f08(1) -> BGM_3_B3

const DIR1 := "res://assets/enemies/boss_x1dr00"
const DIR2 := "res://assets/enemies/boss_x1dr01"
const DIR3 := "res://assets/enemies/boss_dra3"
const START_T := 1.0

var param := 0
var players: Array = []
var room_at: Callable = Callable()
var spawn_shot: Callable = Callable()
var stage_size := Vector2(4096.0, 1024.0)
var on_se: Callable = Callable()
var finished := false                      # +0x1d3 copied from form 3
var forms: Array = []                      # [form 1, form 2, form 3] (null = not built)
var phase := 0                             # +0xf3a8
var start_t := 0.0                         # +0xf3b0
var started := false                       # +0xf3ac
var form_classes: Array = []
# Boss Target label (docs/CAMERA.md "Boss Target label"): the exe controller's +0x58 follows the current form, except form 1 in states 1 / 3
# (hidden / warp out); the label reads it + TargetUIOffset +0x8c: Load (0, -48) = [0x8291f294] + [0x8291f29c] (listing 0x8225d5bc..0x8225d698),
# latch +0xf3b4 (0, -16) once form 1 is outside 1 / 3 / 8, form 2 handover (0, -48), form 3 handover (0, -64) (monitor 0x8225dae8).
var tui_base := Vector2.ZERO
var tui_latch := false

func _init() -> void:
	boss = true
	art_dir = -1
	form_classes = _classes()

func _classes() -> Array:
	return [DraculaForm1, DraculaForm2, DraculaForm3]

static func _json(dir: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(dir + "/enemy.json"))

func setup(dir: String, enemy_json: Dictionary, p_target: Node2D = null, is_hard := false) -> void:
	super.setup(DIR1, _json(DIR1), p_target, is_hard)
	spr.visible = false
	var dirs := [DIR1, DIR2, DIR3]
	max_hp = 0.0
	for i in form_classes.size():
		var f: EnemyBase = form_classes[i].new()
		f.n_players = n_players
		f.players = players
		f.room_at = room_at
		f.spawn_shot = spawn_shot
		f.is_solid = is_solid
		f.hit = hit
		f.stat_f = stat_f   # the three forms are boss-flagged: Hard 00_08 floats 2 / 2 / 2 each
		f.position = position
		f.facing = facing
		f.active = false
		if f.has_signal("boss_music_extra"):
			f.boss_music_extra.connect(func() -> void: boss_music_extra.emit())
		if "boss_fight_started" in f:
			f.boss_fight_started.connect(func() -> void: boss_fight_started.emit())
		if get_parent() != null:
			get_parent().add_child(f)
		else:
			add_child(f)
		f.setup(dirs[i], _json(dirs[i]), p_target, is_hard)
		if i > 0:
			f.visible = false
		forms.append(f)
		max_hp += f.max_hp
	hp = max_hp
	_sum()
	target_ui_offset = Vector2(0.0, -48.0)

func target_ui_point() -> Vector2:   # before the monitor runs, +0x58 = the spawn point (Load copies +0x50)
	return (tui_base if started else position) + target_ui_offset

func _track_label(f: EnemyBase, form1: bool) -> void:   # 0x8225dae8: the not-dead branch after the handover test
	if not is_instance_valid(f) or f.removed:
		return
	var st: int = int(f.get("state")) if form1 else -1
	if form1 and (st == 1 or st == 3):
		return
	tui_base = f.position
	if form1 and not tui_latch and st != 8:
		tui_latch = true
		target_ui_offset = Vector2(0.0, -16.0)

func _current() -> EnemyBase:
	return forms[mini(phase, forms.size() - 1)] if not forms.is_empty() else null

func _sum() -> void:
	var h := 0.0
	for f in forms:
		if is_instance_valid(f):
			h += maxf(f.hp, 0.0)
	hp = h

func _think(dt: float) -> void:   # driver 0x8225d988 + chain monitor 0x8225dae8
	_sum()
	if forms.is_empty():
		return
	var cur: EnemyBase = _current()
	if not started:
		start_t += dt
		if start_t >= START_T:
			started = true
			tui_base = position
			forms[0].activate()
		return
	if is_instance_valid(cur):
		position = cur.position
		facing = cur.facing
	if phase < forms.size() - 1:
		var f = forms[phase]
		var was := phase
		if f.get("handover") == true:
			f.finish_handover()
			phase += 1
			target_ui_offset = Vector2(0.0, -48.0 if phase == 1 else -64.0)
			var n = forms[phase]
			n.start_from(f.position, f.facing)
			n.activate()
		_track_label(f, was == 0)
	else:
		_track_label(forms[phase], false)
		var last = forms[phase]
		if last.get("handover") == true or last.get("final_done") == true:
			if not finished:
				_on_form_done()

func _on_form_done() -> void:
	finished = true
	killed = true
	removed = true
	boss_music_stop.emit()

## Only the controller has a stage index. Each update stands alone so a guest
## can miss a handover or enter interest during a zero-HP morph.
func net_extra() -> Array:
	if forms.is_empty():
		return []
	var f: EnemyBase = _current()
	var pose: Array = []
	if f is DraculaForm1:
		pose = [f.alpha, f.morph_on, f.m_new.visible, f.morph_k, f.glow_alpha]
	elif f is DraculaForm2:
		pose = [f.morph_on, f.part0.visible, f.part1.visible, f.part1.frame, f.m_new.visible, f.morph_k, f.glow_base]
	elif f is DraculaForm3:
		pose = f.net_pose()
	return [phase, started, finished, tui_base, target_ui_offset, f.position, f.facing,
		f.hp, f.state, f.active, f.visible, f.modulate, f.spr.visible, String(f.spr.animation), f.spr.frame, pose]

func net_apply_extra(a: Array) -> void:
	if a.size() != 16 or int(a[0]) < 0 or int(a[0]) >= forms.size():
		return
	phase = int(a[0])
	started = bool(a[1])
	finished = bool(a[2])
	tui_base = a[3]
	target_ui_offset = a[4]
	var f: EnemyBase = _current()
	for sibling: EnemyBase in forms:
		sibling.puppet = true
		sibling.active = false
		sibling.visible = false
	f.position = a[5]
	f.facing = int(a[6])
	f.hp = float(a[7])
	f.state = int(a[8])
	f.active = bool(a[9]) and not finished
	f.visible = bool(a[10]) and not finished
	f.modulate = a[11]
	f.spr.visible = bool(a[12])
	if f.sf.has_animation(a[13]):
		f.spr.animation = a[13]
		f.spr.pause()
		f.spr.frame = int(a[14])
	var pose: Array = a[15]
	if f is DraculaForm1:
		f._set_alpha(float(pose[0]))
		f.net_morph(bool(pose[2]), bool(pose[1]), float(pose[3]), float(pose[4]))
	elif f is DraculaForm2:
		f.net_morph(bool(pose[4]), bool(pose[0]), float(pose[5]), float(pose[6]))
		f.part0.visible = bool(pose[1])
		f.part1.visible = bool(pose[2])
		f.part0.mirror = f.facing == f.art_dir
		f.part1.mirror = f.facing != f.art_dir
		f.part0.place()
		if f.part1.visible:
			f.part1.animation = &"a012"
			f.part1.pause()
			f.part1.frame = int(pose[3])
			f.part1.place()
	elif f is DraculaForm3:
		f.net_apply_pose(pose)
	f._place_sprite()

# ---- delegation to the current form
func hurt_boxes() -> Array:
	var c := _current()
	return c.hurt_boxes() if is_instance_valid(c) and not c.removed else []

func hurt_shapes() -> Array:
	return hurt_boxes()

func contact_boxes() -> Array:
	var c := _current()
	return c.contact_boxes() if is_instance_valid(c) and not c.removed else []

func contact_shapes() -> Array:
	return contact_boxes()

func contact_damage(player_rect: Rect2, player_def: float, player_mnd: float, player_max_hp: float, p_resist: Array = [], flags := 0x40000009) -> float:
	var c := _current()
	if not is_instance_valid(c) or c.removed:
		return 0.0
	return c.contact_damage(player_rect, player_def, player_mnd, player_max_hp, p_resist, flags)

func hittable() -> bool:
	var c := _current()
	return is_instance_valid(c) and not c.removed and c.hittable()

func receive_hit(power: float, flags := 0, dragon_helm: Array = [], berserker: Array = []) -> float:
	if puppet: return forward_hit(power, flags)   # online copy: the host runs this hit rule (EnemyBase.forward_hit)
	var c := _current()
	if not is_instance_valid(c) or c.removed:
		return 0.0
	mark_hit()
	var d := c.receive_hit(power, flags, dragon_helm, berserker)
	_sum()
	return d

func _exit_tree() -> void:
	removed = true
	for f in forms:
		if is_instance_valid(f) and f.get_parent() != null and f.get_parent() != self:
			f.queue_free()
