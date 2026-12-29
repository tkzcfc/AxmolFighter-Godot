extends "res://game/combat.gd"

const Wardrobe := preload("res://game/wardrobe.gd")
const Roster := preload("res://game/roster.gd")

## All positions, headings and movement are in world X/Z, independent of camera and input devices.
const TOWN_START := Vector2(-2.5, 0.0)
const PORTAL := Vector2(3.85, 0.0)
const PORTAL_RADIUS := 1.05
const TOWN_LIMIT := Vector2(5.2, 1.25)
const TURN_SPEED := TAU / 2.5
const TURN_STEP := TAU / 12.0

var place := "town"
var wardrobe := false
var view_angle := 0.0
var actor_index := 0
var _loadouts: Array[Dictionary] = []
var outfit: int:
	get: return _loadouts[actor_index].outfit
var weapon: int:
	get: return _loadouts[actor_index].weapon
var collar: int:
	get: return _loadouts[actor_index].collar
var hair: int:
	get: return _loadouts[actor_index].hair
var pants: int:
	get: return _loadouts[actor_index].pants
var boots: int:
	get: return _loadouts[actor_index].boots
var base_preview := false
var _fraction := 0.0


func _init() -> void:
	for actor in Roster.ACTORS:
		var choices := {}
		for slot: String in Wardrobe.VARIANTS:
			choices[slot] = 0
		_loadouts.append(choices)
	_change_place("town")


func near_portal() -> bool:
	return place == "town" and not wardrobe and hero.pos.distance_to(PORTAL) <= PORTAL_RADIUS


func _change_place(destination: String) -> void:
	place = destination
	_fraction = 0.0
	_reset_combat(TOWN_START)


func command(action: String, movement: Vector2 = Vector2.ZERO) -> void:
	if wardrobe:
		if Wardrobe.VARIANTS.has(action):
			var choices := _loadouts[actor_index]
			var current: int = choices[action]
			if not Wardrobe.valid_choice(action, current):
				push_error("Invalid wardrobe choice for %s: %d" % [action, current])
				return
			choices[action] = (current + 1) % Wardrobe.VARIANTS[action].size()
			base_preview = false
			return
		match action:
			"next_actor":
				actor_index = (actor_index + 1) % Roster.ACTORS.size()
				base_preview = false
			"wardrobe", "close":
				wardrobe = false
				base_preview = false
			"base_preview":
				base_preview = not base_preview
			"left", "right":
				_turn(-TURN_STEP if action == "left" else TURN_STEP)
	elif place == "town":
		if action == "wardrobe":
			wardrobe = true
			view_angle = 0.0
			hero.start("idle")
		elif action == "interact" and near_portal():
			_change_place("dungeon")
	elif result != "":
		if action == "return":
			_change_place("town")
	else:
		_combat_command(action, movement)


func _turn(radians: float) -> void:
	view_angle = fposmod(view_angle + radians, TAU)


func step(delta: float, movement: Vector2 = Vector2.ZERO) -> void:
	if result != "" or delta <= 0.0:
		return
	_fraction += delta * HZ
	while _fraction >= 1.0 and result == "":
		_fraction -= 1.0
		if place == "dungeon":
			_battle_tick(movement)
			continue
		if wardrobe:
			_turn(movement.x * TURN_SPEED / HZ)
		else:
			hero.face(movement)
			var offset := movement.limit_length() * WALK_SPEED / HZ
			hero.walk_to((hero.pos + offset).clamp(-TOWN_LIMIT, TOWN_LIMIT))
		hero.advance()


func hud_data() -> Dictionary:
	var data := _combat_hud(place == "dungeon" and result.is_empty())
	var actor: Dictionary = Roster.ACTORS[actor_index]
	data.merge({"place":place, "wardrobe":wardrobe, "near_portal":near_portal(),
		"actor_index":actor_index, "actor_name":actor.name, "fittings":actor.fittings,
		"base_preview":base_preview})
	data.merge(_loadouts[actor_index])
	return data
