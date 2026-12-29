extends Node3D
## The caller owns world movement, facing and both action clocks.

const Roster := preload("res://game/roster.gd")
const MODEL: PackedScene = Roster.ACTORS[0].model
const TOON := preload("res://hero/ink.gdshader")
const DEG := PI / 180.0
# Godot strips the _Loop suffix from the baked UAL1 Jog_Fwd_Loop on import.
const RUN_CLIP := &"Jog_Fwd"
const Fighter := preload("res://game/fighter.gd")
const Wardrobe := preload("res://game/wardrobe.gd")
const Swordplay := preload("res://hero/swordplay.gd")
## The scene selects this only in town. Combat idle is also the starting pose of attacks.
var town_stance := false:
	set(value):
		if town_stance != value:
			town_stance = value
			_stride.town = value
			reset_locomotion()
var town_grip: Roster.TownGrip = Roster.ACTORS[0].town_grip
var run_grip: Dictionary = Roster.ACTORS[0].run_grip
var locomotion: Roster.Locomotion = Roster.ACTORS[0].locomotion
var _hover := Hover.new()
var _model := MODEL
var _rig: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _bone := {}
var _rest: Array[Basis] = []
var _parts: Dictionary[String, MeshInstance3D] = {}
var _form := Swordplay.new()
var _stride := StrideBlend.new()
var _contact: Array[MeshInstance3D] = []
var _contact_material := StandardMaterial3D.new()
var _face: ShaderMaterial


# A 0.35 s ease applied to the last few movement ticks. A release subtracts the
# same curve that a press adds, so reversing mid-air keeps both lift and velocity.
# The cloth follows the same history a few ticks behind the body.
class Hover:
	const EASE := 21
	const LAG := 3
	const TURN := 14
	const IDLE_STEP := TAU / (1.6 * Fighter.HZ)
	var action := ""
	var frame := 0
	var ticks := 0
	var lift := 0.0
	var trail := 0.0
	var ground_cycle := 0.0
	var _release_cycle := 0.0
	var _travel: Array[bool] = []
	var _heading := Vector2.ZERO
	var _turns: Array[float] = []
	var yaw_lag := 0.0
	var bank := 0.0
	var wake := 0.0

	func sample(next: String, at: int, facing: Vector2) -> void:
		if action == next and at == frame:
			return
		var elapsed := at - frame if action == next and at >= frame else at
		if next == "idle" and action == "run":
			# Choose one arc to the landing breath. Recomputing the shortest arc
			# each tick can reverse halfway through a short tap near half a cycle.
			var landing := IDLE_STEP * EASE
			_release_cycle = landing + angle_difference(landing, ground_cycle)
		action = next
		frame = at
		if next == "idle":
			ground_cycle = IDLE_STEP * frame
			if _travel.is_empty():
				return
			ground_cycle = lerpf(_release_cycle, ground_cycle, smoothstep(0, EASE, at))
		ticks += elapsed
		_steer(facing, elapsed)
		for i in mini(EASE + LAG, elapsed):
			_travel.push_front(next == "run")
			if _travel.size() > EASE + LAG:
				_travel.pop_back()
		lift = _weight(0)
		trail = _weight(LAG)
		if next == "idle" and not _travel.has(true):
			_travel.clear()
			_heading = Vector2.ZERO
			_turns.clear()
			ticks = 0

	func _steer(facing: Vector2, elapsed: int) -> void:
		# The actor already faces its destination. Keep only the remainder of
		# each turn on the model; short opposite inputs cancel rather than spin.
		var turn := 0.0
		if action == "run" and not _heading.is_zero_approx():
			turn = _heading.angle_to(facing)
			# Antipodal headings have no preferred side. Pick opposite arcs
			# for A -> B and B -> A, independent of signed zero in the input.
			if is_equal_approx(absf(turn), PI):
				turn = PI * signf(_heading[_heading.abs().max_axis_index()])
		# Let the active turn finish while landing, but do not bank in idle.
		# Remember lock/wall turns so the next launch does not replay them.
		_heading = facing
		for i in mini(TURN + LAG, elapsed):
			_turns.push_front(turn if i == 0 else 0.0)
			if _turns.size() > TURN + LAG:
				_turns.pop_back()
		yaw_lag = 0.0
		bank = 0.0
		wake = 0.0
		for i in _turns.size():
			var angle := _turns[i]
			if angle == 0.0:
				continue
			var age := i + 1
			yaw_lag += angle * (1.0 - smoothstep(0, TURN, age))
			bank += angle * _pulse(age)
			wake += angle * _pulse(age - LAG)
		bank = tanh(bank)
		wake = tanh(wake)

	func _pulse(age: int) -> float:
		var t := clampf(float(age) / TURN, 0.0, 1.0)
		return 4.0 * t * (1.0 - t)

	func _weight(delay: int) -> float:
		var total := 0.0
		for i in mini(EASE, _travel.size() - delay):
			if _travel[i + delay]:
				total += smoothstep(0, EASE, i + 1) - smoothstep(0, EASE, i)
		return total


# Blend from the last displayed stance, not the last pose queried by the caller.
# Only a town departure transfers weight from the planted leading foot.
class StrideBlend extends SkeletonModifier3D:
	const Combat := preload("res://game/combat.gd")
	const LAUNCH_END := 0.125
	var town := false
	var refresh_contact: Callable
	var _stance: Dictionary[StringName, Transform3D] = {}
	var action := ""
	var phase := 0.0
	var _last := ""
	var _joints: Array[int] = []
	var _shown: Array[Quaternion] = []
	var _source: Array[Quaternion] = []

	func _ready() -> void:
		var rig := get_skeleton()
		for i in rig.get_bone_count():
			if rig.get_bone_name(i) == &"Spine" or rig.get_bone_parent(i) in _joints:
				_joints.append(i)
		_shown.resize(_joints.size())

	func reset_history() -> void:
		# A scene cut must neither finish an active blend nor start one from the old pose.
		# With no last action, the next idle/run overwrites every joint in _shown first.
		_last = ""
		_source.clear()
		_stance.clear()

	func _set_rotation(rig: Skeleton3D, index: int, rotation: Basis) -> void:
		var parent := rig.get_bone_global_pose(rig.get_bone_parent(index)).basis
		rig.set_bone_pose_rotation(index, (parent.inverse() * rotation).get_rotation_quaternion())

	func _step(rig: Skeleton3D, side: String, pose: Dictionary, weight: float) -> void:
		var thigh := rig.find_bone(side + "UpperLeg")
		var calf := rig.find_bone(side + "LowerLeg")
		var foot := rig.find_bone(side + "Foot")
		var toe := rig.find_bone(side + "Toes")
		var start := _stance[side + "Foot"]
		var end: Transform3D = pose[side + "Foot"]
		var travel := Vector3.RIGHT * (phase * Combat.HERO_STRIDE)
		start.origin -= travel
		var ankle := start.interpolate_with(end, weight)
		var roll := weight
		if side == "Left":
			# Pivot flat on the sole first. Then transfer pressure to the baked toe.
			var turn := smoothstep(0.0, 0.07, phase)
			roll = smoothstep(0.06, LAUNCH_END, phase)
			var rest := rig.get_bone_global_rest(foot).basis
			var pivot := rest.inverse() * Vector3(0.075, -0.118, 0.018)
			var flat := start.basis.slerp(rest, turn)
			ankle.basis = flat.slerp(end.basis, roll)
			ankle.origin = (start * pivot - flat * pivot).lerp(end.origin, roll)
			# Compensate the arc below the chord between the two ankle heights.
			ankle.origin.y += 0.0035 * sin(PI * roll)
		else:
			# Lift through the turn to clear the ground as the trailing boot rolls over.
			ankle.origin.y += 0.09 * sin(PI * weight) + 0.012 * sin(PI * phase / LAUNCH_END)

		# Retain the interpolated knee plane and bone roll, solve the reach to the ankle.
		var hip := rig.get_bone_global_pose(thigh).origin
		var a := rig.get_bone_rest(calf).origin.length()
		var b := rig.get_bone_rest(foot).origin.length()
		var distance := hip.distance_to(ankle.origin)
		var line := hip.direction_to(ankle.origin)
		var along := (a*a - b*b + distance*distance) / (2.0 * distance)
		var knee := _stance[side + "LowerLeg"].origin.lerp(pose[side + "LowerLeg"].origin, weight)
		var pole := (knee - hip).slide(line).normalized()
		if side == "Right":
			# The trailing leg nearly straightens at lift-off. Interpolate its bend
			# directions instead of steering through a knee target close to the axis.
			var start_hip := _stance[&"RightUpperLeg"].origin
			var start_line := start_hip.direction_to(_stance[&"RightFoot"].origin)
			var bend := (_stance[&"RightLowerLeg"].origin - start_hip).slide(start_line)
			var forward := Vector3.RIGHT.slide(line).normalized()
			var turn := smoothstep(0.0, 0.024, phase)
			pole = bend.slide(line).normalized().slerp(forward, turn).slerp(pole, weight)
		knee = hip + along * line + pole * sqrt(maxf(0.0, a*a - along*along))
		for joint in [thigh, calf]:
			var key := rig.get_bone_name(joint)
			var basis := _stance[key].basis.slerp(pose[key].basis, weight)
			var aim := hip.direction_to(knee) if joint == thigh else knee.direction_to(ankle.origin)
			_set_rotation(rig, joint, Basis(Quaternion(basis.y.normalized(), aim)) * basis)
		_set_rotation(rig, foot, ankle.basis)
		var toes := _stance[side + "Foot"].basis.inverse() * _stance[side + "Toes"].basis
		rig.set_bone_pose_rotation(toe, toes.get_rotation_quaternion().slerp(rig.get_bone_pose_rotation(toe), roll))

	func _launch(rig: Skeleton3D, weight: float) -> void:
		var pose := {}
		for key in _stance:
			pose[key] = rig.get_bone_global_pose(rig.find_bone(key))
		var hips := rig.find_bone("Hips")
		var target := _stance[&"Hips"].interpolate_with(pose[&"Hips"], weight)
		rig.set_bone_pose_position(hips, target.origin)
		_set_rotation(rig, hips, target.basis)
		for side: String in ["Left", "Right"]:
			_step(rig, side, pose, weight)
			var key := side + "Coat"
			_set_rotation(rig, rig.find_bone(key), _stance[key].basis.slerp(pose[key].basis, weight))
		refresh_contact.call()

	func _process_modification_with_delta(_delta: float) -> void:
		var rig := get_skeleton()
		if action != _last:
			_source.clear()
			if action in ["idle", "run"] and _last in ["idle", "run"]:
				_source.assign(_shown)
			_last = action
		if action not in ["idle", "run"]:
			return
		var weight := smoothstep(0.0, LAUNCH_END if action == "run" else 0.075, phase)
		if weight >= 1.0:
			_source.clear()
		var pelvis := rig.get_bone_global_pose(rig.find_bone("Hips")).basis.get_rotation_quaternion()
		if town and action == "idle":
			for key: StringName in [&"Hips", &"LeftUpperLeg", &"LeftLowerLeg", &"LeftFoot", &"LeftToes", &"LeftCoat",
					&"RightUpperLeg", &"RightLowerLeg", &"RightFoot", &"RightToes", &"RightCoat"]:
				_stance[key] = rig.get_bone_global_pose(rig.find_bone(key))
		var baked := pelvis
		var launching := town and action == "run" and not _source.is_empty()
		if launching:
			_launch(rig, weight)
			pelvis = rig.get_bone_global_pose(rig.find_bone("Hips")).basis.get_rotation_quaternion()
		for j in _joints.size():
			var i := _joints[j]
			var target := rig.get_bone_pose_rotation(i)
			if j == 0:
				target = baked * target
			if not _source.is_empty():
				target = _source[j].slerp(target, weight)
				rig.set_bone_pose_rotation(i, pelvis.inverse() * target if j == 0 else target)
			_shown[j] = target
		if launching:
			# Swing the free arm ahead of the turning thigh without feeding a second
			# offset into the next launch if the player taps the stick repeatedly.
			var swing := smoothstep(0.0, 0.029, phase) * (1.0 - smoothstep(0.035, 0.09, phase))
			var arm := rig.find_bone("LeftUpperArm")
			var lift := Basis(Vector3.BACK, deg_to_rad(8.0) * swing)
			_set_rotation(rig, arm, lift * rig.get_bone_global_pose(arm).basis)


func _ready() -> void:
	_bind_model()
	_make_contact()
	pose("idle", 0.0)


# Keep the scene's hero and its two contact shadows. Everything under the rig,
# including the modifier's pose history, belongs to the previous skeleton.
func set_model(model: PackedScene) -> bool:
	if model == _model:
		return false
	_rig.free()
	_bone.clear()
	_rest.clear()
	_parts.clear()
	_stride = StrideBlend.new()
	_model = model
	_bind_model()
	return true


func bind_actor(actor: Dictionary) -> bool:
	var changed := set_model(actor.model)
	town_grip = actor.town_grip
	run_grip = actor.run_grip
	if changed or locomotion != actor.locomotion:
		locomotion = actor.locomotion
		reset_locomotion()
	return changed


func reset_locomotion() -> void:
	if not _hover.action.is_empty():
		_clear_hover_pose()
	_hover = Hover.new()
	_stride.reset_history()


func track_locomotion(action: String, frame: int, facing := Vector2.ZERO) -> void:
	if locomotion != Roster.Locomotion.HOVER:
		return
	if action in ["run", "idle"]:
		# A standalone pose sample uses the displayed actor's world heading.
		_hover.sample(action, frame, Vector2.RIGHT.rotated(-rotation.y) if facing == Vector2.ZERO else facing)
	elif not _hover.action.is_empty():
		reset_locomotion()


func _bind_model() -> void:
	_rig = _model.instantiate()
	add_child(_rig)
	_skeleton = _rig.get_node("Armature/Skeleton3D")
	_stride.town = town_stance
	_stride.refresh_contact = _update_contact
	_skeleton.add_child(_stride)
	_player = _rig.get_node("AnimationPlayer")
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_face = ShaderMaterial.new()
	_face.shader = TOON
	for i in _skeleton.get_bone_count():
		_bone[_skeleton.get_bone_name(i)] = i
		_rest.append(_skeleton.get_bone_global_rest(i).basis)
	if _bind_parts():
		set_appearance(0, 0, 0)
	else:
		_rig.hide()


func _bind_parts() -> bool:
	var missing := Wardrobe.all_parts()
	var parts: Dictionary[String, MeshInstance3D] = {}
	for part: MeshInstance3D in _rig.find_children("*", "MeshInstance3D", true, false):
		var key := str(part.name)
		if key not in missing:
			push_error("Unexpected or duplicate hero part: " + key)
			return false
		if part.mesh == null or part.skin == null or part.get_node_or_null(part.skeleton) != _skeleton:
			push_error("Invalid hero mesh or skeleton binding: " + key)
			return false
		parts[key] = part
		missing.erase(key)
	if not missing.is_empty():
		push_error("Missing hero parts: " + ", ".join(missing))
		return false
	var face_mesh: Mesh = parts.Face.mesh
	if face_mesh.get_surface_count() != 1 or not (face_mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2):
		push_error("Expected a single Face surface with expression UV2: " + _model.resource_path)
		return false
	_parts = parts
	var material := ShaderMaterial.new()
	material.shader = TOON
	var outline := ShaderMaterial.new()
	outline.shader = TOON
	outline.set_shader_parameter("silhouette", true)
	material.next_pass = outline
	var hair_material := ShaderMaterial.new()
	hair_material.shader = TOON
	hair_material.set_shader_parameter("hair", true)
	hair_material.next_pass = outline
	for key: String in _parts:
		_parts[key].material_override = hair_material if key in Wardrobe.VARIANTS.hair else material
	_face.next_pass = outline
	_parts.Face.material_override = _face
	_skeleton.skeleton_updated.connect(_orient_face)
	return true


func _orient_face() -> void:
	# Compatibility skinning precedes vertex(). Use the final Head rotation, including the stride blend.
	var i: int = _bone.Head
	var axes := _skeleton.get_bone_global_pose(i).basis * _rest[i].transposed()
	_face.set_shader_parameter("head_axes", axes)


# Only fixed action frames advance the face. Repeated draws, hitstop and inspection sample the same pose.
# Components: lid closure, lateral gaze, brow tension, lip-corner lift.
static func face_pose(player: Fighter, idle_start := 0) -> Vector4:
	var frame := player.frame
	if player.action == "idle":
		frame -= idle_start
		# A quick close and slower release. Don't tie the intervals to the 96-frame body loop.
		var tick := frame % 1493
		var blink := 0.0
		for onset: int in [68, 312, 493, 786, 1008, 1339]:
			var t := tick - onset
			if t >= 0 and t < 11:
				blink = smoothstep(0, 3, t) * (1.0 - smoothstep(5, 11, t))
				break
		var glance := frame % 537
		var right := smoothstep(28, 33, glance) * (1.0 - smoothstep(61, 67, glance))
		var left := smoothstep(198, 204, glance) * (1.0 - smoothstep(263, 271, glance))
		var breath := sin(frame * TAU / 192.0)
		return Vector4(blink, right * 0.82 - left, 0, breath)
	if player.action == "hurt":
		var close := smoothstep(0, 2, frame) * (1.0 - smoothstep(4, 10, frame))
		return Vector4(close, 0, sin(PI * player.phase()), 0)
	if not player.move.is_empty() and player.action != "dodge":
		var focus := smoothstep(0, 5, frame) * (1.0 - smoothstep(0.65, 1, player.phase()))
		return Vector4(0.09 * focus, 0, focus, 0)
	return Vector4.ZERO


func sync_face(player: Fighter, idle_start := 0) -> void:
	_face.set_shader_parameter("expression", face_pose(player, idle_start))


func sync_defeat_face(phase: float) -> void:
	# The simulation is frozen at impact. Close during the stagger, relax the brow on the way down.
	var close := smoothstep(0.0, 0.18, phase)
	var tension := close * (1.0 - smoothstep(0.2, 0.7, phase))
	_face.set_shader_parameter("expression", Vector4(close, 0, tension, 0))


func _make_contact() -> void:
	# A tiny painted penumbra per boot, independent of the stage's lighting.
	var tex := GradientTexture2D.new()
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(0.07, 0.035, 0.10, 0.81), Color(0.07, 0.035, 0.10, 0.62),
		Color(0.07, 0.035, 0.10, 0.15), Color(0.07, 0.035, 0.10, 0.0)])
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_contact_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact_material.albedo_texture = tex
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.56, 0.37)
	plane.material = _contact_material
	for i in 2:
		var shadow := MeshInstance3D.new()
		shadow.mesh = plane
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(shadow)
		_contact.append(shadow)


func _update_contact(hover := 0.0) -> void:
	# Compatibility ignores instance transparency. Fade both overlapping planes
	# together through their shared material as they converge under the hips.
	_contact_material.albedo_color.a = lerpf(1.0, 0.22, hover)
	for i in 2:
		var side := "Right" if i == 0 else "Left"
		var rest: Basis = _rest[_bone[side + "Foot"]]
		var foot := _skeleton.get_bone_global_pose(_bone[side + "Foot"])
		var p := foot * (rest.inverse() * Vector3(0.045, -0.115, 0.0))
		# At altitude the two penumbras merge below the centre of mass.
		_contact[i].position = Vector3(p.x, 0.016 - position.y, p.z).lerp(
			Vector3(-0.055, 0.016 - position.y, 0), 0.78 * hover)
		if hover > 0.0:
			_contact[i].position = _rig.basis * _contact[i].position
		var air := clampf((p.y + position.y) / 0.46, 0.0, 1.0)
		_contact[i].transparency = 0.84 * air * (1.0 - hover)
		_contact[i].scale = Vector3(1.0 + 0.25 * air + hover, 1.0, 1.0 + 0.31 * air + 0.62 * hover)


func set_appearance(outfit: int, weapon: int, collar: int, hair: int = 0, pants: int = 0,
		boots: int = 0, base_preview: bool = false) -> void:
	var shown := Wardrobe.visible_parts({"outfit":outfit, "weapon":weapon, "collar":collar,
		"hair":hair, "pants":pants, "boots":boots}, base_preview)
	if shown.is_empty():
		return
	for key: String in _parts:
		_parts[key].visible = key in shown


func _rotate(key: StringName, delta: Basis) -> void:
	# Convert bind-space deltas into each parent's local axes, preserving bone roll.
	var index: int = _bone[key]
	var parent := _skeleton.get_bone_parent(index)
	var local := _rest[parent].transposed() * delta * _rest[index]
	_skeleton.set_bone_pose_rotation(index, local.get_rotation_quaternion())


func _turn(key: StringName, x: float, y: float, z: float) -> void:
	_rotate(key, Basis.from_euler(Vector3(x, y, z) * DEG))


func _leg(side: String, x: float, spread: float, lift := 0.0, toe_roll := 0.0) -> void:
	# Keep the sole tangent to the floor, including the rear boot in a kneel.
	var roll := toe_roll * DEG
	var ankle := maxf(0.118 * cos(roll) + 0.223 * sin(roll), 0.097 * cos(roll) + 0.23 * sin(roll))
	var drop := _skeleton.get_bone_pose_position(_bone.Hips).y - ankle - lift
	var length := sqrt(drop * drop + spread * spread)
	var reach := minf(Vector2(length, x).length(), 0.967)
	var bend := acos(clampf((reach * reach + 0.483**2 - 0.484**2) / (2.0 * reach * 0.483), -1.0, 1.0))
	var hip := Basis(Vector3.RIGHT, -atan2(spread, drop)) * Basis(Vector3.BACK, atan2(x, length) + bend)
	var knee := Basis(Vector3.BACK, -bend - asin(0.483 / 0.484 * sin(bend)))
	_rotate(side + "UpperLeg", hip)
	_rotate(side + "LowerLeg", knee)
	_rotate(side + "Foot", (hip * knee).transposed() * Basis(Vector3.BACK, -roll))


func _equipment(blade: Basis, flutter: float, scarf: float, breath: float,
		ripple := 0.0, sway := 0.0) -> void:
	_turn("RightCoat", -3.0 + sway, 0, flutter * 1.14 + ripple)
	_turn("LeftCoat", 3.0 + sway, 0, flutter * 0.86 - ripple)
	_turn("Scarf", 0, breath * 7.0, scarf)
	_grasp(blade)
	_update_contact()


func _grasp(blade: Basis) -> void:
	# Bend the wrist across the hilt rather than driving the pommel up the sleeve.
	var forearm := _skeleton.get_bone_global_pose(_bone.RightLowerArm).basis
	var axis: Vector3 = _rest[_bone.RightLowerArm] * forearm.transposed() * blade.x
	var palm := Vector3.DOWN.slide(axis).normalized()
	var across := -axis.normalized()
	_rotate("RightHand", Basis(across, -palm, across.cross(-palm)))
	var wrist := _skeleton.get_bone_global_pose(_bone.RightHand)
	var grip := wrist.basis.inverse() * blade * _rest[_bone.Grip]
	_skeleton.set_bone_pose_rotation(_bone.Grip, grip.get_rotation_quaternion())


func _stop_jog() -> void:
	if _player.is_playing():
		_player.stop()
		_skeleton.reset_bone_poses()


func _torso(lean: float, twist: float, nod: float) -> void:
	_turn("Spine", 0, twist * 0.4, lean * 0.64)
	_turn("Chest", 0, twist * 0.6, lean * 0.36)
	_turn("Neck", 0, -5, -lean * 0.28)
	_turn("Head", -3, -24 - twist * 0.72, -lean * 0.44 + nod)


func _resting_stance(breath: float, cycle: float) -> void:
	# Match the two hip-to-ankle reaches. The ribcage breathes above a quiet
	# pelvis: near extension even a millimetre of bob visibly pumps the knees.
	var shift := 0.1095
	_skeleton.set_bone_pose_position(_bone.Hips, Vector3(shift, 1.0715, 0.0))
	_turn("Spine", 1, -3, -2.0 + 0.6 * breath)
	_turn("Chest", -2, -5.0 + breath, 2.0)
	_turn("Neck", 0, -4, -2)
	_turn("Head", 0, -6.0 - breath, -0.6 * breath)
	_turn("LeftUpperArm", 9, -4, -9.0 + breath)
	_turn("LeftLowerArm", -2, 0, 17.0 - 1.5 * breath)
	var blade: Basis
	match town_grip:
		Roster.TownGrip.RAISED:
			# Keep the short blade high at the hip, guard outside the sleeve.
			_turn("RightUpperArm", -18, 3, -22.0 - breath)
			_turn("RightLowerArm", 2, 0, 31.0 + 1.5 * breath)
			blade = Basis(Vector3.UP, 0.44) * Basis(Vector3.BACK, (189.0 + 0.3 * breath) * DEG)
		Roster.TownGrip.TRAILING:
			_turn("RightUpperArm", -14, -3, -16.0 - breath)
			_turn("RightLowerArm", 3, 0, 17.0 + 1.5 * breath)
			blade = Basis(Vector3.UP, 0.24) * Basis(Vector3.BACK, (207.5 + 0.3 * breath) * DEG)
	# Solve in each boot's heading so the knee tracks its toe without sliding the ankle.
	for side: String in ["Right", "Left"]:
		var rear := side == "Right"
		# Keep the leading toe over the launch pivot, bring the rear boot under the hip.
		var heading := Basis(Vector3.UP, (-12.0 if rear else 0.0) * DEG)
		var offset := Vector3(-0.027 if rear else 0.260, 0.0, 0.064 if rear else 0.004)
		var target := heading.transposed() * (offset - Vector3.RIGHT * shift)
		_leg(side, target.x, target.z)
		var thigh: int = _bone[side + "UpperLeg"]
		var hip := _skeleton.get_bone_global_pose(thigh).basis * _rest[thigh].transposed()
		_rotate(side + "UpperLeg", heading * hip)
	# Let the hem settle a little later than the chest on each breath.
	var drape := -1.4 + 0.9 * sin(cycle - 0.4)
	_equipment(blade, drape, 9.0 + 2.0 * breath, breath * 0.5,
		0.25 * sin(cycle - 1.4), 0.25 * sin(cycle - 1.38) - 0.25)


func pose_move(fighter: Fighter) -> void:
	track_locomotion(fighter.action, fighter.frame)
	if fighter.action == "dodge":
		pose("dodge", fighter.phase())
		return
	_stop_jog()
	_stride.action = fighter.action
	_stride.phase = fighter.phase()
	_form.sample(fighter)
	var body := _form.body
	var feet := _form.feet
	var arm := _form.arm
	var guard := _form.guard
	var edge := _form.edge * DEG
	_skeleton.set_bone_pose_position(_bone.Hips, Vector3(body.x, body.y, 0))
	_torso(body.z, body.w, -5.0 + _form.look)
	_turn("RightUpperArm", arm.y, arm.z, arm.x)
	_turn("RightLowerArm", 4, 0, arm.w)
	_turn("LeftUpperArm", guard.y, -5, guard.x)
	_turn("LeftLowerArm", -8, 0, guard.z)
	_leg("Right", feet.y - body.x, 0.126, maxf(feet.w, 0.0), feet.z)
	_leg("Left", feet.x - body.x, -0.126, maxf(-feet.w, 0.0))
	# Open the free arm as the wrist passes the raised knee in a low lunge.
	var wrist := _skeleton.get_bone_global_pose(_bone.LeftHand).origin
	var knee := _skeleton.get_bone_global_pose(_bone.LeftLowerLeg).origin
	var clearance := 1.0 - smoothstep(0.08, 0.16, wrist.distance_to(knee))
	if clearance > 0.0:
		_turn("LeftUpperArm", guard.y + 10.0 * clearance, -5, guard.x)
	var blade := Basis(Vector3.UP, -edge.x) * Basis(Vector3.BACK, edge.y) * Basis(Vector3.RIGHT, edge.z)
	_equipment(blade, _form.coat, _form.scarf, _form.sway)


# Blend from the current grounded pose, not from the last render. The leg
# rotations below describe suspended limbs, with no planted-foot IK or stride.
func _float_joint(key: StringName, x: float, y: float, z: float, weight: float) -> void:
	var i: int = _bone[key]
	var ground := _skeleton.get_bone_pose_rotation(i)
	_turn(key, x, y, z)
	_skeleton.set_bone_pose_rotation(i, ground.slerp(_skeleton.get_bone_pose_rotation(i), weight))


# These channels are unused by the grounded and combat poses. Restore them
# before sampling the ground grip too, so it never depends on the last draw.
func _clear_hover_pose() -> void:
	_rig.rotation.y = 0.0
	for key: StringName in [&"LeftShoulder", &"RightShoulder", &"LeftHand"]:
		_skeleton.reset_bone_pose(_bone[key])


func _hover_pose() -> void:
	var grip := _skeleton.get_bone_global_pose(_bone.Grip).basis * _rest[_bone.Grip].transposed()
	var lift := _hover.lift
	var trail := _hover.trail
	var cycle := _hover.ticks * TAU / (2.4 * Fighter.HZ)
	var wave := sin(cycle - 0.6)
	var silk := sin(cycle - 1.4)
	var flow := sin(cycle - 2.1)
	var bank := _hover.bank
	var wake := _hover.wake
	var sway := cos(cycle - 0.6)
	# Only the model eases into a new heading. The actor, camera target and
	# strike direction stay on the simulation heading even during a reversal.
	_rig.rotation.y = _hover.yaw_lag
	var hips := _skeleton.get_bone_pose_position(_bone.Hips)
	var target := Vector3(0.045 + 0.012 * silk, 1.361 + 0.022 * wave, 0.013 * sway + 0.024 * bank)
	_skeleton.set_bone_pose_position(_bone.Hips, hips.lerp(target, lift))
	# Lead with the gaze, bank through the ribs and counterbalance at the neck.
	_float_joint("Spine", 1 + sway + 5 * bank, -5 - 3 * bank, -5 + 1.5 * wave, lift)
	_float_joint("Chest", -1 + 1.5 * silk + 2 * bank, -6 + 3 * sway - 4 * bank, 1 + silk, lift)
	_float_joint("Neck", -0.7 * silk - 2 * bank, 2 - 3 * bank, 1 - 0.6 * wave, lift)
	_float_joint("Head", -0.6 * sway - 2.5 * bank, 4 - 2 * sway - 5 * bank, 2 - silk - 0.6 * wave, lift)
	# A soft leading ankle and a longer line to the trailing toe. The two
	# knees never trade places; both float with the same slow swell.
	_float_joint("LeftUpperLeg", -1, 0, 5 + silk, lift)
	_float_joint("LeftLowerLeg", 0, 0, -7, lift)
	_float_joint("LeftFoot", 0, 0, -31 + flow, lift)
	_float_joint("RightUpperLeg", 1, -6, -13 + silk, lift)
	_float_joint("RightLowerLeg", 0, 0, -17, lift)
	_float_joint("RightFoot", 0, 0, -6 + flow, lift)
	# The open hand balances the trailing pole. Lead at the clavicles; the
	# flared cuffs are skinned to the forearms, not separate cloth bones.
	var sleeve := lerpf(lift, trail, 0.7)
	_float_joint("LeftShoulder", 2 + 2 * wave, -4 + 2 * sway, 0, lift)
	_float_joint("RightShoulder", 2 + 1.5 * wave, -4 - 2 * sway, 0, lift)
	_float_joint("LeftUpperArm", 30 + 5 * silk + 5 * bank, -8, -13 + 6 * wave, lift)
	_float_joint("LeftLowerArm", -5 + 3 * flow, -4 * wake, 54 + 7 * flow, sleeve)
	_float_joint("LeftHand", -7, 8 + 6 * flow, -22 + 5 * sin(cycle - 2.6), trail)
	_float_joint("RightUpperArm", -23 + 3 * silk - 3 * bank, -5, -21 + 4 * silk, lift)
	_float_joint("RightLowerArm", 4 - 2 * flow, 3 * wake, 45 + 5 * flow, sleeve)
	# Both long hair variants blend progressively onto Scarf and the two
	# coat bones. Let their ends travel outward after the shoulders roll.
	var drift := 8 * flow + 14 * wake
	_float_joint("LeftCoat", 5 + drift, -drift, -29 + 9 * flow, trail)
	_float_joint("RightCoat", -5 + drift, -drift, -33 + 9 * flow, trail)
	_float_joint("Scarf", drift, -0.5 * drift, 6 + 10 * silk, trail)
	var yaw: float = run_grip.yaw + (4 * silk + 7 * wake) * DEG
	var tilt: float = run_grip.tilt_deg + 5 * flow - 4 * wake
	var blade := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, tilt * DEG)
	_grasp(grip.slerp(blade, lift))
	_update_contact(lift)


func pose(action: String, phase: float, frame := 0) -> void:
	track_locomotion(action, frame)
	if locomotion == Roster.Locomotion.HOVER:
		_clear_hover_pose()
	_stride.action = action
	_stride.phase = phase
	var breath := sin(phase * TAU)
	if locomotion == Roster.Locomotion.HOVER and (action == "run" or _hover.lift > 0.0 or _hover.trail > 0.0):
		_stride.action = "hover"
		_stop_jog()
		_ground_pose("idle", _hover.ground_cycle / TAU)
		_hover_pose()
		return
	if action == "run":
		if not _player.is_playing():
			_player.play(RUN_CLIP)
		_player.seek(phase * _player.current_animation_length, true, true)
		var blade := Basis(Vector3.UP, run_grip.yaw) * Basis(Vector3.BACK, (run_grip.tilt_deg + 3.0 * breath) * DEG)
		# One rebound per footfall, with a slower alternating pull across
		# the seam. Both follow distance, even at half speed or on seek.
		var cycle := phase * TAU
		var step := 2.0 * cycle - 0.45
		var drape := -39.0 + 3.75 * sin(step) + 0.7 * sin(cycle - 0.67)
		var ripple := 1.1 + 2.9 * sin(cycle - 0.4) + 1.1 * cos(step)
		_equipment(blade, drape, 31.0 + breath * 4.0, breath, ripple, -2.8 * sin(cycle - 0.88))
		return
	_stop_jog()
	_ground_pose(action, phase)


func _ground_pose(action: String, phase: float) -> void:
	var breath := sin(phase * TAU)
	if action == "idle" and town_stance:
		_resting_stance(breath, phase * TAU)
		return
	var recoil := sin(PI * pow(phase, 0.57)) if action == "hurt" else 0.0
	var shift := -0.09 * recoil
	var height := 0.988 + 0.012 * breath - 0.055 * recoil
	var lean := -7.0 + 2.0 * breath + 28.0 * recoil
	# Only the upper body opens toward the side camera. Feet always face +X.
	var twist := -19.0 + 2.0 * breath
	var nod := -5.0
	var shoulder := -35.0 - 3.0 * breath - 21.0 * recoil
	var spread := -44.0 - 3.0 * recoil
	var elbow := 26.0 + 5.0 * breath
	var guard := 15.0 + 4.0 * breath + 59.0 * recoil
	var guard_spread := -8.0
	var angle := 202.0 + 3.0 * breath - 20.0 * recoil
	var flutter := 2.0 * breath
	var scarf := 0.9 * breath
	var yaw := 0.30
	var rear := -0.267
	var front := 0.267
	var roll := 0.0
	var lift := 0.0
	if action == "dodge":
		# A low passing step with the weapon trailing, independent of the jog.
		var dash := smoothstep(0.0, 0.26, phase) * (1.0 - smoothstep(0.64, 1.0, phase))
		var glide := sin(PI * phase)
		shift += 0.105 * dash
		height -= 0.21 * dash
		lean -= 41.0 * dash
		twist += 6.0 * dash
		shoulder += 12.0 * dash
		spread += 10.0 * dash
		elbow -= 8.0 * dash
		guard += 84.0 * dash
		angle -= 35.0 * dash
		yaw += 0.4 * dash
		flutter -= 43.0 * dash
		scarf += 31.0 * dash
		rear -= 0.265 * dash
		front += 0.23 * dash
		roll = 49.0 * dash
		lift = 0.078 * glide * glide
	elif action == "defeat":
		# Stagger, drop onto the rear knee, then bow and keep the final pose.
		var stagger := sin(PI * smoothstep(0.0, 0.49, phase))
		var kneel := smoothstep(0.17, 0.71, phase)
		var bow := smoothstep(0.46, 0.96, phase)
		shift -= 0.12 * stagger
		height = lerpf(height - 0.066 * stagger, 0.518, kneel)
		lean += 24.0 * stagger - 31.0 * bow
		nod -= 40.0 * bow
		twist += 10.0 * kneel
		shoulder += 78.0 * kneel
		spread += 10.0 * kneel
		elbow -= 14.0 * bow
		guard += 31.0 * kneel
		guard_spread += 8.0 * kneel
		angle = lerpf(angle - 12.0 * stagger, 183.0, kneel)
		yaw += 0.29 * kneel
		flutter -= 41.0 * kneel
		scarf += 43.0 * bow
		rear = lerpf(rear, -0.46, kneel)
		front = lerpf(front, 0.46, kneel)
		roll = 76.0 * kneel
	_skeleton.set_bone_pose_position(_bone.Hips, Vector3(shift, height, 0))
	_torso(lean, twist, nod)
	_turn("RightUpperArm", spread, 0, shoulder)
	_turn("RightLowerArm", 4, 0, elbow)
	_turn("LeftUpperArm", 19, -5, guard)
	_turn("LeftLowerArm", guard_spread, 0, 43)
	_leg("Right", rear - shift, 0.126, lift, roll)
	_leg("Left", front - shift, -0.126)
	_equipment(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, angle * DEG), flutter, scarf, breath)
