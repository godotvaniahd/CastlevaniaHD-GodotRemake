## Julius's weapon swing: the Belmont whip lash (BelmontWhip) with dllJulius's data (JULIUS.md 2): the stroke pick vt+0x414 (0x832e1470) chooses one of
## the nine wpa9 anims by posture and held direction (stand: forward / up / up-forward, crouch, air: forward / up / up-forward / down-forward / down), each
## with its own body anim; stand and crouch lashes have the recoveries 0xbf / 0xc0, air lashes none. RB is a second lash button (host 0x82450860, ability
## bit 0x200: buttons X, Y, RB); only an RB lash can latch onto a magnet (0x832e1748 needs button 8): the host weapon update (0x824527f0) looks for the magnet
## point nearest to each weapon box centre and grabs it when the point lies inside that box; the lash state then changes to the swing 0x28 (JuliusSwing).
class_name JuliusAttack extends BelmontWhip

## Weapon anim (= vt+0x414 value) -> body anim (DLL id): 0 stand, 1 crouch, 2 air, 3 stand up, 4 stand up-forward, 5 air up, 6 air up-forward,
## 7 air down-forward, 8 air down (0x17 Enter 0x832e17d8, 0x18 Enter 0x832e1a08, 0x19 Enter 0x832e1c88).
const STROKE_ANIM := [0xbb, 0xbc, 0xbd, 0xc1, 0xc2, 0xc3, 0xc4, 0x4b, 0x4c]
## Host button ids of the weapon attack (bit numbers of the pressed word): X 5, RB 8.
const BUTTON_X := 5
const BUTTON_RB := 8

## Button that started the running lash (obj+0x148).
var button := BUTTON_X
## The magnet swing (state 0x28 / 0x29); null in tests without it.
var swing: JuliusSwing = null
## Magnet point found by the weapon this frame (obj+0x214..0x21c), null = none (reset every weapon frame by the host).
var magnet = null
## Tests: RB pressed this frame.
var script_rb := false

func _init() -> void:
	start_whip = 174
	stand_anim = 0xbb
	crouch_anim = 0xbc
	air_rise_anim = 0xbd
	air_fall_anim = 0xbd
	stand_recovery = 0xbf
	crouch_recovery = 0xc0
	crouch_offset_y = 0.0   # wpa9 has its own crouch anim (syagami), drawn low already (INFERRED: no extra weapon offset, the offset function was not traced)
	diagonal = true
	weapon_pivot = false    # wpa9 frames are origin-relative (pivot 0), like Jonathan's wp75

## vt+0x414 for item type 0x11 (0x832e1470). Posture 0: up -> 3, up + a side -> 4, else 0; posture 1 -> 1; posture 2 / 3: up -> 5, up + side -> 6,
## down + side -> 7, down -> 8, else 2. A side alone (or nothing) is the forward lash of the stance.
func stroke_for(a: Vector2) -> int:
	if not is_whip():
		return 0
	var pst := posture()
	if pst == 0:
		if a.y < 0.0:
			return 3 if a.x == 0.0 else 4
		return 0
	if pst == 1:
		return 1
	if a.y == 0.0:
		return 2
	if a.x == 0.0:
		return 5 if a.y < 0.0 else 8
	return 6 if a.y < 0.0 else 7

func _on_swing_start() -> void:
	x_kept = true
	magnet = null
	if sf != null:
		stroke = stroke_for(aim())
		var names := sf.get_animation_names()
		anim = names[stroke] if stroke < names.size() else names[0]
		var aid: int = STROKE_ANIM[stroke]
		body_ids[2 if air else (1 if crouch else 0)] = _opd(aid)
		body_ticks = _measure_body()
		_show()

func body_names() -> Array:   # every lash and recovery anim: they play once
	var out := []
	for i in STROKE_ANIM + [stand_recovery, crouch_recovery]:
		if def != null and def.opd_of(i) >= 0:
			out.append("a%03d" % _opd(i))
	return out

## GetLandAttackAnime (0x832e1650): the air lash 0xbd lands as 0xbb, 0xc3 as 0xc1, 0xc4 as 0xc2; the down lashes 0x4b / 0x4c give 0 = no conversion.
const LAND_ANIM := {0xbd: 0xbb, 0xc3: 0xc1, 0xc4: 0xc2}

func land_anim_for(anim_id: int) -> int:
	return LAND_ANIM.get(anim_id, 0)

## Landing helper 0x830abc10: a lash with no conversion (the down lashes) is cut like any other landing; a converted one carries on as the stand lash.
func _landing_cuts_swing() -> bool:
	return land_anim_for(STROKE_ANIM[stroke]) == 0 or super._landing_cuts_swing()

func _land_as_stand_swing() -> void:
	super._land_as_stand_swing()
	body_ids[0] = _opd(land_anim_for(STROKE_ANIM[stroke]))

func _rb_pressed() -> bool:
	if "use_script" in player and player.use_script:
		var r := script_rb
		script_rb = false
		return r
	return InputMap.has_action("guardian") and GameInput.just("guardian")

func _physics_process(dt: float) -> void:
	# 0x82450860 with ability 0x200: the buttons are read X, Y, RB and the last one that is pressed wins; RB fires the X hand (kind 0).
	var rb := _rb_pressed()
	var x_or_y := InputMap.has_action("attack") and GameInput.just("attack") or (InputMap.has_action("attack2") and GameInput.just("attack2"))
	if rb and not attacking and request(0):
		button = BUTTON_RB
	elif x_or_y and not attacking:
		button = BUTTON_X
	super._physics_process(dt)
	if attacking:
		_find_magnet()
		if magnet != null and button == BUTTON_RB and kind == 0 and swing != null:
			var m: Vector2 = magnet
			cancel()
			swing.begin(m)

## Host 0x824527f0 (weapon object update, only with ability 0x200 and a local player): for each box of the current weapon frame, the magnet point nearest
## to the box centre (0x823c3440 over the room's 0x40000000 colliders) is taken when it lies inside the box.
func _find_magnet() -> void:
	magnet = null
	var pts := magnet_points()
	if pts.is_empty():
		return
	for b: Rect2 in boxes():
		var c := b.get_center()
		var best = GimmickMagnetHook.nearest(pts, c)   # 0x823c3440: nearest of the room, no cap; then the box test
		if best != null and b.grow(0.001).has_point(best):
			magnet = best
			return

## World points of every magnet hook in the stage (gimmick magnetHook, group "magnet_hooks").
func magnet_points() -> Array:
	var out := []
	if player == null or not player.is_inside_tree():
		return out
	var room := -1   # room-scoped like the other users (magnetHook.md): only a player in the hook object's room finds its anchors
	if "hit" in player and player.hit != null:
		room = player.hit.room_px(player.body_rect().get_center())
	return GimmickMagnetHook.query(player.get_tree(), room)
