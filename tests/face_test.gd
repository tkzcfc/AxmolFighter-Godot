extends SceneTree
## Fixed-frame face controls, including the actual view binding and inspection pause.

const Main := preload("res://main.gd")
const Hero := preload("res://hero/hero.gd")
const Session := preload("res://game/session.gd")
const STEP := 1.0 / Session.HZ

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok and not failed:
		failed = true
		push_error(message)


func _idle() -> void:
	var game := Session.new()
	var lids: Array[float] = []
	var peaks: Array[int] = []
	var closed := 0
	var limits := Vector2.ZERO
	var breath := Vector2.ZERO
	for frame in 1493 * 2:
		var pose := Hero.face_pose(game.hero)
		_check(pose == Hero.face_pose(game.hero) and game.hero.frame == frame, "Sampling advanced idle")
		_check(pose.x >= 0 and pose.x <= 1 and pose.z == 0, "Invalid idle controls")
		if frame < 1493:
			if pose.x == 1:
				closed += 1
				if lids.is_empty() or lids.back() < 1:
					peaks.append(frame)
			lids.append(pose.x)
		else:
			_check(lids[frame - 1493] == pose.x, "Blink cycle drifted")
		limits = Vector2(minf(limits.x, pose.y), maxf(limits.y, pose.y))
		breath = Vector2(minf(breath.x, pose.w), maxf(breath.y, pose.w))
		game.step(STEP)
	_check(peaks == [71, 315, 496, 789, 1011, 1342] and closed == 18, "Unexpected blink rhythm")
	_check(limits.is_equal_approx(Vector2(-1, 0.82)) and breath == Vector2(-1, 1), "Missing glance or breath")
	print("Idle: full closure starts ", peaks, ", closed frames ", closed, ", gaze ", limits, ", breath ", breath)


func _actions() -> void:
	var game := Session.new()
	var player := game.hero
	for frame in 56:
		game.step(STEP, Vector2.RIGHT)
		_check(player.action == "run" and Hero.face_pose(player) == Vector4.ZERO, "Stale running expression")
	player.cast(game.moves.fixed.dodge, Vector2.RIGHT)
	player.frame = 6
	_check(Hero.face_pose(player) == Vector4.ZERO, "Dodge retained focus")
	_check(game.moves.skills.size() == 16, "Expected sixteen skills")
	for spec: Dictionary in game.moves.skills:
		player.cast(spec, player.facing)
		_check(Hero.face_pose(player) == Vector4.ZERO, "Stale skill start: " + spec.id)
		player.frame = spec.field_at if spec.has("field_at") else spec.hits[0].at
		_check(Hero.face_pose(player).is_equal_approx(Vector4(0.09, 0, 1, 0)), "Missing focus: " + spec.id)
		player.frame = player.duration
		_check(Hero.face_pose(player) == Vector4.ZERO, "Focus did not release: " + spec.id)
	player.react(Vector2.LEFT, game.moves.enemy_attack.hits[0])
	for frame in player.duration + 1:
		player.frame = frame
		var pose := Hero.face_pose(player)
		_check((pose.x == 1) == (frame >= 2 and frame <= 4), "Incorrect hurt closure")
		if frame >= 10:
			_check(pose.x == 0, "Hurt did not reopen eyes")
	player.finish()
	_check(Hero.face_pose(player).is_zero_approx(), "Hurt expression leaked into recovery")


func _expression(main: Main) -> Vector4:
	return main._hero._face.get_shader_parameter("expression")


func _mask(actor: Hero, index: int) -> void:
	var path: String = Hero.Roster.ACTORS[index].model.resource_path
	_check(actor._rig.visible and actor._rig.scene_file_path == path, "Failed model binding: " + path)
	if failed:
		return
	var mesh: Mesh = actor._parts.Face.mesh
	_check(mesh.get_surface_count() == 1 and (mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2) != 0,
		"Missing Face UV2: " + path)
	_check(actor._face != null and actor._face.shader == Hero.TOON, "Missing expression material: " + path)
	for part: String in actor._parts:
		_check((actor._parts[part].material_override == actor._face) == (part == "Face"), "Shared face material: " + path)
	if failed:
		return
	var uv: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	_check(uv.size() == mesh.surface_get_array_len(0), "Incomplete Face UV2: " + path)
	var low := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1, 1])
	var high := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	for v in uv:
		if not v.is_finite() or v.x < 0 or v.x >= 1 or v.y < 0 or v.y > 1:
			_check(false, "Invalid expression UV2: " + path)
			return
		var region := int(v.x * 8)
		low[region] = minf(low[region], v.y)
		high[region] = maxf(high[region], v.y)
	# Whites and irises span the aperture. The other channels encode travel around 0.5.
	for region in range(1, 8):
		_check(high[region] - low[region] > 0.001, "Missing or constant channel %d: %s" % [region, path])
	for region in [1, 2]:
		_check(low[region] < 0.3 and high[region] > 0.7, "Missing aperture %d: %s" % [region, path])
	for region in [3, 5, 6]:
		_check(low[region] < 0.499, "No downward travel for upper lid, crease or brow %d: %s" % [region, path])
	for region in [4, 7]:
		_check(high[region] > 0.501, "No upward travel for lower lid or lips %d: %s" % [region, path])
	print("Face UV2: ", path, " vertices=", uv.size(), " min=", low, " max=", high)


func _first_blink(main: Main, origin: int) -> void:
	var game := main._game
	for f in range(1, 80):
		game.step(STEP)
		main._sync_view(STEP)
		var pose := _expression(main)
		_check(game.hero.action == "idle" and game.hero.frame == origin + f, "Selection altered body frame")
		_check(pose == Hero.face_pose(game.hero, origin), "Selection idle origin drifted")
		_check((pose.x > 0) == (f >= 69 and f <= 78) and (pose.x == 1) == (f >= 71 and f <= 73), "Wrong first blink")
		main._sync_view(STEP)
		_check(_expression(main) == pose, "Repeat draw advanced face")


func _wardrobe(main: Main) -> void:
	var game := main._game
	var actor := main._hero
	var materials: Array[ShaderMaterial] = []
	_check(Hero.Roster.ACTORS.size() == 3, "Expected three portraits")
	# Reel selects at frame zero; the first draw after selection is already at frame one.
	for index in Hero.Roster.ACTORS.size():
		main._on_command("wardrobe")
		# As on a fresh scene, start with the default model before sending all Tabs in one draw.
		if game.actor_index != 0:
			for tab in Hero.Roster.ACTORS.size() - game.actor_index:
				main._on_command("next_actor")
			main._sync_view(0.0)
		for tab in index:
			main._on_command("next_actor")
		_first_blink(main, 0)
		_mask(actor, index)
		if failed:
			return
		_check(actor._face not in materials, "Reused expression material across models")
		materials.append(actor._face)
		main._on_command("close")
	print("Wardrobe: first blink 69..78, fully closed 71..73 for all three selections")
	main._on_command("wardrobe")
	for i in Hero.Roster.ACTORS.size():
		game.step(72 * STEP)
		main._sync_view(0.0)
		var held := _expression(main)
		var material := actor._face
		_check(held.x == 1, "Expected closed eyes before switch")
		for command in ["hair", "outfit", "base_preview", "base_preview"]:
			var preview := game.base_preview
			main._on_command(command)
			main._sync_view(0.0)
			if command == "base_preview":
				_check(game.base_preview != preview, "Base preview did not toggle")
			_check(actor._face == material and _expression(main) == held, "Appearance reset face: " + command)
		var origin := game.hero.frame
		main._on_command("next_actor")
		main._sync_view(0.0)
		_check(game.hero.frame == origin and actor._face != material and _expression(main) == Vector4.ZERO,
			"New actor inherited the previous blink")
		_check(material.get_shader_parameter("expression") == held, "Switch rewrote retired face")
	# Close and reopen before a draw; this restarts idle even though the model stays bound.
	main._on_command("close")
	main._on_command("wardrobe")
	_first_blink(main, 0)
	main._on_command("next_actor")
	_first_blink(main, game.hero.frame)
	main._on_command("close")
	game.step(STEP, Vector2.RIGHT)
	main._sync_view(STEP)
	_check(_expression(main) == Vector4.ZERO, "Idle expression survived run")
	_first_blink(main, 0)
	_check(game.actor_index == 0 and actor._face != null, "Missing face on return")


func _view(main: Main) -> void:
	var game := main._game
	var actor := main._hero
	game.step(70 * STEP)
	main._sync_view(0.0)
	var material := actor._face
	var held := Hero.face_pose(game.hero)
	_check(held.x > 0 and held.x < 1, "Expected partial closure")
	main._inspecting = true
	for tick in 8:
		main._physics_process(STEP)
		main._process(STEP)
		_check(game.hero.frame == 70 and material.get_shader_parameter("expression") == held, "Inspection advanced face")
	main._inspecting = false
	main._on_command("wardrobe")
	game.step(70 * STEP)
	main._on_command("hair")
	main._sync_view(0.0)
	_check(actor._face == material and _expression(main) == held, "Hair reset the face")
	main._on_command("close")
	_wardrobe(main)
	if failed:
		return
	game.hero.pos = Session.PORTAL
	main._on_command("interact")
	_check(game.place == "dungeon" and _expression(main) == Vector4.ZERO, "Town expression survived entry")
	game.enemy.pos = game.hero.pos + Vector2.RIGHT
	game.command("attack")
	game.step(float(game.hero.move.hits[0].at) * STEP)
	main._sync_view(0.0)
	var contact := game.hero.frame
	var focus := Hero.face_pose(game.hero)
	var stop := game.hitstop
	_check(stop > 0 and focus.z > 0, "Expected a focused hit")
	for tick in stop:
		game.step(STEP)
		main._sync_view(STEP)
		_check(game.hero.frame == contact and actor._face.get_shader_parameter("expression") == focus, "Hitstop changed focus")
	game.step(STEP)
	_check(game.hero.frame == contact + 1, "Hitstop did not release")
	print("View: inspection 8 ticks, wardrobe, model cycle, contact freeze ", stop, " ticks")
	_interrupt(main)
	_defeat(main)


func _interrupt(main: Main) -> void:
	var game := main._game
	# Let the AI retaliate. Start a cut six ticks before its strike so our wind-up is interrupted.
	for tick in 180:
		if game.enemy.move_id == game.moves.enemy_attack.id and game.enemy.frame == game.enemy.move.hits[0].at - 6:
			break
		game.step(STEP)
	main._on_command("attack")
	game.step(5 * STEP)
	main._sync_view(STEP)
	_check(not game.hero.move.is_empty() and _expression(main).z == 1, "Missing interrupted wind-up")
	game.step(STEP)
	main._sync_view(STEP)
	_check(game.hero.action == "hurt" and game.hero.move.is_empty() and game.hitstop > 0, "AI hit missed")
	_check(_expression(main) == Vector4.ZERO, "Attack focus survived interruption")
	for tick in game.hitstop:
		game.step(STEP)
		main._sync_view(STEP)
		_check(game.hero.frame == 0 and _expression(main) == Vector4.ZERO, "Reaction advanced in hitstop")
	game.step(2 * STEP)
	main._sync_view(STEP)
	_check(_expression(main).x == 1, "Eyes did not close after interruption")
	game.step(8 * STEP)
	main._sync_view(STEP)
	_check(_expression(main).x == 0, "Eyes did not reopen after interruption")
	print("Interruption: focused wind-up -> hitstop -> closed at hurt 2 -> open at hurt 10")


func _defeat(main: Main) -> void:
	var game := main._game
	game.step(30.0)
	main._sync_view(0.0)
	_check(game.result == "loss" and game.hero.frame == 0 and _expression(main) == Vector4.ZERO, "Expected lethal hit")
	main._sync_view(Main.DEFEAT_DURATION * 0.09)
	var held := _expression(main)
	_check(held.x > 0 and held.x < 1, "Defeat skipped lid travel")
	paused = true
	main._sync_view(1.0)
	paused = false
	_check(_expression(main) == held, "Pause advanced defeat")
	main._sync_view(0.0)
	_check(_expression(main) == held, "Resampling advanced defeat")
	main._sync_view(Main.DEFEAT_DURATION * 0.15)
	_check(_expression(main).x == 1 and _expression(main).z > 0, "Missing defeat closure")
	main._sync_view(2.0)
	_check(_expression(main) == Vector4(1,0,0,0) and game.hero.frame == 0, "Defeat did not settle")
	main._on_command("return")
	_check(game.place == "town" and main._defeat_elapsed == 0 and _expression(main) == Vector4.ZERO, "Stale defeat on return")
	_first_blink(main, 0)
	print("Defeat: partial closure, pause, relaxed closed pose, return and fresh idle")


func _run() -> void:
	_idle()
	_actions()
	var main := Main.new()
	root.add_child(main)
	_view(main)
	main.free()
	if not failed:
		print("Face test PASS")
	quit(int(failed))
