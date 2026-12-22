extends CanvasLayer
## Optional on-foot construction and local stock sheet. Actions are revalidated
## against fresh Flight status; only the owning Main executes them.

signal action_requested(action: String, good: String, count: int)
signal dismissed()

const Economy = preload("res://scripts/port_economy.gd")
const INK = Color("edf7f9")
const MUTED = Color("adc0c9")
const MINT = Color("a4e9d6")
var _sim: RefCounted
var _layout: MarginContainer
var _panel: PanelContainer
var _title: Label
var _place: Label
var _summary: Label
var _cost: Label
var _reason: Label
var _build_button: Button
var _route_button: Button
var _stock_title: Label
var _scroll: ScrollContainer
var _empty: Label
var _close_button: Button
var _rows: Dictionary[String, Dictionary] = {}
var _buttons: Array[Button] = []
var _stage := 0
var _pointer := -1
var _held: Button
var _start := Vector2.ZERO
var _dragged := false
var _scrolling := false


func build() -> void:
	if is_instance_valid(_layout):
		return
	layer = 10
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.025, 0.055, 0.075, 0.88)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout = MarginContainer.new()
	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_layout.add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _style(Color("101f2a"), Color("355360"), 16))
	center.add_child(_panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	_panel.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)
	_title = _label(header, "Форпост", 26, INK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_button = _button(header, "Закрыть")
	_close_button.pressed.connect(func() -> void: dismissed.emit())
	_place = _label(content, "", 17, MUTED)
	_summary = _label(content, "", 19, MINT)
	_cost = _label(content, "", 17, INK)
	_build_button = _button(content, "Построить маяк")
	_build_button.pressed.connect(_request_build)
	_reason = _label(content, "", 17, MUTED)
	_route_button = _button(content, "К базе")
	_route_button.pressed.connect(_request.bind("route", ""))
	_stock_title = _label(content, "Доступно / Склад · передача по 1 ед.", 17, MINT)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_scroll)
	var goods := VBoxContainer.new()
	goods.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	goods.add_theme_constant_override("separation", 6)
	_scroll.add_child(goods)
	_empty = _label(goods, "В трюме и на складе пока нет груза.", 17, MUTED)
	for good: String in Economy.ALL_GOODS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		goods.add_child(row)
		var name := _label(row, Economy.good_name(good), 17, INK)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var amount := _label(row, "", 17, MINT)
		amount.autowrap_mode = TextServer.AUTOWRAP_OFF
		amount.custom_minimum_size.x = 76
		var store := _button(row, "Сдать 1")
		store.pressed.connect(_request.bind("store", good))
		var withdraw := _button(row, "Взять 1")
		withdraw.pressed.connect(_request.bind("withdraw", good))
		_rows[good] = {"row": row, "amount": amount, "store": store, "withdraw": withdraw}
	get_viewport().size_changed.connect(_fit)
	_fit()
	hide()


func open(sim: RefCounted) -> void:
	if sim == null:
		return
	build()
	_sim = sim
	_clear_pointer()
	_scroll.scroll_vertical = 0
	show()
	refresh()


func close() -> void:
	_clear_pointer()
	_sim = null
	hide()


func is_open() -> bool:
	return visible and _sim != null


func refresh() -> void:
	if not is_open():
		return
	var status: Dictionary = _sim.surface_outpost_status()
	var onsite := bool(status.get("available", false))
	_stage = int(status.get("stage", 0))
	_title.text = "Форпост"
	_place.text = str(status.get("site_name", ""))
	if _stage == 0:
		_summary.text = "Установка исследовательского маяка"
	elif _stage == 1:
		_summary.text = "Исследовательский маяк"
	else:
		_summary.text = "Склад · занято %d из %d" % [
			int(status.get("stored", 0)), int(status.get("capacity", 0)),
		]
	var cargo: Dictionary = status.get("cargo", {})
	var stock: Dictionary = status.get("stock", {})
	_build_button.visible = onsite and _stage < 2
	_build_button.text = "Построить маяк" if _stage == 0 else "Построить склад"
	_build_button.disabled = not _eligible(status, "beacon" if _stage == 0 else "warehouse", "")
	_cost.visible = onsite and _stage < 2
	var costs: Dictionary = status.get("beacon_cost", {"ore": 4, "circuits": 2})
	if _stage == 1:
		costs = status.get("warehouse_cost", {"ore": 8, "circuits": 4})
	var materials := PackedStringArray()
	for good: String in Economy.ALL_GOODS:
		if costs.has(good):
			materials.append("%s %d/%d" % [
				Economy.good_name(good), int(cargo.get(good, 0)), int(costs[good]),
			])
	_cost.text = " · ".join(materials)
	_reason.text = str(status.get("reason", ""))
	if not onsite:
		_reason.text = "Можно проложить маршрут к базе." if bool(status.get("can_route", false)) else ""
	_reason.visible = not _reason.text.is_empty()
	_route_button.visible = bool(status.get("can_route", false))
	_route_button.disabled = not _route_button.visible
	_stock_title.visible = _stage == 2
	_stock_title.text = "Доступно / Склад · передача по 1 ед." if onsite else "Запасы склада"
	_scroll.visible = _stage == 2
	_empty.text = "В трюме и на складе пока нет груза." if onsite else "Склад пока пуст."
	var count := 0
	for good: String in Economy.ALL_GOODS:
		var row := _rows[good]
		var owned := int(cargo.get(good, 0))
		var stored := int(stock.get(good, 0))
		row.row.visible = owned > 0 or stored > 0 if onsite else stored > 0
		if not row.row.visible:
			continue
		count += 1
		row.amount.text = "%d / %d" % [owned, stored] if onsite else "%d ед." % stored
		row.store.visible = onsite
		row.withdraw.visible = onsite
		row.store.disabled = not _eligible(status, "store", good)
		row.withdraw.disabled = not _eligible(status, "withdraw", good)
	_empty.visible = count == 0
	_fit()


static func _eligible(status: Dictionary, action: String, good: String) -> bool:
	if action == "route":
		return bool(status.get("can_route", false))
	if not bool(status.get("available", false)):
		return false
	var stage := int(status.get("stage", 0))
	if action == "beacon":
		return stage == 0 and bool(status.get("can_build_beacon", false))
	if action == "warehouse":
		return stage == 1 and bool(status.get("can_build_warehouse", false))
	if stage != 2 or not bool(status.get("can_transfer", false)) or good not in Economy.ALL_GOODS:
		return false
	if action == "store":
		return int(status.get("cargo", {}).get(good, 0)) > 0 \
			and int(status.get("stored", 0)) < int(status.get("capacity", 0))
	return action == "withdraw" and int(status.get("stock", {}).get(good, 0)) > 0 \
		and int(status.get("cargo_free", 1)) > 0


func _request_build() -> void:
	_request("beacon" if _stage == 0 else "warehouse", "")


func _request(action: String, good: String) -> void:
	if not is_open() or not _eligible(_sim.surface_outpost_status(), action, good):
		return
	if action in ["beacon", "warehouse"] and not _build_button.is_visible_in_tree():
		return
	if action in ["store", "withdraw"] \
			and (not _rows.has(good) or not _rows[good].row.is_visible_in_tree()):
		return
	_clear_pointer()
	action_requested.emit(action, good, 1)


func _button_at(point: Vector2) -> Button:
	for button: Button in _buttons:
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point) \
				and (not _scroll.is_ancestor_of(button) or _scroll.get_global_rect().has_point(point)):
			return button
	return null


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _pointer < 0:
				_pointer = event.index
				_start = event.position
				_held = _button_at(event.position)
				_dragged = false
				_scrolling = false
		elif event.index == _pointer:
			var button := _held
			var activate: bool = not event.canceled and not _dragged and button != null \
				and _button_at(event.position) == button
			_clear_pointer()
			if activate:
				button.pressed.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _pointer:
			if event.position.distance_to(_start) > 10:
				_dragged = true
				_held = null
				_scrolling = _scroll.visible and _scroll.get_global_rect().has_point(_start)
			if _scrolling:
				_scroll.scroll_vertical -= roundi(event.relative.y)
		get_viewport().set_input_as_handled()


func _clear_pointer() -> void:
	_pointer = -1
	_held = null
	_dragged = false
	_scrolling = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_clear_pointer()


func _fit() -> void:
	if not is_instance_valid(_panel):
		return
	_clear_pointer()
	var margin := Vector4(16, 16, 16, 16)
	if OS.has_feature("android"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe := DisplayServer.get_display_safe_area()
		if window.x > 0 and window.y > 0 and safe.has_area():
			var ratio := get_viewport().get_visible_rect().size / window
			margin += Vector4(
				maxf(0, safe.position.x * ratio.x), maxf(0, safe.position.y * ratio.y),
				maxf(0, (window.x - safe.end.x) * ratio.x), maxf(0, (window.y - safe.end.y) * ratio.y)
			)
	var edges := [
		["margin_left", margin.x], ["margin_top", margin.y],
		["margin_right", margin.z], ["margin_bottom", margin.w],
	]
	for entry: Array in edges:
		_layout.add_theme_constant_override(entry[0], ceili(entry[1]))
	var room := get_viewport().get_visible_rect().size - Vector2(margin.x + margin.z, margin.y + margin.w)
	var height := 570.0 if _stage == 2 else 350.0
	_panel.custom_minimum_size = Vector2(maxf(0, minf(720, room.x)), maxf(0, minf(height, room.y)))


static func _label(parent: Control, text: String, points: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_stylebox_override("normal", _style(Color("173b41"), Color("457783"), 10))
	button.add_theme_stylebox_override("pressed", _style(Color("14313a"), MINT, 10))
	button.add_theme_stylebox_override("hover", _style(Color("205459"), MINT, 10))
	button.add_theme_stylebox_override("disabled", _style(Color("15242e"), Color("355360"), 10))
	parent.add_child(button)
	_buttons.append(button)
	return button


static func _style(fill: Color, border: Color, padding: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding * 0.7
	style.content_margin_bottom = padding * 0.7
	return style
