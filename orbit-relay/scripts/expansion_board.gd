extends CanvasLayer

signal project_requested()
signal supply_route_requested()
signal convoy_requested(system: int, id: String)
signal search_requested(action: String)
signal lunar_requested(action: String)
signal strategy_route_requested(faction: int)
signal thargoid_requested(action: String, port: int)
signal diplomacy_requested(action: String, faction: int)
signal dismissed()

const DiplomacyPanel := preload("res://scripts/diplomacy_panel.gd")
const Sector = preload("res://scripts/sector_catalog.gd")
const Economy = preload("res://scripts/port_economy.gd")
const Factions = preload("res://scripts/faction_fronts.gd")
const INK := Color("edf7f9")
const MUTED := Color("adc0c9")
const MINT := Color("a4e9d6")
const AMBER := Color("f0c59a")
const ALERT := Color("ffa79e")
const BORDER := Color("355360")
const STAGES := ["Принять заказ", "Обследовать систему", "Сдать отчёт", "Доставить материалы"]
const NEWS_LIMIT := 3
const OFFER_LIMIT := 4

enum Section { EXPEDITION, CONVOY, SEARCH, LUNAR }

var _sim: RefCounted
var _insets: MarginContainer
var _heading: Label
var _frontier_body: HBoxContainer
var _location: Label
var _diplomacy_tab: Button
var _diplomacy: DiplomacyPanel
var _thargoid_tab: Button
var _thargoid_page: VBoxContainer
var _thargoid_report: ScrollContainer
var _thargoid_name: Label
var _thargoid_focus: Label
var _thargoid_next: Label
var _thargoid_budget: Label
var _thargoid_metrics: Dictionary[String, Label] = {}
var _thargoid_history: Label
var _survey: VBoxContainer
var _survey_phase: Label
var _survey_progress: ProgressBar
var _survey_detail: Label
var _survey_rows: Array[Dictionary] = []
var _thargoid_scroll: ScrollContainer
var _thargoid_list: VBoxContainer
var _thargoid_rows: Array[Dictionary] = []
var _thargoid_message: Label
var _thargoid_bar: HBoxContainer
var _thargoid_confirm: Button
var _thargoid_cancel: Button
var _thargoid_pending: Dictionary = {}
var _thargoid_finger := -1
var _thargoid_drag_area: ScrollContainer
var _thargoid_origin := Vector2.ZERO
var _thargoid_offset := 0
var _project_panel: VBoxContainer
var _project_card: PanelContainer
var _project_tab: Button
var _project_title: Label
var _issuer: Label
var _reward: Label
var _steps: Array[Dictionary] = []
var _supplies: VBoxContainer
var _materials: Array[Label] = []
var _reason: Label
var _project_button: Button
var _supply_route_button: Button
var _convoy_tab: Button
var _convoy_orders: VBoxContainer
var _convoy_title: Label
var _convoy_info: Label
var _convoy_briefing: Label
var _convoy_route: Button
var _convoy_offers: Array = []
var _offer_rows: Array[Dictionary] = []
var _search_tab: Button
var _search_panel: VBoxContainer
var _search_title: Label
var _search_detail: Label
var _search_target: Label
var _search_terms: Label
var _search_deadline: Label
var _search_passenger: Label
var _search_action: Button
var _search_pickup: Button
var _search_route: Button
var _lunar_tab: Button
var _lunar_panel: VBoxContainer
var _lunar_title: Label
var _lunar_place: Label
var _lunar_terms: Label
var _lunar_progress: Label
var _lunar_reason: Label
var _lunar_batches: Array[Dictionary] = []
var _lunar_buttons: Dictionary[String, Button] = {}
var _close_button: Button
var _systems: Array[Dictionary] = []
var _convoy_panel: VBoxContainer
var _convoys: Array[Label] = []
var _news_scroll: ScrollContainer
var _news: Array[Label] = []
var _touch_buttons: Array[Button] = []
var _touches: Dictionary[int, Button] = {}
var _news_finger := -1
var _fronts_tab: Button
var _strategy_tab: Button
var _fronts_content: VBoxContainer
var _strategy_scroll: ScrollContainer
var _strategy_rows: Array[Dictionary] = []
var _strategy_empty: Label
var _strategy_finger := -1
var _fronts_card: PanelContainer


func build() -> void:
	if is_instance_valid(_insets):
		return
	layer = 9
	var backdrop := ColorRect.new()
	backdrop.color = Color("09141d")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_insets = MarginContainer.new()
	add_child(_insets)
	_insets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := _column(_insets, 14)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	page.add_child(header)
	_heading = _label(header, "Освоение рубежей", 33, INK)
	_heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	_location = _label(header, "", 19, MINT)
	_location.autowrap_mode = TextServer.AUTOWRAP_OFF
	_location.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_location.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_diplomacy_tab = _button(header, "Дипломатия")
	_diplomacy_tab.pressed.connect(_toggle_diplomacy)
	_touch_buttons.append(_diplomacy_tab)
	_thargoid_tab = _button(header, "Таргоиды")
	_thargoid_tab.custom_minimum_size.x = 143
	_thargoid_tab.pressed.connect(_toggle_thargoids)
	_touch_buttons.append(_thargoid_tab)
	_close_button = _button(header, "Закрыть")
	_close_button.custom_minimum_size.x = 128.0
	_close_button.pressed.connect(func() -> void: dismissed.emit())
	_touch_buttons.append(_close_button)
	_frontier_body = HBoxContainer.new()
	_frontier_body.add_theme_constant_override("separation", 16)
	_frontier_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(_frontier_body)
	_build_project(_frontier_body)
	_build_fronts(_frontier_body)
	_build_thargoids(page)
	_diplomacy = DiplomacyPanel.new()
	page.add_child(_diplomacy)
	_diplomacy.build(get_script())
	_diplomacy.requested.connect(diplomacy_requested.emit)
	_touch_buttons.append_array(_diplomacy.buttons)
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func open(sim: RefCounted) -> void:
	if sim == null:
		return
	build()
	_sim = sim
	_thargoid_tab.visible = sim.has_method("thargoid_status")
	_set_thargoids(false)
	_touches.clear()
	_news_finger = -1
	_strategy_finger = -1
	_news_scroll.scroll_vertical = 0
	_strategy_scroll.scroll_vertical = 0
	show()
	refresh()


func refresh(notice := "") -> void:
	if not is_open():
		return
	_location.text = "Система «%s»" % Sector.system(_sim.system_id).name
	_location.tooltip_text = _location.text
	if _diplomacy.visible:
		_diplomacy.refresh(_sim, notice)
		return
	if _thargoid_page.visible:
		_refresh_thargoids(_sim.thargoid_status(), notice)
		return
	var status: Dictionary = _sim.frontier_status()
	_refresh_project(status)
	_refresh_convoy_orders()
	_refresh_search()
	if _lunar_panel.visible:
		_refresh_lunar()
	_refresh_fronts(status)
	if _strategy_scroll.visible:
		_refresh_strategy()


func close() -> void:
	_touches.clear()
	_thargoid_finger = -1
	_thargoid_pending = {}
	_news_finger = -1
	_strategy_finger = -1
	if is_instance_valid(_diplomacy):
		_diplomacy.reset()
	_sim = null
	hide()


func is_open() -> bool:
	return _sim != null and visible


func _build_thargoids(page: VBoxContainer) -> void:
	_thargoid_page = _column(page, 8)
	_thargoid_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_thargoid_page.hide()
	# Keep approval away from the order buttons in the right-hand scroll.
	_thargoid_bar = HBoxContainer.new()
	_thargoid_bar.add_theme_constant_override("separation", 10)
	_thargoid_page.add_child(_thargoid_bar)
	_thargoid_confirm = _button(_thargoid_bar, "Передать 1 ед.")
	_thargoid_confirm.pressed.connect(_confirm_thargoid_delivery)
	_thargoid_cancel = _button(_thargoid_bar, "Отмена")
	_thargoid_cancel.pressed.connect(_clear_thargoid_prompt)
	_touch_buttons.append_array([_thargoid_confirm, _thargoid_cancel])
	_thargoid_message = _label(_thargoid_bar, "", 17, AMBER)
	_thargoid_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 12)
	sides.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_thargoid_page.add_child(sides)
	_thargoid_report = _thargoid_pane(sides)
	var report := _card(_thargoid_report, 0)
	report.add_theme_constant_override("separation", 7)
	_thargoid_name = _label(report, "", 23, INK)
	_thargoid_focus = _label(report, "", 17, MINT)
	_thargoid_next = _label(report, "", 16, MUTED)
	report.add_child(HSeparator.new())
	_thargoid_pair(report, "population", "Население", "fleet", "Корабли")
	_thargoid_pair(report, "stations", "Станции", "trust", "Доверие")
	report.add_child(HSeparator.new())
	_label(report, "Запасы", 20, INK)
	_thargoid_pair(report, "ore", Economy.good_name("ore"), "alloys", Economy.good_name("alloys"))
	_thargoid_pair(report, "ice", Economy.good_name("ice"), "crystal", Economy.good_name("crystal"))
	_thargoid_budget = _label(report, "", 16, MINT)
	_build_survey(report)
	report.add_child(HSeparator.new())
	_label(report, "Журнал событий", 20, INK)
	_thargoid_history = _label(report, "", 16, MUTED)
	_thargoid_scroll = _thargoid_pane(sides)
	_thargoid_scroll.size_flags_stretch_ratio = 1.28
	_thargoid_list = _column(_thargoid_scroll, 10)
	_thargoid_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL


static func _thargoid_pane(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	return scroll


func _thargoid_pair(parent: Control, a: String, caption_a: String, b: String, caption_b: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	for id: String in [a, b]:
		var cell := HBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(cell)
		_label(cell, caption_a if id == a else caption_b, 16, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var amount := _label(cell, "", 17, INK)
		amount.autowrap_mode = TextServer.AUTOWRAP_OFF
		_thargoid_metrics[id] = amount


func _build_survey(report: Control) -> void:
	_survey = _column(report, 7)
	_survey.add_child(HSeparator.new())
	_label(_survey, "Дальняя разведка", 20, INK)
	_survey_phase = _label(_survey, "", 17, MINT)
	_survey_progress = _thargoid_meter(_survey)
	_survey_detail = _label(_survey, "", 16, MUTED)


func _add_survey_row() -> void:
	var panel := _column(_survey, 6)
	panel.add_child(HSeparator.new())
	var target := _label(panel, "", 18, INK)
	var result := _label(panel, "", 16, MUTED)
	var receive := _button(panel, "")
	receive.custom_minimum_size.y = 46
	receive.pressed.connect(_request_survey.bind(_survey_rows.size()))
	_touch_buttons.append(receive)
	_survey_rows.append({"panel": panel, "target": target, "result": result, "button": receive, "offer": {}})


func _refresh_survey() -> void:
	_survey.visible = _sim.has_method("thargoid_survey_status")
	if not _survey.visible:
		return
	var status: Dictionary = _sim.thargoid_survey_status()
	_survey_progress.visible = status.phase not in ["building", "done"]
	_survey_progress.value = status.progress
	if status.phase == "building":
		_survey_phase.text = "Города-ульи · %d / %d" % [status.cities, Sector.THARGOID_SYSTEMS.size()]
		_survey_detail.text = "Когда все ульи станут городами, флот обследует соседние системы без портов."
	elif status.total == 0:
		_survey_phase.text = "В радиусе разведки нет подходящих систем."
		_survey_detail.text = "Разведчики ищут миры без портов в пределах одного перелёта от города-улья."
	else:
		var count := "Обследовано систем · %d / %d" % [status.reports.size(), status.total]
		if status.phase == "done":
			_survey_phase.text = count
		else:
			var phase: String = {"outbound": "Перелёт", "survey": "Сканирование", "return": "Возвращение"}[status.phase]
			var distance := ("%.2f" % status.distance).replace(".", ",")
			_survey_phase.text = "%s — %s · %s св. г.\n%s · %d%% · До отчёта %s" % [
				status.origin, status.name, distance, phase, status.progress, _remaining(status.remaining)]
		_survey_detail.text = "Для форпоста выбирают самую богатую рудой планету. В системе нужны лёд и кристаллы. Занятые залежи пропускают."
		if status.phase != "done":
			_survey_detail.text = count + "\n" + _survey_detail.text
	while _survey_rows.size() < status.reports.size():
		_add_survey_row()
	for i in range(_survey_rows.size()):
		var row := _survey_rows[i]
		row.panel.visible = i < status.reports.size()
		if not row.panel.visible:
			continue
		var report: Dictionary = status.reports[i]
		row.offer = report
		row.target.text = "%s · сектор %d, %d" % [report.name, report.sector.x, report.sector.y]
		row.button.visible = report.site >= 0
		if report.site < 0:
			row.result.text = "Система не подходит для форпоста. Дефицит · %s." % ", ".join(report.missing)
			continue
		var resources: Array[String] = []
		for good: String in ["ore", "ice", "crystal"]:
			var source: Dictionary = report.deposits[good]
			resources.append("%s · %s × %d" % [source.name, Sector.resource_name(good), source.units])
		row.result.text = "\n".join(resources)
		row.button.text = ("Выбрать планету" if report.local else "Курс к системе") if report.known else "Принять сигнал"
		row.button.disabled = not report.available


func _request_survey(index: int) -> void:
	if not is_open() or not _thargoid_page.visible or not _thargoid_pending.is_empty():
		return
	var row := _survey_rows[index]
	if not row.button.is_visible_in_tree() or row.button.disabled:
		return
	var report: Dictionary = row.offer
	thargoid_requested.emit("survey_route" if report.known else "survey_signal", report.site)


static func _thargoid_meter(card: Control) -> ProgressBar:
	var progress := ProgressBar.new()
	progress.custom_minimum_size.y = 7
	progress.show_percentage = false
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_theme_stylebox_override("background", _style(Color("233d47"), Color("233d47"), 3, 0))
	progress.add_theme_stylebox_override("fill", _style(Color("70cfb3"), Color("70cfb3"), 3, 0))
	card.add_child(progress)
	return progress


func _add_thargoid_colony() -> void:
	var card := _card(_thargoid_list, 0)
	card.add_theme_constant_override("separation", 5)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	card.add_child(head)
	var title := _label(head, "", 21, INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var level := _label(head, "", 16, MINT)
	level.autowrap_mode = TextServer.AUTOWRAP_OFF
	var site := _label(card, "", 16, MUTED)
	var stage := _label(card, "", 17, INK)
	var progress := _thargoid_meter(card)
	var demand := _label(card, "", 16, AMBER)
	var reason := _label(card, "", 16, MUTED)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	card.add_child(actions)
	var route := _button(actions, "Курс")
	var deliver := _button(actions, "Передать груз")
	for button: Button in [route, deliver]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		button.add_theme_font_size_override("font_size", 16)
		_touch_buttons.append(button)
	route.pressed.connect(_request_thargoid.bind(_thargoid_rows.size(), "route"))
	deliver.pressed.connect(_request_thargoid.bind(_thargoid_rows.size(), "deliver"))
	_thargoid_rows.append({"panel": card.get_parent(), "title": title, "level": level, "site": site,
		"stage": stage, "progress": progress, "demand": demand, "reason": reason, "actions": actions, "route": route,
		"deliver": deliver, "offer": {}})


func _toggle_thargoids() -> void:
	if not is_open() or not _thargoid_tab.visible:
		return
	_set_thargoids(_frontier_body.visible)
	refresh()


func _toggle_diplomacy() -> void:
	if not is_open() or not _diplomacy_tab.visible:
		return
	_clear_thargoid_prompt()
	_show_diplomacy(not _diplomacy.visible)
	refresh()


func _show_diplomacy(active: bool) -> void:
	_diplomacy.reset()
	_diplomacy.visible = active
	_thargoid_page.visible = not active and not _frontier_body.visible
	_diplomacy_tab.visible = not _frontier_body.visible and _sim.has_method("diplomacy_status")
	_diplomacy_tab.text = "Колонии" if active else "Дипломатия"
	_heading.text = "Дипломатия" if active else ("Развитие колоний" if _thargoid_page.visible else "Освоение рубежей")


func _set_thargoids(active: bool) -> void:
	_clear_thargoid_prompt()
	_news_finger = -1
	_strategy_finger = -1
	_thargoid_scroll.scroll_vertical = 0
	_thargoid_report.scroll_vertical = 0
	_frontier_body.visible = not active
	_show_diplomacy(false)
	_thargoid_tab.text = "К рубежам" if active else "Таргоиды"
	if not active:
		_fit_strategy_height.call_deferred()


func _refresh_thargoids(status: Dictionary, notice: String) -> void:
	_thargoid_name.text = status.name
	_thargoid_focus.text = "Цель · %s" % status.focus
	_thargoid_next.text = "Следующая смена через %s" % _remaining(status.next_in)
	_thargoid_budget.visible = status.has("budget")
	_thargoid_budget.text = "Бюджет закупок · %d кр." % status.get("budget", 0)
	for key: String in _thargoid_metrics:
		_thargoid_metrics[key].text = str(status[key])
	_thargoid_metrics.stations.text = "%d / %d" % [status.stations, status.capacity]
	_thargoid_metrics.trust.text = "%d / 100" % status.trust
	_refresh_survey()
	_thargoid_history.text = "Пока нет событий." if status.history.is_empty() else "\n".join(status.history)
	var colonies: Array = status.colonies
	while _thargoid_rows.size() < colonies.size():
		_add_thargoid_colony()
	for index in range(_thargoid_rows.size()):
		var row := _thargoid_rows[index]
		row.panel.visible = index < colonies.size()
		if not row.panel.visible:
			row.offer = {}
			continue
		var colony: Dictionary = colonies[index]
		var offer := _thargoid_offer(colony)
		if row.offer != offer:
			_touches.clear()
		row.offer = offer
		var built: bool = colony.level > 0
		var rank: String = ["Нет станции", "Форпост", "Верфь", "Город-улей"][colony.level]
		row.title.text = colony.name if built else colony.system_name
		row.level.text = "%s · %d/3" % [rank, colony.level] if built else rank
		row.level.modulate = Color.WHITE if built else MUTED
		row.site.visible = built
		row.site.text = "Население · %d" % colony.population
		if built and not colony.system_name in colony.name:
			row.site.text = "%s · %s" % [colony.system_name, row.site.text]
		# A commissioned outpost waiting for its next project has no
		# construction in progress, even though its progress field is zero.
		row.stage.visible = colony.stage != rank
		row.progress.visible = row.stage.visible and (colony.progress > 0 or colony.stage.begins_with("Строится"))
		row.stage.text = "%s · %d %%" % [colony.stage, colony.progress] if row.progress.visible else colony.stage
		row.progress.value = colony.progress
		row.demand.visible = built and not offer.good.is_empty()
		if row.demand.visible:
			row.demand.text = "%s · %d кр. за ед. · В трюме %d" % [
				Economy.good_name(offer.good), offer.reward, _sim.mining.cargo_amount(offer.good)]
		row.reason.text = colony.reason
		row.reason.visible = built and not row.reason.text.is_empty()
		row.actions.visible = built or offer.can_route or offer.can_deliver
		row.route.text = colony.route_label if not colony.route_label.is_empty() else "Курс"
		row.route.disabled = not offer.can_route
		row.deliver.disabled = not offer.can_deliver
	if not notice.is_empty():
		_clear_thargoid_prompt(notice)
	elif not _thargoid_pending.is_empty() and not _thargoid_valid(_thargoid_pending, status):
		_clear_thargoid_prompt("Условия поставки изменились. Проверьте груз и оплату.")


func _thargoid_offer(colony: Dictionary) -> Dictionary:
	return {"port": colony.port, "docked": _sim.docked, "good": colony.good, "reward": colony.reward,
		"can_route": colony.can_route, "route_label": colony.route_label,
		"can_deliver": colony.can_deliver and _sim.docked == colony.port and _sim.station_services_available()
			and not colony.good.is_empty() and _sim.mining.cargo_amount(colony.good) > 0}


func _thargoid_valid(offer: Dictionary, status: Dictionary) -> bool:
	for colony: Dictionary in status.colonies:
		if colony.port == offer.port:
			return _thargoid_offer(colony) == offer
	return false


func _request_thargoid(index: int, action: String) -> void:
	if not is_open() or not _thargoid_page.visible or not _thargoid_pending.is_empty():
		return
	var row := _thargoid_rows[index]
	if not row.panel.visible or row[action].disabled:
		return
	_touches.clear()
	var offer: Dictionary = row.offer
	var status: Dictionary = _sim.thargoid_status()
	if not _thargoid_valid(offer, status):
		_refresh_thargoids(status, "Данные колонии обновились. Проверьте выбранное действие.")
		return
	if action == "route":
		thargoid_requested.emit(action, offer.port)
		return
	_thargoid_pending = offer
	_thargoid_message.text = "%s · «%s» за %d кр.?" % [row.title.text, Economy.good_name(offer.good), offer.reward]
	_thargoid_confirm.show()
	_thargoid_cancel.show()
	_thargoid_bar.show()


func _confirm_thargoid_delivery() -> void:
	if not is_open() or not _thargoid_page.visible or _thargoid_pending.is_empty():
		return
	var offer := _thargoid_pending
	_clear_thargoid_prompt()
	if not _thargoid_valid(offer, _sim.thargoid_status()):
		refresh("Условия поставки изменились. Проверьте груз и оплату.")
		return
	thargoid_requested.emit("deliver", offer.port)


func _clear_thargoid_prompt(notice := "") -> void:
	_touches.clear()
	_thargoid_finger = -1
	_thargoid_pending = {}
	_thargoid_bar.visible = not notice.is_empty()
	_thargoid_confirm.hide()
	_thargoid_cancel.hide()
	_thargoid_message.text = notice


func _build_project(body: HBoxContainer) -> void:
	var card := _card(body, 458.0)
	_project_card = card.get_parent()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	card.add_child(tabs)
	_project_tab = _tab(tabs, "Экспедиция", Section.EXPEDITION)
	_convoy_tab = _tab(tabs, "Заказы конвоев", Section.CONVOY)
	_search_tab = _tab(tabs, "Поиск", Section.SEARCH)
	_lunar_tab = _tab(tabs, "Иней", Section.LUNAR)
	_project_panel = _column(card, 10)
	_project_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_expedition(_project_panel)
	_build_convoy_orders(card)
	_build_search(card)
	_build_lunar(card)
	_show_section(Section.EXPEDITION)


func _tab(parent: HBoxContainer, caption: String, section: Section) -> Button:
	var button := _button(parent, caption)
	button.custom_minimum_size.y = 48.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.pressed.connect(_show_section.bind(section))
	_touch_buttons.append(button)
	return button


func _show_section(section: Section) -> void:
	_project_tab.set_pressed_no_signal(section == Section.EXPEDITION)
	_convoy_tab.set_pressed_no_signal(section == Section.CONVOY)
	_search_tab.set_pressed_no_signal(section == Section.SEARCH)
	_lunar_tab.set_pressed_no_signal(section == Section.LUNAR)
	_project_panel.visible = section == Section.EXPEDITION
	_convoy_orders.visible = section == Section.CONVOY
	_search_panel.visible = section == Section.SEARCH
	_lunar_panel.visible = section == Section.LUNAR
	_touches.clear()
	if section == Section.LUNAR and is_open():
		_refresh_lunar()


func _build_expedition(card: VBoxContainer) -> void:
	_project_title = _label(card, "", 29, INK)
	_issuer = _label(card, "", 17, MUTED)
	_reward = _label(card, "", 16, MINT)
	var stages := _column(card, 4)
	for caption: String in STAGES:
		_steps.append(_status_row(stages, caption))
	_supplies = _column(card, 3)
	_label(_supplies, "Материалы для оставшихся поставок", 17, MINT)
	for good: String in Economy.LEGACY_GOODS:
		_materials.append(_label(_supplies, "", 17, INK))
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(spacer)
	_reason = _label(card, "", 18, INK)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	card.add_child(actions)
	_project_button = _button(actions, "")
	_project_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_project_button.pressed.connect(_request_project)
	_touch_buttons.append(_project_button)
	_supply_route_button = _button(actions, "К заказчику за грузом")
	_supply_route_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_supply_route_button.pressed.connect(_request_supply_route)
	_touch_buttons.append(_supply_route_button)


func _build_convoy_orders(card: VBoxContainer) -> void:
	_convoy_orders = _column(card, 11)
	_convoy_orders.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_convoy_title = _label(_convoy_orders, "", 27, INK)
	_convoy_info = _label(_convoy_orders, "", 17, MINT)
	_convoy_briefing = _label(_convoy_orders, "", 17, MUTED)
	for index in range(OFFER_LIMIT):
		var row := _column(_convoy_orders, 4)
		var details := _label(row, "", 16, MUTED)
		var take := _button(row, "")
		take.pressed.connect(_take_convoy.bind(index))
		_touch_buttons.append(take)
		_offer_rows.append({"row": row, "details": details, "button": take})
	_convoy_route = _button(_convoy_orders, "")
	_convoy_route.pressed.connect(_route_convoy)
	_touch_buttons.append(_convoy_route)


func _build_search(card: VBoxContainer) -> void:
	_search_panel = _column(card, 9)
	_search_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_search_title = _label(_search_panel, "", 27, INK)
	_search_detail = _label(_search_panel, "", 18, INK)
	_search_target = _label(_search_panel, "", 17, MINT)
	_search_terms = _label(_search_panel, "", 17, MUTED)
	_search_deadline = _label(_search_panel, "", 17, AMBER)
	_search_passenger = _label(_search_panel, "", 16, MUTED)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_search_panel.add_child(spacer)
	_search_action = _button(_search_panel, "")
	_search_action.pressed.connect(_request_search.bind("primary", _search_action))
	_search_pickup = _button(_search_panel, "Принять на борт")
	_search_pickup.pressed.connect(_request_search.bind("pickup", _search_pickup))
	_search_route = _button(_search_panel, "Проложить курс")
	_search_route.pressed.connect(_request_search.bind("follow", _search_route))
	_touch_buttons.append_array([_search_action, _search_pickup, _search_route])


func _refresh_search() -> void:
	var status: Dictionary = _sim.search_status()
	_search_title.text = str(status.title) if status.stage != "locked" else "Поисковые объявления"
	_search_detail.text = str(status.detail)
	var site := int(status.route_site)
	_search_target.visible = site >= 0
	if site >= 0:
		_search_target.text = "%s · %s" % [Sector.system(Sector.system_of_site(site)).name, _sim.target_name(site)]
	_search_terms.visible = status.stage in ["offer", "clue", "inspect", "report", "complete"]
	_search_terms.text = "Выплачено %d кр." % int(status.paid) if int(status.paid) > 0 else "За сведения %d кр. · За возвращение +%d кр." % [int(status.reward), int(status.bonus)]
	_search_deadline.visible = status.stage in ["clue", "inspect", "report"]
	if _search_deadline.visible:
		_search_deadline.text = "Сдать до %s" % _sim.calendar_stamp(float(status.deadline))
	_search_passenger.visible = status.aboard or status.show_pickup
	if status.aboard:
		_search_passenger.text = "%s на борту · занято одно место в каюте" % str(status.subject)
	elif status.show_pickup:
		_search_passenger.text = "В каюте есть место для инженера." if status.can_pickup else "Все места в каюте заняты. Можно передать сведения диспетчеру."
	_search_action.visible = not str(status.action).is_empty()
	_search_action.disabled = not status.can_act
	_search_action.text = str(status.caption)
	_search_pickup.visible = status.show_pickup
	_search_pickup.disabled = not status.can_pickup
	_search_route.visible = site >= 0
	_search_route.disabled = not status.can_follow


func _build_lunar(card: VBoxContainer) -> void:
	_lunar_panel = _column(card, 9)
	_lunar_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lunar_title = _label(_lunar_panel, "", 27, INK)
	_lunar_place = _label(_lunar_panel, "", 17, MUTED)
	_lunar_terms = _label(_lunar_panel, "", 17, MINT)
	_lunar_progress = _label(_lunar_panel, "", 17, INK)
	var batches := _column(_lunar_panel, 6)
	for index in range(2):
		_lunar_batches.append(_status_row(batches, "Поставка %d" % (index + 1)))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lunar_panel.add_child(spacer)
	_lunar_reason = _label(_lunar_panel, "", 18, MUTED)
	_lunar_button(_lunar_panel, "accept", "Принять заказ")
	_lunar_button(_lunar_panel, "deliver", "Разгрузить")
	_lunar_button(_lunar_panel, "dock", "К станции")
	var routes := HBoxContainer.new()
	routes.add_theme_constant_override("separation", 8)
	_lunar_panel.add_child(routes)
	_lunar_button(routes, "follow", "К стройплощадке")
	_lunar_button(routes, "sponsor", "К Тихому порту")


func _lunar_button(parent: Control, action: String, caption: String) -> void:
	var button := _button(parent, caption)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(_request_lunar.bind(action, button))
	_lunar_buttons[action] = button
	_touch_buttons.append(button)


func _refresh_lunar() -> void:
	var status: Dictionary = _sim.lunar_status()
	var phase := str(status.phase)
	var building := phase == "build"
	var active := phase == "active"
	var has_batches := phase == "offer" or building
	_lunar_title.text = "Станция «%s»" % status.station
	_lunar_place.text = "Система «%s»" % status.system_name
	if building and float(status.distance) >= 0.0:
		_lunar_place.text += " · до стройплощадки %d м" % roundi(float(status.distance))
	_lunar_terms.visible = phase != "locked"
	_lunar_terms.text = "Фракция · %s" % status.owner_name if active else "%s · За ввод станции %d кр." % [status.owner_name, status.reward]
	_lunar_progress.visible = has_batches
	_lunar_progress.text = "Поставки %d из %d · в трюме / нужно" % [status.lot, status.total]
	if active:
		var front: Dictionary = _sim.factions.system_state(int(status.system))
		var remaining := float(front.next_event_at) - float(_sim.orbit_time)
		_lunar_progress.visible = remaining > 0.0
		_lunar_progress.text = "До следующего события фракций · %s" % _remaining(remaining)
	_lunar_reason.text = str(status.reason)
	for index in range(_lunar_batches.size()):
		var row := _lunar_batches[index]
		row.panel.visible = has_batches
		if not has_batches:
			continue
		var batch: Dictionary = status.batches[index]
		var delivered: bool = index < int(status.lot)
		var current: bool = building and index == int(status.lot)
		var goods := PackedStringArray()
		for good: String in batch:
			var name := Economy.good_name(good)
			var quantity := int(batch[good])
			var owned: int = _sim.mining.cargo_amount(good)
			goods.append("%s ×%d" % [name, quantity] if delivered else "%s %d/%d" % [name, owned, quantity])
		row.name.text = "Поставка %d\n%s" % [index + 1, " · ".join(goods)]
		row.state.text = "Сдана" if delivered else ("Груз собран" if status.missing.is_empty() else "Текущая") if current else ""
		row.state.modulate = MINT if delivered or (current and status.missing.is_empty()) else AMBER
	_lunar_buttons.accept.visible = phase == "offer"
	_lunar_buttons.accept.disabled = not status.can_accept
	_lunar_buttons.deliver.visible = building
	_lunar_buttons.deliver.disabled = not status.can_deliver
	_lunar_buttons.follow.visible = status.can_follow
	_lunar_buttons.sponsor.visible = status.can_sponsor
	_lunar_buttons.dock.visible = status.can_dock


func _build_fronts(body: HBoxContainer) -> void:
	var card := _card(body, 414.0)
	_fronts_card = card.get_parent()
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	card.add_child(tabs)
	_fronts_tab = _button(tabs, "Контроль систем")
	_strategy_tab = _button(tabs, "Фракции")
	for button: Button in [_fronts_tab, _strategy_tab]:
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_touch_buttons.append(button)
	_fronts_tab.pressed.connect(_show_strategy.bind(false))
	_strategy_tab.pressed.connect(_show_strategy.bind(true))
	_fronts_content = _column(card, 10)
	_fronts_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var systems := _column(_fronts_content, 3)
	var displayed_systems := range(Sector.AUTHORED_SYSTEM_COUNT)
	displayed_systems.append(Sector.LUNAR_OUTPOST_SYSTEM)
	for id: int in displayed_systems:
		var row := _status_row(systems, str(Sector.system(id).name))
		row["system"] = id
		_systems.append(row)
	var divider := HSeparator.new()
	_fronts_content.add_child(divider)
	_convoy_panel = _column(_fronts_content, 3)
	_label(_convoy_panel, "Конвои фракций", 23, INK)
	for index in range(Factions.FRONTIER_SYSTEMS.size() * Factions.FACTIONS.size()):
		_convoys.append(_label(_convoy_panel, "", 16, INK))
	_label(_fronts_content, "События фракций", 23, INK)
	_news_scroll = ScrollContainer.new()
	_news_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_news_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fronts_content.add_child(_news_scroll)
	var events := _column(_news_scroll, 8)
	events.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for index in range(NEWS_LIMIT):
		_news.append(_label(events, "", 16, MUTED))
	_build_strategy(card)
	_show_strategy(false)


func _build_strategy(card: VBoxContainer) -> void:
	_strategy_scroll = ScrollContainer.new()
	_strategy_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_strategy_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_child(_strategy_scroll)
	var content := _column(_strategy_scroll, 10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_strategy_empty = _label(content, "Сведения о фракциях пока недоступны.", 17, MUTED)
	for index in range(Factions.FACTIONS.size()):
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _style(Color("142733"), Color("355360"), 8, 10))
		content.add_child(panel)
		var row := _column(panel, 5)
		var name := _label(row, "", 20, INK)
		var budget := _label(row, "", 17, MINT)
		var policy := _label(row, "", 17, INK)
		var outcome := _label(row, "", 16, MUTED)
		var goal := _label(row, "", 17, INK)
		var supplies := _label(row, "", 16, MUTED)
		var supplier := _label(row, "", 16, MUTED)
		var schedule := _label(row, "", 16, AMBER)
		var station := _label(row, "", 17, MINT)
		var route := _button(row, "К станции")
		route.custom_minimum_size.y = 48.0
		route.pressed.connect(_request_strategy_route.bind(index))
		_touch_buttons.append(route)
		_strategy_rows.append({"panel": panel, "name": name, "budget": budget, "goal": goal,
			"policy": policy, "outcome": outcome, "supplier": supplier,
			"supplies": supplies, "schedule": schedule, "station": station, "route": route, "faction": -1})


func _show_strategy(showing: bool) -> void:
	_fronts_tab.set_pressed_no_signal(not showing)
	_strategy_tab.set_pressed_no_signal(showing)
	_fronts_content.visible = not showing
	_strategy_scroll.visible = showing
	_fronts_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN if showing else Control.SIZE_FILL
	_fronts_card.custom_minimum_size.y = 0.0
	if showing:
		_fit_strategy_height()
	_touches.clear()
	_news_finger = -1
	_strategy_finger = -1
	if showing and is_open():
		_refresh_strategy()


func _fit_strategy_height() -> void:
	if not is_instance_valid(_strategy_scroll) or not _strategy_scroll.visible:
		return
	var bottom := float(_insets.get_theme_constant("margin_bottom"))
	var available := get_viewport().get_visible_rect().end.y - bottom - _fronts_card.global_position.y
	_fronts_card.custom_minimum_size.y = maxf(0.0, floorf(available))


func _refresh_strategy() -> void:
	var rows: Array = _sim.faction_strategy_status()
	_strategy_empty.visible = rows.is_empty()
	for index in range(_strategy_rows.size()):
		var row := _strategy_rows[index]
		row.panel.visible = index < rows.size()
		if not row.panel.visible:
			continue
		var status: Dictionary = rows[index]
		row.faction = int(status.id)
		row.name.text = str(status.name)
		row.budget.text = "Бюджет освоения · %d кр." % int(status.credits)
		row.policy.text = str(status.get("policy_label", ""))
		row.outcome.text = str(status.get("policy_result", ""))
		row.policy.visible = not row.policy.text.is_empty()
		row.outcome.visible = not row.outcome.text.is_empty()
		var goal := int(status.goal_system)
		var place := "цель пока не выбрана"
		if Sector.is_system_id(goal):
			place = "«%s»" % Sector.system(goal).name if _sim.system_known(goal) else "неизвестная система"
		row.goal.text = str(status.stage_label) if status.stage == "complete" else "%s · %s" % [str(status.stage_label), place]
		if str(status.stage) == "scouting":
			row.goal.text += " · %d/%d" % [int(status.scout_progress), int(status.scout_total)]
		var shipment: Dictionary = status.shipment
		row.supplies.text = "Груз в пути · %s" % _strategy_goods(shipment.goods) if not shipment.is_empty() else _strategy_supplies(status)
		row.supplies.visible = status.stage != "complete"
		row.supplier.text = _supplier_caption(status)
		row.supplier.visible = not row.supplier.text.is_empty()
		var next := float(status.next_at)
		row.schedule.visible = next > float(_sim.orbit_time)
		if row.schedule.visible:
			var caption := "Прибытие" if str(status.stage) == "transit" else "Следующий этап"
			row.schedule.text = "%s через %s · %s" % [caption, _remaining(float(status.eta)), _sim.calendar_stamp(next)]
		var completed: Array = status.completed_ports
		row.station.text = "Станций пока не введено"
		if not completed.is_empty():
			var station := int(completed.back())
			var system := Sector.system_of_site(station)
			row.station.text = "Введена · «%s»" % _sim.target_name(station) if _sim.system_known(system) else "Введена станция · система ещё не изучена"
			if completed.size() > 1:
				row.station.text += " · Всего %d" % completed.size()
		row.route.visible = _can_strategy_route(status)
		row.route.disabled = not row.route.visible


func _supplier_caption(status: Dictionary) -> String:
	var shipment: Dictionary = status.shipment
	var source := int(shipment.get("source_port", -1))
	if Sector.is_site_id(source) and Sector.is_port(source) and _sim.system_known(Sector.system_of_site(source)):
		var label := "Резервная закупка" if shipment.get("reserve", false) else "Поставка"
		return "%s · «%s» · %d кр., из них за рейс %d" % [
			label, _sim.target_name(source), int(shipment.cost), int(shipment.freight_fee)]
	if status.get("reserve_trips", 0) > 0:
		return "Резервные закупки · %d на сумму %d кр." % [int(status.reserve_trips), int(status.reserve_spent)]
	return ""


static func _strategy_goods(goods: Dictionary) -> String:
	var entries := PackedStringArray()
	var ordered := goods.keys()
	ordered.sort()
	for good: String in ordered:
		entries.append("%s ×%d" % [Economy.good_name(good), int(goods[good])])
	return " · ".join(entries)


static func _strategy_supplies(status: Dictionary) -> String:
	var required: Dictionary = status.requirements
	if required.is_empty():
		return "Снабжение · новая поставка не назначена"
	var delivered: Dictionary = status.delivered
	var entries := PackedStringArray()
	var ordered := required.keys()
	ordered.sort()
	for good: String in ordered:
		entries.append("%s %d/%d" % [Economy.good_name(good), int(delivered.get(good, 0)), int(required[good])])
	return "Снабжение · %s" % " · ".join(entries)


func _can_strategy_route(status: Dictionary) -> bool:
	var port := int(status.get("route_port", -1))
	return bool(status.get("can_route", false)) and Sector.is_site_id(port) and Sector.is_port(port) \
		and _sim.system_known(Sector.system_of_site(port)) and _sim.station_operational(port)


func _request_strategy_route(index: int) -> void:
	if not is_open() or not _strategy_scroll.visible or index < 0 or index >= _strategy_rows.size():
		return
	var row := _strategy_rows[index]
	if not row.route.is_visible_in_tree() or row.route.disabled:
		return
	for status: Dictionary in _sim.faction_strategy_status():
		if int(status.id) == int(row.faction) and _can_strategy_route(status):
			_touches.clear()
			strategy_route_requested.emit(int(status.id))
			return


func _refresh_project(status: Dictionary) -> void:
	var phase: int = status.phase
	var system: int = status.system
	var sponsor: int = status.sponsor
	var sponsor_port: int = status.sponsor_port
	var known: bool = system >= 0 and _sim.system_known(system)
	var series_done: bool = status.series_done
	_project_title.text = "Экспедиция в систему «%s»" % Sector.system(system).name if known else "Пограничная экспедиция"
	if series_done:
		_project_title.text = "Станции введены в строй"
	_issuer.visible = not series_done
	_issuer.text = "Экспедицию финансирует фракция порта, где вы примете заказ."
	if sponsor >= 0 and sponsor_port >= 0:
		_issuer.text = "%s · «%s»" % [Factions.faction_name(sponsor), _sim.target_name(sponsor_port)]
	elif status.can_act and _sim.docked >= 0:
		_issuer.text = "%s · «%s»" % [_sim.system_faction_name(_sim.system_id), _sim.target_name(_sim.docked)]
	_reward.visible = not series_done
	_reward.text = "За ввод станции %d кр." % status.build_reward
	if phase < 3:
		_reward.text = "За отчёт %d кр. · За ввод станции %d кр." % [status.survey_reward, status.build_reward]
	for index in range(_steps.size()):
		var row := _steps[index]
		var caption: String = STAGES[index]
		if index == 1 and phase >= 1:
			caption += " · %d из %d" % [status.scan_index, status.scan_total]
		elif index == 3 and phase >= 3:
			caption += " · %d из %d" % [status.build_index, status.build_total]
		row.name.text = caption
		var active := not series_done and phase == index
		row.state.text = "В работе" if active else ("Готово" if series_done or phase > index else "")
		if active and index == 0:
			row.state.text = "Доступно" if status.can_act else "В порту"
		row.name.modulate = Color.WHITE if active else MUTED
		row.state.modulate = MINT if active else MUTED
	var needs: Dictionary = status.needs
	var totals: Dictionary = status.remaining_needs
	_supplies.visible = not totals.is_empty()
	for index in range(_materials.size()):
		var good: String = Economy.LEGACY_GOODS[index]
		var line := _materials[index]
		var quantity := int(totals.get(good, 0))
		line.visible = quantity > 0
		if not line.visible:
			continue
		var owned: int = _sim.mining.cargo_amount(good)
		line.text = "%s · %d из %d ед." % [Economy.good_name(good), owned, quantity]
		var next := int(needs.get(good, 0))
		if next < quantity:
			line.text += " · в текущую партию %d" % next if next > 0 else " · в следующую партию"
		line.modulate = MINT if owned >= quantity else AMBER
	_reason.text = str(status.reason)
	if status.has_point and not status.can_act:
		var distance := float(status.distance)
		var distance_text := ("%.1f км" % (distance / 1000.0)).replace(".", ",") if distance >= 1000.0 else "%d м" % roundi(distance)
		_reason.text += "\n«%s» · %s" % [_sim.target_name(status.site), distance_text]
	_project_button.visible = not series_done
	var route_system := int(status.route_system)
	var route_port := int(status.route_port)
	var can_plan_jump: bool = route_system >= 0 and route_system != _sim.system_id
	var can_plan_docking: bool = phase == 2 and route_port >= 0 and _sim.docked != route_port
	_project_button.text = str(status.caption)
	if not status.can_act:
		if status.can_follow:
			_project_button.text = "К точке экспедиции"
		elif can_plan_jump:
			_project_button.text = "Проложить прыжок"
		elif can_plan_docking:
			_project_button.text = "К порту заказчика"
	_project_button.disabled = _sim.jump_seconds_left > 0.0 or not (
		status.can_act or status.can_follow or can_plan_jump or can_plan_docking
	)
	_supply_route_button.visible = status.can_route_supply
	_supply_route_button.tooltip_text = "Маршрут за грузом в порт «%s»" % _sim.target_name(sponsor_port) if status.can_route_supply else ""


func _refresh_convoy_orders() -> void:
	var mission: Dictionary = _sim.convoy_status()
	var active: bool = mission.active
	var finished: bool = mission.phase in ["succeeded", "failed"]
	_convoy_offers = _sim.convoy_offers() if not active and _sim.docked >= 0 else []
	_convoy_title.text = "Заказы фракций"
	_convoy_info.visible = active or finished
	_convoy_info.text = ""
	_convoy_info.add_theme_color_override("font_color", ALERT if mission.phase == "failed" else MINT)
	_convoy_route.visible = active and mission.phase != "escorted"
	if active:
		_convoy_title.text = "%s · %s" % [_convoy_kind(mission.kind), mission.name]
		_convoy_info.text = "%s · %d кр. · Осталось %s" % [
			Sector.system(mission.system).name, mission.reward, _remaining(mission.remaining),
		]
		_convoy_briefing.text = str(mission.reason)
		if mission.local:
			_convoy_route.text = "Отключить помощь" if _sim.convoy_course else "К цели заказа"
		else:
			_convoy_route.text = "Проложить прыжок"
		_convoy_route.disabled = not mission.can_route
	else:
		if finished:
			_convoy_info.text = str(mission.reason)
		if _sim.docked < 0:
			_convoy_briefing.text = "Заказ фракции можно принять в действующем порту."
		elif _convoy_offers.is_empty():
			_convoy_briefing.text = "В этом порту пока нет заказов. Фракции выдают их, когда конвои везут снабжение к рубежу."
		else:
			var sponsor: Dictionary = _convoy_offers[0]
			_convoy_briefing.text = "%s · «%s»" % [Factions.faction_name(sponsor.faction), _sim.target_name(sponsor.port)]
	for index in range(_offer_rows.size()):
		var row := _offer_rows[index]
		row.row.visible = index < _convoy_offers.size()
		if not row.row.visible:
			continue
		var offer: Dictionary = _convoy_offers[index]
		row.details.text = "%s · «%s» · До прибытия %s" % [
			offer.name, Sector.system(offer.system).name, _remaining(float(offer.deadline) - _sim.orbit_time),
		]
		row.button.text = "Взять · %s · %d кр." % [_convoy_kind(offer.kind), offer.reward]


static func _convoy_kind(kind: String) -> String:
	return "Сопровождение" if kind == "escort" else "Перехват"


static func _remaining(time: float) -> String:
	var seconds := maxi(0, ceili(time))
	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]


func _refresh_fronts(status: Dictionary) -> void:
	var convoy_count := 0
	for row: Dictionary in _systems:
		var id := int(row.system)
		row.panel.visible = _sim.system_known(id)
		if id == Sector.LUNAR_OUTPOST_SYSTEM:
			row.panel.visible = row.panel.visible and _sim.station_operational(Sector.LUNAR_OUTPOST_PORT)
		if not row.panel.visible:
			continue
		var front: Dictionary = _sim.factions.system_state(id)
		if int(front.owner) < 0:
			row.state.text = "Строительство" if status.system == id and status.phase == 3 else "Разведка"
			row.state.modulate = MUTED
		else:
			row.state.text = _sim.system_faction_name(id)
			row.state.modulate = MINT
			if front.stage == "war":
				row.state.text += " · Оспаривается (%d%%)" % int(front.pressure)
				row.state.modulate = AMBER
		for convoy: Dictionary in front.get("convoys", []):
			_sync_convoy(_convoys[convoy_count], id, convoy)
			convoy_count += 1
	_convoy_panel.visible = convoy_count > 0
	for index in range(_convoys.size()):
		_convoys[index].visible = index < convoy_count
	var news: Array = _sim.factions.news()
	for index in range(_news.size()):
		var item := _news[index]
		item.visible = index < news.size() or index == 0
		if item.visible:
			item.text = str(news[index]) if index < news.size() else "Сводок пока нет."


func _sync_convoy(line: Label, system: int, convoy: Dictionary) -> void:
	var seconds := maxi(0, ceili(float(convoy.due_at) - _sim.orbit_time))
	var state := "В пути · %d с" % seconds
	var tint := INK
	match convoy.stage:
		"delivered":
			state = "Доставлен"
			tint = MINT
		"intercepted":
			state = "Перехвачен"
			tint = ALERT
	line.text = "%s · %s · %s ×%d · %s" % [
		Sector.system(system).name, Factions.faction_name(convoy.faction), convoy.shipment, convoy.units, state,
	]
	line.add_theme_color_override("font_color", tint)


func _request_project() -> void:
	if is_open() and _project_button.is_visible_in_tree() and not _project_button.disabled:
		_touches.clear()
		project_requested.emit()


func _request_supply_route() -> void:
	if is_open() and _supply_route_button.is_visible_in_tree() and not _supply_route_button.disabled:
		_touches.clear()
		supply_route_requested.emit()


func _take_convoy(index: int) -> void:
	if not is_open() or not _convoy_orders.visible or index >= _convoy_offers.size():
		return
	var offer: Dictionary = _convoy_offers[index]
	_touches.clear()
	convoy_requested.emit(offer.system, offer.id)


func _route_convoy() -> void:
	if is_open() and _convoy_route.is_visible_in_tree() and not _convoy_route.disabled:
		_touches.clear()
		convoy_requested.emit(-1, "")


func _request_search(action: String, button: Button) -> void:
	if not is_open() or not button.is_visible_in_tree() or button.disabled:
		return
	_touches.clear()
	search_requested.emit(str(_sim.search_status().action) if action == "primary" else action)


func _request_lunar(action: String, button: Button) -> void:
	if is_open() and button.is_visible_in_tree() and not button.disabled:
		_touches.clear()
		lunar_requested.emit(action)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventScreenTouch:
		var button: Button = _touches.get(event.index)
		_touches.erase(event.index)
		if event.index == _news_finger:
			_news_finger = -1
		if event.index == _strategy_finger:
			_strategy_finger = -1
		if event.index == _thargoid_finger:
			_thargoid_finger = -1
		if not event.canceled:
			if event.pressed:
				if _thargoid_page.visible or _diplomacy.visible:
					if _thargoid_finger >= 0:
						get_viewport().set_input_as_handled()
						return
					_thargoid_finger = event.index
					_thargoid_origin = event.position
					_thargoid_drag_area = null
					var panes: Array = _diplomacy.panes if _diplomacy.visible else [_thargoid_report, _thargoid_scroll]
					for pane: ScrollContainer in panes:
						if pane.get_global_rect().has_point(event.position):
							_thargoid_drag_area = pane
							_thargoid_offset = pane.scroll_vertical
							break
				var hit := _button_at(event.position)
				if hit != null and hit not in _touches.values():
					_touches[event.index] = hit
				elif _news_finger < 0 and _news_scroll.is_visible_in_tree() and _news_scroll.get_v_scroll_bar().visible and _news_scroll.get_global_rect().has_point(event.position):
					_news_finger = event.index
				elif _strategy_finger < 0 and _strategy_scroll.is_visible_in_tree() and _strategy_scroll.get_v_scroll_bar().visible and _strategy_scroll.get_global_rect().has_point(event.position):
					_strategy_finger = event.index
			elif button != null and _button_at(event.position) == button:
				button.pressed.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _thargoid_finger:
			if _thargoid_origin.distance_to(event.position) >= 8.0:
				_touches.erase(event.index)
				if _thargoid_drag_area != null:
					_thargoid_drag_area.scroll_vertical = _thargoid_offset + roundi(_thargoid_origin.y - event.position.y)
		elif event.index == _news_finger:
			_news_scroll.scroll_vertical -= roundi(event.relative.y)
		elif event.index == _strategy_finger:
			_strategy_scroll.scroll_vertical -= roundi(event.relative.y)
		else:
			var held: Button = _touches.get(event.index)
			if held != null and not held.get_global_rect().has_point(event.position):
				_touches.erase(event.index)
		get_viewport().set_input_as_handled()


func _button_at(point: Vector2) -> Button:
	for button: Button in _touch_buttons:
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point) \
				and (not _thargoid_report.is_ancestor_of(button) or _thargoid_report.get_global_rect().has_point(point)) \
				and (not _thargoid_scroll.is_ancestor_of(button) or _thargoid_scroll.get_global_rect().has_point(point)) \
				and (not _strategy_scroll.is_ancestor_of(button) or _strategy_scroll.get_global_rect().has_point(point)) \
				and (not _diplomacy.visible or _diplomacy.contains_button_at(button, point)):
			return button
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_touches.clear()
		if is_instance_valid(_thargoid_bar):
			_clear_thargoid_prompt()
		if is_instance_valid(_diplomacy):
			_diplomacy.clear_prompt()
		_news_finger = -1
		_strategy_finger = -1


func _update_insets() -> void:
	var viewport_width := get_viewport().get_visible_rect().size.x
	var insets := Vector4(12, 10, 12, 10) if viewport_width < 1000 else Vector4(24, 20, 24, 20)
	if OS.has_feature("android"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe_area := DisplayServer.get_display_safe_area()
		if window.x > 0.0 and window.y > 0.0 and safe_area.has_area():
			var scale := get_viewport().get_visible_rect().size / window
			insets.x += maxf(0.0, safe_area.position.x * scale.x)
			insets.y += maxf(0.0, safe_area.position.y * scale.y)
			insets.z += maxf(0.0, (window.x - safe_area.end.x) * scale.x)
			insets.w += maxf(0.0, (window.y - safe_area.end.y) * scale.y)
	_insets.add_theme_constant_override("margin_left", ceili(insets.x))
	_insets.add_theme_constant_override("margin_top", ceili(insets.y))
	_insets.add_theme_constant_override("margin_right", ceili(insets.z))
	_insets.add_theme_constant_override("margin_bottom", ceili(insets.w))
	var compact := viewport_width - insets.x - insets.z < 960.0
	_heading.add_theme_font_size_override("font_size", 24 if compact else 33)
	_location.add_theme_font_size_override("font_size", 16 if compact else 19)
	_project_card.custom_minimum_size.x = 416.0 if compact else 458.0
	_fronts_card.custom_minimum_size.x = 326.0 if compact else 414.0
	_convoy_tab.text = "Конвои" if compact else "Заказы конвоев"
	for tab: Button in [_project_tab, _convoy_tab, _search_tab, _lunar_tab, _fronts_tab, _strategy_tab]:
		tab.add_theme_font_size_override("font_size", 16 if compact else 18)
	_fit_strategy_height.call_deferred()


static func _card(parent: Control, width: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style(Color("101f2a"), BORDER, 14, 19))
	parent.add_child(panel)
	return _column(panel, 10)


static func _column(parent: Control, gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	parent.add_child(column)
	return column


static func _status_row(parent: Control, caption: String) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = 39.0
	panel.add_theme_stylebox_override("panel", _style(Color("142733"), Color("253f4c"), 7, 8))
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var name := _label(row, caption, 18, INK)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state := _label(row, "", 16, INK)
	state.autowrap_mode = TextServer.AUTOWRAP_OFF
	return {"panel": panel, "name": name, "state": state}


static func _label(parent: Control, caption: String, points: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


static func _button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 52.0
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_stylebox_override("normal", _style(Color("173b41"), Color("457783"), 8, 12))
	button.add_theme_stylebox_override("hover", _style(Color("205459"), MINT, 8, 12))
	button.add_theme_stylebox_override("pressed", _style(Color("14313a"), MINT, 8, 12))
	button.add_theme_stylebox_override("disabled", _style(Color("15242e"), BORDER, 8, 12))
	var focus := _style(Color.TRANSPARENT, MINT, 8, 0)
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button


static func _style(fill: Color, border: Color, radius: int, padding: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding * 0.7
	box.content_margin_bottom = padding * 0.7
	return box
