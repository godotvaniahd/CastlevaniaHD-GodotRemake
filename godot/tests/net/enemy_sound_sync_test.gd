# Headless test: godot --headless --path godot --script res://tests/net/enemy_sound_sync_test.gd
# Enemy sounds online. The original runs ordinary enemies on every console (NETCODE.md 4), so everybody hears them. Here the host runs them all: what an enemy
# plays in its think or on a hit, and what its shots play, must reach the guests once, at the same place, and nothing that a guest already plays by itself may
# sound twice. Both consoles share this process and SePlayer; NetSession.enemy_heard lists what the guest played from the host's messages.
extends SceneTree
var th := TestHarness.new(self)
const PORT := 25540
var t: Array = []
var ld: Array = []

## An enemy whose think, hit and shot play one cue each.
class Loud extends EnemyBase:
	var say := ""
	func _think(_dt: float) -> void:
		if say != "":
			SePlayer.play_cue(say, position)
			say = ""
	func _on_hit_alive() -> void:
		SePlayer.play(0x41, position)

func _heard(cue: String) -> int:
	return t[1].enemy_heard.filter(func(e): return e[0] == cue).size()

func _init() -> void:
	await th.setup()
	t = [th.net_node("H"), th.net_node("C")]
	t[0].char_id = CharacterRegistry.SOMA
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 2}, PORT)
	t[1].char_id = CharacterRegistry.ALUCARD
	t[1].join_lobby("127.0.0.1", PORT)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	for n in t:
		var specs := []
		for r in n.roster:
			specs.append({"char": int(r[NetSession.R_CHAR]), "color": 0})
		seed(n.start_seed)
		var l := StageLoader.new()
		l.build(n.get_parent(), "00_01", specs, n.local_slot)
		n.attach(l.players, l.objs, l.session, l.chests())
		ld.append(l)
	for e in ld[0].objs.all_enemies():
		e.process_mode = Node.PROCESS_MODE_DISABLED
	await th.step(30)
	var copy: Player = ld[0].players[1]
	var near := copy.position + Vector2(60, 0)
	var level: Node = ld[0].objs

	var loud := Loud.new()
	loud.position = near
	loud.active = true
	loud.hp = 100.0
	loud.max_hp = 100.0
	level.add_child(loud)
	await th.step(4)
	t[1].enemy_heard.clear()
	loud.say = "SE_EN_SKELTON_NAGE"
	th.check("a cue of the think reaches the guest", await th.wait_for(func(): return _heard("SE_EN_SKELTON_NAGE") == 1, 60), str(t[1].enemy_heard))
	th.check("... at the enemy's place", not t[1].enemy_heard.is_empty() and t[1].enemy_heard[0][1].distance_to(near) < 1.0, str(t[1].enemy_heard))
	loud._hit_alive_scoped()
	th.check("a cue of a hit reaches the guest", await th.wait_for(func(): return _heard(SePlayer.cue(0x41)) == 1, 60))
	loud.position = near + Vector2(4000, 0)
	loud.say = "SE_EN_SOCCERBOY_BOUND"
	await th.wait_seconds(0.3)
	th.check_eq("one out of the guest's reach is not sent", _heard("SE_EN_SOCCERBOY_BOUND"), 0)

	# A shot runs outside its owner's think
	var bone := EnemyBone.new()
	bone.position = near
	level.add_child(bone)
	bone.set_physics_process(false)
	await th.step(6)
	t[1].enemy_heard.clear()
	SePlayer.enemy_play_cue(bone, "SE_EN_SOCCERBOY_BOUND", bone.position)
	th.check("a shot's own cue reaches the guest", await th.wait_for(func(): return _heard("SE_EN_SOCCERBOY_BOUND") == 1, 60))
	# ... but not one that every console plays for itself
	t[1].enemy_heard.clear()
	bone.set_meta(AttackReplay.COPY, true)
	SePlayer.enemy_play_cue(bone, "SE_EN_SOCCERBOY_BOUND", bone.position)
	var dome := DraculaMegiddo.new()
	dome.boss = copy
	SePlayer.enemy_play_cue(dome, "SE_EN_SOCCERBOY_BOUND", bone.position)
	dome.free()
	await th.wait_seconds(0.3)
	th.check_eq("a replayed attack's and a union's cues are not sent", _heard("SE_EN_SOCCERBOY_BOUND"), 0)

	# The guest plays the same cue by itself (a shot it builds, a death it replays): only once, whichever is first
	SePlayer.recent.clear()
	SePlayer.play_cue("SE_EN_SKELTON_OUT", near)   # outside any think: the guest's own
	loud.position = near
	loud.say = "SE_EN_SKELTON_OUT"
	await th.wait_seconds(0.12)
	th.check_eq("own cue first: the host's is dropped", _heard("SE_EN_SKELTON_OUT"), 0)
	await th.wait_seconds(0.4)
	loud.say = "SE_EN_SKELTON_OUT"
	await th.wait_for(func(): return _heard("SE_EN_SKELTON_OUT") == 1, 60)
	var n0 := SePlayer.played.count("SE_EN_SKELTON_OUT")
	SePlayer.play_cue("SE_EN_SKELTON_OUT", near)
	th.check_eq("the host's first: the own one is dropped", SePlayer.played.count("SE_EN_SKELTON_OUT"), n0)

	# A loop lives as long as its owner
	var beam := Node2D.new()
	beam.position = near
	level.add_child(beam)
	SePlayer.enemy_loop_cue(beam, "SE_GM_HIBASIRA_FIRE", near)
	th.check("a loop starts on the guest", await th.wait_for(func(): return t[1].enemy_loops.size() == 1, 60))
	beam.queue_free()
	th.check("... and stops when its owner is gone", await th.wait_for(func(): return t[1].enemy_loops.is_empty(), 60))
	for n in t:
		n.shutdown()
	loud.position = near
	loud.say = "SE_EN_SKELTON_NAGE"
	await th.step(6)
	th.check("after the session nothing is relayed", not SePlayer.relay.is_valid())
	th.finish()
