extends SceneTree

const Session := preload("res://game/session.gd")
const DT := 1.0 / 60.0
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_town()
	_test_stride()
	_test_blocked_run()
	_test_stride_reset()
	_test_strikes()
	_test_headings()
	_test_lock()
	_test_dodge_directions()
	_test_arena()
	_test_pursuit()
	_test_cooldowns()
	_test_enemy()
	_test_frozen_loss()
	_test_replay()
	print("Session checks: %d, failures: %d" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error(message)


func _ticks(game: Session, count: int, movement: Vector2 = Vector2.ZERO) -> void:
	for tick in count:
		game.step(DT, movement)


func _enter(game: Session) -> void:
	_ticks(game, 106, Vector2.RIGHT)
	_check(game.near_portal(), "Walking from spawn should reach the portal")
	game.command("interact")
	_check(game.place == "dungeon", "Portal interaction should start a challenge")


func _test_town() -> void:
	var game := Session.new()
	_check_full_health(game)
	game.command("interact")
	game.command("outfit")
	game.command("weapon")
	game.command("collar")
	game.command("lock")
	_check(not game.locked and not game.hud_data().locked, "Town should not allow lock-on")
	game.command("attack")
	_check(game.place == "town" and game.hero.pos == Vector2(-2.5, 0), "Entry outside portal")
	_check(game.hero.action == "idle", "Town accepted an attack")
	_check_appearance(game, Vector3i.ZERO)
	_ticks(game, 240, Vector2(1, -1))
	_check(game.hero.pos == Vector2(5.2, -1.25), "Upper movement bounds")
	_ticks(game, 260, Vector2(-1, 1))
	_check(game.hero.pos == Vector2(-5.2, 1.25), "Lower movement bounds")
	game.hero.pos = Vector2(3.85, 1.25)
	game.command("interact")
	_check(game.place == "town", "Portal must account for depth")
	game.hero.pos = Session.PORTAL
	game.command("wardrobe")
	game.command("lock")
	_check(not game.locked, "Wardrobe should not allow lock-on")
	game.command("collar")
	_check_appearance(game, Vector3i(0, 0, 1))
	game.command("outfit")
	_check_appearance(game, Vector3i(1, 0, 1))
	game.command("weapon")
	game.command("interact")
	_ticks(game, 180, Vector2(1, -1))
	_check(game.wardrobe and game.place == "town" and not game.near_portal(), "Wardrobe mode lock")
	_check(game.hero.pos == Session.PORTAL and game.hero.action == "idle", "Wardrobe allowed movement")
	_check(is_equal_approx(game.view_angle, TAU * 0.2), "Held rotation should wrap at 360 degrees")
	var angle := game.view_angle
	game.command("left")
	_check(game.view_angle < angle, "Left button rotation")
	game.command("right")
	_check(is_equal_approx(game.view_angle, angle), "Right button rotation")
	game.command("close")
	_check(not game.wardrobe, "Escape did not exit wardrobe")
	_check_appearance(game, Vector3i.ONE)
	game.command("wardrobe")
	game.command("outfit")
	game.command("weapon")
	game.command("collar")
	game.command("wardrobe")
	_check(not game.wardrobe, "C did not exit wardrobe")
	_check_appearance(game, Vector3i.ZERO)


func _test_stride() -> void:
	var game := Session.new()
	_check(game.hero.stride == 3.3534 and game.hero.phase() == 0.0, "Wrong boot stride or initial phase")
	_ticks(game, 10, Vector2(0.3, 0.4))
	_check(is_equal_approx(game.hero.phase(), 0.3 / 3.3534), "Analog run used elapsed time instead of distance")
	_ticks(game, 10, Vector2(-0.3, -0.4))
	_check(game.hero.pos.is_equal_approx(Session.TOWN_START) and is_equal_approx(game.hero.run_distance, 0.6), "Reversal lost path length")
	_ticks(game, 60, Vector2.RIGHT)
	_check(is_equal_approx(game.hero.phase(), 4.2 / 3.3534 - 1.0), "Run phase did not wrap")
	_ticks(game, 12)
	_check(game.hero.action == "idle" and game.hero.run_distance == 0.0 and is_equal_approx(game.hero.phase(), 0.2 / 1.6), "Idle did not resume its own clock")
	game.step(DT, Vector2.RIGHT)
	_check(is_equal_approx(game.hero.phase(), 0.06 / 3.3534), "Restart retained previous stride")
	game.command("wardrobe")
	_check(game.hero.run_distance == 0.0 and game.hero.phase() == 0.0, "Wardrobe retained running phase")


func _test_blocked_run() -> void:
	var game := Session.new()
	game.hero.pos = Vector2(0, 1.23)
	game.step(DT, Vector2.DOWN)
	_check(game.hero.action == "run" and is_equal_approx(game.hero.phase(), 0.02 / 3.3534), "Town edge counted blocked distance")
	_ticks(game, 5, Vector2.DOWN)
	_check(game.hero.action == "idle" and game.hero.run_distance == 0.0, "Running in place against town edge")
	game.step(DT, Vector2(1, 1))
	_check(is_equal_approx(game.hero.phase(), 0.06 / sqrt(2.0) / 3.3534), "Wall slide counted blocked motion")
	game = _duel(Vector2.RIGHT * 0.78)
	game.command("lock")
	game.step(DT, Vector2.RIGHT)
	_check(is_equal_approx(game.hero.run_distance, 0.03), "Body contact did not shorten stride")
	_ticks(game, 5, Vector2.RIGHT)
	_check(game.hero.action == "idle" and game.hero.run_distance == 0.0, "Running in place against enemy")
	game.step(DT, Vector2.UP)
	_check(is_equal_approx(game.hero.phase(), 0.06 / 3.3534), "Locked strafe did not restart running phase")
	game.command("dodge", Vector2.LEFT)
	_ticks(game, 4)
	_check(game.hero.run_distance == 0.0 and is_equal_approx(game.hero.phase(), 4.0 / 20), "Dodge advanced running phase")


func _test_stride_reset() -> void:
	var game := Session.new()
	_enter(game)
	_check(game.hero.run_distance == 0.0 and game.hero.phase() == 0.0, "Town run survived entry")
	_ticks(game, 12, Vector2.DOWN)
	_check(is_equal_approx(game.hero.phase(), 0.72 / 3.3534), "Wrong dungeon stride")
	_check(is_equal_approx(game.enemy.phase(), 0.2 / 0.48), "Enemy lost full-speed cadence")
	# Seed a result before a finishing hit resets either actor's running state.
	game.result = "win"
	game.command("return")
	_check_spawn_clocks(game)
	game.step(DT, Vector2.RIGHT)
	_check(is_equal_approx(game.hero.phase(), 0.06 / 3.3534), "First town stride after return was not fresh")


func _check_spawn_clocks(game: Session) -> void:
	for actor in [game.hero, game.enemy]:
		_check(actor.action == "idle" and actor.run_distance == 0.0 and actor.frame == 0 and actor.phase() == 0.0, "Return retained an action clock or running distance")


func _check_full_health(game: Session) -> void:
	var data := game.hud_data()
	_check(game.hero.max_hp == 100 and game.enemy.max_hp == 100, "Unexpected starting health limits")
	_check(game.hero.hp == game.hero.max_hp and game.enemy.hp == game.enemy.max_hp, "Spawn did not restore full health")
	_check(data.hp == data.max_hp and data.max_hp == game.hero.max_hp and data.enemy_hp == data.enemy_max_hp
		and data.enemy_max_hp == game.enemy.max_hp, "Wrong spawn health facts in " + game.place)


func _check_appearance(game: Session, expected: Vector3i) -> void:
	var data := game.hud_data()
	_check(Vector3i(game.outfit, game.weapon, game.collar) == expected, "Wrong equipment: expected %s" % expected)
	_check(Vector3i(data.outfit, data.weapon, data.collar) == expected, "Wrong HUD equipment: expected %s" % expected)


# Lock the opponent in windup so each test controls the exact separation at contact.
func _duel(offset: Vector2) -> Session:
	var game := Session.new()
	_enter(game)
	game.enemy.pos = game.hero.pos + offset
	game.enemy.cast(game.moves.enemy_attack, game.enemy.facing)
	return game


func _test_headings() -> void:
	for angle in [0.0, 22.5, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0, 337.0]:
		var forward := Vector2.RIGHT.rotated(deg_to_rad(angle))
		var side := forward.orthogonal()
		var game := _duel(forward * 1.5)
		game.step(DT, forward)
		_check(game.hero.facing.is_equal_approx(forward), "Wrong heading while walking at %s" % angle)
		for action: String in ["attack", "skill"]:
			var reach := 2.1 if action == "attack" else 3.2
			var width := 0.68 if action == "attack" else 1.0
			var hp := 88
			var hits := [Vector2(1.5, 0), Vector2(reach, width), Vector2(1.5, -width)]
			var misses := [Vector2(-1.5, 0), Vector2(reach + 0.02, 0), Vector2(1.5, -width - 0.02)]
			for local: Vector2 in hits + misses:
				game = _duel(forward * local.x + side * local.y)
				game.hero.facing = -forward
				game.command(action, forward * 0.6)
				_ticks(game, 16, -forward)
				_check(game.hero.facing.is_equal_approx(forward) and game.enemy.hp == (hp if local in hits else 100),
						"%s failed at %s degrees, local target %s" % [action, angle, local])


func _test_lock() -> void:
	var game := _duel(Vector2.UP * 1.5)
	_check(not game.locked and game.hero.facing == Vector2.RIGHT and game.enemy.facing == Vector2.LEFT, "Wrong spawn facing or lock")
	game.command("lock")
	_check(game.hud_data().locked and game.hero.facing == Vector2.UP, "Lock did not acquire enemy")
	_ticks(game, 4, Vector2.RIGHT)
	_check(game.hero.facing.is_equal_approx(game.hero.pos.direction_to(game.enemy.pos)), "Locked strafe lost target")
	game.command("lock")
	game.step(DT, Vector2.DOWN)
	_check(not game.locked and game.hero.facing == Vector2.DOWN, "Unlock did not restore movement heading")
	game.command("attack")
	_ticks(game, 10)
	_check(game.enemy.hp == 100, "No-input attack turned behind automatically")
	for action: String in ["attack", "skill"]:
		game = _duel(Vector2.UP * 1.5)
		game.command("lock")
		game.command(action, Vector2.DOWN)
		_ticks(game, 16, Vector2.RIGHT)
		_check(game.enemy.hp < 100 and game.hero.facing == Vector2.UP, "Lock should take priority over attack input")
		game = _duel(Vector2.UP * 1.5)
		game.command("lock")
		game.command(action)
		_ticks(game, 3)
		game.enemy.pos = game.hero.pos + Vector2.LEFT * 1.5
		game.command("lock")
		game.command("lock")
		_ticks(game, 13, Vector2.LEFT)
		_check(game.hero.facing == Vector2.UP and game.enemy.hp == 100, "Committed swing tracked a crossing target")
	game = _duel(Vector2.LEFT * 1.5)
	game.command("skill")
	game.command("lock")
	_ticks(game, 16)
	_check(game.hero.facing == Vector2.RIGHT and game.enemy.hp == 100, "Mid-skill lock redirected the cast")
	_ticks(game, 25)
	_check(game.hero.facing == Vector2.LEFT, "Lock did not resume after skill recovery")
	game = _duel(Vector2.ZERO)
	game.command("lock")
	_check(game.hero.facing == Vector2.RIGHT, "Coincident lock destroyed heading")
	game.step(DT)
	_check(game.hero.pos.distance_to(game.enemy.pos) > 0.7 and game.hero.facing.is_normalized(), "Coincident actors did not separate")


func _test_dodge_directions() -> void:
	for direction: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var game := _duel(Vector2.RIGHT * 1.5)
		var start := game.hero.pos
		game.command("lock")
		game.command("dodge", direction)
		_ticks(game, 20, -direction)
		_check(game.hero.pos.is_equal_approx(start + direction * 2.4), "Locked dodge lost its movement vector")
		_check(game.hero.facing.is_equal_approx(game.hero.pos.direction_to(game.enemy.pos)), "Dodge lost lock direction")
	var game := _duel(Vector2.RIGHT * 1.5)
	var diagonal := Vector2(-1, -1).normalized()
	game.step(DT, diagonal)
	var start := game.hero.pos
	game.command("dodge")
	_ticks(game, 20)
	_check(game.hero.pos.is_equal_approx(start + diagonal * 2.4), "No-input dodge ignored current heading")


func _test_arena() -> void:
	var game := _duel(Vector2.RIGHT * 2.0)
	game.enemy.start("hurt", 1200)
	_ticks(game, 220, Vector2(1, 1))
	_check(game.hero.pos == Vector2(6, 5), "Wrong positive arena bounds")
	_check(game.hero.action == "idle" and game.hero.run_distance == 0.0, "Running in place at arena corner")
	game.command("dodge", Vector2(1, 1))
	_ticks(game, 20)
	_check(game.hero.pos == Vector2(6, 5), "Dodge bypassed arena bounds")
	_ticks(game, 300, Vector2(-1, -1))
	_check(game.hero.pos == Vector2(-6, -5), "Wrong negative arena bounds")
	game = _duel(Vector2.RIGHT * 1.2)
	game.command("dodge", Vector2.RIGHT)
	game.step(0.32)
	_check(game.enemy.pos.x - game.hero.pos.x >= 0.74, "Single dodge step tunneled through enemy")
	_ticks(game, 15, Vector2.RIGHT)
	_check(game.enemy.pos.x - game.hero.pos.x >= 0.74, "Walking pushed through enemy")
	game.hero.pos = Vector2(6, 5)
	game.enemy.pos = game.hero.pos
	game.step(DT)
	_check(game.hero.pos.distance_to(game.enemy.pos) > 0.7 and game.hero.pos == game.hero.pos.clamp(Vector2(-6, -5), Vector2(6, 5)), "Wall overlap recovery failed")


func _test_pursuit() -> void:
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.RIGHT.rotated(0.4)]:
		var game := Session.new()
		_enter(game)
		game.hero.pos = Vector2.ZERO
		game.enemy.pos = -direction * 4.0
		_ticks(game, 90)
		_check(game.enemy.action == "attack" and game.enemy.facing.is_equal_approx(direction), "Enemy did not pursue on world heading")
		_check(is_equal_approx(game.enemy.pos.length(), 1.45), "Pursuit ignored stand-off distance")
		var position := game.enemy.pos
		_ticks(game, 15, direction.orthogonal())
		_ticks(game, 30)
		_check(game.enemy.facing.is_equal_approx(direction) and game.enemy.pos == position and game.hero.hp == 100, "Enemy tracked through windup")
		game.enemy.start("idle")
		game.hero.pos = Vector2.ZERO
		_ticks(game, 44)
		_check(game.hero.hp == 84, "Enemy swing missed a stationary target on world heading")


func _test_strikes() -> void:
	var game := _duel(Vector2(2.0, 0.6))
	game.command("attack")
	game.command("skill")
	_ticks(game, 8, Vector2.LEFT)
	_check(game.enemy.hp == 100 and game.skill_cd == 0.0, "Windup damage or attack cancellation")
	_ticks(game, 1)
	_check(game.enemy.hp == 88 and game.enemy.action == "hurt", "Basic hit and interruption")
	_ticks(game, 35)
	_check(game.enemy.hp == 88 and game.hero.hp == 100, "Repeated damage or interrupted swing landed")
	for offset: Vector2 in [Vector2(2.2, 0), Vector2(1, 0.75), Vector2(-1, 0)]:
		game = _duel(offset)
		game.command("attack")
		_ticks(game, 10)
		game.enemy.pos = game.hero.pos + Vector2.RIGHT
		_ticks(game, 15)
		_check(game.enemy.hp == 100, "A missed attack hit early or late: %s" % offset)
	game = _duel(Vector2(-1, 0))
	_ticks(game, 1, Vector2.LEFT)
	game.command("attack")
	_ticks(game, 10)
	_check(game.enemy.hp == 88, "Facing left should reverse reach")


func _test_cooldowns() -> void:
	var game := _duel(Vector2(3.0, 0.9))
	game.command("skill")
	_ticks(game, 14)
	_check(game.enemy.hp == 100, "Skill dealt damage before contact")
	_ticks(game, 32)
	_check(game.enemy.hp == 74 and game.skill_cd > 0.0, "Skill range, damage or cooldown")
	game.command("skill")
	_check(not game.hero.busy(), "Skill ignored cooldown")
	_ticks(game, 145)
	game.command("skill")
	_check(game.hero.action == "skill", "Skill did not become available again")
	game = _duel(Vector2.RIGHT)
	_ticks(game, 39)
	game.command("dodge", Vector2.UP)
	_check(game.hero.phase() == 0.0, "Dodge did not start at zero")
	_ticks(game, 4)
	_check(is_equal_approx(game.hero.phase(), 4.0 / 20), "Dodge used a looping phase")
	_check(is_equal_approx(game.hero.pos.y, -0.48) and game.hero.hp == 100 and game.hero.action == "dodge", "Invulnerability failed in reach")
	_ticks(game, 17)
	game.command("dodge")
	_check(not game.hero.busy() and game.dodge_cd > 0.0, "Dodge ignored cooldown")
	_ticks(game, 54)
	game.command("dodge")
	_check(game.hero.action == "dodge", "Dodge did not become available again")


func _test_enemy() -> void:
	var game := Session.new()
	_enter(game)
	game.command("wardrobe")
	game.command("return")
	_ticks(game, 120)
	_check(not game.wardrobe and game.place == "dungeon", "Exited a live battle")
	_check(game.enemy.action == "attack" and game.hero.hp == 100, "Enemy chase or windup")
	var locked := game.enemy.pos
	_ticks(game, 24, Vector2.DOWN)
	_ticks(game, 25)
	_check(game.enemy.pos == locked and game.hero.hp == 100, "Sidestep did not avoid attack")
	game = _duel(Vector2.RIGHT)
	_ticks(game, 41)
	_check(game.hero.hp == 100, "Enemy hit before windup finished")
	_ticks(game, 2)
	game.command("dodge")
	_check(game.hero.hp == 84 and game.hero.action == "hurt", "Damage or hit stun missing")
	_ticks(game, 25)
	_check(game.hero.hp == 84 and not game.hero.busy(), "Hit stun did not expire cleanly")


func _test_frozen_loss() -> void:
	var game := _duel(Vector2.RIGHT)
	game.hero.hp = 1
	game.command("dodge", Vector2.LEFT)
	_ticks(game, 20)
	game.command("skill")
	game.enemy.pos = game.hero.pos + Vector2.RIGHT
	game.enemy.cast(game.moves.enemy_attack, game.enemy.facing)
	game.enemy.frame = 36
	_ticks(game, 8)
	_check(game.result == "loss" and game.skill_cd > 0 and game.dodge_cd > 0, "Expected lethal interruption during cooldowns")
	var frozen := game.hud_data()
	_ticks(game, 240)
	_check(game.hud_data() == frozen, "Cooldowns or damage changed after defeat")
	game.command("return")
	_enter(game)
	_check(game.skill_cd == 0.0 and game.dodge_cd == 0.0 and game.hero.hp == 100, "Defeat leaked into next battle")


func _test_replay() -> void:
	var game := Session.new()
	for outfit in 2:
		for weapon in 2:
			for collar in 2:
				game.command("wardrobe")
				if game.outfit != outfit:
					game.command("outfit")
				if game.weapon != weapon:
					game.command("weapon")
				if game.collar != collar:
					game.command("collar")
				game.command("close")
				_test_round_trip(game, Vector3i(outfit, weapon, collar))


func _test_round_trip(game: Session, appearance: Vector3i) -> void:
	for expected: String in ["win", "loss", "win"]:
		_enter(game)
		_check(not game.locked, "New challenge retained old lock")
		game.command("lock")
		game.command("collar")
		_check_appearance(game, appearance)
		_check_full_health(game)
		_check(game.result == "", "Stale encounter")
		for tick in 1200:
			if expected == "win" and game.hero.pos.distance_to(game.enemy.pos) < 1.9:
				game.command("skill" if game.skill_cd == 0.0 else "attack")
			game.step(DT)
			if game.result != "":
				break
		_check(game.result == expected, "Expected %s, got %s" % [expected, game.result])
		var frozen := game.hud_data()
		_check(frozen.max_hp == 100 and frozen.enemy_max_hp == 100 and frozen.hp == game.hero.hp
			and frozen.enemy_hp == game.enemy.hp, "Result lost health limits: " + expected)
		var clocks := Vector2(game.hero.elapsed, game.enemy.elapsed)
		var positions := [game.hero.pos, game.enemy.pos]
		game.command("dodge")
		game.command("collar")
		game.command("lock")
		_ticks(game, 120, Vector2.RIGHT)
		_check(game.hud_data() == frozen and Vector2(game.hero.elapsed, game.enemy.elapsed) == clocks, "Battle continued after result")
		_check([game.hero.pos, game.enemy.pos] == positions, "Actors moved after result")
		game.command("return")
		_check(not game.locked and not game.hud_data().locked, "Town retained lock")
		_check(game.place == "town" and game.hero.pos == Session.TOWN_START, "Return to town failed")
		_check_spawn_clocks(game)
		_check_full_health(game)
		_check_appearance(game, appearance)
		_check(game.skill_cd == 0.0 and game.dodge_cd == 0.0, "Return kept cooldowns")
