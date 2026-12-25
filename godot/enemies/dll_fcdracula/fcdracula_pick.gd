class_name FcDraculaPick extends RefCounted
## DLL_FcDracula state picks (0x8bf148e8 timer, 0x8bf149b8 form 0/1, 0x8bf14c58 form 2; docs/enemies/DLL_FcDracula.md), moved out of enemy_dll_fcdracula.gd (M10 P4).

var own: EnemyDllFcDracula

func _init(o: EnemyDllFcDracula) -> void:
	own = o

func _pick_timer(dt: float) -> void:   # 0x8bf148e8
	if own.running or not own.awake:
		return
	own.pick_t -= dt
	if own.pick_t > 0.0:
		return
	own.pick_t = EnemyDllFcDracula.PICK_WAIT
	match own.form:
		0: own._go(EnemyDllFcDracula.S_APPEAR)
		1: _pick1()
		2: _pick2()

func _pick1() -> void:   # 0x8bf149b8
	if own.latch:
		own._go(EnemyDllFcDracula.S_TRANSFORM)
		return
	var p := own.state
	if p == EnemyDllFcDracula.S_APPEAR or p == EnemyDllFcDracula.S_DASH:
		_go_cape()
	elif p == EnemyDllFcDracula.S_CAPE:
		var c := clampi(own.rng.randi_range(-2, own.cols + 1), 0, own.cols - 1)
		if c < 4 or c >= own.cols - 4:
			own.dir_byte = 1 if c < 4 else 0   # an edge column: into the arena, whatever side the target is on
		else:
			own.dir_byte = 1 if clampf(float(c) * 16.0 + own.left, own.left + 16.0, own.right - 16.0) <= own._tp().x else 0
		own.col = c
		own.target_x = own._col_x(c)
		own._go(EnemyDllFcDracula.S_TELEPORT)
	elif p == EnemyDllFcDracula.S_TELEPORT:
		var my_col := own._col_of(own.position.x)
		var cond := (own.facing_f > 0.0 and my_col >= 4) or (own.facing_f < 0.0 and my_col <= own.cols - 5)
		if own._behind() and cond and own.rng.randi_range(0, 9999) < (8000 if own.hard else 4000):
			own.col = 0 if own.facing_f > 0.0 else own.cols - 1
			own.target_x = own._col_x(own.col)
			own._go(EnemyDllFcDracula.S_DASH)
		else:
			_go_cape()
	else:
		_go_cape()

func _go_cape() -> void:
	own.volley = 0x11 if own.hard else 1
	own._go(EnemyDllFcDracula.S_CAPE)

func _pick2() -> void:   # 0x8bf14c58
	own.dir_byte = own._to_right()
	var r := own.rng.randi_range(0, 9999)
	var behind_d := (own.position.x - own.left) if own.facing_f > 0.0 else (own.right - own.position.x)
	var ahead_d := (own.right - own.position.x) if own.facing_f > 0.0 else (own.position.x - own.left)
	var ok := behind_d >= 64.0 and ahead_d >= 256.0
	if own.other_room:
		own._go(EnemyDllFcDracula.S_CAST)
		return
	var p := own.state
	if p == EnemyDllFcDracula.S_TRANSFORM:
		own._go(EnemyDllFcDracula.S_SPIRAL)
	elif p == EnemyDllFcDracula.S_HOPS or p == EnemyDllFcDracula.S_TURN:
		if r < 4000:
			own._go(EnemyDllFcDracula.S_LEAP if ok else EnemyDllFcDracula.S_SPIRAL)
		elif ok and r < 6400:
			own._go(EnemyDllFcDracula.S_SPIRAL)
		else:
			_generic2(p)
	elif p == EnemyDllFcDracula.S_SPIRAL:
		if ok and r < 4000:
			own._go(EnemyDllFcDracula.S_LEAP)
		else:
			_generic2(p)
	elif p == EnemyDllFcDracula.S_LEAP:
		own._go(EnemyDllFcDracula.S_TURN)
	else:
		_generic2(p)

func _generic2(p: int) -> void:   # 0x8bf14dd0: p = min(2000 + |dx| x 15.625, 9500): r < p -> the big jump at the target (7), else small hops (6); the state he is in now -> spiral (8)
	var pr := minf(2000.0 + absf(own._dx()) * 15.625, 9500.0)
	var s := EnemyDllFcDracula.S_TURN if float(own.rng.randi_range(0, 9999)) < pr else EnemyDllFcDracula.S_HOPS
	if s == p:
		own._go(EnemyDllFcDracula.S_SPIRAL)
	elif s == EnemyDllFcDracula.S_TURN:
		own._go(s)
	else:
		own.hop_i = own.rng.randi_range(0, 4)
		own._go(EnemyDllFcDracula.S_HOPS)
