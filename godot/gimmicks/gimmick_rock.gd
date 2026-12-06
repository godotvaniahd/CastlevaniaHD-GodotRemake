# Rock (level object): the boulder spawner. Class vtable 0x821e7270, Init 0x823a3680, Update 0x823a3858, spawn 0x823a37e0; docs/gimmicks/Rock.md. Exe 0.0.2.4, CONFIRMED.
# set.dat: p0 = direction (s32, only the sign matters: p0 <= 0 -> left), p1 = spawn interval in tenths of a second, p2 = boulders to spawn (0 = endless).
# Load sets the timer to the interval (first boulder one full interval after the STAGE START: state 1 waits for vt+0x50), Update counts it down and when it goes below 0 the timer is
# reset to the interval (no carry) and one boulder is requested. No limit on live boulders, no player / room / camera check, no sound.
# Boulders are the RockBoulder shot (rock_boulder.gd). Not synced online: every console runs its own spawners.
# Gap: whether the object manager pauses spawners of rooms nobody is in was not read (the Godot spawner always runs).
class_name GimmickRock extends Node2D

var dir := -1                 # sign of p0 (+0xec)
var interval := 5.0           # +0x108 = p1 x 0.1
var count := 0                # +0x110
var endless := true           # +0x114
var timer := 0.0              # +0x10c
var state := 1                # +0xe4: 1 waiting for the stage start, 2 running
var started := false          # stage_start() called (base flag vt+0x50 "stage not started" false)
var done := false             # +0xe8
var dead := false
var harmful := false
var spawned := 0
var stage: Node = null

static func s32(v) -> int:   # set.dat words are unsigned in the json
	var n := int(v) & 0xffffffff
	return n - 0x100000000 if n >= 0x80000000 else n

static func add_to(so: Node, o: Dictionary) -> GimmickRock:
	var p: Array = o.params
	var g := GimmickRock.new()
	g.position = Vector2(int(o.x), int(o.y))
	g.dir = 1 if s32(p[0]) > 0 else -1
	g.interval = float(s32(p[1])) * 0.1
	g.count = s32(p[2])
	g.endless = g.count == 0
	g.timer = g.interval
	g.stage = so
	so.add_child(g)
	if so.has_method("on_stage_start"):
		so.on_stage_start(g.stage_start)   # Update state 1 waits for vt+0x50 (StageObjects stage-start hook)
	else:
		g.started = true                   # a test parent without the hook: started at once
	return g

func stage_start() -> void:   # 0x8247c3b0 clears vt+0x50: state 1 -> 2 on the next update
	started = true

func _physics_process(dt: float) -> void:
	step(minf(dt, Player.DT_MAX))

func step(dt: float) -> void:   # 0x823a3858
	if done:
		dead = true
		queue_free()
		return
	if state == 1:   # waits until vt+0x50 returns 0 (the stage started)
		if started:
			state = 2
		return
	timer -= dt
	if timer < 0.0:
		timer = interval
		RockBoulder.spawn(stage, position, dir)
		spawned += 1
		if not endless:
			count -= 1
			if count <= 0:
				done = true
