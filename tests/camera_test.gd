extends SceneTree

const CameraRig := preload("res://camera_rig.gd")
const Combat := preload("res://game/combat.gd")
const Hero := preload("res://hero/hero.gd")
const Enemy := preload("res://world/enemy.gd")
const DT := 1.0 / 60.0
var _moves := Combat.Moves.new()
var _rig := CameraRig.new()
var _camera := Camera3D.new()
var _stage := Node3D.new()
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _run() -> void:
	root.add_child(_stage)
	root.add_child(_camera)
	_rig.setup(_camera, _stage)
	_rig.tick(0.0, Vector2.ZERO)
	var start := _camera.transform
	_check(_camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "Expected perspective gameplay camera")
	_check(_rig.world_move(Vector2.UP).is_equal_approx(Vector2.RIGHT), "Forward should start along +X")
	_check(_rig.world_move(Vector2.RIGHT).is_equal_approx(Vector2.DOWN), "Right should start along +Z")
	_check(_rig.world_move(Vector2.ZERO) == Vector2.ZERO, "Zero input drifted")
	_check(is_equal_approx(_rig.world_move(Vector2(0.3, -0.4)).length(), 0.5), "Analog strength changed")
	_check(is_equal_approx(_rig.world_move(Vector2(1, -1)).length(), 1.0), "Diagonal movement exceeded full speed")
	_rig.rotate(PI * 0.5, 0.2)
	_check(_rig.world_move(Vector2.UP).is_equal_approx(Vector2.RIGHT), "Input used a pending camera turn")
	_settle()
	_check(_rig.world_move(Vector2.UP).is_equal_approx(Vector2.DOWN), "Quarter turn did not face +Z")
	_check(_camera.basis.z.y > start.basis.z.y, "Positive pitch did not tilt down")
	var before_zoom := _camera.position
	_rig.zoom(2.0)
	_settle()
	_check(is_equal_approx(before_zoom.distance_to(_camera.position), 0.9), "Wrong zoom step")
	_check((_camera.position - before_zoom).dot(-_camera.basis.z) > 0.0, "Positive zoom should move closer")
	_rig.recenter(Vector2.LEFT)
	_settle()
	_check(_rig.world_move(Vector2.UP).is_equal_approx(Vector2.LEFT), "Recenter ignored facing")
	_check(is_equal_approx(_camera.basis.z.y, start.basis.z.y), "Recenter retained pitch")
	_rig.reset()
	_rig.tick(0.0, Vector2.ZERO)
	_check(_camera.transform.is_equal_approx(start), "Reset retained zoom or rotation")
	_test_lock()
	_test_obstacle(start)
	_test_strafe()
	_test_framing(start)
	_stage.free()
	_camera.free()
	print("Camera checks: %d, failures: %d" % [_checks, _failures])
	quit(1 if _failures else 0)


func _settle(target := Vector2.INF) -> void:
	for frame in 120:
		_rig.tick(DT, Vector2.ZERO, target)
		var forward := -_camera.basis.z
		var flat := Vector2(forward.x, forward.z).normalized()
		_check(_rig.world_move(Vector2.UP).is_equal_approx(flat), "Movement diverged from displayed heading")


func _test_lock() -> void:
	for target: Vector2 in [Vector2(5, 0), Vector2(0, -4), Vector2(-4, 3), Vector2(0, 1)]:
		_settle(target)
		for feet: Vector3 in [Vector3.ZERO, Vector3(target.x, 0, target.y)]:
			for height: float in [0.0, 2.15]:
				var point := feet + Vector3.UP * height
				_check(_camera.is_position_in_frustum(point), "Locked pair outside view for %s" % target)
		var heading := _rig.world_move(Vector2.UP)
		_rig.rotate(1.0, 0.0)
		_rig.tick(DT, Vector2.ZERO, target)
		_check(_rig.world_move(Vector2.UP).is_equal_approx(heading), "Manual yaw broke target tracking")
	var before := _camera.transform
	_rig.tick(DT, Vector2.ZERO, Vector2.INF)
	_check(_camera.position.distance_to(before.origin) < 0.1, "Unlock jumped to single framing")
	_check(_camera.basis.z.dot(before.basis.z) > 0.999, "Unlock changed heading abruptly")
	_settle()
	_check(_camera.position.distance_to(before.origin) > 0.2, "Unlock kept pair framing")


func _test_obstacle(start: Transform3D) -> void:
	# A narrow vertical wall intersects the default shot but leaves its sides clear.
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.15, 4.0, 1.0)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	wall.mesh = mesh
	wall.position = Vector3(-2.0, 2.0, 0.4)
	_stage.add_child(wall)
	_rig.setup(_camera, _stage)
	_settle()
	_check(absf(_rig.world_move(Vector2.UP).y) > 0.2, "Camera failed to go around wall")
	wall.free()
	_rig.setup(_camera, _stage)
	_settle()
	_check(_camera.transform.is_equal_approx(start), "Stage setup retained stale obstacles or avoidance")


# Express the HUD boundaries in design pixels even on a scaled display.
func _screen(point: Vector3) -> Vector2:
	return _camera.unproject_position(point) * Vector2(1280, 720) / root.get_visible_rect().size


func _test_strafe() -> void:
	for side: float in [-1.0, 1.0]:
		_rig.reset()
		var span := Vector2.DOWN * side * Combat.BODY_GAP
		_settle(span)
		var dodge := Combat.Fighter.new(Vector2.ZERO, span.normalized(), Combat.HERO_STRIDE)
		var step := Combat.WALK_SPEED * DT / Combat.BODY_GAP
		# Circle at minimum spacing, then break away along the tangent.
		for frame in 60 + int(_moves.fixed.dodge.duration):
			var before := _rig.world_move(Vector2.UP)
			if frame < 60:
				span = span.rotated(side * step)
			else:
				if frame == 60:
					dodge.cast(_moves.fixed.dodge, span.normalized().rotated(-side * PI / 2.0))
				dodge.advance()
				span -= dodge.travel()
			_rig.tick(DT, -span, Vector2.ZERO)
			var turn := before.angle_to(_rig.world_move(Vector2.UP)) * side
			_check(turn >= -0.0001 and turn <= 4.5 * DT + 0.0001, "Strafe reversed or snapped yaw")
			var feet := Vector3(-span.x, 0, -span.y)
			var gap := _screen(Vector3.UP).x - _screen(feet + Vector3.UP).x
			_check(gap * side > 75.0, "Close strafe lost screen separation or swapped shoulders")
			_check(_screen(feet).y - _screen(feet + Vector3.UP * 2.0).y > 220.0, "Strafe pulled too far back")


func _heavy_tip(skeleton: Skeleton3D) -> Vector2:
	# Blade1 ends on its axis at 1.44 m (build_hero.weapon); Blade0 has the curved tip.
	var grip := skeleton.find_bone("Grip")
	var local := skeleton.get_bone_global_rest(grip).basis.transposed() * Vector3(1.44, 0, 0)
	return _screen(skeleton.global_transform * (skeleton.get_bone_global_pose(grip) * local))


func _test_framing(start: Transform3D) -> void:
	var hero := Hero.new()
	var enemy := Enemy.new()
	root.add_child(hero)
	root.add_child(enemy)
	hero.set_appearance(1, 1, 1)
	var skeleton: Skeleton3D = hero.find_children("*", "Skeleton3D", true, false)[0]
	_rig.setup(_camera, _stage)
	_rig.tick(0.0, Vector2.ZERO)
	var skills := {}
	for spec: Dictionary in _moves.skills:
		skills[spec.id] = spec
	_test_approach(hero, skeleton, skills.afterglow.field.hit.reach)
	_test_jump(hero, enemy, skeleton, skills)
	_test_air_release(hero, start)
	hero.free()
	enemy.free()


func _test_approach(hero: Hero, skeleton: Skeleton3D, radius: float) -> void:
	var player := Combat.Fighter.new(Vector2.ZERO, Vector2.RIGHT, Combat.HERO_STRIDE)
	for frame in 110:
		player.advance()
		hero.pose("idle", player.phase())
		var gap := maxf(Combat.ENEMY_ATTACK_DISTANCE, 5.0 - Combat.ENEMY_SPEED * player.elapsed)
		var previous := _camera.position
		_rig.tick(DT, Vector2.ZERO, Vector2.RIGHT * gap)
		_check(previous.distance_to(_camera.position) < 0.41, "Lock entry jumped")
		var tip := _heavy_tip(skeleton)
		_check(Rect2(24, 100, 1232, 520).has_point(tip), "Heavy sword clipped during approach: %s" % tip)
	_settle(Vector2.RIGHT * Combat.ENEMY_ATTACK_DISTANCE)
	for i in 72:
		var edge := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 72.0) * radius
		_check(Rect2(0, 100, 1280, 520).has_point(_screen(edge)), "Field edge crossed HUD")


func _test_jump(hero: Hero, enemy: Enemy, skeleton: Skeleton3D, skills: Dictionary) -> void:
	var target := Vector2.RIGHT * Combat.BODY_GAP
	_settle(target)
	var ground := _camera.transform
	var player := Combat.Fighter.new(Vector2.ZERO, Vector2.RIGHT, Combat.HERO_STRIDE)
	var foe := Combat.Fighter.new(target, Vector2.LEFT, 1.0)
	foe.react(Vector2.RIGHT, skills.wake.hits[0])
	player.cast(skills.crater, player.facing)
	for frame in player.duration:
		foe.advance()
		enemy.position.y = foe.height
		player.advance()
		hero.position.y = player.height
		hero.pose_move(player)
		var previous := _camera.position
		_rig.tick(DT, Vector2.ZERO, target)
		_check(previous.distance_to(_camera.position) < 0.27, "Launch or landing moved camera abruptly")
		if player.frame == player.move.jump.x:
			_check(_camera.position.y > ground.origin.y + 0.1, "Camera ignored airborne enemy")
		if player.height > 0.0:
			var tip := _heavy_tip(skeleton)
			_check(Rect2(24, 100, 1232, 520).has_point(tip), "Jump sword crossed HUD: %s" % tip)
			var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
			_check(_screen(skeleton.to_global(head)).y > 130.0, "Jump head crossed HUD")
			var shot := _camera.transform
			_camera.transform = Transform3D.IDENTITY
			_rig.tick(0.0, Vector2.ZERO, target)
			_check(_camera.transform.is_equal_approx(shot), "Inspection return advanced airborne shot")
	_settle(target)
	_check(_camera.transform.is_equal_approx(ground), "Grounded shot retained lift")


func _test_air_release(hero: Hero, start: Transform3D) -> void:
	var target := Vector2.RIGHT * Combat.BODY_GAP
	hero.position.y = 1.2
	_settle(target)
	var peak := _camera.transform
	var heading := _rig.world_move(Vector2.UP)
	_rig.tick(DT, Vector2.ZERO)
	_check(_camera.position.distance_to(peak.origin) < 0.1, "Unlock dropped airborne framing")
	_check(_camera.basis.z.dot(peak.basis.z) > 0.999, "Unlock turned away in midair")
	for frame in 60:
		var previous := _camera.position
		_rig.tick(DT, Vector2.ZERO)
		_check(_rig.world_move(Vector2.UP).is_equal_approx(heading), "Air release reversed heading")
		_check(_camera.position.distance_to(previous) < 0.30, "Air release snapped back")
	_settle()
	var free := _camera.transform
	_rig.reset(heading)
	_rig.tick(0.0, Vector2.ZERO)
	_check(_camera.transform.is_equal_approx(free), "Unlocked camera still followed actor height")
	_settle(target)
	_rig.reset()
	_rig.tick(0.0, Vector2.ZERO)
	_check(_camera.transform.is_equal_approx(start), "Reset retained airborne framing")
