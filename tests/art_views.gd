extends SceneTree
## ART_VIEWS_DIR must point to an empty directory outside the project.
## Run with --fixed-fps 60 --disable-vsync --script res://tests/art_views.gd.
## Compare full-playthrough views 01, 09 and 35 separately; this route only saves live captures.

const Scene := preload("res://main.tscn")
const Main := preload("res://main.gd")
const SIZE := Vector2i(1280, 720)
const VIEWS := 37
const WARDROBE_FRAME := 12
const LIGHT_FRAME := 108
var main: Main
var game: Main.Session
var probe: Camera3D
var output := OS.get_environment("ART_VIEWS_DIR").simplify_path()
var started := Time.get_ticks_msec()
var frame := 0
var shots := 0
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _process(delta: float) -> bool:
	if not is_equal_approx(delta, 1.0 / 60.0) or Engine.physics_ticks_per_second != 60:
		_fail("Expected --fixed-fps 60 and 60 Hz physics")
	if frame > 1000 or Time.get_ticks_msec() - started > 90000:
		_fail("Art route timed out")
	return false


func _fail(reason: String) -> void:
	if not failed:
		failed = true
		push_error("Art views failed at frame %d after %d PNGs: %s" % [frame, shots, reason])
		quit(1)


func _frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw
		frame += 1


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)


func _shot(label: String, camera: Camera3D, ui := false) -> void:
	if failed:
		return
	if root.get_camera_3d() != camera or main._hud.visible != ui or main._shown_place != game.place:
		_fail("Unexpected camera, HUD or stage: " + label)
		return
	var image := root.get_texture().get_image()
	var name := "%02d_%s.png" % [shots + 1, label]
	if image.is_empty() or image.get_size() != SIZE or image.save_png(output.path_join(name)) != OK:
		_fail("Expected a writable 1280x720 capture: " + name)
		return
	shots += 1
	print("PNG %s frame=%d tick=%d stage=%s camera=%s ui=%s lock=%s gear=%s hero=%s:%d enemy=%s:%d player_pos=%s enemy_pos=%s height=(%.3f,%.3f) camera_pos=%s view=%s fov=%.1f size=%.2f projection=%d" % [
		name, frame, game.clock, game.place, "player" if camera == main._camera else "probe", ui,
		game.locked, main._shown_appearance, game.hero.move_id if game.hero.busy() and not game.hero.move_id.is_empty() else game.hero.action,
		game.hero.frame, game.enemy.move_id if not game.enemy.move_id.is_empty() else game.enemy.action,
		game.enemy.frame, game.hero.pos, game.enemy.pos, game.hero.height, game.enemy.height,
		camera.global_position, -camera.global_basis.z, camera.fov, camera.size, camera.projection])


# Hold only while inspecting a rendered pose. No manual pose, combat step or event consumption.
func _hold() -> void:
	paused = true
	main._hud.hide()


func _resume() -> void:
	main._camera.make_current()
	main._hud.show()
	paused = false


func _view(label: String, target: Vector3, offset: Vector3, fov: float) -> void:
	var pose_frame := Vector3i(game.clock, game.hero.frame, game.enemy.frame)
	probe.fov = fov
	probe.look_at_from_position(target + offset, target)
	probe.make_current()
	await _frames(1)
	if not paused or pose_frame != Vector3i(game.clock, game.hero.frame, game.enemy.frame):
		_fail("Pose advanced during inspection: " + label)
		return
	_shot(label, probe)


func _streets(place: String) -> void:
	var player := main._camera
	await _frames(1)
	_shot(place + "_player_clean", player)
	# Reverse the actual player view about the standing actor, preserving pitch and distance.
	var pivot := main._hero.global_position
	var position := pivot + (player.global_position - pivot).rotated(Vector3.UP, PI)
	var facing := (-player.global_basis.z).rotated(Vector3.UP, PI)
	await _view(place + "_reverse", position + facing, -facing, player.fov)
	for side in [1, -1]:
		await _view(place + ("_wide" if side == 1 else "_wide_reverse"), Vector3(0, 1.3, 0), Vector3(0, 2.5, side * 5.5), 76.0)


func _head(rig: Skeleton3D, bone: int) -> Transform3D:
	# Undo the bone's rest roll: the mesh faces local +X, not the bone's tip.
	var pose := rig.get_bone_global_pose(bone)
	var axes := (rig.global_basis * pose.basis * rig.get_bone_global_rest(bone).basis.inverse()).orthonormalized()
	return Transform3D(axes, rig.to_global(pose.origin) + axes.y * 0.065 - axes.x * 0.035)


func _head_lighting(label: String, rig: Skeleton3D, bone: int, initial_front: Vector3) -> void:
	# Sample the same idle phase at each heading, using the existing stage key and wardrobe controls.
	var lights := main._stage.find_children("*", "DirectionalLight3D", false, false)
	if lights.is_empty():
		_fail("Stage key light not found")
		return
	var key: DirectionalLight3D = lights[0]
	var light := Vector3(key.global_basis.z.x, 0.0, key.global_basis.z.z).normalized()
	for side in [1, -1]:
		_tap(KEY_C)
		if not game.wardrobe or game.hero.frame != 0:
			_fail("Wardrobe did not restart at idle frame zero")
			return
		var yaw := initial_front.signed_angle_to(light * side, Vector3.UP)
		var steps := roundi(absf(yaw) * 60.0 / Main.Session.TURN_SPEED)
		var turn_key := KEY_A if yaw < 0.0 else KEY_D
		if steps > LIGHT_FRAME:
			_fail("Cannot reach the light heading at the capture frame")
			return
		_key(turn_key, true)
		await _frames(steps)
		_key(turn_key, false)
		await _frames(LIGHT_FRAME - steps)
		var head := _head(rig, bone)
		var horizontal := Vector3(head.basis.x.x, 0.0, head.basis.x.z).normalized()
		var alignment := horizontal.dot(light)
		if game.hero.action != "idle" or game.hero.frame != LIGHT_FRAME or alignment * side < 0.99:
			_fail("Wardrobe light heading or idle phase mismatch")
			return
		var name := label + ("head_toward_key" if side == 1 else "head_away_from_key")
		print("LIGHT %s alignment=%.4f wardrobe_yaw=%.2f" % [name, alignment, rad_to_deg(game.view_angle)])
		_hold()
		await _view(name, head.origin, head.basis.x * 1.5, 26.0)
		_resume()
		_tap(KEY_ESCAPE)
		await _frames(3)


func _wardrobe(index: int) -> void:
	# Reopen for the second set so both outfits use the same idle phase.
	_tap(KEY_C)
	if index == 1:
		for key: Key in [KEY_1, KEY_2, KEY_3]:
			_tap(key)
	await _frames(WARDROBE_FRAME)
	var label := "set%d_" % index
	if not game.wardrobe or main._shown_appearance != Vector3i.ONE * index or game.hero.action != "idle" or game.hero.frame != WARDROBE_FRAME:
		_fail("Wardrobe state mismatch: " + label)
		return
	_shot(label + "wardrobe_ui", main._camera, true)
	_hold()
	var hero := main._hero
	var rig := hero._skeleton
	var head := rig.find_bone("Head")
	if head < 0:
		_fail("Missing Head bone")
		return
	var face := _head(rig, head)
	var angles := {"front":0, "three_quarter":45, "profile":90, "back":180}
	for angle: String in angles:
		var yaw := deg_to_rad(angles[angle])
		await _view(label + "head_" + angle, face.origin, face.basis.x.rotated(face.basis.y, -yaw) * 1.5, 26.0)
	var center := hero.global_position + Vector3.UP * 1.08
	var front := hero.global_basis.x
	await _view(label + "full_front", center, front * 4.6 + Vector3.UP * 0.24, 32.0)
	await _view(label + "full_back", center, -front * 4.6 + Vector3.UP * 0.24, 32.0)
	await _view(label + "full_45", center, front.rotated(Vector3.UP, -PI / 4.0) * 4.6 + Vector3.UP * 0.24, 32.0)
	_resume()
	_tap(KEY_ESCAPE)
	await _frames(3)
	var horizontal := Vector3(face.basis.x.x, 0.0, face.basis.x.z).normalized()
	await _head_lighting(label, rig, head, horizontal)


func _dungeon() -> void:
	_key(KEY_W, true)
	for i in 145:
		await _frames(1)
		if game.near_portal():
			break
	_key(KEY_W, false)
	if not game.near_portal():
		_fail("Walk did not reach the portal")
		return
	_tap(KEY_E)
	# Entry synchronously activates the new stage and poses both actors before pursuit.
	if game.place != "dungeon" or not main._enemy.is_visible_in_tree() or game.enemy.action != "idle" or game.locked:
		_fail("Expected unlocked dungeon spawn")
		return
	_hold()
	var enemy := main._enemy
	var target := enemy.global_position + Vector3.UP * 0.9
	var forward := -enemy.global_basis.x
	await _view("enemy_idle_front", target, forward * 3.8 + Vector3.UP * 0.32, 33.0)
	await _view("enemy_idle_side", target, enemy.global_basis.z * 3.8 + Vector3.UP * 0.32, 33.0)
	await _view("enemy_idle_back", target, -forward * 3.8 + Vector3.UP * 0.32, 33.0)
	if game.clock != 0 or game.enemy.frame != 0:
		_fail("Spawn pose advanced during inspection")
		return
	_resume()
	await _frames(2)
	_shot("dungeon_unlocked_ui", main._camera, true)
	_hold()
	await _streets("dungeon")
	_resume()
	_tap(KEY_TAB)
	await _frames(32)
	if not game.locked or not main._rig._locked:
		_fail("Target lock failed")
		return
	_shot("dungeon_locked_ui", main._camera, true)
	var confrontation := false
	for i in 200:
		await _frames(1)
		if not confrontation and game.enemy.action == "run" and game.enemy.pos.distance_to(game.hero.pos) <= 1.65:
			if game.hero.action != "idle" or not game.enemy.move_id.is_empty() or game.hero.height != 0.0 or game.enemy.height != 0.0:
				_fail("Expected a grounded confrontation without a cast")
				return
			confrontation = true
			_hold()
			var pair := main._hero.global_position.lerp(enemy.global_position, 0.5)
			await _view("close_confrontation_side", pair + Vector3.UP * 1.06, enemy.global_basis.z * 4.5 + Vector3.UP * 0.4, 36.0)
			_resume()
		if game.enemy.move_id == "claw" and game.enemy.frame == 41:
			if not confrontation:
				_fail("Claw began before the confrontation capture")
				return
			_hold()
			var center := enemy.global_position + Vector3.UP * 0.94 + forward * 0.52
			await _view("enemy_claw_41", center, enemy.global_basis.z * 4.1 + Vector3.UP * 0.45, 34.0)
			_resume()
			await _frames(1)
			if game.enemy.frame != 42 or game.hero.hp >= game.hero.max_hp:
				_fail("Expected normal claw contact after resuming")
				return
			print("RESTORED claw=%d tick=%d player_hp=%d" % [game.enemy.frame, game.clock, game.hero.hp])
			await _landing()
			return
	_fail("No claw windup observed")


func _landing() -> void:
	for i in 90:
		if game.hitstop == 0 and not game.hero.busy():
			break
		await _frames(1)
	if game.hitstop != 0 or game.hero.busy() or game.page != 0:
		_fail("Not ready for the first-page landing skill")
		return
	var hp := game.enemy.hp
	_tap(KEY_U)
	var airborne := false
	for i in 48:
		await _frames(1)
		if game.hero.move_id != "crater":
			break
		if game.hero.height > 0.0:
			airborne = true
		elif airborne and game.enemy.hp < hp and game.hitstop > 0 and main._hero.global_position.y == 0.0:
			_hold()
			var center := main._hero.global_position + Vector3.UP * 0.88
			await _view("crater_landing_contact", center, main._hero.global_basis.z * 4.4 + Vector3.UP * 0.55, 42.0)
			_resume()
			await _frames(1)
			return
	_fail("No grounded crater contact after the jump")


func _run() -> void:
	var project := ProjectSettings.globalize_path("res://")
	if not output.begins_with("/") or (output + "/").begins_with(project) or not DirAccess.dir_exists_absolute(output) \
			or not DirAccess.get_files_at(output).is_empty() or not DirAccess.get_directories_at(output).is_empty():
		_fail("Set ART_VIEWS_DIR to an empty absolute directory outside the project")
		return
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_fail("Expected a graphical GL Compatibility renderer")
		return
	print("Art views engine=%s adapter=%s project=%s output=%s" % [Engine.get_version_info().string, RenderingServer.get_video_adapter_name(), project, output])
	main = Scene.instantiate()
	root.add_child(main)
	current_scene = main
	game = main._game
	probe = Camera3D.new()
	main.add_child(probe)
	await _frames(5)
	if game.place != "town" or game.wardrobe or game.hero.pos != Main.Session.TOWN_START:
		_fail("Unexpected initial town")
		return
	_shot("town_spawn_ui", main._camera, true)
	_hold()
	await _streets("town")
	_resume()
	for index in 2:
		await _wardrobe(index)
		if failed:
			return
	await _dungeon()
	if failed:
		return
	if paused or root.get_camera_3d() != main._camera or not main._hud.visible or shots != VIEWS:
		_fail("Incomplete route or player view not restored")
		return
	print("Art views PASS frames=%d PNGs=%d size=%s output=%s" % [frame, shots, SIZE, output])
	quit(0)
