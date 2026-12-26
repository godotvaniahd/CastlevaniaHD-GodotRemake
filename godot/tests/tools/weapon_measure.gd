# Tool: godot --headless --fixed-fps 60 --path godot --script res://tests/tools/weapon_measure.gd -- <char 1..11>
# Every weapon of the character is swung once standing, crouching and in the air (hand 1) before a row of targets 12 px apart. One line per swing: ticks until
# the swing is over and until he may act again, the first and last hit tick, how many targets were reached (12 px each) and the power, flags, knock-back and
# re-hit time the targets saw, the sounds. Compare with the weaponset row (docs/attacks/weapon-type/*.md).
extends SceneTree

class Target extends Node2D:
	var hp := 1.0e9
	var removed := false
	var log: Array = []
	var clock: Callable
	var hit_knock := 0.0
	var hit_from := Vector2.ZERO
	var hit_vec := Vector2.ZERO
	var hit_by: Node = null
	func target_point() -> Vector2: return position + Vector2(0, -24)
	func hurt_boxes() -> Array: return [Rect2(position + Vector2(-5, -44), Vector2(10, 44))]
	func receive_hit(power: float, flags := 0, _h := [], _m := []) -> float:
		log.append([clock.call(), power, flags, hit_knock])
		return power

var ticks := 0

func _init() -> void:
	GameInput.setup()
	SePlayer.enabled = false
	await process_frame
	var ch := int(OS.get_cmdline_user_args()[0])
	for id in range(51, 551):
		var d := ItemDef.of(id)
		if d == null or d.kind != ItemDef.KIND_WEAPON or not d.can_equip(ch): continue
		for pose: String in ["stand", "crouch", "air"]:
			await _swing(ch, d, pose)
	quit()

func _swing(ch: int, d: ItemDef, pose: String) -> void:
	var w := Node2D.new()
	root.add_child(w)
	var kit := CharacterRegistry.kit(ch)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = TestHarness.flat_floor(480)
	p.use_script = true
	p.position = Vector2(300, 480)
	var foes := []
	for i in 14:
		var t := Target.new()
		t.position = Vector2(300 + 12 + 12 * i, 480)
		t.clock = func() -> int: return ticks
		w.add_child(t)
		foes.append(t)
	w.add_child(p)
	kit.build(p, null, SaveData.new())
	var at: Node = p.attack
	at.enemies = foes
	p.fx = 300.0; p.fy = 480.0; p.position = Vector2(300, 480)
	p.facing = 1
	at.set_hands(d, null)
	for i in 20: await physics_frame
	if pose == "crouch":
		p.script_in = Vector3(0, 0, 1)
		for i in 20: await physics_frame
	elif pose == "air":
		p.script_in = Vector3(0, 1, 0)
		for i in 8: await physics_frame
	for t in foes: t.log.clear()
	SePlayer.played.clear()
	ticks = 0
	var ok: bool = at.request(0)
	var swing := -1
	var free := -1
	for i in 260:
		await physics_frame
		ticks += 1
		if swing < 0 and not at.attacking: swing = ticks
		if free < 0 and not at.attacking and at.press_open(): free = ticks
		if free >= 0 and ticks > free + 4: break
	var first := 999
	var last := -1
	var reach := 0
	var hits := 0
	var seen := {}
	for i in foes.size():
		for h in foes[i].log:
			first = mini(first, h[0]); last = maxi(last, h[0])
			reach = maxi(reach, i + 1)
			hits += 1
			seen["%.1f/%08x/%d" % [h[1], h[2], int(h[3])]] = true
	print("M\t%d\t%d\t%d\t%s\t%s\t%d\t%d\t%d\t%d\t%d\t%d\t%s\t%s\t%.4f\t%.1f" % [ch, d.id, d.weapon_type(), pose, "ok" if ok else "NO", swing, free, first, last, reach, hits, "|".join(seen.keys()), "|".join(SePlayer.played), at.rehit_time, at.power()])
	w.queue_free()
	await process_frame
