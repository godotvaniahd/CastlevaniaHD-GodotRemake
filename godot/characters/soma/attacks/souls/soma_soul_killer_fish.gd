# Soma's Killer Fish soul (DLC local 0x36; SO-B2-13, docs/attacks/soul/killer-fish.md): `dllshotPSkillerfsoul` in player mode. A torpedo (p_ub18 anim 0, speed 2.0, art faces
# left: x mirror, + y flip facing left) made at the cast point - 14 y. Water test at the CAST point (stage water tile, 0x823c2340): in water it fades in 0.5 s (alpha 2 t) then
# runs 269.73 px/s for life = clamp(1 + 0.125 rank, 1, 2) s, homing 0.15 rad per update on the nearest enemy within 300 px (the heading turns the short way); out of water it
# stays harmless (hit off) and only does the end arc. End (1 s fade, alpha 1 - t): cast in water -> speed x1.85 per update along the heading; out of water -> the heading
# turns 0.015 rad per update (+ facing right, - left), runs 269.73, a puff every 0.05 s (p_com00 anim 6, additive, at +-4) and SE 0x37. A tile / guard region while running -> end; pierces.
# Level 9 (rank > 7): afterimage trail from the run start, released 0.5 s into the end state. Flags 0x800000a2 (row), knock 0, re-hit 16 f.
# Rule 9: BREAKABLE NO (no hurt record). Water test (SO-G10): the host callback 0x823c2340 = the player's in-water Callable (sluice colliders + tile bit 0x08); the tile-only test is the fallback without a stage.
class_name SomaSoulKillerFish extends SomaDllShot
const FLAGS := 0x800000a2
const SPEED := 269.73
const TURN := 0.15
const END_TURN := 0.015
const RANGE := 300.0
const APPEAR := 0.5
const END_T := 1.0
const LAUNCH := 1.85
const PUFF_EVERY := 0.05
const SE_RUN := 0x70
const SE_PUFF := 0x37
var in_water := false
var heading := 0.0              # screen angle (y down)
var life := 1.0
var run_t := 0.0
var end_t := 0.0
var target: Node2D = null
var cast_pt := Vector2.ZERO
var water_at := Callable()      # (Vector2) -> bool; default = the stage water tile
var _puff_t := 0.0

func _init() -> void:
	box_mode = BoxMode.QUAD   # SO-G5: the DLL calls vt+0x17c once
	sheet = "res://assets/fx/skill/dlc_ub18"
	anim = 0
	anim_speed = 2.0

func _water(p: Vector2) -> bool:
	if water_at.is_valid():
		return bool(water_at.call(p))
	return stage_hit != null and stage_hit.is_water(int(p.x), int(p.y))

func _init_soul() -> void:
	life = clampf(1.0 + 0.125 * float(rank), 1.0, 2.0)
	heading = 0.0 if dir > 0 else PI
	flip_x = true
	flip_y = dir < 0
	rot = -heading
	alpha = 0.0
	box_on = false
	tag(FLAGS, 0.0)

func _placed() -> void:   # the water test is at the cast point, then y -= 14
	cast_pt = position
	position.y -= 14.0

func _on_solid() -> void:
	_stop()

func _stop() -> void:
	if state == 2:
		box_on = false
		state = 3
		end_t = 0.0

func _update(dt: float) -> void:
	var f := dt * 60.0
	if state == 2 and target == null:
		target = search_tick(position, RANGE)
	elif state != 2:
		target = null
		search_cancel()
	if target != null and (not is_instance_valid(target) or target.removed or target.hp <= 0.0):
		target = null
	match state:
		0:
			if cast_pt == Vector2.ZERO:
				cast_pt = position + Vector2(0, 14)
			in_water = _water(cast_pt)   # the water test is at the CAST point (before y -= 14)
			box_on = in_water
			state = 1
		1:
			alpha = minf(2.0 * t, 1.0)
			if t >= APPEAR:
				alpha = 1.0
				run_t = 0.0
				if not in_water:
					state = 3
					box_on = false
					end_t = 0.0
				else:
					Player.attack_se(self, SE_RUN, position)
					state = 2
					if rank > 7:
						trail_make(0.3, 1.0, 0.02)   # SO-G6: anim trail of part 0
		2:
			run_t += dt
			if run_t > life:
				_stop()
			elif not _water(position):
				_stop()
			else:
				if target != null:
					var want := (enemy_point(target) - position).angle()
					heading = turn_toward(heading, want, TURN * f)
				vel = Vector2.from_angle(heading) * SPEED
				rot = -heading
				trail_move()
		3:
			end_t += dt
			alpha = 1.0 - minf(end_t / END_T, 1.0)
			if end_t >= 0.5:
				trail_release()
			if in_water:
				vel = (vel * pow(LAUNCH, f)).limit_length(1.0e5)   # x1.85 per update as compiled (off screen within a few frames)
			else:
				heading += (END_TURN if dir > 0 else -END_TURN) * f
				vel = Vector2.from_angle(heading) * SPEED
				rot = -heading
				_puff_t += dt
				while _puff_t >= PUFF_EVERY:
					_puff_t -= PUFF_EVERY
					var jit := Vector2(randf_range(-4, 4), randf_range(-4, 4))
					if get_parent() != null:
						var fx := AttackFx.fx_sprite(get_parent(), 6, position + jit)   # record {type 1, kind 0, blend 1} of 0x84811dd0
						if fx != null:
							fx.material = FxSprite.spark_material(0)
					Player.attack_se(self, SE_PUFF, position)
			trail_move()
			if end_t >= END_T:
				remove()
