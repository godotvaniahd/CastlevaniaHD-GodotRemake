# Headless test: godot --headless --path godot --script res://tests/characters/jonathan_held_whip_test.gd
# Roadmap M2/07 J2: Jonathan's held whip (state 0x2b, host effect 10, docs/JONATHAN.md 3): X kept down through a lash starts it, 14 links 4 px apart from the hand,
# direction pushes, limp after 1.87 s, 4 x 4 link boxes with power / 6 and the 0.4004 s re-hit, standing still, release rules.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var atk: JonathanAttack
var whip: BelmontHeldWhip
var guard: BelmontGuard
var dummy: Dummy

class Dummy extends Node2D:
	var hp := 100000.0
	var removed := false
	var got: Array = []
	var got_flags: Array = []
	func hurt_boxes() -> Array:
		return [Rect2(position + Vector2(-8, -48), Vector2(16, 48))]
	func receive_hit(power: float, flags := 0) -> float:
		got.append(power)
		got_flags.append(flags)
		return power

func _init() -> void:
	if not FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../assets/json/soulset_named.json")):
		ItemCatalog.json_dir = "C:/Users/V/Source/ReCastlevaniaHD/assets/json"
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
	p = Player.new()
	p.def = load("res://characters/jonathan/jonathan.tres")
	p.hit = h
	p.use_script = true
	p.fx = 320.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(320, FLOOR)
	root.add_child(p)
	dummy = Dummy.new()
	dummy.position = Vector2(700, FLOOR)
	root.add_child(dummy)
	atk = JonathanAttack.new()
	p.add_child(atk)
	atk.setup_jonathan(p, null, p.def, SaveData.new())
	atk.enemies = [dummy]
	p.attack = atk
	guard = BelmontGuard.new()
	p.add_child(guard)
	guard.setup(p, p.def)
	whip = BelmontHeldWhip.new()
	p.add_child(whip)
	whip.setup_whip(p, atk, guard)
	atk.held_whip = whip
	p.max_hp = 300.0
	p.hp = 300.0
	await physics_frame
	await physics_frame
	th.check_eq("skill chain: the whip is the player's skill", p.skill, whip)
	th.check_eq("idle: not held", [whip.active, whip.busy(), whip.pose()], [false, false, ""])

	# --- X released before the lash ends: no hold
	whip.script_x = true
	th.check_eq("lash accepted", atk.request(0), true)
	await _frames(10)
	whip.script_x = false
	await _frames(80)
	th.check_eq("X released during the lash: no held whip", [whip.active, atk.attacking], [false, false])

	# --- X kept down: the lash ends in the held whip (stand)
	whip.script_x = true
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	await _frames(15)
	th.check_eq("still lashing at tick ~15", [atk.attacking, whip.active], [true, false])
	await _frames(60)
	th.check_eq("lash over, X down: held whip, stand pose anim 0xbb", [atk.attacking, whip.active, whip.busy(), whip.pose()], [false, true, true, "a%03d" % p.def.opd_of(0xbb)])
	th.check_eq("14 links", whip.pos.size(), 14)
	var spaced := true
	for i in range(1, 14):
		spaced = spaced and is_equal_approx((whip.pos[i] as Vector2).distance_to(whip.pos[i - 1]), 4.0)
	th.check_eq("links 4 px apart from the hand anchor, rope starts out forward (MEASURED)", [spaced, whip.pos[0]], [true, Vector2.ZERO])
	th.check_eq("hand at (25, -37) from the feet", whip.hand(), Vector2(25, -37))
	th.check_eq("no attack accepted while held", atk.request(0), false)
	# --- stands still: walking / jumping do nothing
	p.script_in = Vector3(1, 1, 0)
	var x0 := p.position.x
	await _frames(12)
	th.check_eq("held whip stands still (no walk, no jump)", [p.position.x, p.position.y, p.on_ground], [x0, float(FLOOR), true])
	p.script_in = Vector3.ZERO

	# --- the rope hangs limp after 1.87 s
	await _frames(120)
	th.check_eq("limp: straight down", [whip.pos[13], whip.pos[1]], [Vector2(0, 52), Vector2(0, 4)])
	# --- direction push: a right press swings the lower links further than the upper ones
	whip.script_dirs = BelmontHeldWhip.BIT_RIGHT
	await _frames(1)
	await _frames(2)
	var x13: float = whip.pos[13].x
	var x3: float = whip.pos[3].x
	th.check_eq("right press: the tip swings right, further than link 3", x13 > x3 and x3 > 0.0, true)
	var ok := true
	for i in range(1, 14):
		ok = ok and absf((whip.pos[i] as Vector2).distance_to(whip.pos[i - 1]) - 4.0) < 0.01
	th.check_eq("rope keeps 4 px between links", ok, true)
	# a held (not new) direction does not push again
	var t_before := whip.timer
	await _frames(1)
	th.check_eq("held direction is not a new press", whip.timer > t_before, true)
	whip.script_dirs = 0
	await _frames(1)
	var before_left: float = whip.pos[13].x
	whip.script_dirs = BelmontHeldWhip.BIT_LEFT
	await _frames(8)
	th.check_eq("left press pulls the tip back left", whip.pos[13].x < before_left, true)
	whip.script_dirs = 0
	whip.script_dirs = BelmontHeldWhip.BIT_UP
	await _frames(1)
	th.check_eq("a press resets the swing timer", whip.timer < 0.05, true)
	whip.script_dirs = 0
	# --- limp: 1.87 s without a press lays the rope straight again
	await _frames(100)
	th.check_eq("1.6 s later: rope still moving", whip.timer < 1.87 and (whip.pos[13] as Vector2).x != 0.0, true)
	await _frames(20)
	th.check_eq("1.87 s without a press: limp, straight down", [whip.pos[13], whip.pos[1]], [Vector2(0, 52), Vector2(0, 4)])
	# Up press from limp (MEASURED): link i jumps up by min(8 x i, 48) px
	whip.script_dirs = BelmontHeldWhip.BIT_UP
	await _frames(1)
	th.check_eq("up press from limp: link 1 flung to y -4, folded tip at +4", [absf(whip.pos[1].y + 4.0) < 0.3, absf(whip.pos[13].y - 4.0) < 0.5], [true, true])
	whip.script_dirs = 0
	await _frames(140)

	# --- damage: link boxes 4 x 4, power / 6, re-hit 0.4004 s
	var bs := whip.link_boxes()
	th.check_eq("14 link boxes 4 x 4 at the hand", [bs.size(), bs[0], bs[13]], [14, Rect2(p.position + Vector2(25, -37) - Vector2(2, 2), Vector2(4, 4)), Rect2(p.position + Vector2(25, -37 + 52) - Vector2(2, 2), Vector2(4, 4))])
	dummy.position = Vector2(345, FLOOR)
	dummy.got.clear()
	atk.rehit_chain.clear()
	whip.done.clear()
	await _frames(1)
	th.check_eq("first frame: one hit with power / 6", [dummy.got.size(), is_equal_approx(dummy.got[0] if dummy.got.size() > 0 else 0.0, atk.power() / 6.0)], [1, true])
	await _frames(20)
	th.check_eq("no second hit before 0.4004 s", dummy.got.size(), 1)
	await _frames(8)
	th.check_eq("second hit after 0.4004 s (24 frames)", dummy.got.size(), 2)
	th.check_eq("link hit flags = 0x80000001 | element bits 0x40 | 0x80, never 0x20000", dummy.got_flags[0] if dummy.got_flags.size() > 0 else -1, 0x800000c1)
	th.check_eq("link power is not the lash power", atk.power() / 6.0 < atk.power(), true)
	dummy.position = Vector2(700, FLOOR)

	# --- release: back to idle on the floor
	whip.script_x = false
	await _frames(1)
	th.check_eq("X released: not held, idle", [whip.active, whip.pose(), p.on_ground], [false, "", true])
	th.check_eq("rope hidden", whip._layer.visible, false)

	# --- crouch hold: hand y -21, crouch anim 0xbc
	p.script_in = Vector3(0, 0, 1)
	p.down_input = true
	whip.script_dirs = 0
	await _frames(15)
	whip.script_x = true
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	await _frames(100)
	th.check_eq("crouch lash ends in a crouch hold", [whip.active, whip.pose(), whip.hand()], [true, "a%03d" % p.def.opd_of(0xbc), Vector2(25, -21)])
	whip.script_x = false
	p.script_in = Vector3.ZERO
	p.down_input = false
	await _frames(20)

	# --- air hold: floor lost -> air pose; landing keeps the hold unless down is held
	p.position = Vector2(320, FLOOR - 1)
	p.on_ground = true
	whip.script_x = true
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	await _frames(100)
	th.check_eq("stand hold again", [whip.active, whip.pose()], [true, "a%03d" % p.def.opd_of(0xbb)])
	p.on_ground = false
	p.air = Player.Air.FALL
	p.vel = Vector2.ZERO
	await _frames(2)
	th.check_eq("floor lost in the stand hold: air hold anim 0xbd", [whip.active, whip.pose()], [true, "a%03d" % p.def.opd_of(0xbd)])
	# the arrows still steer the flight in the air hold (V, Xenia 2026-10-26)
	var ax0 := p.position.x
	p.script_in = Vector3(1, 0, 0)
	await _frames(4)
	th.check_eq("air hold: right arrow steers the flight", p.position.x > ax0 + 1.0 and whip.active, true)
	p.script_in = Vector3.ZERO
	var n := 0
	while not p.on_ground and n < 200:
		await physics_frame
		n += 1
	await _frames(2)
	th.check_eq("landing: stationary, no leftover air drift", [p.air_mvx, p.vel.x], [0.0, 0.0])
	th.check_eq("landing without down: the hold goes on on the floor", [whip.active, p.on_ground, whip.pose()], [true, true, "a%03d" % p.def.opd_of(0xbb)])
	# release in the air -> fall
	p.on_ground = false
	p.air = Player.Air.FALL
	await _frames(2)
	whip.script_x = false
	await _frames(1)
	th.check_eq("X released in the air: fall", [whip.active, int(p.air)], [false, int(Player.Air.FALL)])
	n = 0
	while not p.on_ground and n < 200:
		await physics_frame
		n += 1
	# landing with down held leaves the state
	await _frames(30)
	whip.script_x = true
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	await _frames(100)
	p.on_ground = false
	p.air = Player.Air.FALL
	await _frames(2)
	p.script_in = Vector3(0, 0, 1)
	n = 0
	while not p.on_ground and n < 200:
		await physics_frame
		n += 1
	await _frames(2)
	th.check_eq("landing with down held: the hold ends", whip.active, false)
	p.script_in = Vector3.ZERO
	whip.script_x = false

	# --- hurt ends the hold
	await _frames(20)
	whip.script_x = true
	atk.cooldowns = [0.0, 0.0]
	atk.request(0)
	await _frames(100)
	th.check_eq("held again", whip.active, true)
	p.hurt_t = 0.2
	await _frames(1)
	th.check_eq("hurt: the hold ends", whip.active, false)
	# the rope pictures are mirrored about their link point: Richter's tip (wp74 frame 1, 8 px wide from -5) spans -3..5 facing left; Jonathan's own is symmetric
	var r := BelmontHeldWhip.new()
	p.add_child(r)
	atk.weapon_dir = "res://assets/fx/weapon/wp/wp74"
	r.setup_whip(p, atk, null)
	r._lay_rope(true)
	for face in [1, -1]:
		p.facing = face
		r._place_rope()
		var tip: Sprite2D = r._sprites[-1]
		var art_x := -5.0 if face > 0 else -3.0
		th.check("Richter's rope tip facing %d: its art starts at %d" % [face, art_x], tip.flip_h == (face < 0) and is_equal_approx(tip.offset.x, art_x), "%s" % tip.offset)
	th.finish()

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

