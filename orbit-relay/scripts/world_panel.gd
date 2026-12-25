extends "res://scripts/recon_panel.gd"
## Journal extension. The panel pauses flight like the rest of the journal.
signal world_requested(page: String, action: String)
const Catalog := preload("res://scripts/sector_catalog.gd")
const Guild := preload("res://scripts/hunters_guild.gd")
const PAGES := {"guild":"Гильдия", "pilots":"Пилоты", "business":"Предприятия", "haul":"Торговля", "bases":"Базы", "law":"Полиция"}
const AMBER := Color("#ffc47b")
const DEEP := Color("#09141e")
const SEA := Color("#122934")
const EDGE := Color("#284755")
const CONFIRM := ["invest", "trade_open", "cancel", "report_base", "take_job", "return_job", "hire"]
var page := "guild"
var _pending := ""
var _trip := 0
var _head: Label
var _meta: Label
var _log: Label
var _balance: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _emblem: Emblem
var _commands := {}
var _finger := -1
var _from_y := 0.0
var _from_scroll := 0

class Emblem extends Control:
	var level := -1
	var badge := false

	func _draw() -> void:
		var center := size * 0.5
		var r := minf(size.x, size.y) * 0.41
		var ink := Color("#ffbe6e") if badge else Color("#81dfd2")
		draw_circle(center, r, Color("#0a1a26"))
		for i in range(12):
			draw_arc(center, r, i * PI / 6.0, i * PI / 6.0 + 0.42, 16, Color("#325667"), 2.0, true)
		if badge:
			var polygon := PackedVector2Array()
			for offset: Vector2 in [Vector2(-0.49,-0.48), Vector2(0,-0.62), Vector2(0.49,-0.48), Vector2(0.44,0.2), Vector2(0,0.68), Vector2(-0.44,0.2), Vector2(-0.49,-0.48)]:
				polygon.append(center + offset * r)
			draw_polyline(polygon, ink, 2.4, true)
			for i in range(3):
				var y := (i * 0.21 - 0.10) * r
				draw_polyline(PackedVector2Array([center + Vector2(-0.28*r, y), center + Vector2(0, y-0.18*r), center + Vector2(0.28*r, y)]),
						ink if level >= i else Color("#415665"), 2.4, true)
			for i in range(6):
				draw_circle(center + Vector2.UP.rotated((i-2.5)*0.28)*r*0.83, 2.8, ink if i <= level else Color("#354958"))
		else:
			draw_arc(center, r * 0.64, 0, TAU, 48, Color("#2c5160"), 1.5, true)
			draw_circle(center, r * 0.17, ink)
			for i in range(3):
				var point := center + Vector2.UP.rotated(i * 2.094 + 0.4) * r * 0.64
				draw_line(center, point, ink, 1.2, true)
				draw_circle(point, r * 0.08, ink)


static func _skin(color: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _key(parent: Container, id: String, title: String) -> Button:
	_button(parent, id, title)
	var key: Button = _buttons[id]
	key.custom_minimum_size = Vector2(74, 48)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.add_theme_font_size_override("font_size", 16)
	key.add_theme_color_override("font_color", TEXT)
	key.add_theme_color_override("font_pressed_color", MINT)
	key.add_theme_stylebox_override("normal", _skin(SEA, EDGE))
	key.add_theme_stylebox_override("hover", _skin(Color("#1b3c46"), MINT))
	key.add_theme_stylebox_override("pressed", _skin(Color("#154343"), MINT))
	key.add_theme_stylebox_override("disabled", _skin(Color("#101e26"), EDGE))
	return key


func build() -> void:
	layer = 10
	var back := ColorRect.new()
	back.color = DEEP
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout = MarginContainer.new()
	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_layout.add_child(rows)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	rows.add_child(header)
	_head = _label(header, "", 25, TEXT)
	_head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_balance = _label(header, "", 18, AMBER)
	_balance.autowrap_mode = TextServer.AUTOWRAP_OFF
	_balance.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var close_key := _key(header, "close", "Закрыть")
	close_key.size_flags_horizontal = Control.SIZE_SHRINK_END
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	rows.add_child(tabs)
	for id: String in PAGES:
		_key(tabs, "tab_" + id, PAGES[id]).toggle_mode = true
	var card := PanelContainer.new()
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _skin(Color("#0e202d"), EDGE))
	rows.add_child(card)
	var block := HBoxContainer.new()
	block.add_theme_constant_override("separation", 14)
	card.add_child(block)
	_emblem = Emblem.new()
	_emblem.custom_minimum_size = Vector2(120, 110)
	block.add_child(_emblem)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	block.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.alignment = BoxContainer.ALIGNMENT_CENTER
	_body.add_theme_constant_override("separation", 10)
	_scroll.add_child(_body)
	_title = _label(_body, "", 26, MINT)
	_detail = _label(_body, "", 21, TEXT)
	_meta = _label(_body, "", 18, AMBER)
	_log = _label(_body, "", 17, MUTED)
	_hint = _label(_body, "", 18, MUTED)
	_result = _label(rows, "", 17, AMBER)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	rows.add_child(actions)
	for i in range(6):
		_key(actions, "cmd%d" % i, "")
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func _update_insets() -> void:
	var size := get_viewport().get_visible_rect().size
	var small := size.y <= 560 or size.x < 980
	var h := 16 if small else clampi(roundi(size.x * 0.065), 28, 132)
	var v := 12 if small else clampi(roundi(size.y * 0.08), 24, 84)
	for side in ["left","right"]:
		_layout.add_theme_constant_override("margin_" + side, h)
	for side in ["top","bottom"]:
		_layout.add_theme_constant_override("margin_" + side, v)
	_emblem.custom_minimum_size.x = 94 if small else 160
	_emblem.visible = size.x >= 780
	_body.add_theme_constant_override("separation", 6 if small else 14)
	_title.add_theme_font_size_override("font_size", 20 if small else 26)
	_detail.add_theme_font_size_override("font_size", 16 if small else 21)
	for item: Label in [_hint, _meta, _log, _result]:
		item.add_theme_font_size_override("font_size", 15 if small else 18)


func open(sim: RefCounted) -> void:
	_pending = ""
	_trip = 0
	_finger = -1
	_scroll.scroll_vertical = 0
	super(sim)


func _haul() -> Dictionary:
	var fleet: RefCounted = _sim.piracy
	var count := int(fleet.routes.size())
	var detail := "Нет отправлений. Посетите два порта разных систем или откройте торговую связь во вкладке «Предприятия»."
	var title := "Межзвёздная торговля"
	var actions := []
	if count > 0:
		_trip = posmod(_trip, count)
		var lot: Dictionary = fleet.routes[_trip]
		title = "%s → %s" % [Catalog.system(Catalog.system_of_site(lot.source)).name, Catalog.system(Catalog.system_of_site(lot.destination)).name]
		detail = "%s → %s\n%s ×%d · фрахт %d кр. · %s" % [Catalog.site(lot.source).name, Catalog.site(lot.destination).name,
			_sim.Economy.good_name(lot.good), lot.quantity, lot.cost, "смен до прибытия %d" % lot.turns if lot.turns else "склад занят"]
		if count > 1:
			actions.append({"id":"next_trip","name":"Рейс %d/%d  ›" % [_trip + 1, count],"enabled":true})
	var local: Dictionary = _sim.piracy_status()
	if local.get("can_hire", false):
		actions.append({"id":"hire","name":"Охрана · %d" % local.price,"enabled":true})
	var recent := "Смена длится 5 минут игрового времени." if fleet.history.is_empty() else str(fleet.history[0])
	return {"title":title,"text":detail,"actions":actions,"hint":recent,
		"lines":["Кораблей в пути · %d    В резерве на оплату · %d кр." % [count,fleet.escrow],
		"Доставлено · %d    Ограблено · %d    Погибло · %d" % [fleet.total, fleet.robbed, fleet.lost]]}


func refresh(message := "") -> void:
	if not is_open():
		return
	_head.text = "Мир  /  " + str(Catalog.system(_sim.system_id).name)
	_balance.text = "%d кр." % _sim.credits
	var info: Dictionary
	match page:
		"guild": info = _sim.guild.status(_sim)
		"pilots": info = _sim.roster.status(_sim)
		"business": info = _sim.director.status(_sim)
		"bases": info = _sim.underworld.status(_sim)
		"law": info = _sim.underworld.police_status(_sim)
		"haul": info = _haul()
	_emblem.badge = page in ["guild","law"]
	_emblem.level = int(info.get("rank", -1))
	_emblem.queue_redraw()
	for id: String in PAGES:
		_buttons["tab_" + id].set_pressed_no_signal(page == id)
	_title.text = info.title
	_detail.text = info.text
	_hint.text = info.hint
	_result.text = message
	_result.visible = not message.is_empty()
	_meta.text = ""
	if page == "guild":
		var index := _emblem.level + 1
		_meta.text = "Звания · " + " / ".join(Guild.TITLES) if index == 0 else (
			"Следующее звание · %s    Выполнено %d из %d" % [Guild.TITLES[index], info.claims, Guild.THRESHOLDS[index]] if index < Guild.TITLES.size() else "Высшее звание гильдии")
	_meta.visible = not _meta.text.is_empty()
	_log.text = "\n".join(info.get("lines", []))
	_log.visible = not _log.text.is_empty()
	_commands.clear()
	for i in range(6):
		var id := "cmd%d" % i
		var button: Button = _buttons[id]
		button.visible = i < info.actions.size()
		if button.visible:
			var entry: Dictionary = info.actions[i]
			button.disabled = not entry.enabled
			button.text = entry.name
			_commands[id] = entry.id


func _request(key: String) -> void:
	if not is_open():
		return
	_touches.clear()
	_scroll.scroll_vertical = 0
	if key == "close":
		dismissed.emit()
		return
	if key.begins_with("tab_"):
		_pending = ""
		page = key.trim_prefix("tab_")
		refresh()
		return
	if not _commands.has(key) or _buttons[key].disabled:
		return
	var action: String = _commands[key]
	if action in CONFIRM and _pending != action:
		_pending = action
		refresh("Нажмите «%s» ещё раз, чтобы подтвердить." % _buttons[key].text)
		return
	_pending = ""
	if action == "next_trip":
		_trip += 1
		refresh()
	else:
		world_requested.emit(page, action)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventScreenDrag:
		if event.index == _finger:
			_scroll.scroll_vertical = _from_scroll + roundi(_from_y - event.position.y)
		elif _touches.has(event.index) and not _hit(_touches[event.index], event.position):
			_touches.erase(event.index)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed and _scroll.get_global_rect().has_point(event.position):
			_finger = event.index
			_from_y = event.position.y
			_from_scroll = _scroll.scroll_vertical
		elif not event.pressed and event.index == _finger:
			_finger = -1
	super(event)
