extends "res://scripts/recon_panel.gd"
## Journal extension. The panel pauses flight like the rest of the journal.
signal world_requested(page: String, action: String)
const Catalog := preload("res://scripts/sector_catalog.gd")
const Guild := preload("res://scripts/hunters_guild.gd")
const PAGES := {"guild":"Гильдия", "pilots":"Пилоты", "business":"Предприятия", "haul":"Торговля", "bases":"Базы", "law":"Полиция"}
const STRATEGY := {"territory":"Территории", "cartels":"Группировки", "company":"Компания", "fleet":"Мой флот", "hive":"Улей"}
const AMBER := Color("#ffc47b")
const DEEP := Color("#09141e")
const SEA := Color("#122934")
const EDGE := Color("#284755")
const CONFIRM := ["invest", "trade_open", "cancel", "report_base", "take_job", "return_job", "hire",
	"ring_pass", "ring_patrol", "ring_attack", "support_defence", "support_assault", "hive_aid", "hive_shield",
	"co_open", "co_fund", "co_withdraw", "co_loan", "co_repay", "co_buy", "co_hire", "co_sell", "co_send", "co_auto", "co_restart"]
var page := "guild"
var _pending := ""
var _last_standard := "guild"
var _last_strategy := "territory"
var _trip := 0
var _ship := 0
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
	var symbol := ""

	func _polygon(center: Vector2, radius: float, n: int, rotation: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in range(n + 1):
			points.append(center + Vector2.UP.rotated(rotation + i * TAU / n) * radius)
		return points

	func _symbol(center: Vector2, r: float, ink: Color) -> void:
		var accent := Color("#ffc47b")
		match symbol:
			"hive":
				for i in 6:
					var petal := center + Vector2.UP.rotated(TAU * i / 6) * r * 0.53
					draw_polyline(_polygon(petal, r * 0.25, 6, PI / 6), ink, 2.0, true)
				draw_colored_polygon(_polygon(center, r * 0.24, 6, PI / 6), accent)
			"cartels":
				for i in 3:
					var point := center + Vector2.UP.rotated(i * TAU / 3) * r * 0.52
					draw_arc(point, r * 0.16, 0, TAU, 28, ink, 2.5, true)
					draw_arc(center, r * 0.72, i * TAU / 3 - 1.28, i * TAU / 3 + 0.24, 28, ink, 2.0, true)
				draw_polyline(_polygon(center, r * 0.26, 3, PI), accent, 2.5, true)
			"territory":
				for i in 3:
					var point := center + Vector2.UP.rotated(i * TAU / 3) * r * 0.54
					var color := ink if i == 0 else accent
					draw_line(center, point, color, 2.0, true)
					draw_circle(point, r * 0.12, color)
				draw_polyline(_polygon(center, r * 0.77, 6, 0), ink, 2.2, true)
			"fleet":
				for offset: Vector2 in [Vector2(0,-0.36), Vector2(-0.4,0.26), Vector2(0.4,0.26)]:
					var ship := PackedVector2Array()
					for point: Vector2 in [Vector2(0,-0.36), Vector2(0.23,0.26), Vector2(0,0.16), Vector2(-0.23,0.26), Vector2(0,-0.36)]:
						ship.append(center + (offset + point) * r)
					draw_polyline(ship, accent if offset.x == 0 else ink, 2.5, true)
			"company":
				draw_polyline(_polygon(center + Vector2.UP * r * 0.32, r * 0.46, 3, 0), ink, 2.3, true)
				for i in 3:
					var x := Vector2.RIGHT * (i - 1) * r * 0.33
					draw_line(center + x, center + x + Vector2.DOWN * r * 0.45, ink, 4.0, true)
				draw_line(center + Vector2(-0.51,0.56) * r, center + Vector2(0.51,0.56) * r, accent, 3.0, true)

	func _draw() -> void:
		var center := size * 0.5
		var r := minf(size.x, size.y) * 0.41
		var ink := Color("#ffbe6e") if badge else Color("#81dfd2")
		draw_circle(center, r, Color("#0a1a26"))
		for i in range(12):
			draw_arc(center, r, i * PI / 6.0, i * PI / 6.0 + 0.42, 16, Color("#325667"), 2.0, true)
		if not symbol.is_empty():
			_symbol(center, r, ink)
		elif badge:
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
	var switch := _key(header, "strategy", "Стратегия  ›")
	switch.add_theme_color_override("font_color", AMBER)
	switch.add_theme_stylebox_override("normal", _skin(Color("#332b21"), Color("#705638")))
	switch.size_flags_horizontal = Control.SIZE_SHRINK_END
	var close_key := _key(header, "close", "Закрыть")
	close_key.size_flags_horizontal = Control.SIZE_SHRINK_END
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	rows.add_child(tabs)
	for group: Dictionary in [PAGES, STRATEGY]:
		for id: String in group:
			_key(tabs, "tab_" + id, group[id]).toggle_mode = true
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
	_ship = 0
	_finger = -1
	_scroll.scroll_vertical = 0
	super(sim)


func _haul() -> Dictionary:
	var fleet: RefCounted = _sim.piracy
	if _ship > 0:
		return _captain_page(fleet)
	var count := int(fleet.routes.size())
	var detail := "Нет отправлений. Посетите порты в разных системах или откройте новый рынок во вкладке «Предприятия»."
	var title := "Межзвёздная торговля"
	var actions := []
	var local_lane := count == 0
	if count > 0:
		_trip = posmod(_trip, count)
		var lot: Dictionary = fleet.routes[_trip]
		var origin := Catalog.system_of_site(lot.source)
		var destination := Catalog.system_of_site(lot.destination)
		local_lane = _sim.system_id in [origin, destination]
		var captain: Dictionary = fleet.captain(lot.ship)
		title = "%s → %s" % [Catalog.system(origin).name, Catalog.system(destination).name]
		detail = "%s · %s    /    %s → %s\n%s ×%d · закупка %d кр. · расходы %d кр. · прибыль при доставке %d кр.\n%s" % [
			captain.name, captain.registration, Catalog.site(lot.source).name, Catalog.site(lot.destination).name,
			_sim.Economy.good_name(lot.good), lot.quantity, lot.purchase, lot.cost, lot.profit,
			"Смен до прибытия · %d" % lot.turns if lot.turns else "Корабль ждёт места на складе"]
		if count > 1:
			actions.append({"id":"next_trip","name":"Рейс %d/%d  ›" % [_trip + 1, count],"enabled":true})
	actions.append({"id":"crew","name":"Капитаны","enabled":true})
	var local: Dictionary = _sim.piracy_status()
	var lines := ["Кораблей в пути · %d    В резерве на оплату · %d кр." % [count, fleet.escrow],
		"Доставлено · %d    Ограблено · %d    Погибло · %d" % [fleet.total, fleet.robbed, fleet.lost]]
	if local_lane and local.get("can_hire", false):
		actions.append({"id":"hire","name":"Охрана · %d кр." % local.price,"enabled":true})
		lines.append("Охрана на 12 смен в системе «%s». Одна смена длится 5 минут." % Catalog.system(_sim.system_id).name)
	elif local.get("guards", false):
		lines.append("Охрана в системе «%s» · осталось смен %d" % [Catalog.system(_sim.system_id).name, local.guard_left])
	var recent := "Смена длится 5 минут игрового времени." if fleet.history.is_empty() else str(fleet.history[0])
	return {"title":title,"text":detail,"actions":actions,"hint":recent,"lines":lines}


func _captain_page(fleet: RefCounted) -> Dictionary:
	var captain: Dictionary = fleet.captain(_ship)
	var title := "%s · %s" % [captain.name, captain.registration]
	var status := "Готов к вылету. Ожидает прибыльного заказа."
	if fleet.replacements.has(str(_ship)):
		status = "Прежний корабль погиб. До выхода нового экипажа осталось смен · %d." % fleet.replacements[str(_ship)]
	else:
		for lot: Dictionary in fleet.routes:
			if lot.ship == _ship:
				status = "%s → %s · %s ×%d" % [Catalog.site(lot.source).name, Catalog.site(lot.destination).name,
					_sim.Economy.good_name(lot.good), lot.quantity]
				break
	return {"title": title, "text": "Борт %02d / %d    ·    %s\n%s" % [_ship, fleet.CAPACITY, "Ветеран" if captain.veteran else "Капитан", status],
		"lines":["Успешных рейсов · %d    Доставлено · %d т    Ограблений · %d" % [captain.deliveries, captain.tonnes, captain.robbed]],
		"hint":"После трёх доставок опыт капитана снижает риск нападения на четверть. После гибели новый экипаж набирает опыт заново.",
		"actions":[{"id":"previous_ship","name":"‹  Назад","enabled":true}, {"id":"next_ship","name":"Вперёд  ›","enabled":true},
		{"id":"trips","name":"К рейсам","enabled":true}]}


func refresh(message := "") -> void:
	if not is_open():
		return
	var strategic := STRATEGY.has(page)
	_buttons.strategy.text = "‹  Обзор" if strategic else "Стратегия  ›"
	_head.text = ("Стратегия  /  " if strategic else "Мир  /  ") + str(Catalog.system(_sim.system_id).name)
	_balance.text = "%d кр." % _sim.credits
	var info: Dictionary
	match page:
		"guild": info = _sim.guild.status(_sim)
		"pilots": info = _sim.roster.status(_sim)
		"business": info = _sim.director.status(_sim)
		"bases": info = _sim.underworld.status(_sim)
		"law": info = _sim.underworld.police_status(_sim)
		"haul": info = _haul()
		"territory": info = _sim.territory.status(_sim)
		"company": info = _sim.company.status(_sim)
		"fleet": info = _sim.company.fleet_status(_sim)
		"cartels": info = _sim.piracy.cartels.status(_sim)
		"hive": info = _sim.hive_council.status(_sim)
	_emblem.symbol = page if strategic else ""
	_emblem.badge = page in ["guild","law"]
	_emblem.level = int(info.get("rank", -1))
	_emblem.queue_redraw()
	for group: Dictionary in [PAGES, STRATEGY]:
		for id: String in group:
			var tab: Button = _buttons["tab_" + id]
			tab.visible = group.has(page)
			tab.set_pressed_no_signal(page == id)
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
			var width := get_viewport().get_visible_rect().size.x
			var compact: bool = width < 1000 and info.actions.size() >= 4
			button.add_theme_font_size_override("font_size", 14 if compact else 16)
			_commands[id] = entry.id


func _request(key: String) -> void:
	if not is_open():
		return
	_touches.clear()
	_scroll.scroll_vertical = 0
	if key == "close":
		dismissed.emit()
		return
	if key == "strategy" or key.begins_with("tab_"):
		_pending = ""
		if key == "strategy":
			page = _last_standard if STRATEGY.has(page) else _last_strategy
		else:
			page = key.trim_prefix("tab_")
			if STRATEGY.has(page):
				_last_strategy = page
			else:
				_last_standard = page
		_ship = 0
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
	match action:
		"next_trip": _trip += 1
		"crew": _ship = _sim.piracy.routes[_trip].ship if not _sim.piracy.routes.is_empty() else 1
		"previous_ship": _ship = posmod(_ship - 2, _sim.piracy.CAPACITY) + 1
		"next_ship": _ship = posmod(_ship, _sim.piracy.CAPACITY) + 1
		"trips": _ship = 0
		_:
			world_requested.emit(page, action)
			return
	refresh()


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
