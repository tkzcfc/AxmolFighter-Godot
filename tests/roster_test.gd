extends SceneTree
## Godot --headless --path . --script res://tests/roster_test.gd

const Main := preload("res://main.gd")
const SCENE := preload("res://main.tscn")
const NAMES := ["神月", "LING", "莉莉姆"]
const MODELS := ["res://hero/swordsman.glb", "res://hero/ling.glb", "res://hero/lilim.glb"]
const HAIR_BONES := [&"Head", &"Chest", &"Scarf", &"LeftCoat", &"RightCoat"]
const BONES := ["Root", "Hips", "Spine", "Chest", "Neck", "Head", "Grip", "Scarf",
	"LeftCoat", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes",
	"RightCoat", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]
const SLOTS := ["Suit", "Blade", "Collar", "Hair", "Pants", "Boots"]
const FIELDS := ["outfit", "weapon", "collar", "hair", "pants", "boots"]
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
const SAVED := [21, 42, 51]
const DT := 1.0 / 60.0

var main: Main
var geometry := {}
var signatures := {}
var combinations := 0
var frames := 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	frames += 1
	if frames > 60:
		push_error("Roster test interrupted")
		quit(2)
	return false


func _run() -> void:
	main = SCENE.instantiate()
	root.add_child(main)
	main.set_process(false)
	main.set_physics_process(false)
	var passed := await _exercise()
	main.free()
	if not passed or combinations != 192:
		push_error("Roster failed after %d combinations" % combinations)
		quit(1)
		return
	print("Roster passed: 3 distinct models, 192 outfits and previews, memory, lock and both returns")
	quit(0)


func _fail(message: String) -> bool:
	push_error(message)
	return false


func _key(code: Key, hold := 0) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if pressed:
			for i in hold:
				main._physics_process(DT)
				main._process(DT)
	main._process(DT)


func _mouse(button: MouseButton, point := Vector2.ZERO) -> void:
	if button == MOUSE_BUTTON_LEFT:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button == MOUSE_BUTTON_LEFT else 0
		event.pressed = pressed
		root.push_input(event, true)
	main._process(DT)


func _exercise() -> bool:
	if not _state(0, 0, false, false): return false
	_key(KEY_C)
	# Identical choices must still replace the model.
	for actor in [1, 2, 0]:
		_key(KEY_TAB)
		if not _state(actor, 0): return false
	var camera := root.get_camera_3d()
	var full := camera.size
	for i in 12: _mouse(MOUSE_BUTTON_WHEEL_UP)
	_key(KEY_D, 20)
	for i in 90: main._process(DT)
	var zoom := camera.size
	var angle := main._hero.rotation.y
	if zoom >= full or is_zero_approx(angle): return _fail("Expected rotated wardrobe close-up")
	for actor in 3:
		# A Gray walk exercises every pair of normal/preview states with one key per change.
		var mask := 0
		for i in 64:
			var next := i ^ (i >> 1)
			for slot in 6:
				if (next ^ mask) == (1 << slot): _key(KEYS[slot])
			mask = next
			if not _state(actor, mask): return false
			_key(KEY_B)
			if not _state(actor, mask, true): return false
			combinations += 1
		for slot in 6:
			if (mask ^ SAVED[actor]) & (1 << slot): _key(KEYS[slot])
		_key(KEY_B)
		if not _state(actor, SAVED[actor], true): return false
		if actor == 1:
			await process_frame
			var ui := main._hud._ui
			if not ui.targets.has("next_actor"): return _fail("Missing next_actor target")
			var point := ui.get_global_transform_with_canvas() * ui.targets.next_actor.get_center()
			if not root.get_visible_rect().has_point(point): return _fail("Offscreen next_actor")
			_mouse(MOUSE_BUTTON_LEFT, point)
		else:
			_key(KEY_TAB)
		for i in 90: main._process(DT)
		if not is_equal_approx(camera.size, zoom) or not is_equal_approx(main._hero.rotation.y, angle):
			return _fail("Switch reset wardrobe turn or zoom")
		if not _state((actor + 1) % 3, SAVED[0] if actor == 2 else 0): return false
	for actor in [1, 2]:
		_key(KEY_TAB)
		if not _state(actor, SAVED[actor]): return false
		if not _challenge(actor, "win" if actor == 1 else "loss"): return false
		_key(KEY_C)
		if not _state(actor, SAVED[actor]): return false
	_key(KEY_TAB)
	return _state(0, SAVED[0])


func _challenge(actor: int, outcome: String) -> bool:
	var game := main._game
	var mask: int = SAVED[actor]
	_key(KEY_ESCAPE)
	if not _state(actor, mask, false, false): return false
	_key(KEY_W, 106)
	_key(KEY_E)
	if not _state(actor, mask, false, false, "dungeon"): return false
	_key(KEY_TAB)
	if not game.locked: return _fail("Dungeon Tab failed to lock")
	for key: Key in [KEY_C, KEY_1, KEY_B]:
		_key(key)
		if not _state(actor, mask, false, false, "dungeon"): return false
	# Only shorten combat; the result and return go through the normal scene paths.
	var defeated := game.enemy if outcome == "win" else game.hero
	defeated.hp = 0
	main._physics_process(DT)
	main._process(DT)
	if game.result != outcome: return _fail("Expected " + outcome)
	_key(KEY_TAB)
	if not _state(actor, mask, false, false, "dungeon"): return false
	_key(KEY_ENTER)
	return _state(actor, mask, false, false)


func _state(actor: int, mask: int, preview := false, wardrobe := true, place := "town") -> bool:
	var data := main._game.hud_data()
	var label := "%s %s mask=%d preview=%s" % [NAMES[actor], place, mask, preview]
	if not _model(actor, mask, preview, label): return false
	if main._game.get("actor_index") != actor or data.get("actor_index") != actor \
			or data.get("actor_name") != NAMES[actor] or data.get("fittings") == null \
			or data.wardrobe != wardrobe or data.place != place or data.base_preview != preview or main._hud._data != data:
		return _fail("Wrong actor, HUD or mode: " + label)
	for slot in 6:
		if data.get(FIELDS[slot]) != ((mask >> slot) & 1): return _fail("Wrong HUD selection: " + label)
	return true


func _model(actor: int, mask: int, preview: bool, label: String) -> bool:
	var rigs := main._hero.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1: return _fail("Expected exactly one character rig: " + label)
	var rig: Skeleton3D = rigs[0]
	var model: Node = rig
	while model != main._hero and model.scene_file_path.is_empty(): model = model.get_parent()
	if model.scene_file_path != MODELS[actor] or rig.get_bone_count() != BONES.size():
		return _fail("Wrong model or bone count: " + label)
	for bone: String in BONES:
		if rig.find_bone(bone) < 0: return _fail("Missing bone " + bone + ": " + label)
	var expected := {"Body": true, "Face": true, "Gloves": true, "BaseTop": preview, "BaseLegs": preview}
	for slot in 6:
		for variant in 2:
			expected[SLOTS[slot] + str(variant)] = variant == ((mask >> slot) & 1) and not (preview and slot in [0, 2, 4])
	var shape := {}
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var key := str(part.name)
		if not expected.has(key) or expected[key] != part.is_visible_in_tree() or not part.skin \
				or part.get_node_or_null(part.skeleton) != rig or not part.mesh or not part.mesh.get_surface_count():
			return _fail("Wrong or duplicate part " + key + ": " + label)
		expected.erase(key)
		# Compare actual vertex streams, not resource IDs or exported file names.
		if not geometry.has(part.mesh):
			if key in ["Face", "Hair0", "Hair1"]:
				var long_hair := actor == 2 and key != "Face"
				if not _head_skin(part, rig, long_hair):
					return _fail("Invalid head or long hair weights for " + key + ": " + label)
			var surfaces := []
			for i in part.mesh.get_surface_count():
				surfaces.append(hash(part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]))
			geometry[part.mesh] = surfaces
		shape[key] = geometry[part.mesh]
	if not expected.is_empty(): return _fail("Missing parts: " + label)
	if not signatures.has(actor) and shape in signatures.values(): return _fail("Duplicate model geometry: " + label)
	if signatures.get(actor, shape) != shape: return _fail("Changed model geometry: " + label)
	signatures[actor] = shape
	return true


func _head_skin(part: MeshInstance3D, rig: Skeleton3D, long_hair: bool) -> bool:
	# Vertex joint indices address Skin binds, not the skeleton's bone order.
	var bones: Array[StringName] = []
	for i in part.skin.get_bind_count():
		var key := part.skin.get_bind_name(i)
		var bone := rig.find_bone(key) if key != &"" else part.skin.get_bind_bone(i)
		if bone < 0 or bone >= rig.get_bone_count(): return false
		bones.append(rig.get_bone_name(bone))
	var lower := 0
	var coat := Vector2.ZERO
	for surface in part.mesh.get_surface_count():
		var arrays := part.mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null: return false
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := 8 if weights.size() == vertices.size() * 8 else 4
		if vertices.is_empty() or weights.size() != vertices.size() * stride or binds.size() != weights.size():
			return false
		for v in vertices.size():
			var p := vertices[v]
			if not p.is_finite(): return false
			var loose := long_hair and p.x <= 0.0 and p.y < 2.1
			var total := 0.0
			var influence := {}
			for j in range(v * stride, (v + 1) * stride):
				var w := weights[j]
				if w == 0: continue
				if not is_finite(w) or w < 0 or binds[j] < 0 or binds[j] >= bones.size(): return false
				var bone := bones[binds[j]]
				if bone != &"Head" and (not loose or bone not in HAIR_BONES): return false
				influence[bone] = influence.get(bone, 0.0) + w
				total += w
			if absf(total - 1.0) > 0.001: return false
			# Below the shoulders each lock follows the chest, with both sides represented overall.
			if loose and p.y < 1.5:
				if influence.get(&"Head", 0.0) < 0.05 or influence.get(&"Chest", 0.0) < 0.4 \
						or influence.get(&"Scarf", 0.0) < 0.03: return false
				coat += Vector2(influence.get(&"LeftCoat", 0.0), influence.get(&"RightCoat", 0.0))
				lower += 1
	return not long_hair or (lower > 0 and minf(coat.x, coat.y) >= 0.01 * lower)
