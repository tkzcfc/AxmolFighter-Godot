extends Node3D

const Session := preload("res://game/session.gd")
const Stage := preload("res://world/stage.gd")
const WardrobeStage := preload("res://world/wardrobe_stage.gd")
const Hero := preload("res://hero/hero.gd")
const Enemy := preload("res://world/enemy.gd")
const Hud := preload("res://ui/hud.gd")
const CameraRig := preload("res://camera_rig.gd")
const CombatFx := preload("res://fx/combat_fx.gd")
const MOUSE_RADIANS := 0.004
const KEY_RADIANS_PER_SECOND := 2.2
# Match the resting gaze, leaving the player's turn angle at zero on entry.
const WARDROBE_AZIMUTH := deg_to_rad(18.0)
const WARDROBE_PITCH := deg_to_rad(5.5)
const WARDROBE_DISTANCE := 4.6
const WARDROBE_TARGET_HEIGHT := 0.92
const WARDROBE_TARGET_LEFT := 0.55
const WARDROBE_FULL_SIZE := 3.6
const WARDROBE_PORTRAIT_SIZE := 0.73
const WARDROBE_PORTRAIT_HEIGHT := 1.82
const WARDROBE_ZOOM_STEPS := 10.0
const WARDROBE_ZOOM_RESPONSE := 18.0
const ORBIT_TARGET := Vector3(0.0, 1.1, 0.0)
const ORBIT_OFFSET := Vector3(0.0, 4.0, 10.0)
const ORBIT_SPEED := TAU / 6.0
const DEFEAT_DURATION := 0.85
const ENEMY_DEFEAT_DURATION := 0.55
const NON_BATTLE_KEYS := {
	KEY_C: "wardrobe", KEY_ESCAPE: "close", KEY_B: "base_preview",
	KEY_1: "outfit", KEY_2: "weapon", KEY_3: "collar",
	KEY_4: "hair", KEY_5: "pants", KEY_6: "boots",
	KEY_E: "interact", KEY_ENTER: "return", KEY_KP_ENTER: "return",
}

class Location:
	var stage := Stage.new()
	var rig := CameraRig.new()


var _game := Session.new()
var _locations: Dictionary[String, Location] = {}
var _stage: Stage
var _wardrobe_stage := WardrobeStage.new()
var _hero := Hero.new()
var _enemy := Enemy.new()
var _fx := CombatFx.new()
var _hud := Hud.new()
var _camera := Camera3D.new()
var _rig: CameraRig
var _rig_suspended := false
var _wardrobe_zoom := 0.0
var _wardrobe_zoom_target := 0.0
var _shown_place := ""
var _shown_appearance := Vector3i(-1, -1, -1)
var _shown_layers := Vector3i(-1, -1, -1)
var _shown_base_preview := false
var _face_actor := 0
var _face_idle_start := 0
var _defeat_elapsed := 0.0
var _inspecting := false
var _orbit_angle := 0.0


func _ready() -> void:
	add_child(_hero)
	add_child(_enemy)
	add_child(_camera)
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.current = true
	add_child(_fx)
	add_child(_hud)
	_hud.command.connect(_on_command)
	# setup reads global mesh transforms. Register only one environment at a time.
	for place in ["dungeon", "town"]:
		var location := Location.new()
		_locations[place] = location
		location.stage.build(place)
		add_child(location.stage)
		location.rig.setup(_camera, location.stage)
		remove_child(location.stage)
	# The display is not a gameplay camera obstruction.
	_locations.town.stage.add_child(_wardrobe_stage)
	_sync_view(0.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# The active stage dies with its parent; parked stages have no parent.
		for location: Location in _locations.values():
			if location.stage != _stage:
				location.stage.free()


func _movement() -> Vector2:
	var left := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var up := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var down := Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var axes := Vector2(int(right) - int(left), int(down) - int(up))
	# A/D turns the inspection camera or mannequin directly, not in world space.
	return axes if _inspecting or _game.wardrobe else _rig.world_move(axes)


func _camera_input(event: InputEvent) -> bool:
	if _inspecting or not _game.result.is_empty():
		return false
	if _game.wardrobe and event is InputEventPanGesture and event.delta.y != 0.0:
		# macOS delivers precise two-finger scrolling as pan gestures.
		_zoom_wardrobe(-event.delta.y)
		return true
	if not _game.wardrobe and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_rig.rotate(event.relative.x * MOUSE_RADIANS, event.relative.y * MOUSE_RADIANS)
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var steps: float = event.factor if event.button_index == MOUSE_BUTTON_WHEEL_UP else -event.factor
			if _game.wardrobe:
				_zoom_wardrobe(steps)
			else:
				_rig.zoom(steps)
			return true
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		if _game.wardrobe:
			_wardrobe_zoom_target = 0.0
		else:
			_rig.recenter(_game.hero.facing)
		return true
	return false


func _zoom_wardrobe(steps: float) -> void:
	_wardrobe_zoom_target = clampf(_wardrobe_zoom_target + steps, 0.0, WARDROBE_ZOOM_STEPS)


func _input(event: InputEvent) -> void:
	if _camera_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	# Inspection is a local camera tool, never a combat or wardrobe command.
	if event.keycode == KEY_F6 or (_inspecting and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		if not _game.wardrobe and _game.result.is_empty():
			_inspecting = not _inspecting
			_orbit_angle = 0.0
			_hud.visible = not _inspecting
		return
	var action: String = Hud.BATTLE_KEYS.get(event.keycode, NON_BATTLE_KEYS.get(event.keycode, ""))
	if _game.wardrobe and event.keycode == KEY_TAB:
		action = "next_actor"
	if not action.is_empty():
		get_viewport().set_input_as_handled()
		_on_command(action)


func _on_command(action: String) -> void:
	if not _inspecting:
		var was_open := _game.wardrobe
		_game.command(action, _movement())
		if not was_open and _game.wardrobe:
			_hero.reset_locomotion()
		_track_face_idle()
		if was_open and not _game.wardrobe:
			# A second C can reopen the wardrobe before the next draw.
			_wardrobe_zoom_target = 0.0
			_wardrobe_zoom = 0.0
			_camera.size = WARDROBE_FULL_SIZE
		if _game.place != _shown_place:
			# The next input may arrive before the first draw of the new stage.
			_sync_view(0.0)


func _physics_process(delta: float) -> void:
	var movement := _movement()
	if _inspecting:
		_orbit_angle = fposmod(_orbit_angle + movement.x * ORBIT_SPEED * delta, TAU)
	else:
		_game.step(delta, movement)
		# Capture even a one-tick coast or interruption between two draws.
		_hero.track_locomotion(_game.hero.action, _game.hero.frame, _game.hero.facing)
		_track_face_idle()


func _track_face_idle() -> void:
	# Selection keeps the body's idle frame. Anchor to the command, not the first draw;
	# subsequent action starts (including reopening the wardrobe) have their own frame zero.
	var player := _game.hero
	if _face_actor != _game.actor_index:
		_face_actor = _game.actor_index
		_face_idle_start = player.frame
	if player.action != "idle" or player.frame < _face_idle_start:
		_face_idle_start = 0


func _process(delta: float) -> void:
	_sync_view(delta)
	# Inspection suspends the whole batch. After a result the simulation clock
	# stops, but the final impact still needs display time to fade out.
	if not _inspecting:
		_fx.sync(_game, _game.take_events(), delta)


func _sync_view(delta: float) -> void:
	var place_changed := _shown_place != _game.place
	if place_changed:
		_defeat_elapsed = 0.0
		_face_idle_start = 0
		# WorldEnvironment must leave the world before the replacement registers.
		if _stage != null:
			_fx.clear()
			remove_child(_stage)
		_shown_place = _game.place
		_hero.town_stance = _shown_place == "town"
		var location := _locations[_shown_place]
		_stage = location.stage
		_rig = location.rig
		_rig.reset()
		_rig_suspended = false
		_stage.reset_transients()
		add_child(_stage)
		_enemy.visible = _shown_place == "dungeon"
	var actor: Dictionary = Session.Roster.ACTORS[_game.actor_index]
	_track_face_idle()
	var model_changed := _hero.bind_actor(actor)
	var appearance := Vector3i(_game.outfit, _game.weapon, _game.collar)
	var layers := Vector3i(_game.hair, _game.pants, _game.boots)
	if model_changed or _shown_appearance != appearance or _shown_layers != layers or _shown_base_preview != _game.base_preview:
		_shown_appearance = appearance
		_shown_layers = layers
		_shown_base_preview = _game.base_preview
		_hero.set_appearance(appearance.x, appearance.y, appearance.z, layers.x, layers.y, layers.z, _game.base_preview)

	# Both outcomes freeze the fighters. Only the defeated actor uses display time.
	var defeat_phase := 0.0
	if not _game.result.is_empty():
		var duration := ENEMY_DEFEAT_DURATION if _game.result == "win" else DEFEAT_DURATION
		if not _inspecting and not get_tree().paused:
			_defeat_elapsed = clampf(_defeat_elapsed + delta, 0.0, duration)
		defeat_phase = _defeat_elapsed / duration
	var player := _game.hero
	_hero.position = Vector3(player.pos.x, player.height, player.pos.y)
	_hero.rotation.y = _game.view_angle if _game.wardrobe else -player.facing.angle()
	_wardrobe_stage.present(_game.wardrobe, _hero.position)
	if _game.result == "loss":
		_hero.pose("defeat", defeat_phase)
		_hero.sync_defeat_face(defeat_phase)
	else:
		if not player.move_id.is_empty():
			_hero.pose_move(player)
		else:
			_hero.pose(player.action, player.phase(), player.frame)
		_hero.sync_face(player, _face_idle_start)
	# Also restore the hidden enemy once on return, including mid-defeat returns.
	if _enemy.visible or place_changed:
		var foe := _game.enemy
		var defeated := _game.result == "win"
		var height := lerpf(foe.height, 0.0, smoothstep(0.0, 1.0, defeat_phase)) if defeated else foe.height
		_enemy.position = Vector3(foe.pos.x, height, foe.pos.y)
		_enemy.rotation.y = PI - foe.facing.angle()
		if defeated:
			_enemy.pose("defeat", defeat_phase)
		else:
			_enemy.pose(foe.action, foe.phase())

	_sync_camera(delta)
	_hud.sync(_game.hud_data())


func _sync_camera(delta: float) -> void:
	if _inspecting:
		_rig_suspended = true
		_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		_camera.fov = 75.0
		var offset := ORBIT_OFFSET.rotated(Vector3.UP, _orbit_angle)
		_camera.look_at_from_position(ORBIT_TARGET + offset, ORBIT_TARGET)
	elif _game.wardrobe:
		_rig_suspended = true
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		# Ease in wheel units, including R. End the exponential tail at the exact shot.
		var follow := 1.0 - exp(-WARDROBE_ZOOM_RESPONSE * delta)
		_wardrobe_zoom = lerpf(_wardrobe_zoom, _wardrobe_zoom_target, follow)
		if is_zero_approx(_wardrobe_zoom - _wardrobe_zoom_target):
			_wardrobe_zoom = _wardrobe_zoom_target
		# Frame the idle face rather than the body's +X. Leave room for the sword beside the HUD.
		var heading := Vector3(cos(WARDROBE_AZIMUTH), 0.0, sin(WARDROBE_AZIMUTH))
		var screen_right := Vector3.UP.cross(heading)
		# Equal wheel steps give equal magnification ratios. Keep the turn axis over
		# the HUD arrows and raise the frame with the crop, not with the idle bob.
		var scale_ratio := pow(WARDROBE_PORTRAIT_SIZE / WARDROBE_FULL_SIZE, _wardrobe_zoom / WARDROBE_ZOOM_STEPS)
		var size := WARDROBE_FULL_SIZE * scale_ratio
		var crop := inverse_lerp(WARDROBE_FULL_SIZE, WARDROBE_PORTRAIT_SIZE, size)
		var height := lerpf(WARDROBE_TARGET_HEIGHT, WARDROBE_PORTRAIT_HEIGHT, crop)
		var target := _hero.position + Vector3.UP * height - screen_right * (WARDROBE_TARGET_LEFT * scale_ratio)
		var offset := (heading + Vector3.UP * tan(WARDROBE_PITCH)) * WARDROBE_DISTANCE
		_camera.size = size
		_camera.look_at_from_position(target + offset, target)
	else:
		# Restore the displayed shot before resuming any unfinished camera motion.
		if _rig_suspended:
			delta = 0.0
			_rig_suspended = false
		if _game.result.is_empty():
			var turn := int(Input.is_key_pressed(KEY_X)) - int(Input.is_key_pressed(KEY_Z))
			_rig.rotate(turn * KEY_RADIANS_PER_SECOND * delta, 0.0)
		_rig.tick(delta, _game.hero.pos, _game.enemy.pos if _game.locked else Vector2.INF)
