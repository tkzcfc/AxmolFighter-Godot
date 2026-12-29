extends SceneTree

const Session := preload("res://game/session.gd")
const CombatFx := preload("res://fx/combat_fx.gd")
const DT := 1.0 / Session.HZ

var _game: Session
var _fx := CombatFx.new()
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_fx)
	_test_skills()
	_test_normals_and_counter()
	_test_fixed_actions()
	_test_miss()
	_test_results()
	_test_clear()
	_fx.free()
	print("FX checks: %d, failures: %d" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _empty() -> bool:
	return _fx._mesh.get_surface_count() == 0 and _fx._tails.is_empty()


func _arena(gap: float, axis := Vector2.RIGHT, passive := true) -> void:
	_fx.clear()
	_check(_empty() and _fx._last_tick == -1 and _fx._outro == 0.0, "Residual effects after clear")
	_game = Session.new()
	_game.hero.pos = Session.PORTAL
	_game.command("interact")
	_game.hero.pos = -axis * gap * 0.5
	_game.enemy.pos = axis * gap * 0.5
	_game.hero.face(axis)
	_game.enemy.face(-axis)
	if passive:
		_game.enemy.start("hurt", 200)
	_fx.sync(_game, _game.take_events(), DT)


func _advance(steps := 1) -> Array[Dictionary]:
	for i in steps:
		_game.step(DT)
	var batch := _game.take_events()
	_fx.sync(_game, batch, DT * steps)
	_check(_fx.get_child_count() == 1 and _fx._mesh.get_surface_count() <= 1, "Unbounded FX geometry")
	for event in batch:
		if event.kind == "hit":
			var impacts := _fx._tails.filter(func(t): return t.kind == "hit" and t.event == event)
			_check(impacts.size() == 1 and _fx._mesh.get_surface_count() == 1, "Missing or duplicated impact: " + event.id)
		elif event.kind in ["land", "evade", "buff"]:
			_check(_fx._tails.any(func(t): return t.kind == event.kind and t.tick == event.tick), "Missing feedback: " + event.kind)
	# A second draw without a rule tick must not recreate strokes. Only results
	# use display time for decay; exercise that clock separately below.
	if _game.result.is_empty():
		var tails := _fx._tails.size()
		_fx.sync(_game, [], DT * 0.5)
		_check(_fx._tails.size() == tails, "Repeated display frame changed active effects")
	return batch


func _test_skills() -> void:
	var moves := Session.Moves.new()
	_check(moves.skills.size() == 16, "Expected all four skill pages")
	for index in moves.skills.size():
		var spec := moves.skills[index]
		var gap := 1.57
		if spec.id in ["wake", "aegis", "pile", "ricochet", "crater"]:
			gap = 2.62
		elif spec.id == "comet":
			gap = 3.72
		_arena(gap, Vector2.RIGHT.rotated(-0.19 if index % 2 else 0.21))
		for page in range(index / moves.PAGE_SIZE):
			_game.command("page")
		_game.command(moves.SLOTS[index % moves.PAGE_SIZE])
		var seen := {}
		var contacts := 0
		var pulses := 0
		for i in 140:
			for event in _advance():
				if event.kind != "hit" or event.source != "hero":
					continue
				contacts += 1
				_check(event.id == spec.id, "Wrong skill impact: " + spec.id)
				if event.effect == "direct":
					var stroke := _fx._tails.any(func(t): return t.kind == "strike" and t.tick == event.tick and t.id == spec.id)
					_check(stroke, "Missing strike at contact: " + spec.id)
				else:
					pulses += 1
					if event.effect == "field" and pulses == 3:
						_check(_game.hero.move.is_empty() and _fx._tails.any(func(t): return t.kind == "field"), "Field vanished on recovery")
			for tail in _fx._tails:
				if tail.kind == "strike" and tail.id == spec.id:
					seen[tail.i] = true
			if i > spec.duration + 26 and spec.id not in ["scar", "afterglow"]:
				break
		_check(contacts > 0 and seen.size() == spec.hits.size(), "Unseen skill stages: " + spec.id)
		if spec.id in ["scar", "afterglow"]:
			_check(pulses == 4, "Missing detached impacts: " + spec.id)


func _test_normals_and_counter() -> void:
	_arena(1.46)
	_game.command("attack")
	var order := []
	for i in 140:
		for event in _advance():
			if event.kind != "hit":
				continue
			if event.source == "hero":
				order.append(event.id)
				if order.size() < _game.moves.normals.size():
					_game.command("attack")
			elif event.id == "retort":
				_check(order == ["cut", "draw", "rise", "fall"], "Incorrect combo before counter")
				_check(_fx._tails.any(func(t): return t.kind == "strike" and t.id == "retort"), "Counter stroke missing")
				return
		if _game.enemy.move_id == "retort" and _game.enemy.frame == 17 and _game.hitstop == 0:
			_check(_fx._mesh.get_surface_count() == 1, "Missing counter warning")
			_game.command("attack")
	_check(false, "Missing counter")


func _test_fixed_actions() -> void:
	for action: String in _game.moves.fixed:
		_arena(3.51 if action == "rush" else 1.38, Vector2.RIGHT, action != "dodge")
		if action == "dodge":
			for i in 38:
				_advance()
			_check(_fx._mesh.get_surface_count() == 1, "Missing claw warning")
		_game.command(action, Vector2.UP if action == "dodge" else Vector2.RIGHT)
		var contact := false
		for i in 36:
			for event in _advance():
				if event.id == action and event.kind in ["hit", "evade"]:
					contact = true
		_check(contact, "Missing fixed action feedback: " + action)
	_arena(1.18, Vector2.RIGHT, false)
	_game.command("page")
	_game.command("slot3")
	var blocked := false
	for i in 96:
		for event in _advance():
			if event.kind == "hit" and event.guarded:
				blocked = true
	_check(blocked, "No guarded contact")


func _test_miss() -> void:
	_arena(2.51, Vector2.UP)
	_game.command("attack", Vector2.RIGHT)
	# At 30 Hz the display never samples frame 9 directly.
	for i in 6:
		_advance(2)
	_check(_fx._tails.size() == 1 and _fx._tails[0].kind == "strike" and _fx._tails[0].tick == 9, "Miss generated contact or skipped its stroke")
	for i in 14:
		_advance()
	_check(_empty(), "Expired miss still visible")


func _test_results() -> void:
	for result: String in ["win", "loss"]:
		_arena(1.3, Vector2.RIGHT, result == "win")
		if result == "win":
			_game.enemy.hp = 1
			_game.command("attack")
		else:
			_game.hero.hp = 1
		for i in 50:
			_advance()
			if not _game.result.is_empty():
				break
		_check(_game.result == result and not _empty(), "Missing final contact: " + result)
		var clock := _game.clock
		_fx.sync(_game, [], 0.0)
		_check(not _empty() and _fx._outro == 0.0, "Zero delta consumed final impact")
		for i in 24:
			_advance()
		_check(_empty() and _game.clock == clock, "Result did not decay independently: " + result)
		_game.command("return")
		_advance()
		_check(_empty() and _fx._last_tick == -1 and _fx._outro == 0.0, "Town reset missing")


func _test_clear() -> void:
	for i in 120:
		_arena(1.6, Vector2.RIGHT.rotated(i * 0.31))
		_game.command("page")
		_game.command("page")
		_game.command("slot2")
		for j in 5:
			_advance(2)
		_check(_fx._tails.any(func(t): return t.kind == "field"), "Missing field before clear")
	_fx.clear()
	_check(_empty() and _fx._last_tick == -1 and _fx._previous == Vector3.ZERO, "Failed final clear")
