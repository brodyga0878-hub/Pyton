extends Control
## The DOS console occupies scanlines 158..199. Art is blitted at the DOS
## offsets, but touch cells partition the arc without overlapping silhouettes.
## Actual command availability and touch ownership stay with FlightHUD.

const Art := preload("res://scripts/console_art.gd")
const Finish := preload("res://scripts/console_finish.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const MIN_WIDTH := 1024.0
const STICK := Rect2(0, 0, 40, 42)
const ROLL := Rect2(55, 30, 45, 12)
const ROW_START := [25, 10, 36, 54]
const X := [58, 75, 92, 108, 125, 144, 163, 181, 198, 211, 224, 237, 261, 278, 297, 320]
const BANKS := [
	["scanner", "camera_cockpit", "camera_rear", "camera_observer", "camera_exterior", "camera_orbit",
		"combat_computer", "flight_assist", "navigation_toggle", "object_labels", "autopilot"],
	["fuel", "settings", "report", "journal", "frontier", "recon", "speed_hold", "frame",
		"navigation_toggle", "object_labels", "autopilot"],
	["navigation_toggle", "map", "galaxy", "navigation_corridor", "object_labels", "ship_markers",
		"scanner", "frame", "frontier", "speed_hold", "autopilot"],
	["comms", "journal", "frontier", "recon", "report", "settings", "voyages", "fuel",
		"navigation_toggle", "object_labels", "autopilot"],
]
const HINTS := {
	"tab0": "Полёт и камеры", "tab1": "Корабль и приборы", "tab2": "Карты и курс",
	"tab3": "Связь и журнал", "camera_cockpit": "Вид из кабины", "camera_exterior": "Вид сзади",
	"camera_orbit": "Облёт · вращайте пальцем", "camera_rear": "Вид назад", "camera_observer": "Наблюдатель",
	"scanner": "Сканер кораблей", "navigation_toggle": "Навигация и камеры", "target": "Следующая цель",
	"flight_menu": "Меню и приборы", "time": "Скорость времени", "time_pause": "Пауза / продолжить",
	"voyages": "Сохранения и рейсы", "throttle_down": "Уменьшить тягу", "throttle_up": "Увеличить тягу",
	"brake": "Торможение", "boost": "Форсаж", "object_labels": "Подписи объектов", "ship_markers": "Метки кораблей",
	"flight_assist": "Стабилизация / инерция", "combat_computer": "Боевой компьютер",
	"navigation_corridor": "Коридор захода", "speed_hold": "Удержание скорости",
}
const EXTRA := ["dock_clearance", "dock_sync", "gear", "dock", "scoop", "patrol", "convoy",
	"orbit_cancel", "rendezvous_cancel", "rendezvous_finish", "mining_pulse", "fragment_collect",
	"rescue_eject", "missile_next", "missile_fire", "decoy", "energy_pulse", "ecm", "aim_lock", "fire"]
const METAL := ["throttle_down", "throttle_up", "brake", "boost"]
const KEY_TEXT := ["−", "+", "СТОП", "»"]
const WHITE := Color("fcfcfc")
const WARM := Color("ffda83")
const GREEN := Color("8cfc90")
const RED := Color("ff7468")

var hd := false
var _finish: Finish
var _roll := 0.0
var _scan_phase := 0.0
var page := 0
var keys := {}
var pressed: Dictionary[int, String] = {}
var ages: Dictionary[int, float] = {}
var camera := Camera.Mode.EXTERIOR
var contacts: Array[Dictionary] = []
var _range := 1.0
var _lock := ""
var _art: Art
var _actions: Dictionary
var _skins := {}
var _on := {}
var _row: Array = []
var _extra: Array[String] = []
var _unit := Vector2.ONE
var _reverse := false
var _paused := false
var _scale := 1
var _cabin_heat := 0.0
var _weapon_heat := 0.0
var _fuel := 0.0
var _hull := 0.0
var _date := ""
var _speed := ""
var _route := ""
var _warning := ""
var _hint := ""
var _hint_time := 0.0
var _mode := ""
var _signature: Array = []
var _sweep := 0
var _shield := 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()


func apply_finish(use_hd: bool) -> void:
	hd = use_hd
	if hd and not _finish:
		_finish = Finish.new()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if hd else CanvasItem.TEXTURE_FILTER_NEAREST
	_signature.clear()
	queue_redraw()


func read_contacts(status: Dictionary) -> void:
	contacts = status.contacts
	_range = maxf(1.0, status.range)
	_lock = status.lock
	queue_redraw()


func sight() -> Texture2D:
	return null if hd else _art.texture(97)


func style_overlays(containers: Array, active: bool) -> void:
	# Leave the real buttons in place, including the disabled and held states.
	# Restore their own styles when the ship lands or a different HUD is chosen.
	if not active:
		for node: Control in _skins:
			for state: String in _skins[node]:
				node.add_theme_stylebox_override(state, _skins[node][state])
		_skins.clear()
		return
	for panel: Control in containers:
		if panel is PanelContainer:
			_skin(panel, "panel", Color("07141bf2") if hd else Color("121216ec"))
		for button: Button in panel.find_children("*", "Button", true, false):
			_skin(button, "normal", Color("172e3e") if hd else Color("43434a"))
			_skin(button, "hover", Color("25475d") if hd else Color("585961"))
			_skin(button, "pressed", Color("0d222f") if hd else Color("222429"))


func _skin(node: Control, state: String, color: Color) -> void:
	if not node.has_theme_stylebox_override(state):
		return
	var current := node.get_theme_stylebox(state)
	if not current is StyleBoxFlat:
		return
	if not _skins.has(node):
		_skins[node] = {}
	_skins[node][state] = current
	var box: StyleBoxFlat = current.duplicate()
	box.bg_color = color
	box.set_corner_radius_all(6 if hd else 0)
	box.border_color = WARM if state == "pressed" else Color("54798f") if hd else Color("9a9ba0")
	box.shadow_color = Color.BLACK
	box.shadow_size = 1
	box.shadow_offset = Vector2(1, 1)
	node.add_theme_stylebox_override(state, box)


func leave() -> void:
	page = 0
	keys.clear()
	_signature.clear()
	pressed.clear()
	ages.clear()
	contacts.clear()
	_hint_time = 0.0
	hide()


func _cell(rect: Rect2) -> Rect2:
	if _reverse:
		rect.position.x = 320.0 - rect.end.x
	var at := (rect.position * _unit).round()
	return Rect2(at, (rect.end * _unit).round() - at)


func key_rect(action: String) -> Rect2:
	if not keys.has(action):
		return Rect2()
	var area: Rect2 = keys[action]
	return Rect2(global_position + area.position, area.size)


func key_at(point: Vector2) -> String:
	var p := point - global_position
	for action: String in keys:
		if keys[action].has_point(p):
			return action
	return ""


func blocks(point: Vector2) -> bool:
	return visible and (get_global_rect().has_point(point) or not key_at(point).is_empty())


func disabled(action: String) -> bool:
	if action in ["autopilot", "target", "dock"] and not _actions[action].visible:
		return true
	return action.is_empty() or (_actions.has(action) and _actions[action].disabled)


func describe(index: int) -> bool:
	return ages.get(index, 0.0) >= 0.60


func cancel(index: int) -> void:
	ages.erase(index)
	pressed.erase(index)
	queue_redraw()


func caption(action: String) -> String:
	if action == "autopilot":
		return "Остановить автопилот" if _on.autopilot else "Автопилот"
	if action == "scope":
		return HINTS.scanner
	if action in ["throttle_up", "throttle_down"] and _on.speed_hold:
		return _actions[action].text
	if HINTS.has(action):
		return HINTS[action]
	if _actions.has(action):
		return str(_actions[action].text).replace("\n", " ")
	return ""


func select_tab(index: int) -> void:
	page = index
	_hint = caption("tab%d" % page)
	_hint_time = 1.35
	_layout()
	queue_redraw()


func _layout() -> void:
	keys.clear()
	_row = BANKS[page].duplicate()
	if page == 0:
		if _actions.camera_turret_top.visible:
			_row[3] = "camera_turret_top"
		if _actions.camera_turret_bottom.visible and (_row[3] != "camera_turret_top" or camera == Camera.Mode.TURRET_TOP):
			_row[3] = "camera_turret_bottom"
		if _actions.dock.visible and not _extra.has("dock"):
			_row[7] = "dock"
	if hd:
		Finish.layout(self, _row)
	else:
		for i in 15:
			var action: String = "tab%d" % i if i < 4 else _row[i - 4]
			var y := 16 if i >= 11 else 7 if i >= 8 else 1
			var bottom := 30 if i < 2 or i in [8, 9, 10] else 22 if i < 8 else 42
			keys[action] = _cell(Rect2(X[i], y, X[i + 1] - X[i], bottom - y))
		keys["time"] = _cell(Rect2(40, 0, 18, 28))
		keys["time_pause"] = _cell(Rect2(40, 28, 15, 14))
		keys["scope"] = _cell(Rect2(100, 22, 94, 20))
		keys["flight_menu"] = _cell(Rect2(195, 30, 21, 12))
		keys["target"] = _cell(Rect2(216, 30, 21, 12))
		for i in 4:
			keys[METAL[i]] = _cell(Rect2(254 + 16.5 * i, 0, 16.5, 16))
	var n := _extra.size()
	var per_row := maxi(1, floori((size.x - 12) / 109.0))
	for i in n:
		var amount := mini(per_row, n - (i / per_row) * per_row)
		var step := minf(146.0, floorf((size.x - 12) / amount))
		var left := size.x - 6 - step * (amount - i % per_row)
		if _reverse:
			left = size.x - left - step
		keys[_extra[i]] = Rect2(left, -89 - 54 * (i / per_row), step, 52)


func sync(hud: CanvasLayer, sim: RefCounted, delta: float) -> void:
	if not hd and not _art:
		_art = Art.new()
	_actions = hud._actions
	_reverse = hud._touch_mirrored
	var available: Vector2 = hud._safe.size
	var height := clampf(roundf(available.y * 0.21), 147.0, 174.0)
	size = Vector2(available.x, height)
	position = Vector2(0, available.y - height)
	_unit = size / Vector2(320, 42)
	_extra.clear()
	for action: String in EXTRA:
		if not _actions[action].visible:
			continue
		if action == "dock" and not hud._approach_context:
			continue
		_extra.append(action)
	var signature := [size, _reverse, _extra.duplicate(), _actions.dock.visible,
		_actions.camera_turret_top.visible, _actions.camera_turret_bottom.visible, camera]
	if signature != _signature:
		_signature = signature
		_layout()
		var base := Vector2(0, -height)
		for pad: Control in [hud._steer, hud._bank]:
			var roll := Rect2(57, 29, 43, 13) if hd else ROLL
			var box := _cell(STICK if pad == hud._steer else roll)
			hud._pin(pad, hud._safe, Vector2(0, 1), Rect2(base + box.position, box.size))
	_paused = sim.time_paused
	_scale = sim.time_scale
	_cabin_heat = hud._thermal_level.ratio if hud._thermal_panel.visible else 0.0
	_weapon_heat = hud._gun_temperature
	for index: int in pressed:
		ages[index] = ages.get(index, 0.0) + maxf(delta, 0.0)
	_fuel = hud._fuel_level.ratio
	_hull = clampf(sim.ship.hull / 100.0, 0.0, 1.0)
	_shield = hud._combat_shield.ratio if hud._combat_readout.visible and hud._combat_shield.visible else 1.0
	_on = {"autopilot": sim.autopilot, "flight_assist": sim.flight_assist, "speed_hold": sim.speed_hold.enabled,
		"object_labels": hud._marks.labels_enabled(), "ship_markers": hud._marks.ships_enabled(),
		"navigation_corridor": hud._navigation_corridor_enabled, "translation_mode": hud._translation_mode,
		"scanner": hud.scanner_is_open(), "flight_menu": hud._quick_menu.get_parent().visible}
	_date = hud._clock.text.replace("\n", "  ")
	_speed = hud._compact_speed.text
	_route = "%s   %s" % [hud._compact_route.text, hud._route_detail.text.get_slice("\n", 0).get_slice("  ·", 0)]
	_warning = hud._compact_alert.text
	if _warning.begins_with("Корпус "):
		_warning = ""
	_mode = sim.autopilot_phase if sim.autopilot else ""
	if _warning.is_empty() and hud._guidance.visible and not hud._approach_context:
		_warning = hud._guidance.text.get_slice("\n", 0)
	if _paused:
		_warning = "ПАУЗА"
	if _warning == "Автопилот" and not _mode.is_empty():
		_warning += " · " + _mode
	_hint_time -= delta
	if not _paused:
		_roll = sim.roll
		_scan_phase = fposmod(_scan_phase + maxf(delta, 0) * TAU / 5.0, TAU)
		_sweep = posmod(floori(sim.roll * 8.0 / TAU), 8)
	queue_redraw()


func _picture(id: int, pos: Vector2, tint := Color.WHITE) -> void:
	draw_texture(_art.texture(id), pos, tint)


func _light(action: String) -> bool:
	match action:
		"camera_cockpit": return camera == Camera.Mode.COCKPIT
		"camera_rear": return camera == Camera.Mode.REAR
		"camera_exterior": return camera == Camera.Mode.EXTERIOR
		"camera_orbit": return camera == Camera.Mode.ORBIT
		"camera_observer": return camera == Camera.Mode.OBSERVER
		"camera_turret_top", "camera_turret_bottom": return Camera.is_turret(camera)
	return _on.get(action, false)


func _draw() -> void:
	if keys.is_empty():
		return
	var down := pressed.values()
	if hd:
		_finish.paint(self, down)
		_readouts(down)
		return
	if not _art:
		return
	# Nearest sampling preserves the palette and sharp key boundaries. Labels
	# are drawn separately in screen pixels and stay readable when mirrored.
	draw_set_transform(Vector2(size.x if _reverse else 0.0, 0.0), 0.0, Vector2(-_unit.x if _reverse else _unit.x, _unit.y))
	draw_texture_rect_region(_art.texture(43), Rect2(0, 0, 320, 42), Rect2(0, 0, 320, 42))
	_picture(254 + int(_sweep), Vector2(101, 17))
	# ConsoleDrawButtons composites increasing indices. Use the same order
	# at the seam of adjacent keys. Replace empty caps with N / L / H.
	for i: int in [3, 2, 1, 0, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4]:
		var start := 25 if i >= 12 and page in [1, 3] else int(ROW_START[page])
		var button := 14 - i if i < 4 else start - (i - 4)
		var action: String = "tab%d" % i if i < 4 else _row[i - 4]
		var active := page == i or action in down or _light(action)
		var tint := Color("868693") if disabled(action) else Color.WHITE
		_picture(_art.sprite(button, active), _art.position(button), tint)
	for i in 6:
		var button := 38 + i
		var step := 0 if _paused else clampi([1, 4, 16, 64, 128, 256].find(_scale) + 1, 1, 5)
		_picture(_art.sprite(button, i == step), _art.position(button))
	for i in 3:
		var at := Vector2([235, 241, 247][i], 2)
		var level: float = [_cabin_heat, _weapon_heat, _fuel][i]
		var texture := _art.texture(273 + i)
		var rows := roundf(texture.get_height() * level)
		if rows > 0.0:
			var start := Vector2(0, texture.get_height() - rows)
			var extent := Vector2(texture.get_width(), rows)
			draw_texture_rect_region(texture, Rect2(at + start, extent), Rect2(start, extent))
	draw_set_transform(Vector2.ZERO, 0.0)
	_draw_radar()
	for i in 4:
		_key(METAL[i], KEY_TEXT[i])
	_key("flight_menu", "МЕНЮ")
	_key("target", "ЦЕЛЬ")
	for action: String in _extra:
		_key(action, caption(action))
	for action: String in down:
		if keys.has(action):
			draw_rect(keys[action].grow(-1), Color(1.0, 0.82, 0.25, 0.22))
			draw_rect(keys[action].grow(-1), WARM, false, 2.0)
	_readouts(down)


func _draw_radar() -> void:
	var center := Vector2(173 if _reverse else 147, 29) * _unit
	for contact in contacts:
		var rel: Vector3 = contact.relative / _range
		var base := center + Vector2(rel.x * 43.0, rel.z * 9.0) * _unit
		var tip := base - Vector2(0, rel.y * 13.0 * _unit.y)
		var color := WARM if contact.id == _lock else RED if contact.attackable else GREEN
		draw_line(base, tip, Color.BLACK, 4.0)
		draw_line(base, tip, color, 1.7)
		draw_rect(Rect2(tip - Vector2(5, 3), Vector2(10, 7)), Color.BLACK)
		draw_rect(Rect2(tip - Vector2(4, 2), Vector2(8, 5)), color)
		if contact.id == _lock:
			draw_rect(Rect2(tip - Vector2(8, 7), Vector2(16, 14)), WARM, false, 1.5)


func _key(action: String, label: String) -> void:
	var rect: Rect2 = keys[action].grow(-1.0)
	var pushed := pressed.values().has(action) or _light(action)
	var soft := Color("4a4b51")
	var bright := Color("d2d2ce")
	draw_rect(rect, Color("17181b"))
	rect = rect.grow(-2.0)
	draw_rect(rect, soft if pushed else bright)
	draw_colored_polygon(PackedVector2Array([Vector2(rect.position.x, rect.end.y),
		rect.end, Vector2(rect.end.x, rect.position.y)]), bright if pushed else soft)
	draw_rect(rect.grow(-3.0), Color("55575d") if pushed else Color("939296"))
	var font := ThemeDB.fallback_font
	var px := 24 if label.length() <= 2 else 16
	while px > 12 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > rect.size.x - 9:
		px -= 1
	var color := Color("414048") if disabled(action) else GREEN if pushed else Color("080914")
	var at := rect.position + Vector2(3, (rect.size.y - font.get_height(px)) * 0.5 + font.get_ascent(px))
	draw_string(font, at.round(), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 6, px, color)


func _text(pos: Vector2, line: String, width: float, color := WHITE, alignment := HORIZONTAL_ALIGNMENT_LEFT, px := 19) -> void:
	var font := ThemeDB.fallback_font
	draw_string_outline(font, pos, line, alignment, width, px, 5, Color.BLACK)
	draw_string(font, pos, line, alignment, width, px, color)


func _readouts(down: Array) -> void:
	var w := size.x
	var half := floorf(w * 0.5)
	var time := "×%d  %s" % [_scale, _date]
	if _shield < 1.0:
		_text(Vector2(10, -position.y + 26), "Щит %d%%" % roundi(_shield * 100), 200, WHITE)
	if _hull < 1.0:
		_text(Vector2(10, -position.y + 52), "Корпус %d%%" % roundi(_hull * 100), 200, RED if _hull < 0.4 else WHITE)
	if hd:
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(21, -9), _speed, HORIZONTAL_ALIGNMENT_LEFT, half * 0.65 - 28, 17, Finish.CYAN)
		draw_string(font, Vector2(half * 0.65 + 6, -9), _route, HORIZONTAL_ALIGNMENT_CENTER, half * 0.7 - 12, 17, Finish.IVORY)
		draw_string(font, Vector2(half * 1.35 + 7, -9), time, HORIZONTAL_ALIGNMENT_RIGHT, half * 0.65 - 28, 16, Finish.BLUE)
	else:
		_text(Vector2(10, -9), _speed, half * 0.65)
		_text(Vector2(half * 0.65, -9), _route, half * 0.7, WHITE, HORIZONTAL_ALIGNMENT_CENTER)
		_text(Vector2(half * 1.35, -9), time, half * 0.65 - 10, WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 17)
	var hint := _hint if _hint_time > 0 else ""
	if not down.is_empty():
		var action: String = down.back()
		hint = caption(action)
		if disabled(action):
			hint += " · недоступно"
		elif describe(pressed.find_key(action)) and action not in ["brake", "boost", "fire"]:
			hint += " · только подсказка"
	if not hint.is_empty() or not _warning.is_empty():
		var right := _reverse and not _extra.is_empty()
		var extent := w - 24 if _extra.is_empty() else maxf(0.0, w - 24 - _extra.size() * 146.0)
		var baseline := -39.0
		if extent < 330:
			baseline -= 54.0 * ceilf(_extra.size() / maxf(1.0, floorf((w - 12) / 109.0)))
			extent = w - 24
		var message := hint if not hint.is_empty() else _warning
		var tint := WARM if not hint.is_empty() or _paused else GREEN if _warning.begins_with("Автопилот") else RED
		var at := Vector2(w - extent - 12 if right else 12, baseline)
		var font := ThemeDB.fallback_font
		if font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x > extent:
			var cut := message.rfind(" ", message.length() / 2)
			if cut > 0:
				_text(at - Vector2(0, 23), message.left(cut), extent, tint, HORIZONTAL_ALIGNMENT_LEFT, 16)
				_text(at, message.substr(cut + 1), extent, tint, HORIZONTAL_ALIGNMENT_LEFT, 16)
				return
		_text(at, message, extent, tint)
