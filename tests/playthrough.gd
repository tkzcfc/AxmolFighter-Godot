extends SceneTree

# External graphical replay. The project owns the hero, input routing, clocks and FX.
# Never consume the event queue: only inspect impacts already displayed by CombatFx.
const Scene := preload("res://main.tscn")
const Main := preload("res://main.gd")
const SKILLS := [
	"crescent", "wake", "crater", "scar", "ricochet", "halo", "aegis", "anchor",
	"rain", "pile", "afterglow", "needle", "gale", "relay", "tempest", "comet",
]
const SLOTS := [KEY_K, KEY_L, KEY_U, KEY_I]
const NORMALS := ["cut", "draw", "rise", "fall"]
const MAX_FRAMES := 8000
const MAX_MS := 240000
var main: Main
var game: Main.Session
var output := OS.get_environment("TMPDIR")
var started := Time.get_ticks_msec()
var watchdog := 0
var frame := 0
var checks := 0
var failed := false
var round_no := 0
var wins := 0
var losses := 0
var dealt := 0
var taken := 0
var shots := 0
var first_hits := {}
var skill_casts := {}
var totals := {}
var used_mouse := {}
var air_seen := false


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	watchdog += 1
	if watchdog > MAX_FRAMES or Time.get_ticks_msec() - started > MAX_MS:
		push_error("P4 replay timeout at frame %d, round %d" % [frame, round_no])
		quit(2)
	return false


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok and not failed:
		failed = true
		push_error("P4 replay failed at check %d, frame %d, round %d: %s" % [checks, frame, round_no, reason])
		_log("FAIL")
		quit(1)


func _range() -> float:
	return game.hero.pos.distance_to(game.enemy.pos)


func _log(label: String) -> void:
	print("[%04d R%d T%d] %s place=%s page=%d lock=%s hero=%s dir=%s %s/%s:%d hp=%d y=%.2f enemy=%s %s/%s:%d hp=%d y=%.2f range=%.2f combo=%d stop=%d result='%s'" % [
		frame, round_no, game.clock, label, game.place, game.page + 1, game.locked,
		game.hero.pos, game.hero.facing, game.hero.action, game.hero.move_id, game.hero.frame, game.hero.hp, game.hero.height,
		game.enemy.pos, game.enemy.action, game.enemy.move_id, game.enemy.frame, game.enemy.hp, game.enemy.height,
		_range(), game.combo, game.hitstop, game.result])


func _shot(label: String) -> void:
	var image := root.get_texture().get_image()
	var path := output.path_join("%02d_%s.png" % [shots + 1, label])
	_check(not image.is_empty() and image.save_png(path) == OK, "Capture failed: " + path)
	shots += 1
	print("PNG frame=%d %s %s" % [frame, image.get_size(), path])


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


func _click(action: String) -> void:
	var ui := main._hud._ui
	if not ui.targets.has(action):
		_check(false, "No HUD target for %s: %s" % [action, ui.targets.keys()])
		return
	var rect: Rect2 = ui.targets[action]
	var point := ui.get_global_transform_with_canvas() * rect.get_center()
	_check(root.get_visible_rect().has_point(point), "HUD center outside viewport: " + action)
	print("[%04d] CLICK %s center=%s" % [frame, action, point])
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for pressed: bool in [true, false]:
		var button := InputEventMouseButton.new()
		button.position = point
		button.global_position = point
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(button, true)
	used_mouse[action] = true


func _frames(count: int) -> void:
	for i in count:
		var hp := game.hero.hp
		var enemy_hp := game.enemy.hp
		await RenderingServer.frame_post_draw
		frame += 1
		if game.hero.hp < hp or game.enemy.hp < enemy_hp:
			_audit_damage(enemy_hp - game.enemy.hp, hp - game.hero.hp)


# Match exact source, tick and damage, including simultaneous field/wound ticks.
# A lingering tail in hitstop is not a second hit. A field can hit without a live cast.
func _audit_damage(outgoing: int, incoming: int) -> void:
	var hero_sum := 0
	var enemy_sum := 0
	for tail: Dictionary in main._fx._tails:
		if tail.kind != "hit" or tail.tick != game.clock:
			continue
		var e: Dictionary = tail.event
		var id: String = e.id
		_check(e.damage > 0 and e.tick == game.clock, "Invalid displayed hit event")
		_log("HIT %s %s/%s contact=%d damage=%d lift=%s air=%s slam=%s" % [e.source, id, e.effect, e.frame, e.damage, e.lift, e.airborne, e.slam])
		if e.source == "enemy":
			enemy_sum += e.damage
			continue
		hero_sum += e.damage
		totals[id] = totals.get(id, 0) + e.damage
		if e.effect == "direct":
			_check(game.hero.move_id == id and game.hero.frame == e.frame, "Direct damage disagreed with current move: " + id)
		if first_hits.has(id):
			continue
		if id in SKILLS:
			_check(skill_casts.has(id) and game.cooldown(id) > 0.0, "Skill hit without cast and cooldown: " + id)
			_check(e.effect == ("field" if id == "afterglow" else "direct"), "Unexpected first contact: " + id)
		first_hits[id] = [round_no, frame, game.clock, e.frame, e.damage, e.effect]
		_shot("hit_" + id)
	_check(hero_sum == outgoing and enemy_sum == incoming, "Displayed impacts did not reconcile with actual HP loss")
	dealt += outgoing
	taken += incoming


func _gear() -> void:
	_check(Vector3i(game.outfit, game.weapon, game.collar) == Vector3i.ONE, "Wardrobe state changed")
	for name: String in ["Suit", "Blade", "Collar"]:
		for variant in 2:
			var parts := main._hero.find_children(name + str(variant), "MeshInstance3D", true, false)
			_check(parts.size() == 1 and parts[0].is_visible_in_tree() == (variant == 1), "Wrong visible part: " + name)


func _equip() -> void:
	_check(game.place == "town" and Vector3i(game.outfit, game.weapon, game.collar) == Vector3i.ZERO, "Unexpected starting town")
	_tap(KEY_C)
	await _frames(2)
	_check(game.wardrobe, "Wardrobe did not open")
	for code: Key in [KEY_1, KEY_2, KEY_3]:
		_tap(code)
		await _frames(1)
	_gear()
	_shot("wardrobe")
	_tap(KEY_ESCAPE)
	await _frames(3)
	_check(not game.wardrobe, "Wardrobe did not close")


func _fresh() -> void:
	var data := game.hud_data()
	_check(data.max_hp == 100 and data.enemy_max_hp == 100 and data.hp == 100 and data.enemy_hp == 100, "Did not start at full health")
	_check(not game.locked and game.result.is_empty() and game.page == 0 and game.combo == 0 and not data.buffered, "Stale encounter state")
	_check(game.hero.power == 0 and game.hero.guard == 0 and game.hitstop == 0, "Stale bonus or hitstop")
	for id: String in SKILLS + ["rush", "burst", "dodge"]:
		_check(game.cooldown(id) == 0.0, "Cooldown survived scene change: " + id)
	_gear()


func _enter() -> void:
	round_no += 1
	dealt = 0
	taken = 0
	_key(KEY_W, true)
	for i in 145:
		await _frames(1)
		if game.near_portal():
			break
	_key(KEY_W, false)
	await _frames(2)
	_check(game.near_portal(), "Walk did not reach portal")
	if round_no == 2:
		_click("interact")
	else:
		_tap(KEY_E)
	await _frames(2)
	_check(game.place == "dungeon" and main._enemy.visible, "Dungeon entry failed")
	_fresh()
	if round_no == 2:
		_click("lock")
	else:
		_tap(KEY_TAB)
	await _frames(4)
	_check(game.locked and game.hero.facing.dot(game.hero.pos.direction_to(game.enemy.pos)) > 0.999, "Target lock failed")
	_log("START")


func _end(expected: String) -> void:
	# Only use ordinary attacks to finish a skill round. For defeat, stop fighting.
	for i in 1200:
		if not game.result.is_empty():
			break
		if expected == "win" and not game.hero.busy() and game.hitstop == 0 and _range() <= 1.8:
			_tap(KEY_J)
		await _frames(1)
	_check(game.result == expected and game.locked, "Expected locked " + expected)
	_check(dealt == 100 - game.enemy.hp and taken == 100 - game.hero.hp, "Round damage mismatch")
	if expected == "win":
		_check(game.enemy.hp == 0 and game.hero.hp > 0, "Invalid victory")
		wins += 1
	else:
		_check(game.hero.hp == 0 and game.enemy.hp > 0, "Invalid defeat")
		losses += 1
	var frozen := [game.clock, game.hero.frame, game.enemy.frame, game.hud_data()]
	_tap(KEY_F6)
	_tap(KEY_TAB)
	_tap(KEY_Q)
	await _frames(58 if expected == "loss" else 22)
	_check(frozen == [game.clock, game.hero.frame, game.enemy.frame, game.hud_data()] and main._hud.visible, "Result did not freeze rules and input")
	_check(main._fx._tails.is_empty() and main._fx._mesh.get_surface_count() == 0, "FX remained over the result")
	_log("END damage=%d taken=%d" % [dealt, taken])
	if wins == 1 or expected == "loss":
		_shot(expected)
	if expected == "loss" or round_no == 2:
		_click("return")
	else:
		_tap(KEY_ENTER)
	await _frames(3)
	_check(game.place == "town" and game.hero.pos == Main.Session.TOWN_START and not main._enemy.visible, "Return did not restore town")
	_check(game.clock == 0 and game.hero.action == "idle" and main._defeat_elapsed == 0.0, "Return did not clear clocks")
	_fresh()
	_log("RETURN gear=1/1/1")


# Wait for real pursuit and avoid starting a long windup just before an incoming hit.
func _opening(distance: float) -> void:
	for i in 320:
		var foe := game.enemy
		var late := foe.move_id == "claw" and foe.frame >= 13 and foe.frame < 42
		if game.hitstop == 0 and not game.hero.busy() and _range() <= distance and not late and not foe.protected_now():
			return
		if not game.result.is_empty():
			break
		await _frames(1)
	_check(false, "Timed out waiting for a safe opening")


func _skill_page(page: int) -> void:
	await _enter()
	for i in page:
		if i == 0:
			_click("page")
		else:
			_tap(KEY_Q)
		await _frames(2)
		_check(game.page == i + 1, "Page action did not advance exactly once")
	_check(game.page == page and main._hud._data.page == page, "Page mismatch")
	_shot("page_%d" % (page + 1))
	for slot in 4:
		var id: String = SKILLS[page * 4 + slot]
		await _opening(1.65)
		var entry: Dictionary = main._hud._data.slots[slot]
		_check(entry.id == id and entry.ready and game.cooldown(id) == 0.0, "Slot not ready: " + id)
		if slot == page:
			_click(entry.command)
		else:
			_tap(SLOTS[slot])
		await _frames(1)
		_check(game.hero.move_id == id and game.cooldown(id) > 0.0 and not main._hud._data.slots[slot].ready, "Skill did not commit: " + id)
		skill_casts[id] = game.clock
		_log("CAST %s cd=%.3f" % [id, game.cooldown(id)])
		for i in 100:
			await _frames(1)
			if id == "crater" and game.hero.frame == 16:
				_check(game.hero.height > 1.0 and is_equal_approx(main._hero.position.y, game.hero.height), "Hero jump height mismatch")
				_shot("crater_jump")
			if not game.result.is_empty() or not game.hero.busy():
				break
		_check(first_hits.has(id), "No damage attributed to " + id)
		if slot < 3:
			_check(game.result.is_empty(), "Duel ended before the last skill")
	await _end("win")


func _inspect_hitstop() -> void:
	var camera := root.get_camera_3d()
	var shot := camera.transform
	var frozen := [game.clock, game.hero.frame, game.enemy.frame, game.hud_data(), main._fx._tails.size()]
	_check(game.hitstop > 0 and not main._fx._tails.is_empty(), "No contact to inspect")
	_tap(KEY_F6)
	_tap(KEY_Q)
	_tap(KEY_K)
	_key(KEY_D, true)
	await _frames(30)
	_key(KEY_D, false)
	_check(not main._hud.visible and not camera.transform.is_equal_approx(shot), "Inspection camera did not move")
	_check(frozen == [game.clock, game.hero.frame, game.enemy.frame, game.hud_data(), main._fx._tails.size()], "F6 changed hitstop, FX or gameplay")
	_shot("f6_contact")
	var stop := game.hitstop
	_tap(KEY_F6)
	await _frames(1)
	_check(main._hud.visible and camera.transform.is_equal_approx(shot), "F6 did not restore the camera")
	_check(game.hitstop == stop - 1 and game.clock == frozen[0] and game.hero.frame == frozen[1], "Hitstop advanced the action clock")
	_log("F6 restored; hitstop held contact")


func _combo() -> void:
	await _enter()
	await _opening(1.65)
	for index in NORMALS.size():
		var id: String = NORMALS[index]
		if index > 0:
			_check(game.hud_data().cancel and game.hero.frame < game.hero.duration, "Did not cancel the preceding normal")
			_log("CANCEL into " + id)
		_tap(KEY_J)
		await _frames(1)
		_check(game.hero.move_id == id and game.hero.frame == 1, "Wrong normal: " + id)
		for tick in 60:
			await _frames(1)
			if id == "cut" and game.hitstop > 0:
				await _inspect_hitstop()
				await _frames(game.hitstop)
			if game.hud_data().cancel or not game.hero.busy():
				break
		_check(game.combo == index + 1 and game.hero.hp == 100, "Broken normal chain: " + id)
		if id == "rise":
			air_seen = game.enemy.height > 0.0 and is_equal_approx(main._enemy.position.y, game.enemy.height)
			_check(air_seen, "Enemy did not appear airborne")
			_shot("rise_air_cancel")
	_check(game.enemy.hp == 50 and game.enemy.height == 0.0, "Four-hit finisher did not land")
	await _end("win")


func _fixed_actions() -> void:
	await _enter()
	await _opening(4.0)
	var start := game.hero.pos
	var launch_tick := game.clock
	_tap(KEY_F)
	await _frames(12)
	_check(game.hero.move_id == "rush" and game.cooldown("rush") > 0 and start.distance_to(game.hero.pos) > 2.0 and first_hits.has("rush"), "Rush missed")
	var window: Vector2i = game.hero.move.cancel
	_tap(KEY_V)
	await _frames(1)
	_check(game.hud_data().buffered and game.hitstop > 0, "Burst was not buffered in hitstop")
	for i in 20:
		await _frames(1)
		if game.hero.move_id == "burst":
			break
	var cancel_frame := game.clock - launch_tick - game.hero.frame
	_check(game.hero.move_id == "burst" and game.cooldown("burst") > 0 and cancel_frame >= window.x and cancel_frame <= window.y, "Buffered burst missed the rush cancel window")
	_log("BUFFER rush -> burst at frame %d" % cancel_frame)
	await _frames(10)
	_check(game.hero.power > 0 and first_hits.has("burst"), "Burst failed to activate or hit")
	_log("POWER remaining=%d" % game.hero.power)
	for i in 200:
		if game.enemy.move_id == "claw" and game.enemy.frame == 39 and not game.hero.busy():
			break
		await _frames(1)
	_check(game.enemy.move_id == "claw" and game.enemy.frame == 39, "No incoming strike for dodge")
	_shot("incoming_claw")
	var hp := game.hero.hp
	var origin := game.hero.pos
	_tap(KEY_SPACE)
	await _frames(3)
	_check(game.hero.move_id == "dodge" and game.dodge_cd > 0 and game.hero.pos.distance_to(origin) > 0.2, "Dodge did not move")
	_check(game.hero.hp == hp and main._fx._tails.any(func(t): return t.kind == "evade" and t.tick == game.clock), "Incoming strike was not evaded")
	_log("EVADE")
	_shot("dodge_evade")
	await _end("loss")


func _run() -> void:
	if output.is_empty() or not DirAccess.dir_exists_absolute(output) or DisplayServer.get_name() == "headless":
		push_error("P4 replay requires an existing TMPDIR and a graphical display")
		quit(2)
		return
	print("P4 input replay project=%s output=%s renderer=%s" % [ProjectSettings.globalize_path("res://"), output, RenderingServer.get_video_adapter_name()])
	main = Scene.instantiate()
	root.add_child(main)
	current_scene = main
	game = main._game
	await _frames(5)
	await _equip()
	await _combo()
	for page in 4:
		await _skill_page(page)
	await _fixed_actions()
	_shot("return_equipped")
	for id: String in SKILLS:
		_check(skill_casts.has(id) and first_hits.has(id) and totals.get(id, 0) > 0, "Missing verified contact: " + id)
		print("VERIFIED %s first=[round,frame,tick,contact,damage,effect] %s total=%d" % [id, first_hits[id], totals[id]])
	for action: String in ["page", "skill", "slot1", "slot2", "slot3", "return"]:
		_check(used_mouse.has(action), "Missing mouse input: " + action)
	_check(wins == 5 and losses == 1 and air_seen, "Missing round or airborne proof")
	print("P4 replay: frames=%d checks=%d failed=%s skills=%d wins=%d losses=%d PNGs=%d" % [frame, checks, failed, skill_casts.size(), wins, losses, shots])
	quit(1 if failed else 0)
