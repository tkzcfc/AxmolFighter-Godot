extends CanvasLayer

signal command(action: String)

const Wardrobe := preload("res://game/wardrobe.gd")
const INK := Color("20294cee")
const INDIGO := Color("323e6d")
const PAPER := Color("fff8e6")
const MUTED := Color("c7d0e3")
const CYAN := Color("87f1d9")
const JADE := Color("16746f")
const GOLD := Color("ffda89")
const BRASS := Color("b2884f")
const RED := Color("ff978c")
const CLEAR := Color(INK, 0)
const DESIGN := Vector2(1280, 720)

# 主场景的按下沿分发也使用这张表。HUD 本身只接收鼠标，不另监听键盘。
const BATTLE_KEYS := {
	KEY_J: "attack", KEY_F: "rush", KEY_SPACE: "dodge", KEY_V: "burst",
	KEY_K: "skill", KEY_L: "slot1", KEY_U: "slot2", KEY_I: "slot3",
	KEY_Q: "page", KEY_TAB: "lock",
}
const FIXED_TITLES := {"attack": "普攻", "rush": "冲斩", "dodge": "闪避", "burst": "强化"}
const PAGE_COLORS := [GOLD, CYAN, Color("d2c3ff"), Color("ffb4be")]
const CARD_HEIGHT := 62
const CARD_GAP := 10
const SLOT_WIDTH := 112
const PAGE_WIDTH := 84
const TIP_SIZE := Vector2(364, 60)

# 只让按钮和可悬停的冷却卡参与鼠标命中，空格和回车不激活按钮。
class Surface extends Control:
	var targets: Dictionary[String, Rect2] = {}
	# 部位标题和数字键都可切换；直接点选款式时，已穿戴的一侧不应切到另一款。
	var equipped: Dictionary[String, Rect2] = {}

	func action_at(point: Vector2) -> String:
		for action in targets:
			if targets[action].has_point(point):
				if equipped.has(action) and equipped[action].has_point(point):
					return ""
				return action
		return ""

	func _has_point(point: Vector2) -> bool:
		return not action_at(point).is_empty()


var _ui := Surface.new()
var _text := SystemFont.new()
var _keys := SystemFont.new()
var _titles := SystemFont.new()
var _data: Dictionary
var _hover := ""
var _show_objective := false


func _ready() -> void:
	layer = 10
	_text.font_names = PackedStringArray(["PingFang SC", "Microsoft YaHei", "Noto Sans CJK SC", "Source Han Sans SC", "Hiragino Sans GB"])
	_text.font_weight = 600
	_keys.font_names = PackedStringArray(["Avenir Next", "Bahnschrift", "Noto Sans"])
	_keys.font_weight = 700
	_titles.font_names = PackedStringArray(["Songti SC", "STSong", "Noto Serif CJK SC", "PingFang SC"])
	_titles.font_weight = 700
	_ui.focus_mode = Control.FOCUS_NONE
	_ui.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ui.draw.connect(_paint)
	_ui.gui_input.connect(_pointer)
	_ui.mouse_exited.connect(_highlight.bind(""))
	add_child(_ui)
	get_viewport().size_changed.connect(_resize)
	_resize()


func _resize() -> void:
	var space := get_viewport().get_visible_rect().size
	var ratio := minf(space.x / DESIGN.x, space.y / DESIGN.y)
	_ui.scale = Vector2.ONE * ratio
	_ui.size = space / ratio
	_ui.queue_redraw()


func sync(data: Dictionary) -> void:
	if data == _data:
		return
	var changed_place: bool = _data.is_empty() or _data.place != data.place
	if changed_place or _data.result != data.result or _data.wardrobe != data.wardrobe \
			or _data.near_portal != data.near_portal or _data.actor_index != data.actor_index:
		# 切换界面后，下一次绘制前也不能点中旧按钮。
		_ui.targets.clear()
		_hover = ""
	elif data.wardrobe and data.fittings.has(_hover) and _data[_hover] != data[_hover]:
		# 切换后鼠标下方可能已是穿戴中的款式，不把悬停高亮带到对侧。
		_hover = ""
	elif data.place == "dungeon" and (_data.page != data.page or (data.buffered and not _data.buffered)
			or (data.move_id != "" and data.move_id != _data.move_id)):
		# 只按规则快照收起旧说明，不在 HUD 再监听一次快捷键。
		_hover = ""
	if changed_place:
		_show_objective = data.place == "dungeon"
	if data.move_id != "" or data.enemy_move_id != "":
		_show_objective = false
	_data = data.duplicate()
	_ui.queue_redraw()


func _highlight(action: String) -> void:
	if _hover != action:
		_hover = action
		_ui.queue_redraw()


func _pointer(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_highlight(_ui.action_at(event.position))
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var action := _ui.action_at(event.position)
		if event.pressed and not action.is_empty():
			_ui.accept_event()
			if _data.place == "dungeon" and _data.result.is_empty():
				_highlight(action)
				# 冷却卡仍可看说明。不能用 can_start 拦截忙碌中的预输入。
				var entry := _move_entry(action)
				if not entry.is_empty() and not entry.ready:
					return
			command.emit(action)


func _paint() -> void:
	_ui.targets.clear()
	_ui.equipped.clear()
	if _data.is_empty():
		return
	var w := _ui.size.x
	var h := _ui.size.y
	if _data.wardrobe:
		_wardrobe(w, h)
		return
	if _data.result != "":
		_result(_data.result == "win")
		return

	_vitals(Vector2(30, 24), _data.hp, false)
	if _data.place == "dungeon":
		_vitals(Vector2(w - 30, 24), _data.enemy_hp, true)
		_battle(w, h)
		return

	_destination(Vector2(w - 34, 34))
	var edge := Vector2(w - 34, h - 64)
	_controls(Vector2(0, h - 128))
	_action(edge - Vector2(142, 0), 142, "wardrobe", "C", "换装", CYAN)
	if _data.near_portal:
		_action(edge - Vector2(334, 0), 180, "interact", "E", "进入副本", GOLD)


func _move_entry(action: String) -> Dictionary:
	if _data.fixed.has(action):
		return _data.fixed[action]
	for entry: Dictionary in _data.slots:
		if entry.command == action:
			return entry
	return {}


func _battle(w: float, h: float) -> void:
	# 接敌前借用玩家状态行，双方任一出招后让位给战斗反馈。
	if _show_objective:
		_fade(Vector2(0, 106), 250, 36, INK, Color(INDIGO, 0.92))
		_fade(Vector2(250, 106), 62, 36, Color(INDIGO, 0.92), CLEAR)
		_star(Vector2(40, 124), 8, GOLD)
		_label("1-1 · 黄昏遭遇战", Vector2(55, 124), 16, PAPER)
		_label("击败守卫", Vector2(190, 124), 16, GOLD)
	_lock_button(Vector2(w - 190, 106))
	_battle_feedback(w)
	var row := h - 18 - CARD_HEIGHT
	var left := Vector2(32, row)
	for action: String in FIXED_TITLES:
		var width := 124 if action == "dodge" else 96
		_move_card(left, Vector2(width, CARD_HEIGHT), _data.fixed[action], CYAN)
		left.x += width + CARD_GAP

	var tint: Color = PAGE_COLORS[_data.page]
	var strip_width: float = _data.slots.size() * (SLOT_WIDTH + CARD_GAP) - CARD_GAP
	var right := Vector2(w - 32 - strip_width, row)
	_page_button(right - Vector2(PAGE_WIDTH + 14, 0), tint)
	for entry: Dictionary in _data.slots:
		_move_card(right, Vector2(SLOT_WIDTH, CARD_HEIGHT), entry, tint)
		right.x += SLOT_WIDTH + CARD_GAP
	if not _hover.is_empty():
		var entry := _move_entry(_hover)
		if not entry.is_empty():
			var fixed: bool = _data.fixed.has(_hover)
			var tip_x := 32.0 if fixed else w - 32 - TIP_SIZE.x
			_move_tip(Vector2(tip_x, row - TIP_SIZE.y - 10), entry, CYAN if fixed else tint)


func _shortcut(p: Vector2, action: String, width: float, tint: Color) -> void:
	_key(p, OS.get_keycode_string(BATTLE_KEYS.find_key(action)), width, tint)


func _lock_button(p: Vector2) -> void:
	var tint := GOLD if _data.locked else PAPER
	var hot := _hover == "lock"
	_ui.targets.lock = Rect2(p, Vector2(156, 42))
	_plate(p, 156, 42, INDIGO if hot else INK, Color(tint, 1.0 if hot else 0.65), 21)
	_icon(p + Vector2(22, 21), "lock", tint)
	_label("已锁定" if _data.locked else "锁定目标", p + Vector2(72, 21), 16, tint, 0.5)
	_shortcut(p + Vector2(111, 8), "lock", 36, tint)
	if _data.locked and (_show_objective or hot):
		_tag(p + Vector2(-14, 50), "右键上下拖动调俯仰", PAPER)


func _page_button(p: Vector2, tint: Color) -> void:
	_ui.targets.page = Rect2(p, Vector2(PAGE_WIDTH, CARD_HEIGHT))
	_plate(p, PAGE_WIDTH, CARD_HEIGHT, INDIGO if _hover == "page" else INK, tint, 18)
	_label("翻页", p + Vector2(10, 19), 16, PAPER)
	_shortcut(p + Vector2(48, 6), "page", 28, tint)
	_label("%02d" % (_data.page + 1), p + Vector2(11, 43), 21, tint, 0, true)
	_label("/ %02d" % PAGE_COLORS.size(), p + Vector2(44, 44), 15, MUTED, 0, true)
	for index in PAGE_COLORS.size():
		var mark := p + Vector2(21 + 14 * index, 57)
		if index == _data.page:
			_star(mark, 5, tint)
		else:
			_ui.draw_circle(mark, 1.6, Color(MUTED, 0.62))


func _seconds(time: float) -> String:
	return "%.1fs" % (ceilf(time * 10.0) / 10.0)


func _move_card(p: Vector2, extent: Vector2, entry: Dictionary, tint: Color) -> void:
	var action: String = entry.command
	var hot := _hover == action
	var color := tint if entry.ready else MUTED
	var active: bool = _data.move_id == entry.id
	var rim := PAPER if active else Color(color, 1.0 if hot else 0.4)
	_ui.targets[action] = Rect2(p, extent)
	var fixed := FIXED_TITLES.has(action)
	var base := INDIGO.lerp(tint, 0.15) if active or hot else INK
	_plate(p, extent.x, extent.y, base, rim, 23 if fixed else 14)
	if hot or active:
		_star(p + Vector2(extent.x * 0.5, 0), 7, rim)
	if fixed:
		var key_width := 56 if action == "dodge" else 28
		_shortcut(p + Vector2(9, 18), action, key_width, color)
		var text := p + Vector2(key_width + 37, 20)
		_label(FIXED_TITLES[action], text, 17, PAPER, 0.5)
		if entry.ready:
			_label(entry.name, text + Vector2(0, 22), 15, color, 0.5)
		else:
			_label(_seconds(entry.cd), text + Vector2(0, 22), 15, PAPER, 0.5, true)
	else:
		_sigil(p + Vector2(21, 18), entry.id, color)
		_shortcut(p + Vector2(76, 5), action, 28, color)
		_label(entry.name, p + Vector2(56, 44), 17, PAPER, 0.5)
		if not entry.ready:
			_label(_seconds(entry.cd), p + Vector2(54, 18), 15, PAPER, 0.5, true)
	if not entry.ready:
		var start := p + Vector2(16, extent.y - 5)
		var span := Vector2(extent.x - 32, 0)
		_line(start, start + span, Color(MUTED, 0.28), 2)
		_line(start, start + span * (1.0 - entry.cd / entry.cooldown), tint, 2)


func _move_tip(p: Vector2, entry: Dictionary, tint: Color) -> void:
	_plate(p, TIP_SIZE.x, TIP_SIZE.y, Color(INK, 0.98), tint)
	_label("悬停说明", p + Vector2(13, 17), 14, MUTED)
	_line(p + Vector2(78, 10), p + Vector2(78, 24), Color(tint, 0.6))
	var title: String = "下一段 · " + entry.name if entry.command == "attack" else entry.name
	_label(title, p + Vector2(88, 17), 17, tint)
	var detail := "无冷却" if entry.cooldown == 0 else "冷却 %s 秒" % str(entry.cooldown)
	if entry.ready and not _data.can_start:
		detail = "可预输入  ·  " + detail
	_label(detail, p + Vector2(TIP_SIZE.x - 13, 17), 14, MUTED, 1)
	_label(entry.description, p + Vector2(13, 42), 16, PAPER)


func _tag(p: Vector2, words: String, tint: Color, bright := false) -> float:
	var width := _text.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 26
	_plate(p, width, 31, tint if bright else INK, Color(tint, 0.6), 15)
	_label(words, p + Vector2(13, 15), 16, INK if bright else tint)
	return width + 6


func _battle_feedback(w: float) -> void:
	var p := Vector2(40, 106)
	if _data.power > 0:
		p.x += _tag(p, "强化 %s" % _seconds(_data.power), GOLD)
	if _data.protected:
		var guard := "防护 %s" % _seconds(_data.guard) if _data.guard > 0 else "防护"
		p.x += _tag(p, guard, CYAN)
	if _data.evading:
		_tag(p, "回避", PAPER, true)
	var foe := PackedStringArray()
	if _data.enemy_move_name != "":
		foe.append(_data.enemy_move_name)
	if _data.enemy_protected:
		foe.append("防护")
	if _data.airborne:
		foe.append("浮空")
	if not foe.is_empty():
		var warning := " · ".join(foe)
		var width := _text.get_string_size(warning, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 26
		_tag(Vector2(w - 199 - width, 111), warning, RED, _data.enemy_protected)

	if _data.combo > 0:
		var flash: bool = _data.hitstop > 0
		var count := str(_data.combo)
		var tag_x := 68 + _keys.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
		_fade(Vector2(0, 162), tag_x + 44, 63, INK, Color(INK, 0.86))
		_fade(Vector2(tag_x + 44, 162), 52, 63, Color(INK, 0.86), CLEAR)
		_feather(Vector2(32, 192), -0.42, 0.92, GOLD)
		_label(count, Vector2(55, 192), 46, PAPER if flash else GOLD, 0, true)
		_label("连击", Vector2(tag_x, 183), 18, PAPER)
		_label(_seconds(_data.combo_left), Vector2(tag_x, 205), 15, GOLD, 0, true)
	p = Vector2(40, 230)
	if _data.move_name != "":
		p.x += _tag(p, _data.move_name, PAPER)
	if _data.cancel:
		p.x += _tag(p, "可取消", GOLD, true)
	if _data.buffered:
		_tag(p, "已预输入", CYAN)


func _label(words: String, p: Vector2, size: int, color: Color, align := 0.0, latin := false, display := false) -> void:
	var font := _titles if display else _keys if latin else _text
	var x := p.x - font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * align
	var y := p.y + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	_ui.draw_string(font, Vector2(roundf(x), roundf(y)), words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _line(a: Vector2, b: Vector2, color: Color, width := 1.0) -> void:
	_ui.draw_line(a, b, color, width, true)


func _poly(points: PackedVector2Array, color: Color) -> void:
	_ui.draw_colored_polygon(points, color)


func _fade(p: Vector2, width: float, height: float, left: Color, right: Color) -> void:
	_ui.draw_polygon([p, p + Vector2(width, 0), p + Vector2(width, height), p + Vector2(0, height)], [left, right, right, left])


func _plate(p: Vector2, w: float, h: float, fill: Color, rim: Color, radius := 12, shadow := true) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = rim
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	if shadow:
		style.shadow_color = Color("11173345")
		style.shadow_offset = Vector2(0, 2)
		style.shadow_size = 4
	_ui.draw_style_box(style, Rect2(p, Vector2(w, h)))


func _star(p: Vector2, size: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 8:
		var length := 0.25 if i % 2 else 0.76 if i % 4 == 0 else 1.0
		points.append(p + Vector2.from_angle(i * PI / 4) * size * length)
	_poly(points, color)


func _feather(p: Vector2, angle: float, scale_factor: float, tint: Color) -> void:
	_ui.draw_set_transform(p, angle, Vector2.ONE * scale_factor)
	_poly([Vector2(-9, 12), Vector2(-9, 3), Vector2(-6, -5), Vector2(-4, -1), Vector2(-4, -9), Vector2(0, -14), Vector2(14, -22), Vector2(6, -9)], tint)
	_poly([Vector2(-6, 12), Vector2(13, -19), Vector2(10, -6), Vector2(3, 0), Vector2(9, -3), Vector2(5, 4), Vector2(-2, 6), Vector2(3, 7)], Color(tint, tint.a * 0.78))
	_line(Vector2(-13, 20), Vector2(-7, 10), tint, 1.5)
	_ui.draw_set_transform(Vector2.ZERO)


func _orbit(p: Vector2, radii: Vector2, angle: float, start: float, end: float, tint: Color) -> void:
	var trail := PackedVector2Array()
	for i in 65:
		var offset := Vector2.from_angle(lerpf(start, end, i / 64.0)) * radii
		trail.append(p + offset.rotated(angle))
	_ui.draw_polyline(trail, tint, 1, true)
	_star(trail[-1], 5, tint)


func _diamond(p: Vector2, radius: float, fill: Color) -> void:
	_poly([p + Vector2.UP * radius, p + Vector2.RIGHT * radius, p + Vector2.DOWN * radius, p + Vector2.LEFT * radius], fill)


# 用局部坐标镜像两条血槽，文字与徽记仍保持正向。
func _vitals(p: Vector2, hp: int, enemy: bool) -> void:
	var maximum: int = _data.enemy_max_hp if enemy else _data.max_hp
	var ratio := float(hp) / maximum
	var accent := RED if enemy or ratio <= 0.25 else CYAN
	var side := -1 if enemy else 1
	_ui.draw_set_transform(p, 0, Vector2(side, 1))
	_fade(Vector2(36, 9), 235, 56, INDIGO, INK)
	_fade(Vector2(271, 9), 56, 56, INK, CLEAR)
	_line(Vector2(67, 9), Vector2(253, 9), Color(GOLD, 0.75))
	_star(Vector2(259, 9), 4, GOLD)
	_line(Vector2(64, 50), Vector2(287, 50), Color("131c39"), 14)
	if hp > 0:
		var dark := Color("cf4961") if accent == RED else Color("179990")
		_fade(Vector2(67, 45), 218 * ratio, 10, dark, accent)
		_line(Vector2(67, 45), Vector2(67 + 218 * ratio, 45), Color(PAPER, 0.7))
	for i in range(1, 10):
		var x := 67 + 21.8 * i
		_line(Vector2(x, 45), Vector2(x, 55 if i == 5 else 50), Color(INK, 0.64))
	_star(Vector2(294, 50), 9, GOLD)
	_ui.draw_set_transform(Vector2.ZERO)
	var center := p + Vector2(side * 37, 37)
	_ui.draw_circle(center, 34, INK, true, -1, true)
	_ui.draw_circle(center, 32, GOLD, false, 1.6, true)
	_ui.draw_circle(center, 28, Color("552c4b") if enemy else INDIGO, true, -1, true)
	_ui.draw_arc(center, 27, 0.3, 4.35, 48, Color(accent, 0.68), 1, true)
	_orbit(center, Vector2(46, 27), side * -0.68, 0.3, 3.93, GOLD)
	_star(center + Vector2(17, -18), 5, PAPER)
	_icon(center, "enemy" if enemy else "attack", accent, 1.3)
	var align := 1.0 if enemy else 0.0
	_label("守卫" if enemy else _data.actor_name, p + Vector2(side * 83, 26), 20, PAPER, align, false, true)
	var value := p + Vector2(-220 if enemy else 233, 27)
	_label(str(hp), value, 19, accent, 1.0, true)
	_label("/ %d" % maximum, value + Vector2(7, 1), 14, MUTED, 0, true)


func _destination(p: Vector2) -> void:
	var goal := "按 E 进入黄昏遭遇战" if _data.near_portal else "初始视角按 W 前往传送门"
	_fade(p - Vector2(316, 0), 70, 60, CLEAR, INK)
	_fade(p - Vector2(246, 0), 280, 60, INK, INDIGO)
	_label("学院 · 校门前", p + Vector2(-51, 16), 20, PAPER, 1, false, true)
	_label(goal, p + Vector2(-51, 43), 16, GOLD, 1)
	var pin := p + Vector2(-16, 30)
	_ui.draw_circle(pin, 19, GOLD, false, 1, true)
	_orbit(pin, Vector2(26, 9), -0.6, 0, 4.1, CYAN)
	_star(pin, 15, GOLD)
	_star(pin, 8, PAPER)


func _key(p: Vector2, caption: String, width: float, tint: Color) -> void:
	_plate(p, width, 26, tint, Color(PAPER, 0.66), 8)
	_label(caption, p + Vector2(width * 0.5, 13), 14, INK, 0.5, true)


func _controls(p: Vector2) -> void:
	# Keep the lower center clear for the lowered blade when the camera turns.
	_fade(p, 214, 110, INDIGO, INK)
	_fade(p + Vector2(214, 0), 18, 110, INK, CLEAR)
	_key(p + Vector2(22, 10), "WASD", 58, PAPER)
	_label("按镜头方向移动", p + Vector2(90, 23), 15, PAPER)
	_key(p + Vector2(22, 42), "Z/X", 58, PAPER)
	_label("或右键拖动转镜头", p + Vector2(90, 55), 15, PAPER)
	_key(p + Vector2(22, 74), "R", 58, PAPER)
	_label("回正", p + Vector2(90, 87), 15, PAPER)
	_star(p + Vector2(134, 87), 5, GOLD)
	_label("滚轮缩放", p + Vector2(148, 87), 15, PAPER)


func _action(p: Vector2, w: float, action: String, key: String, title: String, color: Color) -> void:
	var hot := _hover == action
	_ui.targets[action] = Rect2(p, Vector2(w, 46))
	var compact := action == "left" or action == "right"
	# 转身按钮保留完整热区，底色略透出衣料，减轻特写下的遮挡。
	var fill := Color(INK, 0.74) if compact else INK
	_plate(p, w, 46, INDIGO.lerp(color, 0.14) if hot else fill, GOLD if hot else Color(PAPER, 0.76), 23)
	if hot:
		_star(p + Vector2(w * 0.5, 0), 7, GOLD)
	_icon(p + Vector2(17 if compact else 26, 23), action, color)
	var key_width := 56 if key.length() > 3 else 40 if key.length() > 1 else 28
	_key(p + Vector2(w - key_width - 12, 10), key, key_width, color)
	_label(title, p + Vector2(32 if compact else 49, 23), 17, PAPER)


func _actor_switch(p: Vector2) -> void:
	var hot := _hover == "next_actor"
	_ui.targets.next_actor = Rect2(p, Vector2(256, 44))
	_plate(p, 256, 44, INDIGO.lerp(CYAN, 0.14) if hot else INDIGO, GOLD if hot else CYAN, 14)
	_feather(p + Vector2(23, 18), -0.12, 0.56, CYAN)
	for i in 3:
		var mark := p + Vector2(14 + i * 9, 35)
		if i == _data.actor_index:
			_diamond(mark, 4, GOLD)
		else:
			_ui.draw_circle(mark, 1.7, MUTED, true, -1, true)
	_label(_data.actor_name, p + Vector2(83, 22), 25, PAPER, 0.5, false, true)
	_line(p + Vector2(130, 11), p + Vector2(130, 33), Color(CYAN, 0.45))
	_label("切换角色", p + Vector2(170, 22), 16, PAPER, 0.5)
	_key(p + Vector2(210, 9), "Tab", 38, CYAN)


func _wardrobe(w: float, h: float) -> void:
	# 左栏止于设计画布 x=302；切换角色与衣装时不移动热区。
	var p := Vector2(18, roundf(h * 0.5) - 334)
	_plate(p, 284, 668, Color("1b294df7"), GOLD, 18)
	_fade(p + Vector2(2, 90), 280, 482, Color("f8edda"), Color("fffaf0"))
	for y in [90, 572]:
		_line(p + Vector2(2, y), p + Vector2(282, y), GOLD, 2)
		_diamond(p + Vector2(142, y), 6, BRASS)
		_diamond(p + Vector2(142, y), 4, PAPER)
	_actor_switch(p + Vector2(14, 10))
	_label("试衣间", p + Vector2(26, 71), 20, PAPER, 0, false, true)
	_star(p + Vector2(101, 71), 5, GOLD)
	_label("滚轮近看", p + Vector2(116, 71), 16, GOLD)
	_diamond(p + Vector2(194, 71), 3, GOLD)
	_label("R 复位", p + Vector2(208, 71), 16, GOLD)
	var row := 0
	# 角色款式表的键顺序不决定 1–6 快捷键的顺序。
	for action: String in Wardrobe.VARIANTS:
		_slot(p + Vector2(14, 97 + row * 78), action, str(row + 1))
		row += 1
	_training_preview(p + Vector2(14, 588))

	# 装饰只在按钮外侧，近景不横穿领饰。
	var center := Vector2(roundf(w * 0.5) + 110, h - 61)
	for side in [-1, 1]:
		var edge := center + Vector2(side * 148, 23)
		_diamond(edge, 4, GOLD)
		_line(edge, edge + Vector2(side * 34, 0), GOLD)
	_action(center + Vector2(-134, 0), 118, "left", "A", "左转", CYAN)
	_action(center + Vector2(16, 0), 118, "right", "D", "右转", CYAN)
	_star(center + Vector2(0, 23), 9, GOLD)
	_action(Vector2(w - 220, h - 61), 190, "close", "Esc", "退出换装", GOLD)


func _slot(p: Vector2, action: String, key: String) -> void:
	var items: Array = _data.fittings[action]
	var selected: int = _data[action]
	var hot := _hover == action
	var covered: bool = _data.base_preview and action in Wardrobe.REPLACED_BY_BASE
	_ui.targets[action] = Rect2(p, Vector2(256, 72))
	_icon(p + Vector2(14, 17), action, JADE if hot else INDIGO, 0.85)
	_label(items[0], p + Vector2(34, 17), 18, INDIGO, 0, false, true)
	_diamond(p + Vector2(80, 17), 3, BRASS)
	_line(p + Vector2(83, 17), p + Vector2(160 if covered else 219, 17), Color(BRASS, 0.55))
	if covered:
		_label("已隐藏", p + Vector2(193, 17), 15, INDIGO, 0.5)
	_plate(p + Vector2(228, 5), 26, 24, JADE if hot else INDIGO, CLEAR, 6, false)
	_label(key, p + Vector2(241, 17), 15, PAPER, 0.5, true)
	for index in 2:
		var start := p + Vector2(132 * index, 34)
		var current := index == selected
		if current:
			_ui.equipped[action] = Rect2(start, Vector2(124, 38))
		var fill := Color("5a6882") if covered else JADE
		var idle := Color("dcf5eb") if hot else Color("fffbf3")
		var rim := JADE if hot else Color("c8ae84")
		_plate(start, 124, 38, fill if current else idle, fill if current else rim, 9, false)
		if current:
			var mark := start + Vector2(16, 19)
			_ui.draw_polyline([mark + Vector2(-5, 0), mark + Vector2(-1, 4), mark + Vector2(6, -4)], PAPER if covered else GOLD, 2.4, true)
		var title: String = items[index + 1]
		var font_size := 17
		while font_size > 12 and _text.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > 92:
			font_size -= 1
		_label(title, start + Vector2(72 if current else 62, 19), font_size, PAPER if current else INDIGO, 0.5)


func _training_preview(p: Vector2) -> void:
	var active: bool = _data.base_preview
	var hot := _hover == "base_preview"
	_ui.targets.base_preview = Rect2(p, Vector2(256, 46))
	var tint := INDIGO if active else GOLD
	_plate(p, 256, 46, GOLD if active else INDIGO if hot else INK, PAPER if hot else GOLD, 12)
	_icon(p + Vector2(26, 23), "base_preview", tint)
	_label("恢复原搭配" if active else "预览贴身训练底衣", p + Vector2(126, 23), 17, INDIGO if active else PAPER, 0.5)
	_key(p + Vector2(217, 10), "B", 28, PAPER if active else GOLD)
	var note := "训练底衣预览中 · 换装即结束" if active else "仅供预览 · 不改变当前搭配"
	_label(note, p + Vector2(128, 63), 15, GOLD if active else MUTED, 0.5)


func _result(win: bool) -> void:
	# 结算时仍在播放角色姿态，标题和返城按钮分居上下，留出双人构图。
	var color := GOLD if win else RED
	var p := Vector2(roundf(_ui.size.x / 2), 72)
	_fade(p - Vector2(325, 42), 325, 84, CLEAR, INDIGO)
	_fade(p - Vector2(0, 42), 325, 84, INDIGO, CLEAR)
	for side in [-1, 1]:
		_star(p + Vector2(side * 126, 0), 8, color)
		_orbit(p + Vector2(side * 187, 0), Vector2(46, 13), -0.34, 2.8, 5.83, color)
	_label("战斗胜利" if win else "战斗失败", p, 43, color, 0.5, false, true)
	_action(Vector2(p.x - 104, _ui.size.y - 78), 208, "return", "Enter", "返回学院", CYAN)


# 招式图章仅作图形标识，笔画使用以中心为原点的局部坐标。
const SIGILS := {
	"crescent": [[-4,-11, -10,-4, -10,4, -4,10, 5,10, 11,4, 3,6, -4,2, -6,-4, -4,-11], [5,-10, 5,0], [0,-5, 10,-5]],
	"wake": [[-12,7, -7,6, 0,-5, 7,-8, 11,-5, 6,-5, 3,-1, 5,4, 12,6], [-6,10, 0,6, 6,9, 11,9]],
	"crater": [[-5,-10, 0,0, 5,-10], [-10,3, -12,7, -6,10, 6,10, 12,7, 10,3], [-5,5, 0,8, 5,5]],
	"scar": [[-10,9, 7,-12], [-3,10, 12,-8], [-12,3, 0,-11], [-11,-4, 9,5]],
	"ricochet": [[-10,-7, 10,-10, -6,2, 10,-1, -5,11], [-9,-3, -4,-4]],
	"halo": [[-5,-9, -10,-6, -12,1, -9,7, -3,10, 4,10, 10,6, 11,0, 9,-6], [0,-11, 2,-3, 7,0, 2,2, 0,6, -2,2, -7,0, -2,-3, 0,-11]],
	"aegis": [[0,11, -9,4, -10,-6, 0,-10, 10,-6, 9,4, 0,11], [0,6, 0,-5], [-4,0, 0,-5, 4,0]],
	"anchor": [[-10,1, -8,6, 0,11, 8,6, 10,1], [-6,-3, 6,-3], [0,10, 0,-5, -3,-8, 0,-11, 3,-8, 0,-5]],
	"rain": [[-11,2, -4,-9], [-10,9, 2,-10], [-4,10, 8,-9], [3,10, 11,-3]],
	"pile": [[-3,-11, 3,-11, 3,0, 0,5, -3,0, -3,-11], [-12,2, -6,8, -2,8], [12,2, 6,8, 2,8]],
	"afterglow": [[-10,2, -12,6, -6,10, 6,10, 12,6, 10,2], [0,6, -6,0, -2,-4, -1,-11, 4,-4, 6,0, 0,6]],
	"needle": [[-11,-10, 10,9], [5,9, 10,9, 10,4], [11,-10, -10,9], [-10,4, -10,9, -5,9]],
	"gale": [[-10,-3, -6,-9, 1,-10, 7,-6, 8,0, 4,4], [11,2, 7,9, -1,10, -6,6, -6,0, -1,-3, 2,0]],
	"relay": [[2,-11, -9,2, 0,1, -3,11, 10,-3, 1,-2, 2,-11], [-12,-5, -7,-6], [7,6, 12,5]],
	"tempest": [[-11,11, 8,-8], [-8,2, -8,-4, 0,-10, -2,-4, 11,-11, 7,0, 1,4, -3,4]],
	"comet": [[-10,1, 1,-10], [-11,7, 6,-10], [-6,10, 0,4, 5,9, 11,3, 6,-2, 0,4]],
}


func _sigil(p: Vector2, id: String, tint: Color) -> void:
	for stroke: Array in SIGILS[id]:
		var points := PackedVector2Array()
		for i in range(0, stroke.size(), 2):
			points.append(p + Vector2(stroke[i], stroke[i + 1]))
		_ui.draw_polyline(points, tint, 1.8, true)


func _icon(p: Vector2, kind: String, tint: Color, factor := 1.0) -> void:
	_ui.draw_set_transform(p, 0, Vector2.ONE * factor)
	match kind:
		"lock":
			for i in 4:
				var a := i * PI * 0.5
				_ui.draw_arc(Vector2.ZERO, 10, a + 0.26, a + PI * 0.5 - 0.26, 9, tint, 2, true)
				_line(Vector2.from_angle(a) * 7, Vector2.from_angle(a) * 13, tint, 2)
			if _data.locked:
				_diamond(Vector2.ZERO, 4, tint)
		"attack", "weapon":
			_poly([Vector2(-6, 2), Vector2(8, -11), Vector2(12, -12), Vector2(11, -8), Vector2(-2, 6)], tint)
			_poly([Vector2(-4, 4), Vector2(12, -12), Vector2(8, -11), Vector2(-6, 2)], PAPER)
			_line(Vector2(-10, 0), Vector2(0, 10), tint, 2)
			_line(Vector2(-11, 11), Vector2(-4, 4), tint, 3)
		"enemy":
			for side in [-1, 1]:
				_poly([Vector2(side * 12, -10), Vector2(side, -3), Vector2(side * 2, 11), Vector2(side * 9, 4)], tint)
				_line(Vector2(side * 7, -1), Vector2(side * 3, 2), INK, 2)
		"interact":
			for x in [-10, 0]:
				_poly([Vector2(x, -9), Vector2(x + 5, -9), Vector2(x + 12, 0), Vector2(x + 5, 9), Vector2(x, 9), Vector2(x + 7, 0)], tint)
		"wardrobe", "outfit":
			_ui.draw_polyline([Vector2(-5, -10), Vector2(-13, -5), Vector2(-10, 1), Vector2(-7, 0), Vector2(-7, 10), Vector2(7, 10), Vector2(7, 0), Vector2(10, 1), Vector2(13, -5), Vector2(5, -10), Vector2(0, -5), Vector2(-5, -10)], tint, 2, true)
			_line(Vector2(-5, 6), Vector2(5, 6), tint)
		"collar":
			if _data.collar == 0:
				for side in [-1, 1]:
					_ui.draw_polyline([Vector2(side * 11, -10), Vector2(side * 7, -3), Vector2(0, 1)], tint, 2, true)
				_diamond(Vector2(0, 6), 6, tint)
				_diamond(Vector2(0, 6), 2, CYAN)
			else:
				_poly([Vector2(-10, -9), Vector2(10, -6), Vector2(8, 1), Vector2(-10, -1)], tint)
				_poly([Vector2(-9, 1), Vector2(-1, 2), Vector2(-4, 11), Vector2(-11, 9)], tint)
				_poly([Vector2(1, 2), Vector2(7, 3), Vector2(9, 9), Vector2(3, 10)], tint)
		"hair":
			_poly([Vector2(-10, 9), Vector2(-12, -2), Vector2(-8, -8), Vector2(-2, -11), Vector2(5, -10), Vector2(10, -6), Vector2(12, 0), Vector2(10, 9), Vector2(6, 3), Vector2(5, -3), Vector2(0, 2), Vector2(-5, 4), Vector2(-2, -3), Vector2(-7, 2)], tint)
		"pants":
			_ui.draw_polyline([Vector2(-8, -11), Vector2(8, -11), Vector2(10, 11), Vector2(3, 11), Vector2(0, -2), Vector2(-3, 11), Vector2(-10, 11), Vector2(-8, -11)], tint, 2, true)
			_line(Vector2(-8, -7), Vector2(8, -7), tint, 1.5)
		"boots":
			_ui.draw_polyline([Vector2(-9, -11), Vector2(3, -11), Vector2(1, 1), Vector2(10, 5), Vector2(11, 10), Vector2(-9, 10), Vector2(-8, 0), Vector2(-9, -11)], tint, 2, true)
			_line(Vector2(-9, -7), Vector2(3, -7), tint, 2)
			_line(Vector2(-8, 6), Vector2(10, 6), tint, 1.5)
		"base_preview":
			_ui.draw_polyline([Vector2(-13, 0), Vector2(-7, -6), Vector2(0, -8), Vector2(7, -6), Vector2(13, 0), Vector2(7, 6), Vector2(0, 8), Vector2(-7, 6), Vector2(-13, 0)], tint, 1.8, true)
			_ui.draw_circle(Vector2.ZERO, 4, tint, true, -1, true)
		"left", "right":
			var d := 1 if kind == "right" else -1
			_ui.draw_polyline([Vector2(-4 * d, -7), Vector2(3 * d, 0), Vector2(-4 * d, 7)], tint, 2, true)
		"close", "return":
			_ui.draw_polyline([Vector2(9, -8), Vector2(9, 1), Vector2(-9, 1)], tint, 2, true)
			_ui.draw_polyline([Vector2(-3, -5), Vector2(-9, 1), Vector2(-3, 7)], tint, 2, true)
	_ui.draw_set_transform(Vector2.ZERO)
