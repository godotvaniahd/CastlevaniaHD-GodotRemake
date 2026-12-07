# Headless test: godot --headless --path godot/godot --script res://tests/net/warp_frame_online_test.gd
# The warp frame on two consoles (docs/roadmap/M5/35 MA-10, NETCODE.md 7): the warping player's own console runs the swirl; on the other console the copy JUMPS to
# the destination (no interpolation, no swirl sprite) and that console's frame stays idle. The 2 s gimmick state resync runs during both warps: it must not
# touch a sequence in progress. Script errors are counted through an engine Logger.
extends SceneTree
var th := TestHarness.new(self)
var port := 25160
const FRAME_X := 320
const DEST := Vector2(1300, TestLevel.FLOOR_Y)
const INDEX := 900   # a set.dat object index nothing else uses: the frame is addressable, so it is part of the gimmick digest as on a real stage

class Errors extends Logger:
	var n := 0
	func _log_error(_f: String, _file: String, _l: int, _c: String, _r: String, _en: bool, _t: int, _bt: Array[ScriptBacktrace]) -> void:
		n += 1
	func _log_message(_m: String, _e: bool) -> void:
		pass

var errs := Errors.new()

func _level(n: NetSession) -> TestLevel:
	var ps: Array = []
	for i in n.roster.size():
		var p := Player.new()
		p.def = CharacterRegistry.kit(int(n.roster[i][NetSession.R_CHAR])).player_def()
		ps.append(p)
	var lvl := TestLevel.new()
	n.get_parent().add_child(lvl)
	lvl.build(ps, false, n.local_slot)
	n.attach(ps, lvl.objs, lvl.session, [lvl.gold_chest, lvl.item_chest, lvl.boss_chest])
	return lvl

func _frame(lvl: TestLevel) -> GimmickWarpFrame:
	var o := {"index": INDEX, "params": [0, 0, int(DEST.x), int(DEST.y), 30]}
	var f := GimmickWarpFrame.add_to(lvl.objs, o)
	lvl.objs._index(o, f)
	f.message_point(Vector2(FRAME_X, TestLevel.FLOOR_Y))
	f.message(false)   # side 0: this frame is the active one
	return f

# The player of slot `who` warps on its own console; the other console watches its copy.
func _warp(t: Array, lv: Array, frames: Array, who: int) -> void:
	var tag := "client" if who == 1 else "host"
	var other := 1 - who
	var mine: GimmickWarpFrame = frames[who]
	var theirs: GimmickWarpFrame = frames[other]
	var me: Player = lv[who].session.players[who]
	var copy: Player = lv[other].session.players[who]
	me.position = Vector2(FRAME_X, TestLevel.FLOOR_Y)
	me.fx = me.position.x
	me.fy = me.position.y
	await th.wait_until(func(): return absf(copy.position.x - FRAME_X) < 4.0, 300, "the copy stands at the frame (%s)" % tag)
	var resynced: int = t[1].gim_resynced
	var warps := mine.warps
	var press := [false]
	mine.use_pressed = func(): return press[0]
	theirs.use_pressed = func(): return false
	await th.wait_until(func(): return mine.prompt.visible and mine.prompt.can_confirm(), 300, "%s: painting prompt" % tag)
	press[0] = true
	await th.wait_until(func(): return mine.busy, 60, "%s: the frame takes the player" % tag)
	press[0] = false
	var xs: Array = [copy.position.x]
	var seen := {"swirl_here": false, "swirl_there": false, "copy_hidden": false, "theirs_ran": false}   # a lambda captures plain locals by value
	var done := await th.wait_for(func():
		xs.append(copy.position.x)
		seen.swirl_here = seen.swirl_here or mine.swallowed != null
		seen.swirl_there = seen.swirl_there or theirs.swallowed != null or theirs.fly_draw.visible
		seen.copy_hidden = seen.copy_hidden or not copy.visible
		seen.theirs_ran = seen.theirs_ran or theirs.busy or theirs.state != 1
		return mine.warps == warps + 1 and mine.state == 1 and absf(copy.position.x - DEST.x) < 4.0, 900)
	th.check("%s warps: the sequence finishes on its console" % tag, done, str([mine.warps, mine.state, mine.busy, me.position, copy.position]))
	th.check("%s warps: its own console drew the swirl, the player is out and free" % tag, seen.swirl_here and me.position == DEST and me.visible and me.held_by == null and not me.use_script, str([seen.swirl_here, me.position, me.visible, me.held_by, me.use_script]))
	var between := xs.filter(func(x): return x > FRAME_X + 40.0 and x < DEST.x - 40.0)
	th.check("%s warps: the copy jumps (%d px > SNAP_DIST, never in between)" % [tag, int(DEST.x - FRAME_X)], DEST.x - FRAME_X > NetSession.SNAP_DIST and between.is_empty() and absf(copy.position.x - DEST.x) < 4.0, str(between.slice(0, 5)))
	th.check("%s warps: no swirl on the other console, its frame stays idle, the copy stays drawn" % tag, not seen.swirl_there and not seen.theirs_ran and not seen.copy_hidden, str(seen))
	th.check_eq("%s warps: no state resync of the frame during or after it" % tag, t[1].gim_resynced - resynced, 0)
	th.check_eq("%s warps: no script error" % tag, errs.n, 0)

func _init() -> void:
	await th.setup()
	var t := [th.net_node("H"), th.net_node("C")]
	t[0].char_id = 1
	t[1].char_id = 2
	t[0].host_lobby({"max": 2, "hard": false, "chapter": 1}, port)
	t[1].join_lobby("127.0.0.1", port)
	await th.wait_until(func(): return t[0].roster.size() == 2 and t[1].in_team)
	t[0].finalize()
	await th.wait_until(func(): return t.all(func(x): return x.state == NetSession.State.FINALIZED))
	for x in t:
		x.set_ready(true)
	await th.wait_until(func(): return t[0].all_ready())
	t[0].try_start()
	await th.wait_until(func(): return t.all(func(x): return x.started))
	var lv := [_level(t[0]), _level(t[1])]
	var frames := [_frame(lv[0]), _frame(lv[1])]
	await th.wait_seconds(2.5)   # the first state digest has passed: both consoles agree
	OS.add_logger(errs)
	await _warp(t, lv, frames, 1)
	await th.wait_seconds(2.5)
	await _warp(t, lv, frames, 0)
	await th.wait_seconds(2.5)
	th.check_eq("the lamp's side still heals: only `active` differs -> the host's value arrives", await _heal(frames), true)
	await _mirror(t, lv)
	OS.remove_logger(errs)
	for n in t:
		n.shutdown()
	th.finish()

func _heal(frames: Array) -> bool:
	frames[1].active = false
	return await th.wait_for(func(): return frames[1].active, 360)

# The warp mirror has the same per-console sequence: a resync in the middle of it must not reach it either.
func _mirror(t: Array, lv: Array) -> void:
	var o := {"index": INDEX + 1, "x": 700, "y": TestLevel.FLOOR_Y, "params": [1000, TestLevel.FLOOR_Y, 1]}
	var ms: Array = []
	for l in lv:
		var m := GimmickWarpMirror.add_to(l.objs, o)
		l.objs._index(o, m)
		m.use_pressed = func(): return false
		ms.append(m)
	await th.wait_seconds(2.5)
	var me: Player = lv[1].session.players[1]
	var resynced: int = t[1].gim_resynced
	me.possessed_by = ms[1]   # the state the mirror's own press leaves: possessed, walking to the entrance (state 4)
	ms[1].player = me
	ms[1].chosen = 0
	ms[1].state = 4
	await th.wait_until(func(): return ms[1].warps == 1 and ms[1].state == 2, 900, "the client's mirror warp finishes")
	th.check("mirror: the client's warp runs to its end and frees the player", ms[1].warps == 1 and me.possessed_by == null, str([ms[1].warps, ms[1].state, me.possessed_by]))
	await th.wait_seconds(2.5)
	th.check_eq("mirror: the host's mirror stayed idle, nothing was resynced, no script error", [ms[0].warps, ms[0].state, t[1].gim_resynced - resynced, errs.n], [0, 2, 0, 0])
