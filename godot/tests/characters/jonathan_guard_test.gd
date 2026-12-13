# Headless test: godot --headless --path godot --script res://tests/characters/jonathan_guard_test.gd
# Roadmap M2/07 J6: Jonathan's Guard on RB (docs/JONATHAN.md 6): ground / air guard anims, half damage (minimum 1), no flinch, standing still, release rules,
# and PlayerDamage with no guard unchanged.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var p: Player
var dmg: PlayerDamage
var guard: BelmontGuard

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
	p.fx = 480.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(480, FLOOR)
	root.add_child(p)
	guard = BelmontGuard.new()
	p.add_child(guard)
	guard.setup(p, p.def)
	dmg = PlayerDamage.new()
	dmg.player = p
	p.max_hp = 300.0
	p.hp = 300.0
	await physics_frame
	await physics_frame
	th.check_eq("skill is the guard", p.skill, guard)
	th.check_eq("idle: no guard, factor 0", [guard.guarding, guard.damage_factor(), guard.pose()], [false, 0.0, ""])
	# --- unguarded hit: full damage, flinch
	th.check_eq("unguarded hit lands", dmg.take_hit(20.0), true)
	th.check_eq("unguarded: 20 damage and a flinch", [p.hp, p.hurt_t > 0.0], [280.0, true])
	p.hurt_t = 0.0; dmg.post_inv = 0.0; p.hp = 300.0; dmg.hit_count = 0
	# --- RB pressed on the ground: ground guard, anim 0xea, factor 0.5
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	th.check_eq("RB press: guarding on the ground", [guard.guarding, guard.in_air, guard.damage_factor()], [true, false, 0.5])
	th.check_eq("ground guard anim 0xea", p.spr.animation, "a%03d" % p.def.opd_of(0xea))
	# --- stands still: walking / jumping input does nothing
	p.script_in = Vector3(1, 1, 0)
	var x0 := p.position.x
	for i in 12:
		await physics_frame
	th.check_eq("guard stands still (no walk, no jump)", [p.position.x, p.position.y, p.on_ground], [x0, float(FLOOR), true])
	p.script_in = Vector3.ZERO
	# --- no back-dash, no attack while guarding
	p.script_dash = true
	await physics_frame
	th.check_eq("no back-dash during the guard", p.dash_t < 0.0, true)
	p.script_dash = false
	# --- guarded hit: half damage, no hurt state
	th.check_eq("guarded hit lands", dmg.take_hit(20.0), true)
	th.check_eq("half damage (20 -> 10)", p.hp, 290.0)
	th.check_eq("no hurt state", [p.hurt_t, p.knock], [0.0, false])
	th.check_eq("still guarding after the hit", guard.guarding, true)
	dmg.post_inv = 0.0
	th.check_eq("minimum damage 1", [dmg.take_hit(1.0), p.hp], [true, 289.0])
	dmg.post_inv = 0.0
	# --- every ordinary hit type leaves him guarding; types 0xb / 0xc still throw him
	for t in range(1, 11):
		th.check_eq("hit type %d does not flinch" % t, guard.flinches(t), false)
	th.check_eq("hit types 0xb / 0xc flinch", [guard.flinches(0xb), guard.flinches(0xc)], [true, true])
	# --- a second shot can hit on the next frame, while contact keeps its own gap
	p.hp = 300.0
	dmg.hit_count = 0
	th.check_eq("guarded shot leaves no invincibility", [dmg.take_hit(20.0), dmg.post_inv], [true, 0.0])
	await physics_frame
	th.check_eq("another guarded shot deals half damage", [dmg.take_hit(20.0), p.hp], [true, 280.0])
	th.check_eq("guarded contact retains the gap", [dmg.take_hit(20.0, 0.0, false, 0x40000009, true), dmg.post_inv], [true, 1.5])
	th.check_eq("contact gap stops another immediate hit", dmg.take_hit(20.0), false)
	dmg.post_inv = 0.0
	# --- release: back to idle, full damage
	guard.script_held = false
	await physics_frame
	th.check_eq("release: not guarding, factor 0", [guard.guarding, guard.damage_factor()], [false, 0.0])
	p.hp = 300.0
	dmg.hit_count = 0
	dmg.take_hit(20.0)
	th.check_eq("after release the hit is full again", p.hp, 280.0)
	p.hurt_t = 0.0; dmg.post_inv = 0.0; p.hp = 300.0; dmg.hit_count = 0
	await physics_frame
	# --- air guard: anim 0xeb, vx 0, a rising jump stops rising (vy >= 0), gravity goes on
	p.on_ground = false
	p.fy = FLOOR - 120.0
	p.position.y = p.fy
	p.air = Player.Air.RISE
	p.vel.y = -200.0
	p.air_mvx = 150.0
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	th.check_eq("RB press in the air: air guard", [guard.guarding, guard.in_air], [true, true])
	th.check_eq("air guard anim 0xeb", p.spr.animation, "a%03d" % p.def.opd_of(0xeb))
	th.check_eq("air guard: no rise, no sideways speed", [p.vel.y >= 0.0, p.air_mvx], [true, 0.0])
	var y0 := p.position.y
	var x1 := p.position.x
	for i in 8:
		await physics_frame
	th.check_eq("air guard falls straight down", [p.position.y > y0, p.position.x], [true, x1])
	th.check_eq("air guard: guarded hit is half, no hop", [dmg.take_hit(20.0), p.hp, p.knock, p.hurt_t], [true, 290.0, false, 0.0])
	# --- landing while guarding -> ground guard, no landing lock
	var n := 0
	while not p.on_ground and n < 120:
		await physics_frame
		n += 1
	await physics_frame
	th.check_eq("landed: ground guard", [p.on_ground, guard.guarding, guard.in_air, p.land], [true, true, false, 0])
	th.check_eq("landed: guard anim 0xea again", p.spr.animation, "a%03d" % p.def.opd_of(0xea))
	guard.script_held = false
	await physics_frame
	th.check_eq("release on the floor: free again", [guard.guarding, p.on_ground], [false, true])
	# --- a guard in the air that is released falls
	p.on_ground = false
	p.fy = FLOOR - 120.0
	p.position.y = p.fy
	p.air = Player.Air.FALL
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	guard.script_held = false
	await physics_frame
	th.check_eq("air guard released: falls (air state fall)", [guard.guarding, p.air], [false, Player.Air.FALL])
	# --- can not start while a swing / the dive kick runs
	n = 0
	while not p.on_ground and n < 200:
		await physics_frame
		n += 1
	p.air = Player.Air.NONE
	p.on_ground = true
	p.fy = FLOOR
	p.position.y = FLOOR
	p.hurt_t = 0.2
	guard.script_press = true
	guard.script_held = true
	await physics_frame
	th.check_eq("no guard in the hurt state", guard.guarding, false)
	th.finish()

