extends RefCounted

const HZ := 60
const PUSH_FRAMES := 8
var pos: Vector2
var stride: float
var run_distance := 0.0
var facing: Vector2
var max_hp: int
var hp: int
var height := 0.0
var vertical_speed := 0.0
var push := Vector2.ZERO
var push_left := 0
var guard := 0
var power := 0
var action := "idle"
var frame := 0
var duration := 0
var move: Dictionary = {}
var hits := 0
var travel_dir := Vector2.ZERO

var move_id: String:
	get: return move.get("id", "")

var elapsed: float:
	get: return float(frame) / HZ


func _init(start: Vector2, direction: Vector2, cycle_distance: float, health_limit := 100) -> void:
	pos = start
	stride = cycle_distance
	facing = direction
	max_hp = health_limit
	hp = max_hp


func busy() -> bool:
	return duration > 0


func phase() -> float:
	if busy():
		return minf(1.0, float(frame) / duration)
	return fmod(run_distance / stride if action == "run" else elapsed / 1.6, 1.0)


func face(direction: Vector2) -> void:
	if not direction.is_zero_approx():
		facing = direction.normalized()


func start(next: String, length := 0) -> void:
	action = next
	run_distance = 0.0
	frame = 0
	duration = length
	move = {}
	hits = 0


func cast(spec: Dictionary, direction: Vector2) -> void:
	start(spec.pose, spec.duration)
	move = spec
	travel_dir = direction


func walk_to(destination: Vector2) -> void:
	var next := "idle" if destination.is_equal_approx(pos) else "run"
	if action != next:
		start(next)
	# Only the clipped walking path drives foot contact, never a cast or knockback.
	if action == "run":
		run_distance += pos.distance_to(destination)
	pos = destination


func in_window(key: String) -> bool:
	if move.is_empty():
		return false
	var window: Vector2i = move[key]
	return window.x > 0 and frame >= window.x and frame <= window.y


func protected_now() -> bool:
	return guard > 0 or in_window("protection")


func travel() -> Vector2:
	var delta := Vector2.ZERO
	if push_left > 0:
		push_left -= 1
		delta += push
	if not move.is_empty():
		for span: Dictionary in move.travel:
			if frame >= span.first and frame <= span.last:
				delta += travel_dir * span.step
	return delta


func react(direction: Vector2, hit: Dictionary) -> void:
	start("hurt", hit.stun)
	push_left = PUSH_FRAMES
	push = direction * float(hit.push) / PUSH_FRAMES
	if hit.get("slam", false):
		height = 0.0
		vertical_speed = 0.0
	elif hit.lift > 0.0:
		vertical_speed = hit.lift
	elif height > 0.0:
		# A follow-up can briefly suspend a falling target without an infinite lift.
		vertical_speed = maxf(1.8, vertical_speed)


func advance() -> void:
	frame += 1
	guard = maxi(0, guard - 1)
	power = maxi(0, power - 1)
	if move.has("jump"):
		var span: Vector2i = move.jump
		var t := clampf(float(frame - span.x) / (span.y - span.x), 0.0, 1.0)
		height = 4.8 * t * (1.0 - t)
	elif height > 0.0 or vertical_speed > 0.0:
		vertical_speed -= 22.0 / HZ
		height = clampf(height + vertical_speed / HZ, 0.0, 1.8)
		if height == 0.0:
			vertical_speed = 0.0
	if frame == move.get("buff_at", -1):
		power = maxi(power, move.get("power", 0))
		guard = maxi(guard, move.get("guard", 0))


func finish() -> void:
	if busy() and frame >= duration and height == 0.0:
		start("idle")
