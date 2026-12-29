extends SceneTree

# External runner only. Time consecutive render callbacks, not simulation delta.
const Main := preload("res://main.gd")
var main: Main
var game: Main.Session
var seconds := OS.get_environment("PERF_SECONDS").to_float()
var rows: Array[Array] = []
var phase := "town"
var started := 0
var previous := 0
var since := 0
var switching := 0
var cycles := 0
var changes := 0
var moves := 0
var pages := 0
var seen_moves := {}
var next_press := 0
var walking := false
var finished := false

func _initialize() -> void:
	var method := RenderingServer.get_current_rendering_method()
	print("ENV engine=%s debug=%s renderer=%s driver=%s window=%s vsync=%s" % [Engine.get_version_info().string, OS.is_debug_build(), method, RenderingServer.get_current_rendering_driver_name(), DisplayServer.window_get_size(), DisplayServer.window_get_vsync_mode()])
	if method != "gl_compatibility" or DisplayServer.get_name() == "headless" or seconds <= 0:
		fail("Expected a graphical GL Compatibility run and positive PERF_SECONDS.")
		return
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	game = main._game
	process_frame.connect(drive)
	RenderingServer.frame_post_draw.connect(sample)

func fail(message: String) -> void:
	finished = true
	printerr("FAIL: ", message)
	quit(1)

func walk(pressed: bool) -> void:
	if walking == pressed:
		return
	walking = pressed
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func enter(label: String) -> void:
	phase = label
	since = Time.get_ticks_usec()

func change(action: String, destination: String) -> void:
	switching = Time.get_ticks_usec()
	main._on_command(action)
	if game.place != destination or main._shown_place != destination:
		fail("Stage change rejected: " + action)
		return
	enter("enter" if destination == "dungeon" else "return")

func fight(now: int) -> void:
	if not game.hero.move_id.is_empty():
		seen_moves[game.hero.move_id] = true
	if game.result != "":
		print("RESULT cycle=%d outcome=%s" % [cycles + 1, game.result])
		enter("settlement")
		return
	if not game.locked:
		main._on_command("lock")
	if now < next_press or game.hero.busy() or game.hero.pos.distance_to(game.enemy.pos) > 1.85:
		return
	next_press = now + 130000
	# Let the main scene consume all combat events. Rotate through the HUD's slots.
	var action := "attack"
	if moves % 3 == 2:
		main._on_command("page")
		pages += 1
	else:
		var slots: Array = game.hud_data().slots
		var slot: Dictionary = slots[(pages + moves % 3 + cycles) % slots.size()]
		if slot.ready:
			action = slot.command
	main._on_command(action)
	moves += 1

func drive() -> void:
	if finished or started == 0:
		return
	var now := Time.get_ticks_usec()
	var age := (now - since) / 1e6
	if age > 35.0:
		fail("Stage timeout: " + phase)
		return
	match phase:
		"town":
			if age >= 0.45:
				main._on_command("wardrobe")
				if not game.wardrobe:
					fail("Wardrobe did not open.")
				enter("wardrobe")
		"wardrobe":
			if changes < 4 and age >= (changes + 1) * 0.16:
				main._on_command(["outfit", "weapon", "collar", "right"][changes])
				changes += 1
			elif changes == 4 and age >= 0.85:
				main._on_command("close")
				walk(true)
				enter("approach")
		"approach":
			if game.near_portal():
				walk(false)
				change("interact", "dungeon")
		"enter":
			if switching == 0:
				enter("battle")
		"battle": fight(now)
		"settlement":
			if age >= 0.9:
				change("return", "town")
		"return":
			if switching == 0:
				cycles += 1
				changes = 0
				enter("town")

func sample() -> void:
	if finished:
		return
	var now := Time.get_ticks_usec()
	if previous == 0:
		started = now
		since = now
		previous = now
		return
	var latency := now - switching if switching != 0 else 0
	switching = 0
	rows.append([now - started, phase, now - previous, latency,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	previous = now
	if now - started >= seconds * 1e6 and cycles >= 1 and phase == "town":
		finished = true
		call_deferred("save")

func save() -> void:
	var file := FileAccess.open(OS.get_environment("PERF_CSV"), FileAccess.WRITE)
	if file == null:
		fail("Cannot open frame log.")
		return
	file.store_line("elapsed_us,phase,frame_us,switch_us,draw_calls,primitives")
	for row in rows:
		file.store_line("%d,%s,%d,%d,%d,%d" % row)
	file.close()
	print("COMPLETE cycles=%d combat_commands=%d page_commands=%d observed_move_ids=%s frames=%d" % [cycles, moves, pages, seen_moves.keys(), rows.size()])
	quit(0)
