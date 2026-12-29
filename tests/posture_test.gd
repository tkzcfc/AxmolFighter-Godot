extends SceneTree

const Roster := preload("res://game/roster.gd")
const DT := 1.0 / 60.0

# Replace only the keyboard. Keep the actor selection, physics and draw paths together.
class ControlledMain extends "res://main.gd":
	var direction := Vector2.ZERO

	func _movement() -> Vector2:
		return direction

var _scene: ControlledMain
var _rig: Skeleton3D
var _shown: Dictionary[StringName, Transform3D] = {}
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
func _soles(part: MeshInstance3D, arrays: Array) -> Vector2:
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


func _tick(direction: Vector2) -> void:
	_scene.direction = direction
	_shown.clear()
	_scene._physics_process(DT)
	_scene._sync_view(DT)
	await process_frame
	_check(not _shown.is_empty(), "Missing skeleton update")
	_check(_scene._game.hero.height == 0.0, "Locomotion changed simulation height")


func _measure(running: bool, socket: Vector3) -> Dictionary:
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
	var grip := _shown.RightHand * socket
	return {"chest_yaw": rad_to_deg(atan2(chest.x.z, chest.x.x)),
		"shoulders": rad_to_deg(shoulders.angle_to(Vector3.BACK)), "foot_yaw": foot_yaw,
		"head_side": rad_to_deg(atan2(head.z, head.y)),
		"spine_lean": rad_to_deg(_axes(&"Spine").y.angle_to(Vector3.UP)),
		"chest_lean": rad_to_deg(chest.y.angle_to(Vector3.UP)),
		"grip_mm": grip.distance_to(_shown.Grip.origin) * 1000.0, "standing_knee": knee}


func _cycle(label: String, action: String, count: int, hover := false) -> void:
	var running := action == "run"
	var player := _scene._game.hero
	var part: MeshInstance3D = _scene._hero._parts["Boots%d" % _scene._game.boots]
	var arrays := part.mesh.surface_get_arrays(0) if hover else []
	var limits := {"chest_yaw": 40.0, "shoulders": 40.0, "foot_yaw": 35.0, "head_side": 15.0,
		"spine_lean": 32.0 if running else 15.0, "chest_lean": 32.0 if running else 15.0,
		"grip_mm": 0.1, "standing_knee": 12.0}
	var socket := _rig.get_bone_rest(_rig.find_bone("Grip")).origin
	var worst := {}
	var wraps := 0
	var foot_min := INF
	var foot_max := -INF
	for frame in count:
		var phase := player.phase()
		var start := player.pos
		var direction := Vector2.LEFT if hover and frame >= 60 else Vector2.RIGHT
		await _tick(direction if running else Vector2.ZERO)
		if _shown.is_empty():
			return
		_check(player.action == action, label + " wrong movement action")
		if running and frame > 0 and phase - player.phase() > 0.5:
			wraps += 1
		if hover:
			if frame == 48 or frame == 72:
				_check((player.pos - start).dot(direction) > 0 and _rig.global_basis.x.x * direction.x > 0,
					"Hover did not follow movement direction")
			if frame == 12 or frame == 36:
				var previous := _shown.duplicate()
				_scene._sync_view(0.0)
				await process_frame
				for key in [&"Hips", &"LeftFoot", &"RightFoot"]:
					_check(_shown[key].is_equal_approx(previous[key]), "Repeated draw advanced hover")
			if frame >= 24:
				var low := _soles(part, arrays)
				_check(low.is_finite() and minf(low.x, low.y) > 0.03, "Hover boot lost clearance")
		if running and frame >= (24 if hover else 8):
			var lead := _shown.LeftFoot.origin.x - _shown.RightFoot.origin.x
			foot_min = minf(foot_min, lead)
			foot_max = maxf(foot_max, lead)
		var values := _measure(running, socket)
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
			var low := _soles(part, arrays)
			if direction == Vector2.ZERO:
				_check(low.abs().length() < 0.01, "Hover did not land on both feet")
			else:
				_check(low.is_finite() and minf(low.x, low.y) > 0.03, "Hover did not resume")
	elif running:
		_check(foot_min < -0.2 and foot_max > 0.2, label + " missing alternating stride")
	for key: String in worst:
		_check(false, "%s %s:%d %s %.3f > %.2f" % [label, action, worst[key].y, key, worst[key].x, limits[key]])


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
		_rig = _scene._hero._skeleton
		_rig.skeleton_updated.connect(_capture)
		await _cycle(actor.name, "idle", 96)
		await _cycle(actor.name, "run", 120 if hover else 64, hover)
		_scene.free()
	_check(Roster.ACTORS.size() == 3 and hover_count == 1, "Expected two runners and Lilim")
	print("Posture: %d actors, failures: %d" % [Roster.ACTORS.size(), _errors.size()])
	quit(1 if _errors else 0)
