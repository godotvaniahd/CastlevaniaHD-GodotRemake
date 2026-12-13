# Headless test: godot --headless --path godot --script res://tests/stage/room_scope_test.gd
# Room scope of the box search 0x823c4e00 (docs/stages/00_00.md fix 5): a query in room q sees the regions of room q, q's .hit2 list and room 0.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	var h := StageHit.new()
	h.w = 40
	h.h = 4
	h.data.resize(40 * 4 * 2)
	for y in 4:
		for x in 40:
			h.data[(y * 40 + x) * 2] = 1 if x < 10 else (2 if x < 20 else (3 if x < 30 else 0))
	th.check("no list data: everything in scope", h.scope_sees(1, 3) and h.scope_sees_px(Vector2(8, 8), Vector2(400, 8)))
	h.hit2 = {1: [2], 2: [3], 3: [2]}   # 2 lists 3 but 1 / 3 do not touch; 1 -> 2 is one-way
	th.check("hit_rooms(1) = own room + list + room 0", h.hit_rooms(1) == [1, 2, 0], str(h.hit_rooms(1)))
	th.check("touching rooms see each other (1 -> 2, 3 -> 2)", h.scope_sees(1, 2) and h.scope_sees(3, 2))
	th.check("non-touching rooms do not (1 -> 3, 3 -> 1)", not h.scope_sees(1, 3) and not h.scope_sees(3, 1))
	th.check("one-way pair: 2 lists 3 but 2 does not list 1", h.scope_sees(2, 3) and not h.scope_sees(2, 1))
	th.check("room 0 boxes are seen from everywhere (stage-wide)", h.scope_sees(1, 0) and h.scope_sees(2, 0) and h.scope_sees(3, 0))
	th.check("a query in room 0 only sees room 0 regions", h.scope_sees(0, 0) and not h.scope_sees(0, 1))
	th.check("own room always in scope", h.scope_sees(1, 1) and h.scope_sees(3, 3))
	th.check("from pixels: (8, 8) room 1 vs (170, 8) room 2 yes, vs (330, 8) room 3 no, vs (500, 8) room 0 yes", h.scope_sees_px(Vector2(8, 8), Vector2(170, 8)) and not h.scope_sees_px(Vector2(8, 8), Vector2(330, 8)) and h.scope_sees_px(Vector2(8, 8), Vector2(500, 8)))
	# the player attack walk
	var so := StageObjects.new()
	so.hit = h
	var ca := CharacterAttack.new()
	ca.stage = so
	th.check("CharacterAttack.in_room_scope follows the hit map", ca.in_room_scope(Vector2(8, 8), Vector2(170, 8)) and not ca.in_room_scope(Vector2(8, 8), Vector2(330, 8)) and ca.in_room_scope(Vector2(8, 8), Vector2(500, 8)))
	var ca2 := CharacterAttack.new()
	th.check("no stage: in scope", ca2.in_room_scope(Vector2.ZERO, Vector2(1e5, 1e5)))
	# the enemy-attack-vs-player walk (PS3-stages-2): the player's query room is the room at its feet
	var pd := PlayerDamage.new()
	pd.stage = so
	var pl := Player.new()
	pl.position = Vector2(8, 40)
	pd.player = pl
	th.check("PlayerDamage._in_scope: enemy in a touching room yes, non-touching no, room 0 yes", pd._in_scope(Vector2(170, 8)) and not pd._in_scope(Vector2(330, 8)) and pd._in_scope(Vector2(500, 8)))
	var pd2 := PlayerDamage.new()
	th.check("PlayerDamage._in_scope without a stage: in scope", pd2._in_scope(Vector2(1e5, 1e5)))
	_player_query_feet()
	_player_attack_one_way()
	# the real lists (hit2bin.mjs writes <stage>_rooms.json)
	var r := StageHit.load_bin("res://assets/stage00/stage00_00_hit.bin")
	var sym := true
	for a in r.hit2:
		for b in r.hit2[a]:
			sym = sym and int(a) in r.hit_rooms(int(b))
	th.check("00_00: 50 room lists loaded, symmetric (every listed room lists back)", r.hit2.size() == 50 and sym, str(r.hit2.size()))
	var any_room := -1
	for k in r.hit2:
		if not r.hit2[k].is_empty():
			any_room = k
			break
	th.check("00_00: a room sees its neighbours, not a far room", any_room > 0 and r.scope_sees(any_room, int(r.hit2[any_room][0])) and not r.scope_sees(any_room, 49 if any_room != 49 and not (49 in r.hit2[any_room]) else 48))
	th.finish()

class FakeEnemy extends EnemyBase:
	var box := Rect2()
	func boxes() -> Array:
		return [box]

# rooms in columns of 160 px: 1 (0..159), 2 (160..319), 3 (320..479), 0 beyond; rows 4 x 16 px
func _map() -> StageHit:
	var h := StageHit.new()
	h.w = 40
	h.h = 4
	h.data.resize(40 * 4 * 2)
	for y in 4:
		for x in 40:
			h.data[(y * 40 + x) * 2] = 1 if x < 10 else (2 if x < 20 else (3 if x < 30 else 0))
	return h

func _enemy(box: Rect2, pos: Vector2) -> FakeEnemy:
	var e := FakeEnemy.new()
	e.box = box
	e.position = pos
	e.hp = 100.0
	return e

# PS3-stages-2: feet in room 1, body centre in the row above set to room 2; 1 lists 3, 2 lists 4 only
func _player_query_feet() -> void:
	var h := _map()
	for x in 10:
		h.data[(1 * 40 + x) * 2] = 2
	h.hit2 = {1: [3], 2: [4]}
	var so := StageObjects.new()
	so.hit = h
	var pl := Player.new()
	pl.position = Vector2(8, 40)   # feet tile row 2: room 1; body centre near y 20 (row 1): room 2
	var pd := PlayerDamage.new()
	pd.stage = so
	pd.player = pl
	th.check("setup: feet room 1, body centre room 2", h.room_px(pl.position) == 1 and h.room_px(Vector2(8, 20)) == 2)
	th.check("an enemy box in a room seen only from the feet room is in scope", pd._enemy_in_scope(_enemy(Rect2(330, 4, 8, 8), Vector2(334, 8))))
	h.data[(0 * 40 + 39) * 2] = 4
	th.check("a box in a room seen only from the body-centre room is not", not pd._enemy_in_scope(_enemy(Rect2(626, 4, 8, 8), Vector2(630, 8))))
	th.check("enemy position in an unlisted room but the contact box centre in a listed one: in scope", pd._enemy_in_scope(_enemy(Rect2(330, 4, 8, 8), Vector2(630, 8))))
	th.check("enemy position in a listed room but the contact box centre outside: not in scope", not pd._enemy_in_scope(_enemy(Rect2(626, 4, 8, 8), Vector2(334, 8))))

# PS3-stages-3: one-way pair (2 lists 3, 3 does not list 2): the enemy box is the query, the player's position the region
func _player_attack_one_way() -> void:
	var h := _map()
	h.hit2 = {2: [3], 3: []}
	var so := StageObjects.new()
	so.hit = h
	var ca := CharacterAttack.new()
	ca.stage = so
	var sword := [Rect2(300, 4, 60, 8)]
	var victim_in_3 := _enemy(Rect2(330, 4, 8, 8), Vector2(334, 8))
	th.check("player in room 2, enemy box in room 3: the sword does not reach (3 does not list 2)", ca.first_hurt_in_scope(sword, victim_in_3, Vector2(200, 8)) == -1)
	var victim_in_2 := _enemy(Rect2(300, 4, 8, 8), Vector2(304, 8))
	th.check("swapped: player in room 3, enemy box in room 2: it hits", ca.first_hurt_in_scope(sword, victim_in_2, Vector2(400, 8)) == 0)
