extends SceneTree

const Roster := preload("res://game/roster.gd")
const DT := 1.0 / 60.0
const ROUTE := [Vector2.RIGHT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.LEFT]

# Replace only the keyboard. Keep the actor selection, physics and draw paths together.
class ControlledMain extends "res://main.gd":
	var direction := Vector2.ZERO

	func _movement() -> Vector2:
		return direction

var _scene: ControlledMain
var _rig: Skeleton3D
var _shown: Dictionary[StringName, Transform3D] = {}
var _rest := {}
var _errors := {}


func _initialize() -> void:
	_run.call_deferred()


func _capture() -> void:
	# Skeleton3D restores the input pose after the modifiers finish. Keep the last update.
	for i in _rig.get_bone_count():
		_shown[_rig.get_bone_name(i)] = _rig.get_bone_global_pose(i)


func _axes(key: StringName) -> Basis:
	# Remove bind roll before measuring model-space +X forward, +Y up and +Z right.
	return _shown[key].basis * _rig.get_bone_global_rest(_rig.find_bone(key)).basis.inverse()


func _check(ok: bool, message: String) -> void:
	if not ok and not _errors.has(message):
		_errors[message] = true
		printerr(message)


# Skin both boots with the displayed palette. Ankle height alone misses a pointed toe.
func _soles() -> Vector2:
	var part: MeshInstance3D = _scene._hero._parts["Boots%d" % _scene._game.boots]
	var arrays := part.mesh.surface_get_arrays(0)
	_check(part.is_visible_in_tree(), "Selected boots are not visible")
	var palette: Array[Transform3D] = []
	for i in part.skin.get_bind_count():
		var key := part.skin.get_bind_name(i)
		if key == &"":
			key = _rig.get_bone_name(part.skin.get_bind_bone(i))
		palette.append(_rig.global_transform * _shown[key] * part.skin.get_bind_pose(i))
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var width := weights.size() / points.size()
	var low := Vector2(INF, INF)
	for i in points.size():
		var y := 0.0
		for j in range(i * width, (i + 1) * width):
			if weights[j] > 0:
				y += (palette[joints[j]] * points[i]).y * weights[j]
		var side := int(points[i].z > 0)
		low[side] = minf(low[side], y)
	return low


func _airborne() -> bool:
	var low := _soles()
	return low.is_finite() and minf(low.x, low.y) > 0.03


func _tick(direction: Vector2) -> void:
	_scene.direction = direction
	_shown.clear()
	_scene._physics_process(DT)
	_scene._sync_view(DT)
	if _rig != _scene._hero._skeleton:
		_rig = _scene._hero._skeleton
		_rig.skeleton_updated.connect(_capture)
	await process_frame
	_check(not _shown.is_empty(), "Missing skeleton update")
	_check(_scene._game.hero.height == 0.0, "Locomotion changed simulation height")
	if not _shown.is_empty():
		var socket := _rig.get_bone_rest(_rig.find_bone("Grip")).origin
		var grip := _shown.RightHand * socket
		_check(grip.distance_to(_shown.Grip.origin) * 1000.0 <= 0.1, "Grip separated from hand")


# Compare with the same actor and breathing frame from the uninterrupted idle cycle.
func _check_idle(label: String) -> void:
	var game := _scene._game
	var reference: Dictionary = _rest.get(game.hero.frame, {})
	_check(game.hero.action == "idle" and not reference.is_empty(), label + ": wrong idle frame")
	_check(_soles().length() < 0.01, label + ": boots not grounded")
	for key in reference:
		var expected: Transform3D = reference[key]
		var actual := _shown[key]
		_check(actual.origin.distance_to(expected.origin) < 0.005 and
			actual.basis.get_rotation_quaternion().angle_to(expected.basis.get_rotation_quaternion()) < deg_to_rad(1),
			"%s: residual hover on %s" % [label, key])


func _hold(inspect: bool) -> void:
	var player := _scene._game.hero
	var frame := player.frame
	var pos := player.pos
	var world := _rig.global_transform
	var pose := _shown.duplicate()
	if inspect:
		var key := InputEventKey.new()
		key.keycode = KEY_F6
		key.pressed = true
		_scene._input(key)
		for tick in 3:
			await _tick(Vector2.RIGHT)
		_scene._input(key)
	else:
		_scene._sync_view(0.0)
		await process_frame
	_check(player.frame == frame and player.pos == pos, "Paused or repeated draw advanced movement")
	_check(_rig.global_transform.is_equal_approx(world), "Paused or repeated draw turned the model")
	for bone in pose:
		_check(_shown.has(bone) and _shown[bone].is_equal_approx(pose[bone]), "Frozen pose changed: " + str(bone))


func _measure(running: bool) -> Dictionary:
	var chest := _axes(&"Chest")
	var shoulders := _shown.RightUpperArm.origin - _shown.LeftUpperArm.origin
	var foot_yaw := 0.0
	var knee := 0.0
	for side: String in ["Left", "Right"]:
		if not running:
			var thigh := _shown[side + "LowerLeg"].origin - _shown[side + "UpperLeg"].origin
			var shin := _shown[side + "Foot"].origin - _shown[side + "LowerLeg"].origin
			knee = maxf(knee, rad_to_deg(thigh.angle_to(shin)))
		var forward := _axes(side + "Foot").x
		# A lifted heel can point nearly vertically; only judge headings near the floor.
		if not running or _shown[side + "Toes"].origin.y < 0.10:
			foot_yaw = maxf(foot_yaw, absf(rad_to_deg(atan2(forward.z, forward.x))))
	var head := _axes(&"Head").y
	return {"chest_yaw": rad_to_deg(atan2(chest.x.z, chest.x.x)),
		"shoulders": rad_to_deg(shoulders.angle_to(Vector3.BACK)), "foot_yaw": foot_yaw,
		"head_side": rad_to_deg(atan2(head.z, head.y)),
		"spine_lean": rad_to_deg(_axes(&"Spine").y.angle_to(Vector3.UP)),
		"chest_lean": rad_to_deg(chest.y.angle_to(Vector3.UP)), "standing_knee": knee}


func _cycle(label: String, action: String, count: int, hover := false) -> void:
	var running := action == "run"
	var player := _scene._game.hero
	var limits := {"chest_yaw": 40.0, "shoulders": 40.0, "foot_yaw": 35.0, "head_side": 15.0,
		"spine_lean": 32.0 if running else 15.0, "chest_lean": 32.0 if running else 15.0,
		"standing_knee": 12.0}
	var worst := {}
	var wraps := 0
	var foot_min := INF
	var foot_max := -INF
	var previous_forward := Vector2.ZERO
	for frame in count:
		var phase := player.phase()
		var start := player.pos
		var direction: Vector2 = ROUTE[frame / 20] if hover else Vector2.RIGHT
		var turning := hover and frame > 0 and frame % 20 == 0
		await _tick(direction if running else Vector2.ZERO)
		if _shown.is_empty():
			return
		_check(player.action == action, label + " wrong movement action")
		if not running and player.frame in [1, Roster.ACTORS.size() + 1, 36]:
			_rest[player.frame] = _shown.duplicate()
		if running and frame > 0 and phase - player.phase() > 0.5:
			wraps += 1
		if hover:
			var forward := Vector2(_rig.global_basis.x.x, _rig.global_basis.x.z).normalized()
			if not previous_forward.is_zero_approx():
				_check(absf(previous_forward.angle_to(forward)) < 0.4, "Displayed turn stepped too far")
			previous_forward = forward
			if turning:
				_check(player.facing.dot(direction) > 0.999 and (player.pos - start).dot(direction) > 0,
					"Simulation turn did not apply immediately")
			if frame % 20 == 19:
				_check((player.pos - start).dot(direction) > 0 and forward.dot(direction) > 0.95,
					"Displayed heading did not settle to movement direction")
			if frame == 12 or frame == 36:
				await _hold(false)
			if frame == 62:
				await _hold(true)
			if frame >= 24:
				_check(_airborne(), "Hover boot lost clearance")
		if running and frame >= (24 if hover else 8):
			var lead := _shown.LeftFoot.origin.x - _shown.RightFoot.origin.x
			foot_min = minf(foot_min, lead)
			foot_max = maxf(foot_max, lead)
		var values := _measure(running)
		for key: String in values:
			var value := absf(values[key]) if is_finite(values[key]) else INF
			if value > limits[key] and (not worst.has(key) or value > worst[key].x):
				worst[key] = Vector2(value, player.frame)
	if hover:
		_check(wraps >= 2, "Missing hover phase wraps")
		_check(foot_max - foot_min < 0.30, "Hover alternated feet")
		for direction: Vector2 in [Vector2.ZERO, Vector2.RIGHT]:
			for tick in 36:
				await _tick(direction)
				if _shown.is_empty():
					return
			if direction == Vector2.ZERO:
				_check(player.frame == 36, "Release did not advance idle")
				_check_idle("Settled idle")
			else:
				_check(_airborne(), "Hover did not resume")
	elif running:
		_check(foot_min < -0.2 and foot_max > 0.2, label + " missing alternating stride")
	for key: String in worst:
		_check(false, "%s %s:%d %s %.3f > %.2f" % [label, action, worst[key].y, key, worst[key].x, limits[key]])


func _interruptions() -> void:
	var game := _scene._game
	# Unlike inspection, holding into the boundary stops travel but not the idle clock.
	for tick in 60:
		await _tick(Vector2.UP)
		if game.hero.action == "idle":
			break
	var stopped := game.hero.pos
	for tick in 35:
		await _tick(Vector2.UP)
	_check(game.hero.pos == stopped and game.hero.frame == 36, "Blocked movement did not settle")
	_check_idle("Blocked idle")
	for tick in 36:
		await _tick(Vector2.DOWN if game.hero.pos.y < -0.03 else Vector2.RIGHT)
	_check(_airborne(), "Missing hover before wardrobe")
	var actor := game.actor_index
	_scene._on_command("wardrobe")
	await _tick(Vector2.ZERO)
	_check(game.wardrobe, "Wardrobe did not open")
	_check_idle("Wardrobe")
	for turn in Roster.ACTORS.size():
		_scene._on_command("next_actor")
		await _tick(Vector2.ZERO)
		var expected: Dictionary = Roster.ACTORS[(actor + turn + 1) % Roster.ACTORS.size()]
		_check(_scene._hero._model == expected.model, "Actor switch failed")
		_check(_soles().length() < 0.01, expected.name + " retained hover after switch")
	_check_idle("Wardrobe return")
	_scene._on_command("close")
	for tick in 90:
		await _tick(Vector2.RIGHT)
		if game.near_portal():
			break
	_check(game.near_portal() and _airborne(), "Did not hover to portal")
	_scene._on_command("interact")
	await _tick(Vector2.ZERO)
	_check(game.place == "dungeon" and _soles().length() < 0.01, "Dungeon entry retained hover")
	var guard := _shown.Grip
	for tick in 36:
		await _tick(Vector2.UP)
	var airborne := _shown.Grip
	_check(_airborne(), "Missing hover before attack")
	_scene._on_command("attack")
	await _tick(Vector2.ZERO)
	var low := _soles()
	_check(not game.hero.move_id.is_empty() and absf(minf(low.x, low.y)) < 0.01
		and not _shown.Grip.is_equal_approx(airborne), "Attack did not replace hover")
	for tick in 5:
		await _tick(Vector2.ZERO)
	_check(_shown.Grip.origin.distance_to(guard.origin) > 0.03, "Attack remained in guard")


func _run() -> void:
	var hover_count := 0
	for index in Roster.ACTORS.size():
		_scene = ControlledMain.new()
		root.add_child(_scene)
		_scene.set_process(false)
		_scene.set_physics_process(false)
		var actor: Dictionary = Roster.ACTORS[index]
		# Derive the expectation independently of the configuration under test.
		var hover: bool = actor.model.resource_path == "res://hero/lilim.glb"
		hover_count += int(hover)
		_check((actor.locomotion == Roster.Locomotion.HOVER) == hover, actor.name + " wrong locomotion")
		_scene._on_command("wardrobe")
		for turn in index:
			_scene._on_command("next_actor")
		_scene._on_command("close")
		_scene._sync_view(0.0)
		_check(_scene._hero._model == actor.model, actor.name + " selection failed")
		await _cycle(actor.name, "idle", 96)
		await _cycle(actor.name, "run", ROUTE.size() * 20 if hover else 64, hover)
		if hover:
			await _interruptions()
		_scene.free()
	_check(Roster.ACTORS.size() == 3 and hover_count == 1, "Expected two runners and Lilim")
	print("Posture: %d actors, failures: %d" % [Roster.ACTORS.size(), _errors.size()])
	quit(1 if _errors else 0)
