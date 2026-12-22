## Run with --headless --fixed-fps 60 --script res://tests/stage/roster_smoke_test.gd.
## Exercise live stage physics and teardown for every registered kit.
extends SceneTree

const STAGES := ["00_00", "00_01", "00_02"]

## Godot normally continues after a script error in a node callback.
class ScriptErrors extends Logger:
	var failed: bool = false

	func _log_error(_function: String, _file: String, _line: int, _code: String,
			_reason: String, _notify: bool, kind: int, _trace: Array[ScriptBacktrace]) -> void:
		if kind == Logger.ERROR_TYPE_SCRIPT:
			failed = true


func _init() -> void:
	var errors: ScriptErrors = ScriptErrors.new()
	OS.add_logger(errors)
	var scene: PackedScene = load("res://main/main.tscn")
	for stage: String in STAGES:
		for id: int in CharacterRegistry.KITS:
			print("Smoke ", stage, " character ", id)
			var ok: bool = await _exercise(scene, stage, id)
			if not ok or errors.failed:
				OS.remove_logger(errors)
				printerr("FAIL ", stage, " character ", id)
				quit(1)
				return
	OS.remove_logger(errors)
	print("PASS ", STAGES.size() * CharacterRegistry.KITS.size(), " stage/character pairs")
	quit()


## Use a fresh in-memory save so the user's selected character and gear stay untouched.
func _exercise(scene: PackedScene, stage: String, id: int) -> bool:
	SaveData.set_current(SaveData.new_game())
	SaveData._booted = true
	SaveData.sel_char = id
	var main: Node = scene.instantiate()
	main.stage_id = stage
	root.add_child(main)
	await physics_frame
	var player: Player = main.player
	var ok: bool = main.stage_id == stage and is_instance_valid(player) and player.def != null and player.def.char_id == id
	if ok:
		player.use_script = true
		player.script_in = Vector3.RIGHT
		for tick: int in 300:
			if tick == 60:
				player.script_in = Vector3.ZERO
				player.attack.request(0)
			await physics_frame
		ok = is_instance_valid(player) and player.is_inside_tree()
	main.queue_free()
	await physics_frame
	return ok
