extends CanvasLayer

signal contact_requested(id: String)
signal action_requested(action: String)

const TEXT := Color("ebf6fa")
const QUIET := Color("a0b9c5")
const MINT := Color("94e7d3")
const AMBER := Color("ffd293")
const ALERT := Color("ffa496")
const BORDER := Color("375662")
const MAX_CONTACTS := 6
const CONTACT_HEIGHT := 40
const TOUCH_DRAG := 12.0
const COPY := {
	"title": ["Боевой компьютер", "Combat computer"],
	"close": ["Закрыть", "Close"],
	"hull": ["Корпус", "Hull"],
	"shield": ["Щит", "Shield"],
	"no_shield": ["Щит снят", "No shield"],
	"weapon": ["%s · нагрев %d%%", "%s · heat %d%%"],
	"no_weapon": ["Оружие", "Weapon"],
	"missile_readout": ["%s · %d шт.", "%s · %d loaded"],
	"contacts": ["Контакты", "Contacts"],
	"contact_count": ["Контакты %d из %d", "Contacts %d of %d"],
	"clear": ["Снять захват", "Clear lock"],
	"empty": ["В пределах сканера нет кораблей.", "No ships in scanner range."],
	"lock": ["захват", "locked"],
	"range": ["%d м", "%d m"],
	"approach": ["%+.0f м/с", "%+.0f m/s"],
	"speed": ["%.0f м/с", "%.0f m/s"],
	"range_closing": ["Дальность и скорость сближения", "Range and closing speed"],
	"range_relative": ["Дальность и относительная скорость", "Range and relative speed"],
	"fire": ["Огонь", "Fire"],
	"fire_lock": ["Захватите доступную цель.", "Lock an available target."],
	"missile_fire": ["Пуск", "Launch"],
	"missile_next": ["Рельс %d", "Rail %d"],
	"missile_empty": ["Рельсы", "Rails"],
	"decoy": ["Ловушка %d", "Decoy %d"],
	"ecm": ["РЭБ", "ECM"],
	"energy_pulse": ["Импульс %d", "Pulse %d"],
	"incoming": ["Входящая ракета · %d м", "Incoming missile · %d m"],
}

var _insets: MarginContainer
var _panel: PanelContainer
var _content: VBoxContainer
var _title: Label
var _hull: Dictionary
var _shield: Dictionary
var _weapon: Label
var _missile: Label
var _contact_count: Label
var _empty: Label
var _hint: Label
var _buttons: Dictionary[String, Button] = {}
var _rows: Array[Dictionary] = []
var _layout_contacts := MAX_CONTACTS
var _contacts: Array[Dictionary] = []
var _locked_id := ""
var _missile_slot := -1
var _finger := -1
var _press_position := Vector2.ZERO
var _touch_button: Button
var _touch_context := ""
var _gui_button: Button
var _gui_context := ""


func _ready() -> void:
	layer = 11
	_insets = MarginContainer.new()
	_insets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_insets)
	_insets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dock := HBoxContainer.new()
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.alignment = BoxContainer.ALIGNMENT_END
	_insets.add_child(dock)
	_panel = PanelContainer.new()
	_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_panel.add_theme_stylebox_override("panel", _style(Color("0c1c27"), BORDER, 12, 9))
	dock.add_child(_panel)
	_content = VBoxContainer.new()
	_panel.add_child(_content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	_content.add_child(header)
	_title = _label(header, 21, TEXT, true)
	_add_action(header, "close", false)
	var indicators := HBoxContainer.new()
	indicators.add_theme_constant_override("separation", 14)
	_content.add_child(indicators)
	_hull = _gauge(indicators, MINT)
	_shield = _gauge(indicators, Color("85bbef"))
	var equipment := HBoxContainer.new()
	equipment.add_theme_constant_override("separation", 9)
	_content.add_child(equipment)
	_weapon = _label(equipment, 16, TEXT, true)
	_missile = _label(equipment, 15, QUIET)
	_missile.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	var contact_header := HBoxContainer.new()
	_content.add_child(contact_header)
	_contact_count = _label(contact_header, 17, QUIET, true)
	_add_action(contact_header, "clear", false)
	_empty = _label(_content, 17, QUIET)
	for index in range(MAX_CONTACTS):
		_rows.append(_contact_row(_content, index))
	var actions := GridContainer.new()
	actions.columns = 3
	actions.add_theme_constant_override("h_separation", 5)
	actions.add_theme_constant_override("v_separation", 5)
	_content.add_child(actions)
	for action: String in ["fire", "missile_fire", "missile_next", "decoy", "ecm", "energy_pulse"]:
		_add_action(actions, action, true)
	_hint = _label(_content, 15, AMBER)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	visibility_changed.connect(clear_input)
	get_viewport().size_changed.connect(_fit)
	_fit()
	sync({}, [], "")
	hide()


func sync(status: Dictionary, contacts: Array[Dictionary], locked_id: String) -> void:
	if _panel == null:
		return
	_locked_id = locked_id
	_contacts = contacts
	_title.text = _text("title")
	_buttons.close.text = _text("close")
	_buttons.clear.text = _text("clear")
	var hull := float(status.get("hull", 0.0))
	_set_gauge(_hull, _text("hull"), hull)
	var shield_max := float(status.get("shield_max", 0.0))
	var shield := 100.0 * float(status.get("shield", 0.0)) / shield_max if shield_max > 0.0 else 0.0
	_set_gauge(_shield, _text("shield") if shield_max > 0.0 else _text("no_shield"), shield, shield_max > 0.0)
	var weapon_name := str(status.get("name", _text("no_weapon")))
	var installed := bool(status.get("installed", true))
	_weapon.text = _text("weapon") % [weapon_name, roundi(float(status.get("heat", 0.0)))] if installed else weapon_name
	var missile: Dictionary = status.get("missile", {})
	var missile_fitted := bool(missile.get("fitted", false))
	_missile_slot = int(missile.get("slot", -1))
	_missile.visible = missile_fitted
	_missile.text = _text("missile_readout") % [str(missile.get("name", "")), int(missile.get("ammo", 0))]
	var fire: Dictionary = status.get("fire", {})
	var fire_reason := _text("fire_lock") if locked_id.is_empty() and installed else str(fire.get("reason", ""))
	_set_action("fire", true, bool(fire.get("ok", false)) and not locked_id.is_empty(), _text("fire"), fire_reason)
	_set_action("missile_fire", missile_fitted, bool(missile.get("ready", false)) and not locked_id.is_empty(),
		_text("missile_fire"), str(missile.get("reason", "")))
	var rail := _text("missile_next") % (_missile_slot + 1) if _missile_slot >= 0 else _text("missile_empty")
	_set_action("missile_next", missile_fitted, int(missile.get("next_slot", -1)) >= 0, rail)
	_set_action("ecm", bool(status.get("ecm_fitted", false)), bool(status.get("ecm_ok", false)), _text("ecm"), str(status.get("ecm_reason", "")))
	_set_stock_action("decoy", status.get("decoy", {}))
	_set_stock_action("energy_pulse", status.get("pulse", {}))
	var incoming := bool(status.get("projectile", false))
	_hint.text = _text("incoming") % roundi(float(status.get("projectile_distance", 0.0))) if incoming else fire_reason
	_hint.add_theme_color_override("font_color", ALERT if incoming else AMBER)
	_hint.visible = not _hint.text.is_empty()
	_render_contacts()
	_cancel_changed_presses()


func handle_back() -> bool:
	if not is_open():
		return false
	clear_input()
	action_requested.emit("close")
	return true


func is_open() -> bool:
	return visible and _panel != null


func clear_input() -> void:
	_finger = -1
	_touch_button = null
	_gui_button = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input()


func _render_contacts() -> void:
	var ranked := _contacts.duplicate()
	ranked.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_priority := _contact_priority(left)
		var right_priority := _contact_priority(right)
		if left_priority != right_priority:
			return left_priority < right_priority
		return float(left.distance) < float(right.distance) if left.distance != right.distance else str(left.id) < str(right.id)
	)
	var displayed := mini(_layout_contacts, ranked.size())
	_contact_count.text = _text("contact_count") % [displayed, ranked.size()] if displayed < ranked.size() else _text("contacts")
	_buttons.clear.disabled = _locked_id.is_empty()
	_empty.text = _text("empty")
	_empty.visible = displayed == 0
	for index in range(MAX_CONTACTS):
		var row := _rows[index]
		var button: Button = row.button
		button.visible = index < displayed
		if not button.visible:
			button.set_meta("contact", "")
			continue
		var contact: Dictionary = ranked[index]
		var id := str(contact.id)
		var locked := id == _locked_id
		var lockable := bool(contact.get("lockable", false))
		button.set_meta("contact", id)
		button.disabled = locked or not lockable
		var style: StyleBoxFlat = row.selected if locked else row.inactive
		if button.get_theme_stylebox("disabled") != style:
			button.add_theme_stylebox_override("disabled", style)
		var color := MINT if locked else (AMBER if bool(contact.get("attackable", false)) else QUIET)
		if row.caption.get_theme_color("font_color") != color:
			row.caption.add_theme_color_override("font_color", color)
		row.caption.text = str(contact.name) + (" · " + _text("lock") if locked else "")
		row.distance.text = _text("range") % roundi(float(contact.distance))
		var closing := contact.has("closing_speed")
		var measured := float(contact.get("closing_speed", contact.get("relative_speed", 0.0)))
		row.speed.text = _text("approach" if closing else "speed") % measured
		button.tooltip_text = "%s\n%s" % [row.caption.text, _text("range_closing" if closing else "range_relative")]


func _contact_priority(contact: Dictionary) -> int:
	if str(contact.id) == _locked_id:
		return 0
	if bool(contact.get("lockable", false)):
		return 1
	return 2 if bool(contact.get("attackable", false)) else 3


func _fit() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var upper := Vector2(18, 12)
	var lower := upper
	if OS.has_feature("android"):
		var window_size := Vector2(DisplayServer.window_get_size())
		var safe := DisplayServer.get_display_safe_area()
		if window_size.x > 0.0 and window_size.y > 0.0 and safe.has_area():
			var scale := viewport_size / window_size
			upper += (Vector2(safe.position) * scale).max(Vector2.ZERO)
			lower += ((window_size - Vector2(safe.end)) * scale).max(Vector2.ZERO)
	_insets.add_theme_constant_override("margin_left", ceili(upper.x))
	_insets.add_theme_constant_override("margin_top", ceili(upper.y))
	_insets.add_theme_constant_override("margin_right", ceili(lower.x))
	_insets.add_theme_constant_override("margin_bottom", ceili(lower.y))
	_panel.custom_minimum_size.x = clampf(viewport_size.x * 0.49 - lower.x, 288.0, 500.0)
	var usable_height := viewport_size.y - upper.y - lower.y
	var gap := 2 if usable_height < 370.0 else 5
	_content.add_theme_constant_override("separation", gap)
	_layout_contacts = clampi(floori((usable_height - 244.0) / (CONTACT_HEIGHT + gap)), 1, MAX_CONTACTS)
	if _contact_count != null:
		_render_contacts()
		_cancel_changed_presses()


func _set_stock_action(id: String, status: Dictionary) -> void:
	var count := int(status.get("count", 0))
	_set_action(id, count > 0 or bool(status.get("active", false)), bool(status.get("ready", false)),
		_text(id) % count, str(status.get("reason", "")))


func _set_action(id: String, shown: bool, ready: bool, caption: String, reason := "") -> void:
	var button := _buttons[id]
	button.visible = shown
	button.disabled = not ready
	button.text = caption
	button.tooltip_text = reason


func _add_action(parent: Container, id: String, expand: bool) -> void:
	var button := _button(parent, id, expand)
	if not expand:
		button.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		button.custom_minimum_size.x = 48.0
	button.name = "Combat" + id.to_pascal_case()
	button.set_meta("action", id)
	button.add_theme_stylebox_override("normal", _style(Color("18303a"), BORDER, 6, 6))
	_buttons[id] = button


func _contact_row(parent: Container, index: int) -> Dictionary:
	var button := _button(parent, "contact", true)
	button.name = "CombatContact%d" % (index + 1)
	button.set_meta("contact", "")
	button.add_theme_stylebox_override("normal", _style(Color("152c36"), BORDER, 6, 5))
	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 8)
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 9.0
	content.offset_right = -9.0
	var caption := _label(content, 16, TEXT, true)
	var distance := _label(content, 15, TEXT)
	distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	distance.custom_minimum_size.x = 64.0
	var speed := _label(content, 15, QUIET)
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed.custom_minimum_size.x = 78.0
	return {"button": button, "caption": caption, "distance": distance, "speed": speed,
		"selected": _style(Color("21403e"), MINT, 6, 5),
		"inactive": _style(Color("11252e"), Color("283f49"), 6, 5)}


func _button(parent: Container, id: String, expand: bool) -> Button:
	var button := Button.new()
	button.custom_minimum_size.y = CONTACT_HEIGHT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", QUIET)
	button.add_theme_stylebox_override("hover", _style(Color("21505a"), MINT, 6, 6))
	button.add_theme_stylebox_override("pressed", _style(Color("23404b"), MINT, 6, 6))
	button.add_theme_stylebox_override("disabled", _style(Color("11242d"), Color("2f4852"), 6, 6))
	if expand:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if id == "fire":
		button.add_theme_color_override("font_color", AMBER)
	parent.add_child(button)
	button.button_down.connect(_arm_gui.bind(button))
	button.pressed.connect(_activate_gui.bind(button))
	return button


func _arm_gui(button: Button) -> void:
	_gui_button = button
	_gui_context = _button_context(button)


func _activate_gui(button: Button) -> void:
	if button != _gui_button:
		return
	var context := _gui_context
	_gui_button = null
	_activate(button, context)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		_screen_touch(event)
	elif event is InputEventScreenDrag:
		if event.index == _finger and _press_position.distance_to(event.position) > TOUCH_DRAG:
			_touch_button = null
	else:
		return
	get_viewport().set_input_as_handled()


func _screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed and not event.canceled and _finger < 0:
		_finger = event.index
		_press_position = event.position
		_touch_button = _button_at(event.position)
		_touch_context = "" if _touch_button == null else _button_context(_touch_button)
	elif event.index == _finger:
		var button := _touch_button
		var context := _touch_context
		_finger = -1
		_touch_button = null
		if not event.pressed and not event.canceled and button != null and button == _button_at(event.position):
			_activate(button, context)


func _button_at(point: Vector2) -> Button:
	for button: Button in _buttons.values():
		if _hits(button, point):
			return button
	for row: Dictionary in _rows:
		if _hits(row.button, point):
			return row.button
	return null


func _activate(button: Button, context: String) -> void:
	if not visible or button.disabled or not button.is_visible_in_tree() or _button_context(button) != context:
		return
	if button.has_meta("contact"):
		contact_requested.emit(str(button.get_meta("contact")))
	else:
		var id := str(button.get_meta("action"))
		if id == "clear":
			contact_requested.emit("")
		else:
			action_requested.emit(id)


func _cancel_changed_presses() -> void:
	if _touch_button != null and (_touch_button.disabled or not _touch_button.visible or _button_context(_touch_button) != _touch_context):
		_touch_button = null
	if _gui_button != null and (_gui_button.disabled or not _gui_button.visible or _button_context(_gui_button) != _gui_context):
		_gui_button = null


func _button_context(button: Button) -> String:
	if button.has_meta("contact"):
		return str(button.get_meta("contact"))
	var id := str(button.get_meta("action"))
	match id:
		"clear", "fire": return id + ":" + _locked_id
		"missile_fire": return "%s:%s:%d" % [id, _locked_id, _missile_slot]
		_: return id


static func _hits(button: Button, point: Vector2) -> bool:
	return button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point)


static func _gauge(parent: Container, color: Color) -> Dictionary:
	var gauge := VBoxContainer.new()
	gauge.add_theme_constant_override("separation", 2)
	gauge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(gauge)
	var label := _label(gauge, 15, color)
	var bar := ProgressBar.new()
	bar.custom_minimum_size.y = 4.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", _style(Color("1c343f"), Color.TRANSPARENT, 2, 0))
	bar.add_theme_stylebox_override("fill", _style(color, Color.TRANSPARENT, 2, 0))
	gauge.add_child(bar)
	return {"label": label, "bar": bar}


static func _set_gauge(gauge: Dictionary, title: String, percent: float, measured := true) -> void:
	gauge.label.text = "%s %d%%" % [title, roundi(percent)] if measured else title
	gauge.bar.value = percent


static func _label(parent: Container, font: int, color: Color, expand := false) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_color", color)
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label


static func _style(fill: Color, edge: Color, corner: int, inset: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1 if edge.a > 0.0 else 0)
	style.set_corner_radius_all(corner)
	style.set_content_margin_all(inset)
	return style


static func _text(id: String) -> String:
	return COPY[id][1 if TranslationServer.get_locale().begins_with("en") else 0]
