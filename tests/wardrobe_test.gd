extends SceneTree
## Run after import: Godot --headless --path . --script res://tests/wardrobe_test.gd

const Main := preload("res://main.gd")
const SCENE := preload("res://main.tscn")
const ACTIONS := ["outfit", "weapon", "collar", "hair", "pants", "boots"]
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6]
const SLOTS := ["Suit", "Blade", "Collar", "Hair", "Pants", "Boots"]
const COMMON := ["Body", "Face", "Gloves"]
const BASE := ["BaseTop", "BaseLegs"]
const HIDDEN_IN_PREVIEW := ["Suit", "Collar", "Pants"]


class TracedSession extends Main.Session:
	var received: Array[String] = []

	func command(action: String, movement := Vector2.ZERO) -> void:
		received.append(action)
		super.command(action, movement)


var main: Main
var game := TracedSession.new()
var rig: Skeleton3D
var parts := {}
var failure := ""
var frames := 0
var combinations := 0


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	# An interrupted coroutine must not hang CI or turn into a partial pass.
	frames += 1
	if frames > 90:
		push_error("Wardrobe test interrupted after %d combinations" % combinations)
		quit(2)
		return true
	return false


func _fail(reason: String) -> bool:
	if failure.is_empty():
		failure = reason
	return false


func _run() -> void:
	main = SCENE.instantiate()
	main._game = game
	root.add_child(main)
	# Advance only the HUD draw loop automatically; inputs and scene sync are deterministic.
	main.set_process(false)
	main.set_physics_process(false)
	var passed := await _exercise()
	main.free()
	if not passed or not failure.is_empty() or combinations != 64:
		push_error("Wardrobe failed after %d combinations: %s" % [combinations, failure])
		quit(1)
		return
	print("Wardrobe passed: 17 skins, 64 selections and previews, keys, mouse, win/loss returns")
	quit(0)


func _exercise() -> bool:
	if not _model() or not _state(0, false): return false
	if not await _click("wardrobe") or not _state(0, true): return false
	# Gray code changes exactly one slot. Every transition after the first
	# must also leave preview, even if the selected slot was hidden.
	var mask := 0
	for i in 64:
		var next := i ^ (i >> 1)
		for slot in ACTIONS.size():
			if (mask ^ next) == (1 << slot) and not _key(KEYS[slot], ACTIONS[slot]): return false
		mask = next
		if not _state(mask, true): return false
		if not _key(KEY_B, "base_preview") or not _state(mask, true, true): return false
		combinations += 1
	game.command("left")
	main._sync_view(0.0)
	if not _state(mask, true, true): return false
	if not _key(KEY_B, "base_preview") or not _state(mask, true): return false
	if not _key(KEY_B, "base_preview") or not _state(mask, true, true): return false
	if not _key(KEY_ESCAPE, "close") or not _outside(mask, "town"): return false
	if not _key(KEY_C, "wardrobe") or not _state(mask, true): return false
	for slot in ACTIONS.size():
		if not await _click(ACTIONS[slot]): return false
		mask ^= 1 << slot
		if not _state(mask, true): return false
	if not await _click("base_preview"): return false
	if not _state(mask, true, true): return false
	if not await _click("close"): return false
	if not _state(mask, false): return false
	for outcome in ["win", "loss"]:
		if not _key(KEY_C, "wardrobe") or not _state(mask, true): return false
		if not _key(KEY_6, "boots"): return false
		mask ^= 1 << 5
		if not _state(mask, true): return false
		if not _key(KEY_B, "base_preview") or not _state(mask, true, true): return false
		if not _key(KEY_C, "wardrobe") or not _state(mask, false): return false
		game.hero.pos = Main.Session.PORTAL
		if not _key(KEY_E, "interact") or not _outside(mask, "dungeon"): return false
		# Exercise the real result/return paths without replaying the combat suite.
		var defeated := game.enemy if outcome == "win" else game.hero
		defeated.hp = 0
		game.step(1.0 / Main.Session.HZ, Vector2.ZERO)
		main._sync_view(0.0)
		if game.result != outcome: return _fail("Expected result: " + outcome)
		if not _outside(mask, "dungeon"): return false
		if not _key(KEY_ENTER, "return") or not _state(mask, false): return false
	# The three-argument call must clear any previous optional choices and preview.
	main._hero.call("set_appearance", 1, 1, 1, 1, 1, 1, true)
	if not _visible(63, true): return false
	main._hero.set_appearance(0, 1, 0)
	return _visible(2, false)


func _outside(mask: int, place: String) -> bool:
	if not _state(mask, false, false, place): return false
	# Session must enforce this even if a caller bypasses the input router.
	var blocked := ACTIONS + ["base_preview"]
	if place == "dungeon": blocked.append("wardrobe")
	for action: String in blocked:
		game.command(action)
		main._sync_view(0.0)
		if not _state(mask, false, false, place): return false
	return true


func _key(code: Key, action: String) -> bool:
	game.received.clear()
	for edge in 3:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = edge != 2
		event.echo = edge == 1
		root.push_input(event, true)
		if game.received != [action]:
			return _fail("Key %s edge %d expected only %s, got %s" % [code, edge, action, game.received])
	main._sync_view(0.0)
	return true


func _click(action: String) -> bool:
	# HUD hit regions are registered by the actual Control draw callback.
	await process_frame
	var ui := main._hud._ui
	if not ui.targets.has(action): return _fail("Missing mouse target: " + action)
	var point := ui.get_global_transform_with_canvas() * ui.targets[action].get_center()
	if not root.get_visible_rect().has_point(point): return _fail("Offscreen target: " + action)
	game.received.clear()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.pressed = pressed
		root.push_input(event, true)
	if game.received != [action]: return _fail("Click %s routed to %s" % [action, game.received])
	main._sync_view(0.0)
	return true


func _state(mask: int, wardrobe: bool, preview := false, place := "town") -> bool:
	var data := game.hud_data()
	if main._hud._data != data or main._shown_place != place:
		return _fail("Scene or HUD out of sync: %s mask=%d" % [place, mask])
	var expected := {"place": place, "wardrobe": wardrobe, "base_preview": preview}
	for slot in ACTIONS.size():
		expected[ACTIONS[slot]] = (mask >> slot) & 1
	for field: String in expected:
		var value: Variant = expected[field]
		if not is_same(game.get(field), value) or not is_same(data.get(field), value):
			return _fail("%s mask=%d: %s expected %s, session=%s HUD=%s" % [
				place, mask, field, value, game.get(field), data.get(field)])
	return _visible(mask, preview)


func _visible(mask: int, preview: bool) -> bool:
	var shown := COMMON.duplicate()
	if preview: shown.append_array(BASE)
	for slot in SLOTS.size():
		if preview and SLOTS[slot] in HIDDEN_IN_PREVIEW: continue
		shown.append(SLOTS[slot] + str((mask >> slot) & 1))
	for key: String in parts:
		var part: MeshInstance3D = parts[key]
		if part.get_node_or_null(part.skeleton) != rig or part.is_visible_in_tree() != (key in shown):
			return _fail("Wrong visibility or skeleton: %s mask=%d preview=%s" % [key, mask, preview])
	return true


func _model() -> bool:
	var hero := main._hero
	var rigs := hero.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1: return _fail("Expected one shared Skeleton3D")
	rig = rigs[0]
	if rig.get_bone_count() != 26 or rig.find_bone("Grip") < 0 or rig.find_bone("RightHand") < 0 \
			or rig.get_bone_parent(rig.find_bone("Grip")) != rig.find_bone("RightHand"):
		return _fail("Expected 26 bones with RightHand -> Grip")
	var names := COMMON + BASE
	for slot: String in SLOTS:
		names.append_array([slot + "0", slot + "1"])
	var meshes := hero._rig.find_children("*", "MeshInstance3D", true, false)
	if meshes.size() != names.size() or hero._parts.size() != names.size():
		return _fail("Expected 17 modular meshes, got %s" % [hero._parts.keys()])
	for part: MeshInstance3D in meshes:
		var key := str(part.name)
		if key not in names or parts.has(key) or hero._parts.get(key) != part:
			return _fail("Unexpected or duplicate part: " + key)
		parts[key] = part
		if not _skin(part): return _fail("Invalid bindings or vertex weights: " + key)
	return true


func _skin(part: MeshInstance3D) -> bool:
	var skin := part.skin
	var mesh := part.mesh
	if not skin or not mesh or mesh.get_surface_count() == 0 or part.get_node_or_null(part.skeleton) != rig:
		return false
	# Imported vertex indices address Skin binds, not the rig's bone order.
	var bones: Array[StringName] = []
	for i in skin.get_bind_count():
		var key := skin.get_bind_name(i)
		var bone := rig.find_bone(key) if key != &"" else skin.get_bind_bone(i)
		var bind := skin.get_bind_pose(i)
		if bone < 0 or bone >= rig.get_bone_count() or not bind.is_finite() or is_zero_approx(bind.basis.determinant()):
			return false
		bones.append(rig.get_bone_name(bone))
	var used := {}
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if arrays[channel] == null: return false
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := 8 if weights.size() == vertices.size() * 8 else 4
		if vertices.is_empty() or weights.size() != vertices.size() * stride or binds.size() != weights.size():
			return false
		for v in vertices.size():
			if not vertices[v].is_finite(): return false
			var total := 0.0
			for j in range(v * stride, (v + 1) * stride):
				var w := weights[j]
				if w == 0: continue
				if not is_finite(w) or w < 0 or binds[j] < 0 or binds[j] >= bones.size(): return false
				used[bones[binds[j]]] = true
				total += w
			if absf(total - 1.0) > 0.001: return false
	match str(part.name):
		"Face", "Hair0", "Hair1": return used.size() == 1 and used.has(&"Head")
		"Blade0", "Blade1": return used.size() == 1 and used.has(&"Grip")
		"Body": return used.has_all([&"Neck", &"RightLowerArm", &"LeftLowerArm"])
		"Boots0", "Boots1": return used.has_all([&"RightFoot", &"LeftFoot"])
	return true
