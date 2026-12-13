# Headless test: godot --headless --path godot --script res://tests/characters/slope_slide_anim_test.gd --fixed-fps 60
# AT-P1-5 (characters/soma.md "Slope slide", FACTS): the slide Update picks the slope anim while the host floor angle obj+0x50 (0x824553f0) falls away in the facing
# direction by more than pi/8, else the flat slide anim. Soma 0x17 / 0x18 = OPD 22 / 23, Julius 0x18 / 0x1b = OPD 21 / 29, Yoko 0x18 / 0x1b = OPD 20 / 21, Maria 0x1b.
# Jonathan (and the others without a switch) always play the flat slide anim.
extends SceneTree
var th := TestHarness.new(self)
const FLOOR := 480
var world: Node2D

func _init() -> void:
	GameInput.setup()
	MenuInput.setup()
	world = Node2D.new()
	root.add_child(world)
	for cid in [CharacterRegistry.SOMA, CharacterRegistry.JULIUS, CharacterRegistry.YOKO, CharacterRegistry.MARIA, CharacterRegistry.JONATHAN]:
		await _run(cid)
	th.finish()

# Map: floor tiles on row 30 (y 480) with solid below; tile x 10 / 11 = slope cells for the 45 deg cases, a tall step at x 20 (tiles 20.. solid up to row 28).
func _stage() -> StageHit:
	var h := StageHit.new()
	h.w = 60; h.h = 40
	h.data.resize(h.w * h.h * 2)
	for tx in h.w:
		h.data[((FLOOR >> 4) * h.w + tx) * 2 + 1] = 3
		h.data[((FLOOR >> 4) * h.w + tx + h.w) * 2 + 1] = 3
	h.data[((FLOOR >> 4) * h.w + 10) * 2 + 1] = 0x41   # "\" floor slope: the surface falls to the right
	h.data[((FLOOR >> 4) * h.w + 11) * 2 + 1] = 0x45   # "/" floor slope: rises to the right
	for tx in range(20, 60):
		for ty in range(28, 30):
			h.data[(ty * h.w + tx) * 2 + 1] = 3
	return h

func _make(cid: int, stage: StageHit) -> Player:
	var kit := CharacterRegistry.kit(cid)
	var p := Player.new()
	p.def = kit.player_def()
	p.hit = stage
	p.use_script = true
	p.fx = 100.0; p.fy = FLOOR; p.on_ground = true
	p.position = Vector2(100, FLOOR)
	world.add_child(p)
	kit.build(p, null, SaveData.new())
	return p

func _anim(p: Player, pos: Vector2, facing: int) -> String:
	p.position = pos
	p.fx = pos.x; p.fy = pos.y
	p.facing = facing
	p.cur_anim = ""
	p._play_slide_anim()
	return String(p.spr.animation)

func _run(cid: int) -> void:
	var p := _make(cid, _stage())
	var d: CharacterDef = p.def
	var nm: String = d.key
	await physics_frame
	await physics_frame
	# The flat slide uses 0x18 when this character has no 0x17.
	p.facing = 1
	p.cur_anim = ""
	p._play_dll(0x17 if d.opd_of(0x17) >= 0 else 0x18)
	var flat := String(p.spr.animation)
	var has_switch: bool = Player.SLOPE_SLIDE_ANIM.has(nm)
	var slope := "a%03d" % d.opd_of(int(Player.SLOPE_SLIDE_ANIM[nm])) if has_switch else flat
	th.check_eq(nm + ": flat floor, right: flat anim", _anim(p, Vector2(100, FLOOR), 1), flat)
	th.check_eq(nm + ": flat floor, left: flat anim", _anim(p, Vector2(100, FLOOR), -1), flat)
	# "\" slope (tile x 10, 45 deg falling to the right): feet 12 px into the cell
	_place(p, Vector2(164, FLOOR + 12))
	th.check_eq(nm + ": floor angle -45 deg on the falling slope", snappedf(p.floor_angle(), 0.01), snappedf(-PI / 4.0, 0.01))
	th.check_eq(nm + ": falling slope, facing right (downhill): slope anim", _anim(p, Vector2(164, FLOOR + 12), 1), slope)
	th.check_eq(nm + ": falling slope, facing left (uphill): flat anim", _anim(p, Vector2(164, FLOOR + 12), -1), flat)
	# "/" slope (tile x 11): the floor rises to the right, so facing left is downhill
	th.check_eq(nm + ": rising slope, facing left (downhill): slope anim", _anim(p, Vector2(180, FLOOR + 12), -1), slope)
	th.check_eq(nm + ": rising slope, facing right (uphill): flat anim", _anim(p, Vector2(180, FLOOR + 12), 1), flat)
	# a step taller than 2 x width is no slope: angle 0
	var pa := _anim(p, Vector2(320, FLOOR - 1), -1)
	th.check_eq(nm + ": tall step: angle 0, flat anim", [p.floor_angle(), pa], [0.0, flat])
	if has_switch:
		th.check_eq(nm + ": slope anim differs from the flat one", slope != flat, true)

func _place(p: Player, pos: Vector2) -> bool:
	p.position = pos
	p.fx = pos.x; p.fy = pos.y
	return true
