extends RefCounted

const Fighter := preload("res://game/fighter.gd")
const Moves := preload("res://game/moves.gd")
const HZ := Fighter.HZ
const DUNGEON_LIMIT := Vector2(6.0, 5.0)
const BODY_GAP := 0.75
const ENEMY_ATTACK_DISTANCE := 1.45
const DISTANCE_EPSILON := 0.00001
const WALK_SPEED := 3.6
# Distance per cycle measured on the skinned boots by bake_jog().
const HERO_STRIDE := 3.3534
const ENEMY_SPEED := 1.85
const ENEMY_STRIDE := ENEMY_SPEED * 0.48
const BUFFER_FRAMES := 8
const LINK_FRAMES := 14
const COMBO_FRAMES := 75
const COUNTER_THRESHOLD := 4
const POWER_SCALE := 1.35
const GUARD_SCALE := 0.5

var moves := Moves.new()
var hero: Fighter
var enemy: Fighter
var result := ""
var locked := false
var page := 0
var hitstop := 0
var combo := 0
var clock := 0
var _combo_left := 0
var _pressure := 0
var _next_normal := 0
var _link_left := 0
var _cooldowns: Dictionary[String, int] = {}
var _buffer: Dictionary = {}
var _effects: Array[Dictionary] = []
var _events: Array[Dictionary] = []

var skill_cd: float:
	get: return cooldown(moves.skills[page * Moves.PAGE_SIZE].id)

var dodge_cd: float:
	get: return cooldown(moves.fixed.dodge.id)


func _reset_combat(spawn: Vector2) -> void:
	hero = Fighter.new(spawn, Vector2.RIGHT, HERO_STRIDE)
	enemy = Fighter.new(Vector2(2.5, 0.0), Vector2.LEFT, ENEMY_STRIDE)
	result = ""
	locked = false
	page = 0
	hitstop = 0
	clock = 0
	combo = 0
	_combo_left = 0
	_pressure = 0
	_next_normal = 0
	_link_left = 0
	_cooldowns.clear()
	_buffer.clear()
	_effects.clear()
	_events.clear()


func cooldown(id: String) -> float:
	return float(maxi(0, _cooldowns.get(id, 0) - clock)) / HZ


func take_events() -> Array[Dictionary]:
	var batch := _events
	_events = []
	return batch


func _event(kind: String, actor: Fighter, id: String, facts := {}) -> void:
	var event := {"kind":kind, "tick":clock, "source":"hero" if actor == hero else "enemy",
		"id":id, "pos":actor.pos, "height":actor.height, "direction":actor.facing}
	event.merge(facts, true)
	_events.append(event)


func _combat_command(action: String, movement: Vector2) -> void:
	if action == "page":
		page = (page + 1) % Moves.PAGE_COUNT
		return
	if action == "lock":
		locked = not locked
		if locked and not hero.busy() and hitstop == 0:
			hero.face(enemy.pos - hero.pos)
		return
	var slot := Moves.SLOTS.find(action)
	if slot < 0 and action != "attack" and not moves.fixed.has(action):
		return
	# Capture the selected skill here, not when the buffered tap finally starts.
	var spec: Dictionary = moves.skills[page * Moves.PAGE_SIZE + slot] if slot >= 0 else moves.fixed.get(action, {})
	if not spec.is_empty() and cooldown(spec.id) > 0.0:
		return
	_buffer = {"spec":spec, "movement":movement, "expires":clock + BUFFER_FRAMES}
	_try_cast()


func _can_cancel() -> bool:
	return hero.hits > 0 and hero.in_window("cancel")


func _try_cast() -> void:
	if _buffer.is_empty() or hitstop > 0:
		return
	if clock > _buffer.expires:
		_buffer.clear()
		return
	if hero.busy() and not _can_cancel():
		return
	var spec: Dictionary = _buffer.spec
	var movement: Vector2 = _buffer.movement
	_buffer.clear()
	if spec.is_empty():
		spec = moves.normals[_next_normal]
		_next_normal = (_next_normal + 1) % moves.normals.size()
		_link_left = spec.duration + LINK_FRAMES
	else:
		_next_normal = 0
		_link_left = 0
	if spec.cooldown > 0:
		_cooldowns[spec.id] = clock + spec.cooldown
	hero.face(enemy.pos - hero.pos if locked else movement)
	var direction := hero.facing
	if spec.pose == "dodge" and not movement.is_zero_approx():
		direction = movement.normalized()
	hero.cast(spec, direction)
	_event("cast", hero, spec.id, {"direction":direction})


func _destination(actor: Fighter, offset: Vector2) -> Vector2:
	var destination := (actor.pos + offset).clamp(-DUNGEON_LIMIT, DUNGEON_LIMIT)
	var other := enemy if actor == hero else hero
	var separation := actor.pos - other.pos
	var normal := -actor.facing if separation.is_zero_approx() else separation.normalized()
	# Clip against the contact plane so even a rapid dash cannot cross another body.
	var penetration := BODY_GAP - (destination - other.pos).dot(normal)
	if penetration <= 0.0:
		return destination
	var slide := (destination + normal * penetration).clamp(-DUNGEON_LIMIT, DUNGEON_LIMIT)
	if slide.distance_to(other.pos) >= BODY_GAP - DISTANCE_EPSILON:
		return slide
	var clearance := separation.length() - BODY_GAP
	if clearance < -DISTANCE_EPSILON:
		return other.pos.move_toward(Vector2.ZERO, BODY_GAP)
	return actor.pos.lerp(destination, maxf(clearance, 0.0) / (penetration + maxf(clearance, 0.0)))


func _pursue() -> void:
	var offset := hero.pos - enemy.pos
	enemy.face(offset)
	var retaliate := _pressure >= COUNTER_THRESHOLD
	var remaining := offset.length() - (2.2 if retaliate else ENEMY_ATTACK_DISTANCE)
	if remaining <= DISTANCE_EPSILON:
		enemy.cast(moves.counter if retaliate else moves.enemy_attack, enemy.facing)
		if retaliate:
			_pressure = 0
		_event("cast", enemy, enemy.move_id)
	else:
		enemy.walk_to(_destination(enemy, enemy.facing * minf(ENEMY_SPEED / HZ, remaining)))


func _advance(actor: Fighter) -> void:
	var airborne := actor.height > 0.0
	actor.advance()
	var offset := actor.travel()
	if not offset.is_zero_approx():
		actor.pos = _destination(actor, offset)
	if airborne and actor.height == 0.0:
		_event("land", actor, actor.move_id)
	if actor.frame == actor.move.get("buff_at", -1):
		_event("buff", actor, actor.move_id, {"power":actor.power, "guard":actor.guard})


func _in_range(hit: Dictionary, facing: Vector2, offset: Vector2) -> bool:
	if hit.get("radial", false):
		return offset.length() <= hit.reach + DISTANCE_EPSILON
	var forward := facing.dot(offset)
	return forward > DISTANCE_EPSILON and forward <= hit.reach + DISTANCE_EPSILON \
		and absf(facing.cross(offset)) <= hit.width + DISTANCE_EPSILON


func _damage(actor: Fighter, target: Fighter, id: String, hit: Dictionary, direction: Vector2, kind: String) -> void:
	var guarded := target.protected_now()
	var direct := kind == "direct"
	var scale := POWER_SCALE if actor.power > 0 and direct else 1.0
	if guarded:
		scale *= GUARD_SCALE
	var amount := mini(target.hp, maxi(1, roundi(hit.damage * scale)))
	target.hp -= amount
	if direct:
		actor.hits += 1
	if actor == hero:
		combo += 1
		_combo_left = COMBO_FRAMES
		if direct and not guarded:
			_pressure += 1
	elif not guarded:
		_next_normal = 0
		_link_left = 0
		_buffer.clear()
		combo = 0
		_combo_left = 0
		_pressure = 0
	var impact_height := target.height
	var airborne := impact_height > 0.0
	if not guarded and hit.stun > 0:
		target.react(direction, hit)
	hitstop = maxi(hitstop, hit.stop)
	_event("hit", actor, id, {"effect":kind, "pos":target.pos, "height":impact_height,
		"direction":direction, "damage":amount, "guarded":guarded, "airborne":airborne,
		"lift":not guarded and hit.lift > 0, "slam":not guarded and hit.get("slam", false),
		"ranged":hit.get("ranged", false), "frame":hit.at, "stop":hit.stop})
	if airborne and target.height == 0.0:
		_event("land", target, "")
	if hit.has("on_hit"):
		_schedule(id, hit.on_hit, target.pos)


func _schedule(id: String, spec: Dictionary, center: Vector2) -> void:
	_effects.append({"kind":spec.kind, "id":id, "pos":center, "hit":spec.hit,
		"left":spec.count, "next":clock + spec.delay, "period":spec.period})


func _contacts(actor: Fighter, target: Fighter) -> void:
	if actor.move.is_empty() or target.hp == 0 or actor.hp == 0:
		return
	if actor.frame == actor.move.get("field_at", -1):
		var field: Dictionary = actor.move.field
		_schedule(actor.move_id, field, actor.pos)
		_event("field", actor, actor.move_id, {"radius":field.hit.reach,
			"duration":field.delay + (field.count - 1) * field.period + 1})
	for hit: Dictionary in actor.move.hits:
		if hit.at != actor.frame or actor.hits < hit.get("requires", 0):
			continue
		var offset := target.pos - actor.pos
		if not _in_range(hit, actor.facing, offset) or target.height > hit.ceiling:
			continue
		if target.in_window("invulnerable"):
			_event("evade", target, target.move_id)
			continue
		var direction := offset.normalized() if hit.get("radial", false) else actor.facing
		_damage(actor, target, actor.move_id, hit, direction, "direct")


# Detached effects have their own clocks. They never open the current move's cancel window.
func _pulse() -> void:
	for i in range(_effects.size() - 1, -1, -1):
		var effect := _effects[i]
		if clock < effect.next or enemy.hp == 0:
			continue
		effect.left -= 1
		effect.next += effect.period
		var offset: Vector2 = enemy.pos - (hero.pos if effect.kind == "wound" else effect.pos)
		if effect.kind == "wound" or _in_range(effect.hit, hero.facing, offset):
			var direction := hero.facing if offset.is_zero_approx() else offset.normalized()
			_damage(hero, enemy, effect.id, effect.hit, direction, effect.kind)
		if effect.left == 0:
			_effects.remove_at(i)


func _battle_tick(movement: Vector2) -> void:
	if hitstop > 0:
		hitstop -= 1
		return
	_try_cast()
	clock += 1
	if _combo_left > 0:
		_combo_left -= 1
		if _combo_left == 0:
			combo = 0
			_pressure = 0
	if _link_left > 0:
		_link_left -= 1
		if _link_left == 0:
			_next_normal = 0
	if not hero.busy():
		if not locked:
			hero.face(movement)
		hero.walk_to(_destination(hero, movement.limit_length() * WALK_SPEED / HZ))
	_advance(hero)
	if not enemy.busy():
		_pursue()
	_advance(enemy)
	if locked and (not hero.busy() or hero.action == "dodge"):
		hero.face(enemy.pos - hero.pos)
	# Reactions clear the victim's cast before it can resolve a simultaneous strike.
	_contacts(hero, enemy)
	_pulse()
	_contacts(enemy, hero)
	if enemy.hp == 0 or hero.hp == 0:
		result = "win" if enemy.hp == 0 else "loss"
		hitstop = 0
		_buffer.clear()
		return
	hero.finish()
	enemy.finish()
	_try_cast()


func _slot(spec: Dictionary, input: String, active: bool) -> Dictionary:
	var cd := cooldown(spec.id)
	return {"command":input, "id":spec.id, "name":spec.name, "description":spec.description,
		"cd":cd, "cooldown":float(spec.cooldown) / HZ, "ready":active and cd == 0.0}


func _combat_hud(active: bool) -> Dictionary:
	var slots := []
	for i in Moves.PAGE_SIZE:
		slots.append(_slot(moves.skills[page * Moves.PAGE_SIZE + i], Moves.SLOTS[i], active))
	var fixed := {"attack":_slot(moves.normals[_next_normal], "attack", active)}
	for command: String in moves.fixed:
		fixed[command] = _slot(moves.fixed[command], command, active)
	return {"result":result, "locked":locked, "hp":hero.hp, "max_hp":hero.max_hp,
		"enemy_hp":enemy.hp, "enemy_max_hp":enemy.max_hp,
		"skill_cd":skill_cd, "dodge_cd":dodge_cd, "page":page, "slots":slots, "fixed":fixed,
		"combo":combo, "combo_left":float(_combo_left) / HZ, "power":float(hero.power) / HZ,
		"guard":float(hero.guard) / HZ, "protected":hero.protected_now(), "evading":hero.in_window("invulnerable"),
		"cancel":_can_cancel() and active, "hitstop":hitstop, "move_id":hero.move_id,
		"can_start":active and hitstop == 0 and (not hero.busy() or _can_cancel()),
		"move_name":hero.move.get("name", ""), "enemy_move_name":enemy.move.get("name", ""),
		"power_scale":POWER_SCALE if hero.power > 0 else 1.0, "damage_taken_scale":GUARD_SCALE if hero.protected_now() else 1.0,
		"enemy_protected":enemy.protected_now(), "enemy_move_id":enemy.move_id,
		"airborne":enemy.height > 0.0, "buffered":not _buffer.is_empty()}
