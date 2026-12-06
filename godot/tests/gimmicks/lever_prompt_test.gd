# Headless test: tools_ext/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path godot --script res://tests/gimmicks/lever_prompt_test.gd
# The lever shows the RT prompt "Move lever" (text cat 12 idx 33, prompt id 0xc0021) while a player stands in its use box in state 2.
extends SceneTree
var th := TestHarness.new(self)

class FakePlayer extends Node2D:
	var dead := false
	func body_rect() -> Rect2:
		return Rect2(position + Vector2(-4, -40), Vector2(8, 39))


func _init() -> void:
	var hit := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var so := StageObjects.new()
	so.begin_stage()   # no HUD / intro camera here: the gimmick stage-start hook fires at once
	root.add_child(so)
	so.setup(hit, "00_00", [])
	var lever: LeverSwitch = so.nodes_by_index[55]
	var p := FakePlayer.new()
	root.add_child(p)
	lever.players = [p]
	p.position = Vector2(100000, 100000)
	await physics_frame
	th.check("no prompt with nobody in the box", lever.prompt != null and not lever.prompt.visible)
	th.check("prompt text is 'Move lever'", lever.prompt.text == "Move lever", lever.prompt.text)
	p.position = lever.position + Vector2(0, -10)
	await physics_frame
	th.check("prompt shows with a player in the use box", lever.prompt.visible and lever._local_in_box(), str(lever.half_w))
	var l53: LeverSwitch = so.nodes_by_index[53]
	l53.players = [p]
	p.position = Vector2(l53.position.x, l53.position.y + 1)   # standing 1 px below the box bottom (stage 00_00: box y 224, feet 225)
	th.check("lever 53 sees a standing player (body centre in the box)", l53._local_in_box(), str(l53.use_rect()))
	l53.players = []
	p.position = lever.position + Vector2(0, -10)
	lever.usable = false
	await physics_frame
	th.check("prompt hidden once a one-shot lever is spent", not lever.prompt.visible)
	lever.usable = true
	lever.message()
	for i in 6: await physics_frame
	th.check("prompt hidden while the lever is thrown (state 3)", not lever.prompt.visible, str(lever.state))
	th.finish()
