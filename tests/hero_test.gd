extends SceneTree

const Hero := preload("res://hero/hero.gd")
const Combat := preload("res://game/combat.gd")
const Fighter := preload("res://game/fighter.gd")
const Session := preload("res://game/session.gd")
const PARTS := ["Body", "Suit0", "Suit1", "Blade0", "Blade1", "Collar0", "Collar1"]
var _hero := Hero.new()
var _rig: Skeleton3D
var _parts: Dictionary[String, MeshInstance3D] = {}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> bool:
	if not ok:
		_failures += 1
		push_error(message)
	return ok


func _run() -> void:
	root.add_child(_hero)
	var rigs := _hero.find_children("*", "Skeleton3D", true, false)
	if _check(rigs.size() == 1, "Expected one shared hero skeleton"):
		_rig = rigs[0]
		for key: String in PARTS:
			var matches := _hero.find_children(key, "MeshInstance3D", true, false)
			if _check(matches.size() == 1, "Expected one mesh: " + key):
				_parts[key] = matches[0]
				_check(_bound(_parts[key]), "Invalid skin or weights: " + key)
		for bone: String in ["RightHand", "Grip", "RightFoot", "LeftFoot", "Head", "Scarf"]:
			_check(_rig.find_bone(bone) >= 0, "Missing bone: " + bone)
	if _failures == 0:
		_check_combinations()
		_check_motion()
		_check_moves()
		_check_transitions()
		_check_finisher()
	_hero.free()
	print("Hero regression failures: %d" % _failures)
	quit(1 if _failures else 0)


# Vertex indices address the Skin bind table, not necessarily the skeleton's bone order.
func _bound(part: MeshInstance3D) -> bool:
	if part.get_node_or_null(part.skeleton) != _rig or part.skin == null or part.mesh == null:
		return false
	var bones := PackedInt32Array()
	for i in part.skin.get_bind_count():
		var key := part.skin.get_bind_name(i)
		var bone := _rig.find_bone(key) if key != &"" else part.skin.get_bind_bone(i)
		if bone < 0 or bone >= _rig.get_bone_count() or not part.skin.get_bind_pose(i).is_finite():
			return false
		bones.append(bone)
	var grip := _rig.find_bone("Grip")
	var blade := part.name in [&"Blade0", &"Blade1"]
	var influences := {}
	var blended := false
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			return false
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		var stride := 8 if weights.size() == count * 8 else 4
		if count == 0 or indices.size() != weights.size() or weights.size() != count * stride:
			return false
		for start in range(0, weights.size(), stride):
			var total := 0.0
			var first := -1
			for i in range(start, start + stride):
				if weights[i] == 0.0:
					continue
				if not is_finite(weights[i]) or weights[i] < 0 or indices[i] < 0 or indices[i] >= bones.size():
					return false
				var bone := bones[indices[i]]
				influences[_rig.get_bone_name(bone)] = true
				if blade and bone != grip:
					return false
				blended = blended or (first >= 0 and first != bone)
				first = bone
				total += weights[i]
			if absf(total - 1.0) > 0.001:
				return false
	if part.name == &"Collar0":
		# A standing collar may be rigidly weighted to the upper torso.
		return influences.has(&"Chest") or influences.has(&"Neck")
	if part.name == &"Collar1":
		return blended and influences.has(&"Scarf")
	return not influences.is_empty() and (blade or blended)


func _check_combinations() -> void:
	var fighter := Fighter.new(Vector2.ZERO, Vector2.RIGHT, Combat.HERO_STRIDE)
	fighter.cast(Combat.Moves.new().normals.back(), fighter.facing)
	fighter.frame = fighter.move.hits.front().at
	_hero.pose_move(fighter)
	var contact := _snapshot()
	for outfit in 2:
		for weapon in 2:
			for collar in 2:
				_hero.set_appearance(outfit, weapon, collar)
				_hero.pose("idle", 0.0)
				_hero.pose_move(fighter)
				_check(_same(contact, _snapshot()), "Equipment changed the contact pose")
				var shown := ["Body", "Suit%d" % outfit, "Blade%d" % weapon, "Collar%d" % collar]
				for key: String in PARTS:
					var mesh := _parts[key]
					_check(mesh.is_visible_in_tree() == (key in shown), "Wrong visibility for %s: %s" % [key, shown])
					_check(mesh.get_node_or_null(mesh.skeleton) == _rig, "Changing equipment detached " + key)


func _check_motion() -> void:
	var hand := _rig.find_bone("RightHand")
	var grip := _rig.find_bone("Grip")
	var right := _rig.find_bone("RightFoot")
	var left := _rig.find_bone("LeftFoot")
	var head := _rig.find_bone("Head")
	_check(_rig.get_bone_parent(grip) == hand, "Grip must be attached to RightHand")
	var socket := _rig.get_bone_rest(grip).origin
	var run_samples := PackedVector3Array()
	for action: String in ["idle", "run", "dodge", "hurt", "defeat"]:
		var start := Vector3.ZERO
		var excursion := 0.0
		var run_difference := 0.0
		for step in 9:
			_hero.pose(action, step / 8.0)
			for bone in _rig.get_bone_count():
				var pose := _rig.get_bone_global_pose(bone)
				if not _check(pose.is_finite() and absf(pose.basis.determinant()) > 0.0001,
						"Invalid %s pose: %s" % [action, _rig.get_bone_name(bone)]):
					return
			var point := _rig.get_bone_global_pose(grip).origin
			var head_pos := _rig.get_bone_global_pose(head).origin
			if action == "run":
				run_samples.append(head_pos)
				# Relative stride excludes whole-body bobbing and unrelated accessory motion.
				point = _rig.get_bone_global_pose(right).origin - _rig.get_bone_global_pose(left).origin
			elif action in ["dodge", "defeat"]:
				point = head_pos
				run_difference = maxf(run_difference, point.distance_to(run_samples[step]))
				if action == "defeat" and step == 8:
					_check(point.y < start.y - 0.1, "Defeat did not settle below the starting pose")
			var expected := _rig.get_bone_global_pose(hand) * socket
			_check(_rig.get_bone_global_pose(grip).origin.distance_to(expected) < 0.001, "Grip detached during " + action)
			if step == 0:
				start = point
			excursion = maxf(excursion, point.distance_to(start))
		if action in ["run", "dodge", "defeat"]:
			_check(excursion > 0.05, "No meaningful motion during " + action)
		if action == "dodge":
			_check(run_difference > 0.05, "Dodge reused the run cycle")


func _snapshot() -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for i in _rig.get_bone_count():
		poses.append(_rig.get_bone_global_pose(i))
	return poses


func _same(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	for i in a.size():
		if not a[i].is_equal_approx(b[i]):
			return false
	return true


func _distinct(a: PackedVector3Array, b: PackedVector3Array) -> bool:
	if a.size() != b.size():
		return true
	for i in a.size():
		if a[i].distance_to(b[i]) > 0.12:
			return true
	return false


func _check_moves() -> void:
	var moves := Combat.Moves.new()
	var fighter := Fighter.new(Vector2.ZERO, Vector2.RIGHT, Combat.HERO_STRIDE)
	var grip := _rig.find_bone("Grip")
	var hand := _rig.find_bone("RightHand")
	var socket := _rig.get_bone_rest(grip).origin
	var unbind := _rig.get_bone_global_rest(grip).basis.transposed()
	_hero.pose("idle", 0.0)
	var ready := _snapshot()
	var frames := 0
	var contacts := 0
	var specs := moves.normals + moves.fixed.values() + moves.skills
	var signatures: Dictionary[String, PackedVector3Array] = {}
	for spec: Dictionary in specs:
		fighter.cast(spec, fighter.facing)
		var beats: Array[int] = []
		for hit: Dictionary in spec.hits:
			beats.append(hit.at)
		if spec.has("field_at"):
			beats.append(spec.field_at)
		var previous := ready
		var signature := PackedVector3Array()
		for frame in fighter.duration + 1:
			if frame > 0:
				fighter.advance()
			# Exercise the full score here; real hit gating is tested separately.
			if frame in beats and not spec.has("field_at"):
				fighter.hits += 1
			_hero.pose_move(fighter)
			var label := "%s:%d" % [spec.id, frame]
			var poses := _snapshot()
			for i in poses.size():
				if not _check(poses[i].is_finite() and poses[i].basis.determinant() > .99, "Broken pose " + label):
					return
			var point := poses[grip].origin
			_check(point.distance_to(poses[hand] * socket) < .0001, "Grip detached " + label)
			var blade := poses[grip].basis * unbind
			var tip := point + blade * Vector3(1.551, .151, 0)
			var short_tip := point + blade.x * 1.44
			var axis := (previous[grip].basis * unbind).x
			_check(minf(tip.y, short_tip.y) > 0.0, "Sword below ground " + label)
			_check(point.distance_to(previous[grip].origin) < 0.5, "Grip jumped " + label)
			_check(blade.x.angle_to(axis) < deg_to_rad(50), "Blade flipped " + label)
			if frame in beats:
				signature.append(point)
				signature.append(tip)
				contacts += 1
				_check(point.distance_to(ready[grip].origin) > .2, "Missing contact " + label)
				_hero.pose_move(fighter)
				_check(_same(poses, _snapshot()), "Repeated sample changed pose " + label)
				_hero.pose("run", .31)
				_hero.pose_move(fighter)
				_check(_same(poses, _snapshot()), "Run contaminated pose " + label)
			if frame == 0 or frame == fighter.duration:
				_check(_same(ready, poses), "Not centered " + label)
			frames += 1
			previous = poses
		for other in signatures:
			_check(_distinct(signature, signatures[other]), "Indistinct contacts: %s / %s" % [spec.id, other])
		signatures[spec.id] = signature
	print("Hero: %d moves, %d frames, %d contacts" % [specs.size(), frames, contacts])


func _check_transitions() -> void:
	var game := Session.new()
	game._change_place("dungeon")
	game.enemy.pos = game.hero.pos + Vector2.RIGHT
	game.command("attack")
	var first := game.hero.move
	game.step(float(first.hits[0].at) / Combat.HZ)
	if not _check(game.hitstop > 0, "Expected a hit before cancel"):
		return
	_hero.pose_move(game.hero)
	var contact := _snapshot()
	game.command("attack")
	for tick in game.hitstop:
		game.step(1.0 / Combat.HZ)
		_hero.pose_move(game.hero)
		_check(game.hero.frame == first.hits[0].at and _same(contact, _snapshot()), "Hitstop advanced the cut")
	game.step(float(first.cancel.x - game.hero.frame) / Combat.HZ)
	if not _check(game.hero.move_id == game.moves.normals[1].id and game.hero.frame == 0, "Buffered cancel missed"):
		return
	_hero.pose_move(game.hero)
	var cancelled := _snapshot()
	_hero.pose("idle", 0.0)
	_check(_same(cancelled, _snapshot()), "Cancelled attack left its pose behind")
	# Land an enemy blow during the second wind-up, before the blade connects.
	game.enemy.cast(game.moves.enemy_attack, Vector2.LEFT)
	game.enemy.frame = game.enemy.move.hits[0].at - 3
	game.step(2.0 / Combat.HZ)
	_check(game.hero.move_id == game.moves.normals[1].id and game.hero.frame == 2, "Missing second wind-up")
	_hero.pose_move(game.hero)
	game.step(1.0 / Combat.HZ)
	_check(game.hero.move.is_empty() and game.hero.action == "hurt", "Enemy hit did not interrupt the wind-up")
	_hero.pose(game.hero.action, game.hero.phase())
	_check(_same(cancelled, _snapshot()), "Stale attack bones at the start of hurt")
	print("Hero transitions: hitstop, buffered cancel, interruption into ", game.hero.action)


func _check_finisher() -> void:
	var game := Session.new()
	var grip := _rig.find_bone("Grip")
	var trials := 0
	for spec: Dictionary in game.moves.skills:
		if spec.hits.is_empty() or not spec.hits.back().has("requires"):
			continue
		var last: Dictionary = spec.hits.back()
		var active := Vector3.ZERO
		# Keep the final target in range for both trials. Only earlier hits differ.
		for count: int in [last.requires, last.requires - 1]:
			game._change_place("dungeon")
			game.enemy.start("idle", spec.duration + 1)
			game.hero.cast(spec, Vector2.RIGHT)
			for tick in spec.duration * 2:
				var near: bool = game.hero.hits < count or game.hero.frame + 1 == last.at
				game.enemy.pos = game.hero.pos + Vector2.RIGHT * (1.5 if near else 6.0)
				game.step(1.0 / Combat.HZ)
				if game.hero.frame == last.at:
					break
			_check(game.hero.frame == last.at, "Did not reach the conditional strike")
			_hero.pose_move(game.hero)
			var point := _rig.get_bone_global_pose(grip).origin
			if count == last.requires:
				_check(game.hero.hits == count + 1, "Expected conditional strike")
				active = point
			else:
				_check(game.hero.hits == count and point.distance_to(active) > 0.3, "Unconfirmed finisher played")
			trials += 1
			print("Hero %s at frame %d: %d prior hits, %d total" % [spec.id, last.at, count, game.hero.hits])
	_check(trials >= 2, "Missing conditional strike trials")
