extends SceneTree

const Session := preload("res://game/session.gd")
const DT := 1.0 / 60.0
const INPUTS := ["skill", "slot1", "slot2", "slot3"]
# Expected active ticks and unbuffed damage, independent of the move definitions.
const CASES := [
	["crescent", 39, [15, 24], 26], ["wake", 38, [15], 23],
	["crater", 48, [27], 28], ["scar", 44, [19, 43, 67, 91, 115], 30],
	["ricochet", 51, [11, 22, 34], 28], ["halo", 34, [8], 19],
	["aegis", 37, [17], 21], ["anchor", 33, [12], 8],
	["rain", 53, [9, 16, 23, 30, 37], 27], ["pile", 49, [12, 30], 29],
	["afterglow", 31, [6, 26, 46, 66], 24], ["needle", 45, [8, 16, 28], 27],
	["gale", 54, [10, 22, 35], 28], ["relay", 50, [10, 18, 26, 34], 31],
	["tempest", 58, [8, 14, 20, 26, 39], 31], ["comet", 50, [15, 24, 33], 25],
]
const CANCEL_WINDOWS := [
	Vector2i(25, 34), Vector2i(18, 29), Vector2i.ZERO, Vector2i(23, 32),
	Vector2i(36, 43), Vector2i(12, 23), Vector2i(21, 29), Vector2i.ZERO,
	Vector2i(39, 46), Vector2i.ZERO, Vector2i.ZERO, Vector2i(30, 38),
	Vector2i(37, 46), Vector2i.ZERO, Vector2i.ZERO, Vector2i.ZERO,
]
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_catalog()
	_test_cancel_windows()
	_test_interruption()
	_test_motion()
	_test_fields()
	_test_chain()
	_test_defense()
	_test_burst()
	_test_air()
	_test_buffer()
	_test_counter()
	_test_health_limits()
	_test_event_batches()
	_test_clock_and_reset()
	print("Combat checks: %d, failures: %d" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _arena(offset := Vector2(1.5, 0)) -> Session:
	var game := Session.new()
	game.hero.pos = Session.PORTAL
	game.command("interact")
	game.hero.pos = Vector2.ZERO
	game.enemy.pos = offset
	game.enemy.start("hurt", 3000)
	return game


func _slot(game: Session, index: int) -> void:
	for i in 4:
		if game.page * 4 <= index and index < game.page * 4 + 4:
			break
		game.command("page")
	game.command(INPUTS[index % 4])


func _ticks(game: Session, count: int) -> void:
	for i in count:
		game.step(DT)


func _until(game: Session, target: int) -> void:
	for i in 2000:
		if game.clock >= target or game.result != "":
			break
		game.step(DT)
	_check(game.clock == target, "Clock did not reach tick %d" % target)


func _incoming(game: Session, delay: int) -> void:
	game.enemy.face(game.hero.pos - game.enemy.pos)
	game.enemy.cast(game.moves.enemy_attack, game.enemy.facing)
	game.enemy.frame = 42 - delay


func _hits(game: Session) -> Array:
	return game.take_events().filter(func(e): return e.kind == "hit" and e.source == "hero")


func _test_catalog() -> void:
	var names := {}
	for i in CASES.size():
		var game := _arena()
		var row: Array = CASES[i]
		var id: String = row[0]
		_slot(game, i)
		var slot: Dictionary = game.hud_data().slots[i % 4]
		_check(slot.id == id and game.hero.move_id == id and game.hero.action == "skill", "Wrong move: " + id)
		_check(not names.has(slot.name) and not slot.description.is_empty() and slot.command == INPUTS[i % 4], "Wrong HUD: " + id)
		names[slot.name] = true
		_check(slot.cd > 0 and not slot.ready and game.hero.phase() == 0.0, "Wrong initial state: " + id)
		for turn in 4:
			game.command("page")
		_check(game.hud_data().slots[i % 4].cd == slot.cd and game.hero.move_id == id, "Page reset: " + id)
		_until(game, row[1] - 1)
		_check(game.hero.busy() and game.hero.phase() < 1.0, "Ended early: " + id)
		_until(game, row[1])
		_check(not game.hero.busy() and game.hero.move_id == "" and game.hero.height == 0, "Did not finish: " + id)
		_slot(game, i)
		_check(not game.hero.busy(), "Ignored cooldown: " + id)
		game.enemy.start("hurt", 2000)
		_until(game, 125)
		var ticks := []
		for event: Dictionary in _hits(game):
			ticks.append(event.tick)
			_check(event.id == id and event.direction.is_normalized() and event.pos.is_finite() and event.damage > 0, "Bad hit facts: " + id)
		_check(ticks == row[2], "%s contact ticks %s, expected %s" % [id, ticks, row[2]])
		_check(game.enemy.hp == 100 - row[3] and game.enemy.hp > 0, "%s wrong damage %d" % [id, 100 - game.enemy.hp])
		# The last field pulse may have woken the target. Isolate cooldown from its next swing.
		game.enemy.start("hurt", 2000)
		_until(game, roundi(slot.cd * 60) - 1)
		_check(game.cooldown(id) > 0, "Cooldown ended early: " + id)
		game.step(DT)
		_slot(game, i)
		_check(game.hero.move_id == id and game.hero.frame == 0, "Reuse failed: " + id)
		var miss := _arena(Vector2(-5, 4))
		_slot(miss, i)
		_until(miss, 125)
		_check(miss.enemy.hp == 100 and _hits(miss).is_empty() and not miss.hero.busy(), "Whiff did damage: " + id)


func _test_interruption() -> void:
	for i in CASES.size() + 3:
		var game := _arena()
		_incoming(game, 1)
		if i < CASES.size():
			_slot(game, i)
		else:
			game.command(["attack", "rush", "burst"][i - CASES.size()])
		var id := game.hero.move_id
		var cd := game.cooldown(id)
		game.step(DT)
		_check(game.hero.action == "hurt" and game.hero.hp == 84 and game.hero.move_id.is_empty(), "Windup not interrupted: " + id)
		if cd > 0:
			_check(game.cooldown(id) > 0, "Interruption refunded cooldown: " + id)
		game.enemy.start("hurt", 180)
		_until(game, 120)
		_check(game.enemy.hp == 100 and game.hero.guard == 0 and game.hero.power == 0 and not game.hero.busy(), "Interrupted effects persisted: " + id)
	var game := _arena()
	_slot(game, 8)
	_until(game, 10)
	_incoming(game, 1)
	_until(game, 60)
	_check(game.enemy.hp == 96 and game.hero.hp == 84, "Remaining contacts survived interruption")
	game = _arena(Vector2(1.2, 0))
	_slot(game, 10)
	_until(game, 7)
	_incoming(game, 1)
	_until(game, 69)
	_check(game.hero.hp == 84 and game.enemy.hp == 76, "A placed field vanished on interruption")


func _test_cancel_windows() -> void:
	for i in CASES.size():
		var window: Vector2i = CANCEL_WINDOWS[i]
		var id: String = CASES[i][0]
		var game := _arena()
		_slot(game, i)
		var frames := []
		for tick in 100:
			game.step(DT)
			if not game.hero.busy():
				break
			if game.hud_data().cancel and not frames.has(game.hero.frame):
				frames.append(game.hero.frame)
		var expected := [] if window == Vector2i.ZERO else range(window.x, window.y + 1)
		_check(frames == expected, "Wrong confirmed cancel window: " + id)
		game = _arena()
		_slot(game, i)
		if window == Vector2i.ZERO:
			_until(game, 16)
			game.command("dodge", Vector2.UP)
			_ticks(game, 9)
			_check(game.hero.move_id == id and game.dodge_cd == 0, "Cancelled a committed move: " + id)
		else:
			_until(game, window.x)
			game.command("dodge", Vector2.UP)
			_check(game.hero.move_id == "dodge" and game.cooldown(id) > 0, "Confirmed cancel failed: " + id)
			game = _arena(Vector2.LEFT * 4)
			_slot(game, i)
			_until(game, window.x)
			game.command("dodge")
			_check(not game.hud_data().cancel and game.hero.move_id == id, "Whiff cancelled: " + id)


func _test_motion() -> void:
	var game := _arena(Vector2(4, 0))
	game.command("rush")
	_until(game, 12)
	_check(is_equal_approx(game.hero.pos.x, 2.5) and game.enemy.hp == 87, "Rush did not close distance")
	_until(game, 32)
	game.command("rush")
	_check(not game.hero.busy() and not game.hud_data().fixed.rush.ready, "Rush bypassed cooldown")
	_until(game, 105)
	game.command("rush")
	_check(game.hero.move_id == "rush", "Rush did not recharge")
	game = _arena(Vector2(4, 1.35))
	_slot(game, 1)
	_until(game, 18)
	_check(game.hero.pos.x > 2 and game.enemy.height > 0, "Advancing sweep did not launch")
	game = _arena(Vector2(3, 0))
	_slot(game, 4)
	_until(game, 11)
	var first := game.hero.pos.x
	_until(game, 22)
	var second := game.hero.pos.x
	_until(game, 34)
	_check(first > 1 and second < first and game.hero.pos.x > second and game.hero.hits == 3, "Missing return dash")
	game = _arena(Vector2.LEFT * 2)
	_slot(game, 5)
	_until(game, 18)
	_check(game.enemy.pos.x < -3.5 and game.enemy.action == "hurt", "Shockwave did not push outward behind hero")
	game = _arena(Vector2(4.3, 0))
	_slot(game, 11)
	_until(game, 32)
	_check(game.hero.hits == 1 and game.enemy.hp == 85, "Long thrust did not follow two missed cuts")
	game = _arena(Vector2(1.5, -1.8))
	_slot(game, 12)
	_until(game, 38)
	_check(game.hero.hits == 3 and game.enemy.height > 0, "Wide sweep coverage or launch missing")
	game = _arena(Vector2(5, 0))
	_slot(game, 14)
	_until(game, 48)
	var hits := _hits(game)
	_check(hits.size() == 1 and hits[0].ranged and game.enemy.pos.x == 6, "Ranged finisher or wall clamp failed")
	game = _arena(Vector2(5, 0))
	_slot(game, 15)
	_until(game, 37)
	_check(game.hero.pos.x < -1.7 and game.hero.hits == 3, "Retreating volley failed")


func _test_fields() -> void:
	var game := _arena()
	_slot(game, 3)
	_until(game, 20)
	game.enemy.pos = Vector2(-5, 4)
	game.enemy.start("hurt", 200)
	_until(game, 116)
	_check(game.enemy.hp == 70 and _hits(game).back().effect == "wound", "Wound did not follow target")
	game = _arena()
	_slot(game, 10)
	_until(game, 19)
	_check(game.hero.pos.x < -2 and game.enemy.hp == 94, "Field did not stay at departure point")
	game.enemy.pos = Vector2(4, 0)
	game.enemy.start("hurt", 100)
	_until(game, 35)
	game.enemy.pos = Vector2(1, 0)
	game.command("attack")
	_until(game, 47)
	_check(game.enemy.hp == 88 and game.hero.hits == 0 and not game.hud_data().cancel, "Field opened unrelated cancel or missed re-entry")
	_until(game, 100)
	_check(game.enemy.hp == 82, "Field missed pulse repeated or persisted past expiry")


func _test_chain() -> void:
	var game := _arena(Vector2.LEFT * 2)
	_slot(game, 13)
	_until(game, 20)
	game.enemy.pos = Vector2(2, 0)
	_until(game, 37)
	_check(game.hero.hits == 1 and game.enemy.hp == 95, "Chain triggered without prerequisites")
	game = _arena()
	_slot(game, 13)
	_until(game, 20)
	game.enemy.pos = Vector2(3.8, 0)
	_until(game, 37)
	_check(game.hero.hits == 3 and game.enemy.hp == 74, "Two hits did not enable wider chain finisher")


func _test_defense() -> void:
	var game := _arena()
	_incoming(game, 4)
	game.command("dodge", Vector2.UP)
	_ticks(game, 5)
	_check(game.hero.hp == 100 and game.take_events().back().kind == "evade", "Evade feedback missing")
	game = _arena()
	_incoming(game, 18)
	game.command("dodge", Vector2.RIGHT)
	_ticks(game, 18)
	_check(game.hero.hp == 84 and game.hero.action == "hurt", "Dodge recovery should be vulnerable")
	game = _arena()
	_incoming(game, 9)
	_slot(game, 6)
	_until(game, 18)
	_check(game.hero.hp == 92 and game.enemy.hp == 79 and game.hud_data().protected, "Guarded thrust did not trade")
	_until(game, 22)
	_check(not game.hud_data().protected, "Thrust protection leaked")
	game = _arena()
	_slot(game, 7)
	_until(game, 35)
	_incoming(game, 3)
	game.command("attack")
	_until(game, 46)
	_check(game.hero.hp == 92 and game.enemy.hp == 80 and game.hero.action == "attack", "Armor did not protect next cast")
	game.enemy.start("hurt", 200)
	_until(game, 192)
	_check(not game.hud_data().protected and game.hero.guard == 0, "Armor failed to expire")


func _test_burst() -> void:
	var game := _arena()
	game.command("burst")
	_until(game, 35)
	var hp := game.enemy.hp
	game.command("attack")
	_until(game, 45)
	_check(hp - game.enemy.hp == 16 and game.hud_data().power > 0, "Burst did not amplify hit")
	game.enemy.start("hurt", 1500)
	_until(game, 310)
	game.command("burst")
	_check(not game.hero.busy() and game.hero.power == 0, "Burst duration and cooldown conflated")
	hp = game.enemy.hp
	game.command("attack")
	_until(game, 320)
	_check(hp - game.enemy.hp == 12, "Burst modifier survived expiry")
	_until(game, 840)
	game.command("burst")
	_check(game.hero.move_id == "burst", "Burst did not recharge")


func _test_air() -> void:
	var game := _arena()
	_slot(game, 0)
	_until(game, 26)
	var hits := _hits(game)
	_check(hits.size() == 2 and hits[0].lift and hits[1].airborne and game.enemy.height > 0, "Missing aerial follow-up")
	game.command("attack")
	_until(game, 36)
	_check(_hits(game).back().airborne and game.combo == 3, "Launch cancel did not juggle")
	_until(game, 82)
	_check(game.enemy.height == 0 and game.enemy.vertical_speed == 0, "Target never landed")
	game = _arena()
	_slot(game, 9)
	_until(game, 25)
	_check(game.enemy.height > 0.5, "Slam did not first launch")
	_until(game, 30)
	_check(game.enemy.height == 0.0 and _hits(game).back().slam, "Slam did not ground target")
	game = _arena()
	_incoming(game, 15)
	_slot(game, 2)
	_until(game, 16)
	_check(game.hero.height > 1 and game.hero.hp == 100 and game.enemy.hp == 100, "Leap did not clear low strike")
	_until(game, 27)
	_check(game.hero.height == 0 and game.enemy.hp == 72, "Landing pulse mistimed")


func _test_buffer() -> void:
	var game := _arena()
	game.command("attack")
	_ticks(game, 9)
	game.command("skill")
	game.command("page")
	var frozen := [game.clock, game.hero.frame, game.enemy.frame, game.enemy.hp]
	_ticks(game, 3)
	_check(frozen == [game.clock, game.hero.frame, game.enemy.frame, game.enemy.hp], "Hitstop advanced combat")
	game.step(DT)
	_check(game.hero.move_id == "cut" and not game.hud_data().cancel, "Cancelled before window")
	game.step(DT)
	_check(game.hero.move_id == "crescent" and game.page == 1 and game.skill_cd == 0, "Buffer lost original slot on page switch")
	game = _arena(Vector2.LEFT * 2)
	game.command("attack")
	_ticks(game, 11)
	game.command("rush")
	_ticks(game, 16)
	_check(not game.hero.busy() and game.cooldown("rush") == 0, "Miss opened cancel or stale input survived")
	game = _arena()
	game.command("attack")
	_until(game, 22)
	game.command("rush")
	_check(game.hero.move_id == "cut", "Late cancel bypassed recovery")
	_until(game, 26)
	_check(game.hero.move_id == "rush", "Short tap did not buffer through recovery")
	game = _arena()
	game.command("skill")
	_until(game, 15)
	var cooldown := game.skill_cd
	var height := game.enemy.height
	_ticks(game, 3)
	_check(game.skill_cd == cooldown and game.enemy.height == height and game.clock == 15, "Hitstop advanced cooldown or air time")
	_until(game, 16)
	_check(game.skill_cd < cooldown and game.enemy.height > height, "Hitstop did not resume")


func _test_counter() -> void:
	var game := _arena()
	for id: String in ["cut", "draw", "rise", "fall"]:
		game.command("attack")
		_check(game.hero.move_id == id, "Wrong normal chain stage: " + id)
		for i in 45:
			game.step(DT)
			if game.hud_data().cancel or not game.hero.busy():
				break
	_check(game.enemy.hp == 50 and game.combo == 4, "Normal chain failed")
	for i in 30:
		if game.enemy.move_id == "retort":
			break
		game.step(DT)
	_check(game.enemy.move_id == "retort" and game.hud_data().enemy_protected, "No counter opportunity after chain")
	_ticks(game, 30)
	_check(game.hero.hp == 88 and game.combo == 0, "Counter did not punish standing still")
	game = _arena()
	game.command("attack")
	_until(game, 42)
	game.command("attack")
	_check(game.hero.move_id == "cut", "Normal chain failed to expire")
	game = _arena()
	_slot(game, 8)
	_until(game, 55)
	_check(game.enemy.move_id == "retort", "Flurry provided no counter opportunity")
	_until(game, 72)
	game.command("dodge", Vector2.UP)
	_until(game, 82)
	_check(game.hero.hp == 100 and game.enemy.frame > 24, "Counter should be avoidable")


func _test_health_limits() -> void:
	var game := _arena()
	# Unequal limits expose swapped HUD fields or a hardcoded full-health value.
	game.hero = Session.Fighter.new(game.hero.pos, game.hero.facing, game.hero.stride, 137)
	game.enemy = Session.Fighter.new(game.enemy.pos, game.enemy.facing, game.enemy.stride, 9)
	var data := game.hud_data()
	_check(data.hp == 137 and data.max_hp == 137 and data.enemy_hp == 9 and data.enemy_max_hp == 9, "Health did not start at each fighter's limit")
	game.command("attack")
	_ticks(game, 9)
	data = game.hud_data()
	_check(data.result == "win" and data.enemy_hp == 0 and data.enemy_max_hp == 9 and data.max_hp == 137, "Lethal hit changed health limits")
	_check(_hits(game).back().damage == 9, "Damage exceeded remaining health")


func _test_event_batches() -> void:
	var game := _arena()
	_slot(game, 9)
	_until(game, 30)
	var events := game.take_events()
	_check(events.map(func(e): return e.kind) == ["cast", "hit", "hit", "land"], "Missing or reordered slam events")
	_check(game.take_events().is_empty(), "Events were delivered twice")
	_check(events.size() == 4 and events[0].tick == 0 and events[1].lift and events[2].height > 0.0
		and events[2].slam and events[3].source == "enemy" and events[3].height == 0.0, "Lost pre-impact or landing facts")
	_check(game.hero.run_distance == 0.0 and game.enemy.run_distance == 0.0, "Cast or knockback added stride distance")
	_ticks(game, game.hitstop)
	_check(game.take_events().is_empty(), "Hitstop duplicated an impact")
	game = _arena()
	game.command("burst")
	_until(game, 10)
	events = game.take_events()
	_check(events.map(func(e): return e.kind) == ["cast", "buff", "hit"], "Wrong burst event order")
	_check(events.size() == 3 and events[1].power == 300 and events[2].damage == 8, "Burst activation not reflected in impact")
	game = _arena()
	_incoming(game, 2)
	game.command("rush")
	game.command("skill")
	_ticks(game, 2)
	events = game.take_events()
	_check(events.size() == 2 and events[0].id == "rush" and events[1].source == "enemy" and events[1].kind == "hit", "Wrong interruption batch")
	_check(not game.hud_data().buffered and game.hero.move_id.is_empty(), "Interruption kept a pending move")
	_ticks(game, 30)
	_check(game.take_events().is_empty() and game.hero.run_distance == 0.0, "Interrupted cast emitted a later event or ran during knockback")


func _test_clock_and_reset() -> void:
	var game := _arena()
	var other := _arena()
	_slot(game, 8)
	_slot(other, 8)
	_ticks(game, 90)
	other.step(1.5)
	_check(game.hud_data() == other.hud_data() and game.take_events() == other.take_events(), "Delta batching changed events")
	game = _arena()
	game.command("lock")
	game.enemy.hp = 5
	_slot(game, 10)
	_ticks(game, 10)
	_check(game.result == "win" and game.enemy.hp == 0 and game.page == 2, "Field kill failed")
	var data := game.hud_data()
	game.command("page")
	game.command("burst")
	_ticks(game, 120)
	_check(game.hud_data() == data, "Result did not freeze combat facts")
	var final_batch := game.take_events()
	_check(final_batch.map(func(e): return e.kind) == ["cast", "field", "hit"] and final_batch.back().damage == 5, "Final field hit was lost or repeated")
	_check(game.take_events().is_empty(), "Result replayed final batch")
	game.command("return")
	_check(game.take_events().is_empty() and not game.locked and game.page == 0 and game.combo == 0, "Town retained fight state")
	game.hero.pos = Session.PORTAL
	game.command("interact")
	game.enemy.pos = game.hero.pos + Vector2.RIGHT
	game.enemy.start("hurt", 120)
	_ticks(game, 100)
	_check(game.enemy.hp == 100 and game.cooldown("afterglow") == 0 and game.hero.guard == 0, "Stale field, cooldown or armor on re-entry")
	game = _arena()
	game.command("burst")
	_until(game, 33)
	game.hero.hp = 1
	game.enemy.pos = Vector2.RIGHT
	_incoming(game, 1)
	game.command("rush")
	_ticks(game, 1)
	_check(game.result == "loss" and game.hero.power > 0 and game.cooldown("rush") > 0, "Expected loss while empowered")
	game.step(DT * 0.5)
	game.command("return")
	_check(game.hero.power == 0 and game.cooldown("rush") == 0 and game.take_events().is_empty(), "Defeat retained bonus, cooldown or events")
	game.step(DT * 0.75, Vector2.RIGHT)
	game.hero.pos = Session.PORTAL
	game.command("interact")
	game.step(DT * 0.5)
	_check(game.clock == 0 and game.enemy.frame == 0, "Fractional town tick leaked into battle")
