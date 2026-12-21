# Headless test: godot --headless --path godot --script res://tests/survival/survival_cast_pvp_test.gd
# Survival PvP (roadmap M5/28): the attacks with their own hit walk reach the other players through the same generic path as the weapon swing, the PvpTarget in
# StageObjects.all_enemies(): a spell / cast-object shot (CharacterSpells shot loop, which also feeds the homing shots' target lists), a cast weapon object
# (WeaponCasts -> CharacterAttack.hit_targets) and a thrown object. Never the shooter's own body (a console has no target for its own player), nothing outside
# Survival. DLL shots: every DllShot* class of the port is enemy-owned (the player-soul roles are "not built"), so none exists to hit a player.
extends SceneTree
var th := TestHarness.new(self)

class FakePlayer extends Node2D:   # a remote copy: body box + dead flag
	var dead := false
	func body_rect() -> Rect2:
		return Rect2(position + Vector2(-10, -40), Vector2(20, 40))

class FakeShot extends Node2D:     # a spell / cast-object shot with a box at `box`
	var power := 25.0
	var dead := false
	var box := Rect2()
	var hit_count := 0
	func hit_rects() -> Array:
		return [box]
	func on_hit(_e) -> void:
		hit_count += 1

var sent: Array = []

func _rig(copy_at: Vector2) -> Dictionary:
	var objs := StageObjects.new()
	var copy := FakePlayer.new()
	copy.position = copy_at
	root.add_child(copy)
	var t := PvpTarget.create(copy, 1, func(slot: int, power: float, fl: int, sx: float) -> void: sent.append([slot, power, fl, sx]))
	root.add_child(t)
	t.position = copy_at
	objs.pvp_targets = [t]
	var sp := CharacterSpells.new()
	root.add_child(sp)
	sp.stage = objs
	sp.set_physics_process(false)
	return {"objs": objs, "copy": copy, "t": t, "sp": sp}

func _init() -> void:
	await th.setup()
	# ---- Survival: a spell shot overlapping another player's body is reported to the net (PVP_HIT) with its power and the shot's flags
	StageSession.play_mode = StageSession.MODE_SURVIVAL
	var r := _rig(Vector2(100, 100))
	var sp: CharacterSpells = r.sp
	th.check("the cast host's target list holds the other player's target", sp._targets().any(func(e): return e is PvpTarget))
	var shot := FakeShot.new()
	shot.box = (r.copy as FakePlayer).body_rect()
	shot.set_meta("hit_flags", 0x80000009)
	shot.set_meta("rehit_time", 0.5)
	root.add_child(shot)
	sp.shots.append(shot)
	sp._physics_process(1.0 / 60.0)
	th.check("a cast-object shot on another player's body sends the PvP hit", sent.size() == 1 and sent[0][0] == 1 and is_equal_approx(float(sent[0][1]), 25.0), str(sent))
	th.check("... with the shot's flags (player-owned attack bit)", sent.size() == 1 and (int(sent[0][2]) & 0x80000000) != 0, str(sent))
	th.check("the shot's own hit response ran (on_hit)", shot.hit_count == 1)
	# the same target is not hit again inside the re-hit time
	sp._physics_process(1.0 / 60.0)
	th.check("re-hit list: no second report inside the re-hit time", sent.size() == 1, str(sent.size()))
	# ---- a shot away from the body does nothing
	sent.clear()
	var far := FakeShot.new()
	far.box = Rect2(400, 400, 10, 10)
	root.add_child(far)
	sp.shots = [far]
	sp.rehit.clear()
	sp._physics_process(1.0 / 60.0)
	th.check("a shot away from every body reports nothing", sent.is_empty())
	# ---- a dead (down) player is not a target
	(r.copy as FakePlayer).dead = true
	var late := FakeShot.new()
	late.box = (r.copy as FakePlayer).body_rect()
	root.add_child(late)
	sp.shots = [late]
	sp.rehit.clear()
	sp._physics_process(1.0 / 60.0)
	th.check("a down player is not hit by a shot", sent.is_empty())
	(r.copy as FakePlayer).dead = false
	# ---- own shots never hit the owner: a console has no target for its own player, the list holds the other copies only
	var own_slot_targets: Array = (r.objs as StageObjects).all_enemies().filter(func(e): return e is PvpTarget and e.slot == 0)
	th.check("no PvP target stands for the shooter's own player (slot 0)", own_slot_targets.is_empty())
	# ---- a cast weapon object / thrown object: the shared walk (CharacterAttack.hit_targets)
	sent.clear()
	var atk := CharacterAttack.new()
	root.add_child(atk)
	atk.stage = r.objs
	atk.player = r.copy   # knock_vec reads the owner's facing
	atk.set_physics_process(false)
	var touched := atk.hit_targets([(r.copy as FakePlayer).body_rect()], {}, 40.0, 0x80000009, {}, 0.5)
	th.check("a weapon cast / thrown object box on another player's body sends the PvP hit", touched and sent.size() == 1 and is_equal_approx(float(sent[0][1]), 40.0), str(sent))
	# ---- not Survival: no targets at all (the list is not offered)
	for mode in [StageSession.MODE_SOLO, StageSession.MODE_COOP]:
		StageSession.play_mode = mode
		sent.clear()
		sp.shots = [late]
		(r.copy as FakePlayer).dead = false
		late.box = (r.copy as FakePlayer).body_rect()
		sp.rehit.clear()
		sp._physics_process(1.0 / 60.0)
		var t2 := atk.hit_targets([(r.copy as FakePlayer).body_rect()], {}, 40.0, 0x80000009, {}, 0.5)
		th.check("play mode %d: spell shot and weapon walk do not see players" % mode, sent.is_empty() and not t2 and not sp._targets().any(func(e): return e is PvpTarget))
	StageSession.play_mode = StageSession.MODE_SOLO
	sp.stage = null
	atk.stage = null
	r.objs.free()
	atk.spr.free()   # this fixture never loads a weapon
	var sprite := weakref(r.t.spr) as WeakRef
	r.t.free()
	th.check("PvP target frees its inherited sprite", sprite.get_ref() == null)
	th.finish()
