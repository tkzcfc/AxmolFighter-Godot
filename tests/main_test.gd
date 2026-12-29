extends SceneTree

const SCENE := preload("res://main.tscn")
const Main := preload("res://main.gd")
const DT := 1.0 / 60.0
const SLOT_KEYS := [KEY_K, KEY_L, KEY_U, KEY_I]
const SKILLS := [
	"crescent", "wake", "crater", "scar", "ricochet", "halo", "aegis", "anchor",
	"rain", "pile", "afterglow", "needle", "gale", "relay", "tempest", "comet",
]

# Observe public calls while still running the supplied gameplay and presentation code.
class ObservedSession extends Main.Session:
	var drains := 0
	var commands := 0
	var last_command := ""

	func command(action: String, movement: Vector2 = Vector2.ZERO) -> void:
		commands += 1
		last_command = action
		super.command(action, movement)

	func take_events() -> Array[Dictionary]:
		drains += 1
		return super.take_events()


class ObservedFx extends Main.CombatFx:
	var syncs := 0
	var clears := 0
	var last_delta := 0.0
	var batch: Array = []
	var received := 0

	func sync(game, events: Array, delta: float) -> void:
		syncs += 1
		last_delta = delta
		received += events.size()
		batch = events.duplicate(true)
		super.sync(game, events, delta)

	func has_impact() -> bool:
		return _mesh.get_surface_count() > 0 and _tails.any(func(tail): return tail.kind == "hit")

	func is_clear() -> bool:
		return _tails.is_empty() and _mesh.get_surface_count() == 0

	func clear() -> void:
		clears += 1
		batch.clear()
		super.clear()


class ObservedHero extends Main.Hero:
	var move_calls := 0
	var last_fighter: Main.Session.Fighter
	var observed_id := ""
	var observed_frame := -1

	func pose_move(fighter) -> void:
		move_calls += 1
		last_fighter = fighter
		observed_id = fighter.move_id
		observed_frame = fighter.frame
		super.pose_move(fighter)


class ObservedEnemy extends Main.Enemy:
	var last_action := ""
	var last_phase := -1.0

	func pose(action: String, phase: float) -> void:
		last_action = action
		last_phase = phase
		super.pose(action, phase)


var _main: Main
var _session := ObservedSession.new()
var _fx := ObservedFx.new()
var _player := ObservedHero.new()
var _foe: ObservedEnemy
var _reference: Main.Hero
var _checks := 0
var _failures := 0
var _stages := {}
var _cache_ids := {}
var _initial_dust := {}
var _activations := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _run() -> void:
	_main = SCENE.instantiate()
	_main._game = _session
	_main._fx.free()
	_main._fx = _fx
	_reference = _main._hero
	_main._hero = _player
	_mount_main()
	root.add_child(_reference)
	_reference.hide()
	_check_pose("idle", 0.0)
	_check_appearance(Vector3i.ZERO)
	_test_controls()
	_test_inspection(KEY_ESCAPE)
	_test_wardrobe()
	_test_wardrobe_zoom()
	_test_challenge("loss")
	_test_challenge("win")
	_test_challenge("loss", true)
	_check(_activations == 7, "Expected one activation per place change")
	_test_airborne_win(true)
	_test_airborne_win(false)
	_test_skill_keys()
	_test_combo()
	_test_buffered_skill()
	_test_interruption()
	_check(_activations == 7 + 2 * (SKILLS.size() + 5) and _fx.clears == _activations - 1, "Stage changes and FX clears diverged")
	_check(_session.drains == _fx.syncs, "Each FX sync must receive exactly one drained batch")
	_reference.free()
	_free_main()
	# Destroy a fresh scene with the other stage parked as well.
	_main = SCENE.instantiate()
	_mount_main()
	_test_wardrobe_stage(false)
	_hold(KEY_W, 106)
	_test_wardrobe_stage(true)
	_tap(KEY_E)
	_check_place("dungeon")
	_free_main()
	print("Main scene checks: %d, failures: %d" % [_checks, _failures])
	quit(1 if _failures else 0)


func _mount_main() -> void:
	_stages.clear()
	_cache_ids.clear()
	_initial_dust.clear()
	_activations = 0
	_foe = ObservedEnemy.new()
	_main._enemy.free()
	_main._enemy = _foe
	_main.child_entered_tree.connect(_on_child_entered)
	root.add_child(_main)
	_check(_main._locations.size() == 2 and _stages.size() == 2, "Expected two prepared stages")
	_check(_activations == 1, "Preparation counted as a place change")
	for place in ["town", "dungeon"]:
		_cache_ids[place] = _location_ids(place)
	for id in _cache_ids.town:
		_check(not _cache_ids.dungeon.has(id), "Places shared stage or camera cache")
	_check_place("town")


func _location_ids(place: String) -> Array:
	var location := _main._locations[place]
	return [location.stage.get_instance_id(), location.rig.get_instance_id(), location.rig._solids.get_instance_id()]


func _free_main() -> void:
	_check(_stages.size() == 2 and _main._locations.size() == 2, "Unexpected stage allocation during traversal")
	_main.free()
	for ids: Array in _cache_ids.values():
		for id in ids:
			_check(not is_instance_id_valid(id), "Cached object survived scene teardown")
	_check(root.find_children("*", "WorldEnvironment", true, false).is_empty(), "Environment survived teardown")
	_check(root.find_children("*", "Light3D", true, false).is_empty(), "Lighting survived teardown")


func _on_child_entered(child: Node) -> void:
	if child is Main.Stage:
		for id in _stages:
			if id != child.get_instance_id():
				_check(is_instance_id_valid(id) and not instance_from_id(id).is_inside_tree(), "Previous stage destroyed or still active")
		_stages[child.get_instance_id()] = true
		# Temporary attachments for rig setup are not gameplay activations.
		if child == _main._stage:
			_activations += 1


# Keep all ticks deterministic while routing real input events through the viewport.
func _key(code: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)
	_main._process(DT)


func _hold(code: Key, ticks: int) -> void:
	_key(code, true)
	for tick in ticks:
		_main._physics_process(DT)
		_main._process(DT)
	_key(code, false)


func _drag(offset: Vector2, right := true) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = offset
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT if right else MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func _wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _settle() -> void:
	for tick in 90:
		_main._process(DT)


func _forward() -> Vector2:
	var view := -root.get_camera_3d().basis.z
	return Vector2(view.x, view.z).normalized()


func _check_place(place: String) -> void:
	var town := place == "town"
	var active := _main._locations[place]
	var parked := _main._locations["dungeon" if town else "town"].stage
	_check(_main._stage == active.stage and _main._rig == active.rig, "Wrong active location")
	_check(active.stage.get_parent() == _main and active.stage.is_inside_tree(), "Active stage missing")
	_check(parked.get_parent() == null and not parked.is_inside_tree(), "Inactive stage still attached")
	for key in _cache_ids:
		_check(_location_ids(key) == _cache_ids[key], "Rebuilt stage, rig or obstruction mesh: " + key)
	_check(not _main._rig_suspended and not active.rig._locked and active.rig._pair == Vector2.ZERO, "Rig retained suspension or a locked pair")
	_check(active.stage._time == 0.0, "Stage clock not reset")
	var dust := active.stage._dust.multimesh.get_instance_transform(0)
	if not _initial_dust.has(place):
		_initial_dust[place] = dust
	_check(dust.is_equal_approx(_initial_dust[place]), "Dust retained the previous phase")
	if town:
		_check(is_zero_approx(active.stage._dial.rotation.z), "Portal retained the previous phase")
	# Manual Main ticks do not process child nodes. Leave a nonzero phase for reuse.
	active.stage._process(0.6)
	var lights := root.find_children("*", "Light3D", true, false)
	_check(lights.size() == 2, "Wrong light count")
	for light in lights:
		_check(active.stage.is_ancestor_of(light), "Inactive stage leaked a light")
	_check(_main._game.place == place, "Wrong gameplay place: expected " + place)
	_check(_main._hero.town_stance == town, "Wrong hero stance on entry to " + place)
	_check(_main._enemy.visible != town, "Wrong enemy visibility in " + place)
	_check(_main._defeat_elapsed == 0.0 and _foe.position.y == 0.0, "Defeat time or height survived transition to " + place)
	_check(_foe.last_action == "idle" and _foe.last_phase == 0.0, "Enemy pose was not reset in " + place)
	var environments := root.find_children("*", "WorldEnvironment", true, false)
	_check(environments.size() == 1, "Expected a single WorldEnvironment in " + place)
	if environments.size() == 1:
		_check(_main._stage.is_ancestor_of(environments[0]), "Environment is not on the current stage")
		_check(_main.get_world_3d().environment == environments[0].environment, "World retained stale lighting")
	var gates := root.find_children("Skygate*", "Node3D", true, false)
	_check(gates.size() == int(town), "Unexpected portal count in " + place)
	_check_game_camera()
	_check(_forward().is_equal_approx(Vector2.RIGHT), "Stage did not reset to +X")
	_check(not _main._game.locked, "Stage retained target lock")
	var camera := root.get_camera_3d()
	var focus := _main._hero.position + Vector3(0, 1.32, 0.94)
	_check(is_equal_approx(camera.position.distance_to(focus), Main.CameraRig.DISTANCE), "Stage retained zoom")


func _check_game_camera() -> void:
	var camera := root.get_camera_3d()
	_check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(camera.fov, 52.0), "Expected gameplay rig")
	_check(camera.is_position_in_frustum(_main._hero.position + Vector3.UP), "Hero outside camera frustum")
	_check(_main._hud.visible, "HUD was not restored")
	_check(_main._hud._data == _main._game.hud_data(), "HUD did not receive current session facts")


func _test_controls() -> void:
	# Town ignores combat actions, so dispatch can be observed without starting a move.
	for code: Key in Main.Hud.BATTLE_KEYS:
		var count := _session.commands
		_key(code, true)
		_check(_session.commands == count + 1 and _session.last_command == Main.Hud.BATTLE_KEYS[code], "Battle key diverged from HUD binding")
		_key(code, true, true)
		_key(code, false)
		_check(_session.commands == count + 1, "Echo or release repeated a combat command")
	var camera := root.get_camera_3d()
	var initial := camera.transform
	_drag(Vector2(100, 50), false)
	_tap(KEY_TAB)
	_check(camera.transform.is_equal_approx(initial) and not _main._game.locked, "Left drag or town lock changed shot")
	_hold(KEY_X, 10)
	_settle()
	_check(is_equal_approx(_forward().angle(), 2.2 * 10 * DT), "Wrong X turn speed or sign")
	_hold(KEY_Z, 10)
	_settle()
	_check(camera.transform.is_equal_approx(initial), "Z did not reverse X")
	_drag(Vector2(100, 50))
	_settle()
	_check(is_equal_approx(_forward().angle(), 0.4), "Wrong mouse yaw")
	_check(is_equal_approx(asin(camera.basis.z.y), 0.5), "Wrong mouse pitch")
	var before_zoom := camera.position
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_settle()
	_check(is_equal_approx((camera.position - before_zoom).dot(-camera.basis.z), 0.45), "Wheel up should zoom in once")
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_settle()
	_check(camera.position.is_equal_approx(before_zoom), "Wheel down did not restore distance")
	var origin := _main._game.hero.pos
	var direction := _forward()
	_hold(KEY_W, 3)
	_check((_main._game.hero.pos - origin).is_equal_approx(direction * 3.6 * 3 * DT), "Step ignored displayed heading")
	_check_pose("run", 0.18 / 3.3534)
	_check(_main._hero.basis.x.is_equal_approx(Vector3(direction.x, 0, direction.y)), "Hero local +X ignored world heading")
	_hold(KEY_S, 3)
	_check(_main._game.hero.pos.is_equal_approx(origin), "Reverse step did not return")
	_main._physics_process(DT)
	_drag(Vector2(-50, -25))
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_settle()


func _check_appearance(expected: Vector3i) -> void:
	var data := _main._game.hud_data()
	_check(Vector3i(data.outfit, data.weapon, data.collar) == expected, "Wrong wardrobe state: expected %s" % expected)
	var slots := {"Suit": expected.x, "Blade": expected.y, "Collar": expected.z}
	for slot: String in slots:
		for variant in 2:
			var key := slot + str(variant)
			var meshes := _main._hero.find_children(key, "MeshInstance3D", true, false)
			_check(meshes.size() == 1 and meshes[0].is_visible_in_tree() == (slots[slot] == variant), "Wrong equipment: " + key)


func _check_move(id: String) -> void:
	_check(_player.last_fighter == _session.hero and _player.observed_id == id
		and _player.observed_frame == _session.hero.frame, "Wrong pose_move fighter, move or frame: " + id)


# Ordinary poses still have the two-argument contract. Combat poses are move-specific.
func _check_pose(action: String, phase: float) -> void:
	var game := _main._game
	_reference.set_appearance(game.outfit, game.weapon, game.collar)
	_reference.town_stance = game.place == "town"
	_reference.pose(action, phase)
	var actual: Skeleton3D = _main._hero.find_children("*", "Skeleton3D", true, false)[0]
	var expected: Skeleton3D = _reference.find_children("*", "Skeleton3D", true, false)[0]
	var mismatch := ""
	for bone in expected.get_bone_count():
		var pose := actual.get_bone_global_pose(bone)
		if not pose.is_equal_approx(expected.get_bone_global_pose(bone)):
			mismatch = expected.get_bone_name(bone)
			break
	_check(mismatch.is_empty(), "Wrong %s pose at %.3f: %s" % [action, phase, mismatch])


func _test_inspection(exit_key: Key) -> void:
	var game := _main._game
	var camera := root.get_camera_3d()
	var original := camera.transform
	var data := game.hud_data()
	var elapsed := game.hero.elapsed
	var player := game.hero.pos
	var enemy := game.enemy.pos
	var syncs := _fx.syncs
	_tap(KEY_F6)
	_check(not _main._hud.visible and camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "Inspection mode missing")
	var start := camera.position
	_check(start.is_equal_approx(Vector3(0, 5.1, 10)), "Incorrect orbit start")
	_tap(KEY_C)
	_tap(KEY_SPACE)
	_tap(KEY_Q)
	_tap(KEY_V)
	_tap(KEY_TAB)
	_tap(KEY_R)
	_drag(Vector2(100, 50))
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_hold(KEY_X, 8)
	_main._hud.command.emit("attack")
	_hold(KEY_D, 90)
	_check(camera.position.is_equal_approx(Vector3(10, 5.1, 0)), "Orbit did not move a quarter turn")
	var forward := camera.position.direction_to(Vector3(0, 1.1, 0))
	_check((-camera.basis.z).is_equal_approx(forward), "Camera lost orbit center")
	_hold(KEY_LEFT, 90)
	_check(camera.position.is_equal_approx(start), "Reverse orbit failed")
	_check(game.hud_data() == data and game.hero.elapsed == elapsed, "Commands or timers advanced during inspection")
	_check(game.hero.pos == player and game.enemy.pos == enemy, "Actors moved during inspection")
	_check(_fx.syncs == syncs and _session.drains == syncs, "Inspection advanced FX or drained events")
	_tap(exit_key)
	_check_game_camera()
	_check(camera.transform.is_equal_approx(original), "Camera transform was not restored")
	_main._physics_process(DT)
	_check(game.hero.elapsed > elapsed, "Gameplay failed to resume")


func _test_wardrobe() -> void:
	var camera := root.get_camera_3d()
	var original := camera.transform
	var facing := _main._game.hero.facing
	_tap(KEY_C)
	var default_view := camera.transform
	_check(_main._game.wardrobe and is_zero_approx(_main._game.view_angle)
		and _main._game.hero.action == "idle" and _main._game.hero.frame == 0, "Wardrobe did not open on the default idle frame")
	_check(_main._hero.town_stance, "Wardrobe did not retain the town stance")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(camera.size, 3.6), "Wrong first-frame wardrobe projection")
	_check_pose("idle", 0.0)
	_check_wardrobe_framing(camera)
	_tap(KEY_3)
	_check_appearance(Vector3i(0, 0, 1))
	_tap(KEY_1)
	_check_appearance(Vector3i(1, 0, 1))
	_main._hud.command.emit("collar")
	_main._process(DT)
	_check_appearance(Vector3i(1, 0, 0))
	_main._hud.command.emit("weapon")
	_main._process(DT)
	_check_appearance(Vector3i(1, 1, 0))
	_tap(KEY_1)
	_check_appearance(Vector3i(0, 1, 0))
	_tap(KEY_3)
	_check_appearance(Vector3i(0, 1, 1))
	_tap(KEY_1)
	_check_appearance(Vector3i.ONE)
	_check_wardrobe_framing(camera)
	_tap(KEY_2)
	_hold(KEY_A, 20)
	_check(is_equal_approx(_main._game.view_angle, TAU - 20 * DT * Main.Session.TURN_SPEED), "Wardrobe A was projected")
	_check(is_equal_approx(wrapf(_main._hero.rotation.y, -PI, PI), -20 * DT * Main.Session.TURN_SPEED)
		and camera.transform.is_equal_approx(default_view), "Wardrobe A should turn the model left without orbiting the camera")
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "Wardrobe should stay orthographic")
	var view := camera.transform
	_drag(Vector2(100, 50))
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_tap(KEY_R)
	_hold(KEY_Z, 8)
	_tap(KEY_F6)
	_check(_main._game.wardrobe and _main._hud.visible, "Inspection interrupted wardrobe")
	_check(is_equal_approx(camera.size, 3.6) and camera.transform.is_equal_approx(view), "Wardrobe camera changed")
	_check_appearance(Vector3i(1, 0, 1))
	_hold(KEY_D, 40)
	_check(is_equal_approx(_main._game.view_angle, 20 * DT * Main.Session.TURN_SPEED)
		and is_equal_approx(_main._hero.rotation.y, _main._game.view_angle)
		and camera.transform.is_equal_approx(default_view), "Wardrobe D should turn the model right without orbiting the camera")
	_check(_main._game.hero.facing == facing, "Wardrobe turns changed gameplay facing")
	_check_pose("idle", _main._game.hero.phase())
	_tap(KEY_ESCAPE)
	_check_pose("idle", _main._game.hero.phase())
	_check(not _main._game.wardrobe and not _main._rig_suspended and camera.transform.is_equal_approx(original)
		and camera.projection == Camera3D.PROJECTION_PERSPECTIVE and is_equal_approx(camera.fov, 52.0), "Wardrobe did not restore the gameplay shot on exit")
	_check(_main._game.hero.facing == facing and _main._hero.basis.x.is_equal_approx(Vector3(facing.x, 0.0, facing.y)), "Wardrobe did not restore the gameplay pose heading on exit")
	_settle()
	_check_game_camera()
	_check(camera.transform.is_equal_approx(original), "Wardrobe changed suspended camera")
	_hold(KEY_W, 1)
	_drag(Vector2(100, 0))
	_tap(KEY_R)
	_settle()
	_check(_forward().is_equal_approx(_main._game.hero.facing), "R should realign with hero facing")
	_drag(Vector2(-50, 0))
	_settle()


func _test_wardrobe_zoom() -> void:
	var camera := root.get_camera_3d()
	var street := camera.transform
	_tap(KEY_C)
	var full := camera.transform
	var size := camera.size
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_tick()
	var first := camera.size
	_settle()
	_check(camera.size < first and first < size, "Wardrobe wheel should ease into a closer shot")
	for i in 32:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	_settle()
	var close_size := camera.size
	var rig: Skeleton3D = _main._hero.find_children("*", "Skeleton3D", true, false)[0]
	for bone in ["Head", "LeftUpperArm", "RightUpperArm", "LeftToes"]:
		var point := rig.to_global(rig.get_bone_global_pose(rig.find_bone(bone)).origin)
		_check(camera.is_position_in_frustum(point) == (bone != "LeftToes"), "Wrong close-up framing: " + bone)
	for i in 32:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	_settle()
	_check(close_size > 0.0 and is_equal_approx(camera.size, close_size), "Wardrobe zoom failed to stop")
	# Pair the toggles and turns to leave the next challenge's outfit and heading intact.
	for key: Key in [KEY_1, KEY_B, KEY_B, KEY_1, KEY_A, KEY_D]:
		_hold(key, 8)
		_settle()
		_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(camera.size, close_size),
			"Lost wardrobe close-up after " + OS.get_keycode_string(key))
	_tap(KEY_R)
	_settle()
	_check(is_equal_approx(camera.size, size) and camera.transform.is_equal_approx(full), "R did not restore full body")
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_settle()
	_check(camera.size < size, "Wardrobe zoom failed after reset")
	_tap(KEY_ESCAPE)
	_settle()
	_check_game_camera()
	_check(camera.transform.is_equal_approx(street), "Wardrobe zoom leaked into gameplay")
	_tap(KEY_C)
	_check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and is_equal_approx(camera.size, size)
		and camera.transform.is_equal_approx(full), "Wardrobe reopened zoomed in")
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_settle()
	_check(camera.size < size, "Wardrobe zoom failed after reopening")
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	_settle()
	_check(is_equal_approx(camera.size, size) and camera.transform.is_equal_approx(full), "Wheel down did not restore full body")
	_tap(KEY_C)


func _test_wardrobe_stage(at_portal: bool) -> void:
	var game := _main._game
	var player := game.hero.pos
	var facing := game.hero.facing
	var feet := _main._hero.global_position
	var shot := _main._camera.transform
	var display := _main._wardrobe_stage
	var hud := _main._hud
	var hidden_prop := Node3D.new()
	hidden_prop.hide()
	_main._stage.add_child(hidden_prop)
	var scenery := _main._stage.find_children("*", "GeometryInstance3D", true, false).filter(
		func(node: Node3D) -> bool: return node.is_visible_in_tree())
	var lights := _main._stage.find_children("*", "DirectionalLight3D", true, false)
	_check(not scenery.is_empty() and not lights.is_empty() and not display.visible, "Expected a lit street before wardrobe")
	_check(hud._data.near_portal == at_portal, "Wrong portal prompt before wardrobe")
	_tap(KEY_C)
	_tap(KEY_F6)
	_hold(KEY_D, 75)
	_check(game.wardrobe and not _main._inspecting and hud.visible and not hud._data.near_portal, "Wrong wardrobe HUD after F6")
	_check(display.is_visible_in_tree() and display.global_position.is_equal_approx(feet)
		and _main._hero.is_visible_in_tree() and _main._hero.global_position.is_equal_approx(feet), "Display lost the real actor")
	_check(scenery.all(func(node: Node3D) -> bool: return not node.is_visible_in_tree()), "Street geometry can block wardrobe")
	_check(lights.all(func(node: Light3D) -> bool: return node.is_visible_in_tree()), "Wardrobe disabled street lighting")
	if at_portal:
		_tap(KEY_2)
	# During a turn the blade can extend farther right, above the exit button.
	var frames := roundi(TAU / (Main.Session.TURN_SPEED * DT))
	_key(KEY_D, true)
	for frame in frames:
		_tick()
		_check_wardrobe_points(_main._camera, Rect2(0.24, 0.10, 0.70, 0.73))
	_key(KEY_D, false)
	_check(game.hero.pos == player and game.hero.facing == facing, "Display changed gameplay position or facing")
	_tap(KEY_C)
	_check(not display.visible and not hidden_prop.visible and scenery.all(
		func(node: Node3D) -> bool: return node.is_visible_in_tree()), "Wardrobe failed to restore scenery visibility")
	_check(game.near_portal() == at_portal and hud._data.near_portal == at_portal, "Wardrobe failed to restore portal prompt")
	_check(_main._camera.transform.is_equal_approx(shot) and game.hero.pos == player and game.hero.facing == facing,
		"Wardrobe did not return to the same street view")
	_tap(KEY_F6)
	_check(_main._inspecting and not display.visible and not hud.visible, "Wardrobe leaked into street inspection")
	_tap(KEY_ESCAPE)
	hidden_prop.free()


func _check_wardrobe_framing(camera: Camera3D) -> void:
	_check_wardrobe_points(camera, Rect2(0.24, 0.10, 0.58, 0.73), true)


func _check_wardrobe_points(camera: Camera3D, safe: Rect2, default_view := false) -> void:
	var rig := _main._hero._skeleton
	var head := rig.find_bone("Head")
	var head_pose := rig.get_bone_global_pose(head)
	# The mesh faces rest-space +X, not the bone's tip.
	var head_basis := (rig.global_basis * head_pose.basis * rig.get_bone_global_rest(head).basis.inverse()).orthonormalized()
	if default_view:
		_check(head_basis.x.dot(camera.global_basis.z) > 0.95, "Default wardrobe shot lost the front of the idle face")
	var grip := rig.find_bone("Grip")
	var grip_basis := rig.get_bone_global_rest(grip).basis.inverse()
	var grip_pose := rig.get_bone_global_pose(grip)
	# Both jewels peak slightly off-axis. Use the rear vertex and the profile's tip center relative to rest Grip.
	var pommel := Vector3(-0.255385, 0.00216, 0.0027)
	var tip := Vector3(1.551, 0.151, 0.0) if _main._game.weapon == 0 else Vector3(1.44, 0.0, 0.0)
	var points := {
		"face": rig.to_global(head_pose.origin) + head_basis.y * 0.065 - head_basis.x * 0.035,
		"left foot": rig.to_global(rig.get_bone_global_pose(rig.find_bone("LeftToes")).origin),
		"right foot": rig.to_global(rig.get_bone_global_pose(rig.find_bone("RightToes")).origin),
		"sword pommel": rig.to_global(grip_pose * (grip_basis * pommel)),
		"sword tip": rig.to_global(grip_pose * (grip_basis * tip)),
	}
	_check(points["sword tip"].y > _main._wardrobe_stage.global_position.y, "Wardrobe blade entered the dais")
	for label: String in points:
		var point: Vector3 = points[label]
		var projected := camera.unproject_position(point) / root.get_visible_rect().size
		_check(camera.is_position_in_frustum(point) and safe.has_point(projected),
			"Wardrobe shot lost the %s at %.1f degrees: %s" % [label, rad_to_deg(_main._game.view_angle), projected])


func _test_challenge(expected: String, early_return := false) -> void:
	_hold(KEY_W, 106)
	_check(_main._game.near_portal(), "Forward did not reach the portal")
	_drag(Vector2(100, 50))
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	_main._process(DT)
	_key(KEY_E, true)
	_check(not _main._hero.town_stance, "Town stance survived the portal command")
	_check_pose("idle", 0.0)
	_key(KEY_E, false)
	_key(KEY_W, true)
	_check(_main._movement().is_equal_approx(Vector2.RIGHT), "First input after entry used previous stage yaw")
	_key(KEY_W, false)
	_main._process(DT)
	_check_place("dungeon")
	_check_appearance(Vector3i(1, 0, 1))
	_check_pose("idle", 0.0)
	var game := _main._game
	if early_return:
		_drag(Vector2(120, 0))
		_settle()
		_key(KEY_W, true)
	_tap(KEY_SPACE)
	if early_return:
		_key(KEY_W, false)
		_check(game.hero.travel_dir.is_equal_approx(_forward()), "Dodge command ignored camera-relative direction")
	for tick in 20:
		_main._physics_process(DT)
		if tick == 8:
			_main._process(DT)
			_check(game.hero.action == "dodge", "Space did not initiate a dodge")
			_check_move("dodge")
	_tap(KEY_TAB)
	_settle()
	_check(game.locked and _main._hud._data.locked, "Tab did not lock")
	_check(root.get_camera_3d().is_position_in_frustum(_main._enemy.position + Vector3.UP), "Lock lost enemy")
	if early_return:
		var before := game.hero.pos
		var right := _forward().rotated(PI * 0.5)
		_hold(KEY_D, 1)
		_check((game.hero.pos - before).is_equal_approx(right * 3.6 * DT), "Locked strafe ignored screen right")
		_check(not game.hero.facing.is_equal_approx(right), "Locked strafe turned away from enemy")
	var aim := game.hero.pos.direction_to(game.enemy.pos)
	var axis := Vector3(aim.x, 0, aim.y)
	_check(_main._hero.basis.x.is_equal_approx(axis), "Locked hero did not face enemy")
	_check((-_main._enemy.basis.x).is_equal_approx(-axis), "Enemy local -X did not face hero")
	_tap(KEY_TAB)
	_check(not game.locked and not _main._hud._data.locked, "Tab did not unlock")
	if early_return:
		_key(KEY_A, true)
		_main._hud.command.emit("attack")
		_key(KEY_A, false)
		_check(game.hero.facing.is_equal_approx(_forward().rotated(-PI * 0.5)), "HUD attack ignored camera-relative input")
		for tick in 27:
			_main._physics_process(DT)
			_main._process(DT)
		aim = game.hero.pos.direction_to(game.enemy.pos)
	_tap(KEY_TAB)
	_tap(KEY_K)
	_check(game.hero.move_id == "crescent" and game.hero.facing.is_equal_approx(aim), "Locked skill ignored target")
	_check_move("crescent")
	_test_inspection(KEY_F6)
	for tick in 1200:
		if game.result != "":
			break
		if expected == "win" and not game.hero.busy() and game.hero.pos.distance_to(game.enemy.pos) < 1.9:
			_tap(KEY_J)
		_main._physics_process(DT)
		if game.result.is_empty():
			_main._process(DT)
	_main._process(0.0)
	_check(game.result == expected, "Expected challenge result: " + expected)
	_check(_fx.batch.any(func(e): return e.kind == "hit"), "Missing final damage event")
	_check(_fx.has_impact(), "Final impact was not drawn: " + expected)
	var received := _fx.received
	if expected == "loss":
		_test_defeat(early_return)
	else:
		_check_move(game.hero.move_id)
		_test_victory(false)
	_tap(KEY_F6)
	_tap(KEY_TAB)
	_check(_fx.received == received and _fx.last_delta == DT and _fx.is_clear(), "Result replayed or retained an effect: " + expected)
	_check_game_camera()
	_check(game.locked and root.get_camera_3d().is_position_in_frustum(_main._enemy.position + Vector3.UP), "Result lost locked pair")
	_check(game.result == expected and _main._hud.visible, "Inspection interrupted results")
	_check(not _main._hero.town_stance, "Town stance leaked into result: " + expected)
	_key(KEY_ENTER, true)
	_check(_main._hero.town_stance, "Town stance not restored by return command: " + expected)
	_check_pose("idle", 0.0)
	_key(KEY_ENTER, false)
	_main._process(DT)
	_check_place("town")
	_check_pose("idle", 0.0)
	_check_appearance(Vector3i(1, 0, 1))


func _test_defeat(early_return: bool) -> void:
	var game := _main._game
	var data := game.hud_data()
	var clocks := [game.hero.elapsed, game.enemy.elapsed]
	_check_pose("defeat", 0.0)
	for tick in 60:
		_main._physics_process(DT)
	_check_pose("defeat", 0.0)
	_main._process(0.425)
	_check(_fx.last_delta == 0.425 and _fx.is_clear(), "Defeat did not retire strike and impact tails")
	_check_pose("defeat", 0.5)
	if not early_return:
		_main._process(0.425)
		_check_pose("defeat", 1.0)
		_main._process(2.0)
		_check_pose("defeat", 1.0)
		_check(_main._defeat_elapsed == 0.85, "Hero defeat clock was not capped at 0.85 seconds")
	_check(_foe.last_action == game.enemy.action and _foe.last_phase == game.enemy.phase(), "Victory pose applied to the winning enemy")
	_check(game.hud_data() == data and clocks == [game.hero.elapsed, game.enemy.elapsed], "Defeat advanced combat")


func _check_enemy_defeat(phase: float) -> void:
	_check(_foe.last_action == "defeat" and is_equal_approx(_foe.last_phase, phase), "Wrong enemy defeat phase: expected %.3f" % phase)
	_check(is_equal_approx(_main._defeat_elapsed, phase * 0.55), "Wrong enemy defeat clock")


func _test_victory(early_return: bool) -> void:
	var enemy := _session.enemy
	var height := enemy.height
	var speed := enemy.vertical_speed
	var data := _session.hud_data()
	var clocks := [_session.clock, _session.hero.frame, enemy.frame]
	var received := _fx.received
	var clears := _fx.clears
	_check_enemy_defeat(0.0)
	_check(is_equal_approx(_foe.position.y, height), "Victory snapped the enemy to the ground")
	for tick in 60:
		_main._physics_process(DT)
	_check_enemy_defeat(0.0)
	if early_return:
		_main._process(DT)
		_check_enemy_defeat(DT / 0.55)
		_check(_fx.has_impact() and _foe.position.y > 0.0 and _foe.position.y < height, "Early return missed the live airborne impact")
	else:
		_main._process(0.275)
		_check_enemy_defeat(0.5)
		_check(is_equal_approx(_foe.position.y, height * 0.5), "Enemy did not descend from the frozen impact height")
		_main._process(0.275)
		_check_enemy_defeat(1.0)
		_check(_foe.position.y == 0.0 and _fx.is_clear(), "Victory retained height or impact tails")
		_main._process(2.0)
		_check_enemy_defeat(1.0)
		_check(_foe.position.y == 0.0, "Defeated enemy rose after landing")
	_check(_session.hud_data() == data and clocks == [_session.clock, _session.hero.frame, enemy.frame], "Victory advanced combat")
	_check(enemy.height == height and enemy.vertical_speed == speed, "Presentation changed airborne combat state")
	_check(_fx.received == received and _fx.clears == clears and _fx.batch.is_empty(), "Victory replayed events or cleared FX prematurely")


func _test_airborne_win(early_return: bool) -> void:
	# The first crescent hit launches; its second contact defeats the airborne target.
	_enter_duel(26)
	_tap(KEY_K)
	_tick(15)
	_check(_session.enemy.hp == 14 and _session.enemy.vertical_speed > 0.0, "Crescent failed to launch")
	_tick(_session.hitstop + 8)
	_check(_session.result.is_empty() and _session.enemy.height > 0.0, "Missing airborne target before the finishing hit")
	_main._physics_process(DT)
	_main._process(0.0)
	_check(_session.result == "win" and _session.enemy.hp == 0 and _session.enemy.height > 0.0, "Expected airborne victory")
	_check(_fx.has_impact() and _fx.batch.size() == 1 and _fx.batch[0].kind == "hit" and _fx.batch[0].airborne, "Missing airborne final impact")
	_check_move("crescent")
	_test_victory(early_return)
	var clears := _fx.clears
	_tap(KEY_ENTER)
	_check_place("town")
	_check(_fx.is_clear() and _fx.clears == clears + 1 and _fx.batch.is_empty(), "Airborne victory effects survived return")
	_check_appearance(Vector3i(1, 0, 1))


# Control only the initial spacing and HP. Inputs, contact frames and results go through Main.
func _enter_duel(hp: int) -> void:
	_session.hero.pos = Main.Session.PORTAL
	var clears := _fx.clears
	_tap(KEY_E)
	_check_place("dungeon")
	_check(_fx.clears == clears + 1 and _fx.is_clear(), "Entry did not clear effects exactly once")
	_check(_session.place == "dungeon" and _session.clock == 0, "Failed to start a fresh duel")
	_session.enemy.pos = _session.hero.pos + Vector2.RIGHT * 1.4
	_session.enemy.hp = hp
	_tap(KEY_TAB)
	_check(_session.locked and _fx.batch.is_empty(), "Lock or event reset failed at entry")


func _tick(count := 1) -> void:
	for i in count:
		_main._physics_process(DT)
		_main._process(DT)


func _finish_duel() -> void:
	_check(_session.result == "win" and _fx.last_delta == DT and _fx.has_impact(), "Victory did not draw its last impact")
	var snapshot := _session.hud_data()
	var frame := _session.hero.frame
	var clock := _session.clock
	var received := _fx.received
	var clears := _fx.clears
	_tap(KEY_Q)
	_tap(KEY_F)
	_check(_fx.has_impact(), "Victory removed impact without allowing a fade")
	_tick(18)
	_check(_fx.is_clear() and _fx.clears == clears, "Victory did not naturally retire all FX before return")
	_main._process(0.125)
	_check(_session.clock == clock and _session.hero.frame == frame and _session.hud_data() == snapshot, "Result accepted input or advanced combat")
	_check(_fx.received == received and _fx.last_delta == 0.125 and _fx.is_clear(), "Result replayed events or regenerated a stale strike")
	_tap(KEY_ENTER)
	_check_place("town")
	_check(_fx.clears == clears + 1 and _fx.batch.is_empty(), "Return did not clear effects exactly once")
	_check(_session.place == "town" and not _session.locked and _session.page == 0 and _session.combo == 0, "Return retained combat state")
	_check(_session.hero.move_id.is_empty() and _session.hero.power == 0 and _session.hero.guard == 0 and _session.clock == 0, "Move or bonus survived return")
	_check(_main._hero.position.y == 0.0 and not _main._enemy.visible and _main._hud._data == _session.hud_data(), "Stale presentation after return")
	for id: String in SKILLS:
		_check(_session.cooldown(id) == 0, "Return retained cooldown: " + id)


func _test_skill_keys() -> void:
	for index in SKILLS.size():
		_enter_duel(1)
		var id: String = SKILLS[index]
		var page := index / 4
		var slot := index % 4
		for turn in page:
			_tap(KEY_Q)
		_check(_session.page == page and _main._hud._data.slots[slot].id == id, "Wrong skill page: " + id)
		var poses := _player.move_calls
		var syncs := _fx.syncs
		_tap(SLOT_KEYS[slot])
		_check(_session.hero.move_id == id and _session.hero.frame == 0, "Wrong skill binding: " + id)
		_check(_player.move_calls == poses + 1, "Expected one pose_move call: " + id)
		_check_move(id)
		_check(_fx.syncs == syncs + 1 and _session.drains == _fx.syncs and _fx.last_delta == DT, "Wrong FX clock or drains: " + id)
		_check(_fx.batch.size() == 1 and _fx.batch[0].kind == "cast" and _fx.batch[0].id == id, "Wrong cast event: " + id)
		_check(_main._hud._data == _session.hud_data() and not _main._hud._data.slots[slot].ready, "HUD missed cast: " + id)
		for turn in 4:
			_tap(KEY_Q)
		_check(_fx.batch.is_empty() and _session.page == page and _session.hero.move_id == id, "Paging replayed or changed cast: " + id)
		for tick in 60:
			_tick()
			if id == "crater" and _session.hero.frame == 16:
				_check(_session.hero.height > 1.0 and is_equal_approx(_player.position.y, _session.hero.height), "Hero jump not reflected in world Y")
			if not _session.result.is_empty():
				break
		var hits := _fx.batch.filter(func(e): return e.kind == "hit")
		_check_move(id)
		_check(hits.size() == 1 and hits[0].id == id and hits[0].damage == 1, "Missing or repeated final hit: " + id)
		if id == "afterglow":
			_check(_fx.batch.map(func(e): return e.kind) == ["field", "hit"], "Field and impact not delivered together")
		_finish_duel()


func _test_combo() -> void:
	_enter_duel(50)
	var syncs := _fx.syncs
	_key(KEY_J, true)
	_key(KEY_J, false)
	_tap(KEY_F6)
	_tick(4)
	_check(_session.clock == 0 and _fx.syncs == syncs and _session.drains == syncs, "Inspection consumed a pending cast")
	_tap(KEY_F6)
	_check(_fx.batch.size() == 1 and _fx.batch[0].id == "cut", "Pending cast missing on resume")
	for id: String in ["cut", "draw", "rise", "fall"]:
		if id != "cut":
			_tap(KEY_J)
			_check(_fx.batch.size() == 1 and _fx.batch[0].kind == "cast" and _fx.batch[0].id == id, "Chain cast missing: " + id)
		_check(_session.hero.move_id == id, "Wrong attack stage: " + id)
		_check_move(id)
		var impacts := 0
		for frame in 45:
			_tick()
			for event: Dictionary in _fx.batch:
				if event.kind == "hit" and event.source == "hero":
					impacts += 1
			if _session.hud_data().cancel or _session.result != "":
				break
		_check(impacts == 1, "Wrong number of impacts: " + id)
		if id == "rise":
			_check(_session.enemy.height > 0.0 and is_equal_approx(_main._enemy.position.y, _session.enemy.height), "Launch not reflected in enemy world Y")
	_check(_session.combo == 4 and _main._enemy.position.y == 0.0, "Finisher failed to ground enemy")
	_check(_fx.batch.map(func(e): return e.kind) == ["hit", "land"], "Slam events lost or reordered")
	_finish_duel()


func _test_buffered_skill() -> void:
	_enter_duel(25)
	_session.enemy.pos = _session.hero.pos + Vector2.RIGHT * 4.0
	var origin := _session.hero.pos
	_tap(KEY_F)
	_tick(12)
	_check_move("rush")
	_check(is_equal_approx(_session.hero.pos.distance_to(origin), 2.5) and _session.enemy.hp == 12, "F did not dash and strike")
	_check(_session.hitstop > 0 and _fx.batch.size() == 1 and _fx.batch[0].id == "rush", "Rush impact missing")
	_tap(KEY_K)
	_tap(KEY_Q)
	_check(_session.page == 1 and _main._hud._data.buffered and _fx.batch.is_empty(), "Hitstop lost the buffered skill")
	_tick(_session.hitstop)
	_check(_session.hero.frame == 12 and _session.hero.move_id == "rush", "Buffered input bypassed hitstop")
	_tick(3)
	_check(_session.hero.move_id == "crescent" and _session.page == 1 and _session.skill_cd == 0, "Page switch changed queued skill")
	_check(_fx.batch.size() == 1 and _fx.batch[0].id == "crescent" and _fx.batch[0].kind == "cast", "Missing buffered cast event")
	_tick(15)
	_check(_session.combo == 2 and _session.enemy.hp == 0, "Rush into buffered skill did not connect")
	_finish_duel()


func _test_interruption() -> void:
	_enter_duel(6)
	_tick(41)
	_check(_session.enemy.move_id == "claw" and _session.enemy.frame == 41, "Enemy windup was not reached")
	_key(KEY_F, true)
	_key(KEY_F, false)
	_key(KEY_K, true)
	_key(KEY_K, false)
	_check(_session.hero.move_id == "rush" and _session.hud_data().buffered, "Rush or buffered skill missing")
	var poses := _player.move_calls
	var syncs := _fx.syncs
	for step in 3:
		_main._physics_process(DT)
	_main._process(DT)
	_check(_fx.syncs == syncs + 1 and _fx.batch.map(func(e): return e.id) == ["rush", "claw"], "Batched cast and interruption were not delivered in order")
	_check(_session.hero.action == "hurt" and not _session.hud_data().buffered and _player.move_calls == poses, "Interrupted move kept its pose or buffer")
	_check_pose("hurt", _session.hero.phase())
	var clock := _session.clock
	_tick()
	_check(_fx.batch.is_empty() and _session.clock == clock, "Hitstop advanced combat or replayed events")
	_tick(20)
	_check(not _session.hero.busy() and _session.enemy.hp == 6 and _session.cooldown("rush") > 0.0, "Interrupted rush survived recovery")
	_tap(KEY_V)
	_check_move("burst")
	_check(_session.hero.move_id == "burst", "V did not start burst")
	_tick(10)
	_check(_session.hero.power > 0 and _fx.batch.map(func(e): return e.kind) == ["buff", "hit"], "Burst activation or impact missing")
	_finish_duel()
