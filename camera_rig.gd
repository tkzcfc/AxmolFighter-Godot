extends RefCounted
## 位置、朝向均用世界 (X, Z)。偏航从 +X 起算，向右转为正；俯角向下为正。

const PITCH := 0.30
const DISTANCE := 4.85
const Hero := preload("res://hero/hero.gd")
const Enemy := preload("res://world/enemy.gd")
const NON_BLOCKING_BATCHES := [
	&"Skyline0", &"Skyline1", &"Skyline2", &"Skyline3",
	&"District0", &"District1", &"District2", &"Rotor",
]

var _camera: Camera3D
var _hero: Hero
var _enemy: Enemy
var _lift := 0.0
var _solids: TriangleMesh
var _yaw := 0.0
var _pitch := PITCH
var _distance := DISTANCE
var _want_yaw := 0.0
var _want_pitch := PITCH
var _want_distance := DISTANCE
var _locked := false
var _side := 1.0
var _pair := Vector2.ZERO
var _blend := 0.0
var _release := 1.0
var _avoid := 0.0


## 在 stage.build() 后调用。排除远景与旋转刻度，保留桥面上方的实物与门面。
func setup(camera: Camera3D, stage: Node3D) -> void:
	_camera = camera
	# 地面坐标仍由 tick 提供；只在布景时绑定同场演员，取已展示的离地高度。
	_hero = null
	_enemy = null
	for actor in camera.get_parent().get_children():
		if actor is Hero:
			_hero = actor
		elif actor is Enemy:
			_enemy = actor
	var faces := PackedVector3Array()
	for node: MeshInstance3D in stage.find_children("*", "MeshInstance3D", true, false):
		if node.name in NON_BLOCKING_BATCHES:
			continue
		var mesh := node.mesh
		var solid := mesh is ArrayMesh or (mesh is QuadMesh and mesh.material is ShaderMaterial)
		if solid and (node.global_transform * mesh.get_aabb()).end.y > 0.8:
			faces.append_array(node.global_transform * mesh.get_faces())
	_solids = null
	if not faces.is_empty():
		_solids = TriangleMesh.new()
		_solids.create_from_faces(faces)
	reset()


func reset(facing := Vector2.RIGHT) -> void:
	recenter(facing)
	_yaw = _want_yaw
	_pitch = PITCH
	_distance = DISTANCE
	_want_distance = DISTANCE
	_locked = false
	_pair = Vector2.ZERO
	_lift = 0.0
	_blend = 0.0
	_release = 1.0
	_avoid = 0.0


func recenter(facing := Vector2.RIGHT) -> void:
	_want_yaw = facing.angle()
	_want_pitch = PITCH


func rotate(yaw_delta: float, pitch_delta: float) -> void:
	if not _locked:
		_want_yaw = wrapf(_want_yaw + yaw_delta, -PI, PI)
	_want_pitch = clampf(_want_pitch + pitch_delta, -0.10, 1.05)


func zoom(steps: float) -> void:
	_want_distance = clampf(_want_distance - steps * 0.45, 3.45, 7.8)


## 输入 (右 - 左, 下 - 上)，按实际显示的镜头方向移动，保留模拟摇杆强度。
func world_move(input: Vector2) -> Vector2:
	return Vector2(-input.y, input.x).rotated(_yaw + _avoid).limit_length()


func tick(delta: float, hero_pos: Vector2, target_pos := Vector2.INF) -> void:
	var locked := target_pos != Vector2.INF
	var span := target_pos - hero_pos if locked else Vector2.ZERO
	if locked and not _locked:
		# 入锁时选择转动较小的一侧，不随敌人横移反复换肩。
		_side = -1.0 if world_move(Vector2.RIGHT).dot(span) < 0.0 else 1.0
	if _locked and not locked:
		# 接管上一帧实际看到的朝向，包括绕开障碍的角度，松锁时只收回构图。
		_yaw += _avoid
		_avoid = 0.0
		_want_yaw = _yaw
	var separation := span.length()
	# 冲刺收短间距时，偏角随双人构图一起收拢，不和位移同时抢转。
	var framing_span := maxf(separation, _pair.length() * 2.0)
	var close := 1.0 - smoothstep(1.0, 2.6, framing_span)
	if locked and separation > 0.45:
		var bias := lerpf(1.52, 0.52, smoothstep(1.0, 6.0, framing_span))
		_want_yaw = span.angle() - _side * bias
	elif locked:
		_want_yaw = _yaw
	_locked = locked
	var follow := 1.0 - exp(-9.0 * delta)
	var drift := _pair.distance_to(span * 0.5)
	var pan := minf(follow, 7.5 * delta / maxf(drift, 0.01))
	# 松锁后用约 0.1 秒加速，避免远距离双人构图在第一帧急拉近。
	_release = 0.0 if locked else minf(1.0, _release + 10.0 * delta)
	if not locked:
		pan *= _release
	_pair = _pair.lerp(span * 0.5, pan)
	_blend = lerpf(_blend, float(locked), pan)
	# 近身绕行时缩短跟随延迟，但不提高每秒最大转角。
	var response := 9.0 + 3.0 * close if locked else 30.0
	var turn := angle_difference(_yaw, _want_yaw) * (1.0 - exp(-response * delta))
	var turn_limit := (4.5 if locked else 10.0) * delta
	_yaw = wrapf(_yaw + clampf(turn, -turn_limit, turn_limit), -PI, PI)
	_pitch = lerpf(_pitch, _want_pitch, 1.0 - exp(-24.0 * delta))
	_distance = lerpf(_distance, _want_distance, 1.0 - exp(-12.0 * delta))
	# 起跳时为举剑让出上沿，浮空目标只需少量余量；限制砸地时的回收速度。
	var rise := _hero.position.y if locked and _hero else 0.0
	if locked and _enemy:
		rise = maxf(rise, _enemy.position.y * 0.42)
	var lift_step := (rise - _lift) * (1.0 - exp(-21.0 * delta))
	_lift += clampf(lift_step, -8.4 * delta, 8.4 * delta) * (1.0 if locked else _release)

	var hero := Vector3(hero_pos.x, 0, hero_pos.y)
	var target := Vector3(target_pos.x, 0, target_pos.y) if locked else hero
	var correction := _clear_angle(hero, target)
	var step := (correction - _avoid) * (1.0 - exp(-15.0 * delta))
	_avoid += clampf(step, -5.0 * delta, 5.0 * delta)
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = 52.0
	_camera.global_transform = _shot(hero, _yaw + _avoid)


func _shot(hero: Vector3, yaw: float) -> Transform3D:
	var forward := Vector3(cos(yaw), 0, sin(yaw))
	var right := forward.cross(Vector3.UP)
	var half_span := Vector3(_pair.x, 0, _pair.y)
	var pitch := lerpf(_pitch, clampf(_pitch - 0.17, 0.12, 0.50), _blend) + 0.06 * _lift
	var focus := hero + half_span + Vector3.UP * lerpf(1.32, 0.84, _blend)
	focus += right * lerpf(0.94, 0.0, _blend)
	# 重剑斜向画面外伸出，随平滑后的纵深压低焦点，横向宽时适度偏向主角。
	var width := right.dot(half_span)
	var depth := absf(forward.dot(half_span))
	focus.y = lerpf(focus.y, hero.y + 0.50, minf(depth / 1.25, 1.0)) + _lift * 1.28
	focus -= right * width * 0.34 * smoothstep(0.7, 1.4, half_span.length())
	var arm := lerpf(_distance, maxf(5.10, _distance), _blend)
	var clearance := 3.40 + maxf(0.0, pitch - 0.30) * 2.0 * _blend
	arm = maxf(arm, clearance + depth * (cos(pitch) + 2.35 * sin(pitch)))
	arm = maxf(arm, depth + 1.4 * absf(width) + 1.55)
	arm += _lift * 0.55
	var view := forward * cos(pitch) - Vector3.UP * sin(pitch)
	return Transform3D(Basis.looking_at(view), focus - view * arm)


# 先试玩家所选视角；仅在被挡时才试相邻机位，略偏向上次的避让侧，防止左右摆动。
func _clear_angle(hero: Vector3, target: Vector3) -> float:
	if not _solids or _clear(_shot(hero, _yaw), hero, target):
		return 0.0
	var step := deg_to_rad(-12.0 if _avoid < 0.0 else 12.0)
	for i in range(1, 16):
		var angle := step * i
		if _clear(_shot(hero, _yaw + angle), hero, target):
			return angle
		var other := -step * (i - 2 if absf(_avoid) > 0.2 else i)
		if other * step < 0.0 and _clear(_shot(hero, _yaw + other), hero, target):
			return other
	return 0.0


func _clear(shot: Transform3D, hero: Vector3, target: Vector3) -> bool:
	return _visible(shot, hero) and (hero == target or _visible(shot, target))


func _visible(shot: Transform3D, feet: Vector3) -> bool:
	var chest := feet + Vector3.UP * 1.3
	var shoulder := shot.basis.x * 0.27
	for point: Vector3 in [chest, chest + Vector3.UP * 0.6, chest + shoulder, chest - shoulder, chest - Vector3.UP * 0.58]:
		if not _solids.intersect_segment(point, shot.origin).is_empty():
			return false
	return true
