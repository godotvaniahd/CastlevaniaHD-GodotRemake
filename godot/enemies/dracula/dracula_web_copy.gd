# Dracula form 3 flying web copy (vtable 0x821ebad0, Load 0x824c7690, update 0x824c76b0, region 0x824c7a98; docs/enemies/DRA3.md "RE pass 4" item W): thrown by the main web, 180 px/s along the aim,
# spinning (pi/8 rad/s) and shrinking (s -= 0.025 dt; every tip offset := R(a) x (s x offset) each update, compounding); removed after 5 s or when |T0 - P| < 4 px. Same triangle region / draw as
# the web (colours as thrown, not cycled: the copy's update has no colour step). Rule 9: NOT breakable.
class_name DraculaWebCopy extends DraculaWeb

var dir := Vector2.DOWN
var s := 1.0
var a := 0.0

func _update_tick() -> void:
	var rot := Transform2D(a, Vector2.ZERO)   # 0x8222ada8: x' = x c - y s, y' = x s + y c
	for i in 3:
		offs[i] = rot * ((offs[i] as Vector2) * s)

func _physics_process(delta: float) -> void:
	var dt := minf(delta, Player.DT_MAX)
	if dead:
		return
	age += dt
	s = maxf(s - COPY_SHRINK * dt, 0.0)
	a += COPY_SPIN * dt
	_acc += dt
	while _acc >= TICK:
		_acc -= TICK
		_update_tick()
	position += dir * COPY_SPEED * dt
	if age > COPY_LIFE or (offs[0] as Vector2).length() < 4.0:
		end()
		return
	queue_redraw()
