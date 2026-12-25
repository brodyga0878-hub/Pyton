extends CanvasLayer

signal destination_selected(site_id: int)
signal orbit_requested(focus_id: int)
signal gravity_model_requested(local: bool, historical: bool)
signal rendezvous_requested(site_id: int, gap: int)
signal rendezvous_finish_requested()
signal survey_requested(site: int)
signal frame_selected(selection: int)
signal frame_rotation_selected(selection: int)
signal dismissed()

const Sector := preload("res://scripts/sector_catalog.gd")
const Solar := preload("res://scripts/solar_system.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Thargoids := preload("res://scripts/thargoid_civilization.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Expedition := preload("res://scripts/expedition.gd")
const Freight := preload("res://scripts/npc_freight.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Patrol := preload("res://scripts/patrol_encounter.gd")
const Rendezvous := preload("res://scripts/rendezvous_navigation.gd")
const TEXT := Color("e8f4fa")
const MUTED := Color("a5bac7")
const MINT := Color("9debd7")
const INTERCEPT := Color("ffb18e")
const THARGOID := Color("b8ed84")
const TRAJECTORY := Color("dec1ff")
const RENDEZVOUS := Color("9bd9ff")
const BORDER := Color("365561")
const SOLAR_SCROLL_THRESHOLD := 8.0
const ORBIT_METRICS := [
	["radius", "Текущий радиус"],
	["relative_speed", "Относительная скорость"],
	["radial_speed", "Радиальная скорость"],
	["circular_speed", "Круговая скорость"],
	["periapsis", "Перицентр"],
	["apoapsis", "Апоцентр"],
	["eccentricity", "Эксцентриситет"],
	["period", "Период"],
]
const RENDEZVOUS_METRICS := [
	["eta", "Оценка времени встречи"],
	["distance", "До текущей точки (3D)"],
	["relative_speed", "Относительная скорость"],
	["shift", "Смещение точки"],
]
const SURVEY_METRICS := [
	["radius", "Радиус модели"],
	["diameter", "Диаметр модели"],
	["physical_type", "Тип объекта"],
	["mass_kg", "Гравитационная масса модели"],
	["temperature_k", "Оценка температуры"],
	["gravity", "Притяжение на радиусе"],
	["gravity_parameter", "Параметр тяготения μ"],
	["ground_reference", "На поверхности"],
	["associated_ports", "Действующие порты"],
	["orbit_reference", "Центр орбиты"],
	["period", "Период обращения"],
	["semimajor", "Большая полуось"],
	["eccentricity", "Эксцентриситет"],
	["astronomy_epoch", "Эпоха элементов"],
	["periapsis", "Перицентр"],
	["apoapsis", "Апоцентр"],
	["spin_period", "Период вращения"],
	["spin", "Угловая скорость"],
	["surface", "Посадка и стыковка"],
	["contact", "Касание грунта"],
	["atmosphere_height", "Атмосферный слой"],
	["atmosphere_density", "Относительная плотность"],
	["scoop", "Сбор водорода"],
	["resource", "Запас сырья"],
]

var _sheet: Control
var _insets: MarginContainer
var _chart: SectorChart
var _title: Label
var _here: Label
var _convoy_order: VBoxContainer
var _convoy_name: Label
var _convoy_info: Label
var _detail_title: Label
var _haven_warning: Label
var _detail: Label
var _view_button: Button
var _vicinity_button: Button
var _trajectory_button: Button
var _rendezvous_button: Button
var _survey_button: Button
var _navigation_panel: VBoxContainer
var _trajectory_panel: VBoxContainer
var _trajectory_scroll: ScrollContainer
var _rendezvous_panel: VBoxContainer
var _survey_panel: VBoxContainer
var _survey_target: Label
var _survey_state: Label
var _survey_approach: Label
var _survey_scroll: ScrollContainer
var _survey_scale: Label
var _survey_identity: Label
var _survey_note: Label
var _survey_values: Dictionary[String, Label] = {}
var _survey_captions: Dictionary[String, Label] = {}
var _survey_status: Dictionary = {}
var _scan_button: Button
var _rendezvous_gap_buttons: Dictionary[int, Button] = {}
var _rendezvous_target: Label
var _rendezvous_stage: Label
var _rendezvous_values: Dictionary[String, Label] = {}
var _rendezvous_hint: Label
var _rendezvous_finish: Button
var _rendezvous_action: Button
var _focus_buttons: Dictionary[int, Button] = {}
var _focus_choices: HBoxContainer
var _companion_focus_choices: HBoxContainer
var _orbit_state: Label
var _orbit_reference: Label
var _frame_label: Label
var _frame_button: Button
var _frame_rotation_button: Button
var _orbit_values: Dictionary[String, Label] = {}
var _orbit_window: Label
var _forecast_summary: Label
var _forecast_horizon_button: Button
var _gravity_model_button: Button
var _forecast_horizon := 180.0
var _orbit_note: Label
var _orbit_button: Button
var _close_button: Button
var _select_button: Button
var _site_list: VBoxContainer
var _solar_targets: VBoxContainer
var _solar_search: LineEdit
var _solar_clear: Button
var _ports_filter: Button
var _ports_only := false
var _search_terms: Dictionary[int, PackedStringArray] = {}
var _port_parents: Dictionary[int, int] = {}
var _solar_scroll: ScrollContainer
var _solar_site_list: VBoxContainer
var _solar_empty: Label
var _solar_matches: Array[int] = []
var _site_buttons: Dictionary[int, Button] = {}
var _listed_targets: Array = []
var _compact_home_ports := false
var _touches: Dictionary[int, Button] = {}
var _touch_sites: Dictionary[int, int] = {}
var _scroll_touch := -1
var _solar_search_touch := -1
var _solar_scroll_origin := 0.0
var _solar_scroll_start := 0
var _solar_scroll_dragged := false
var _flight: RefCounted
var _candidate := -1
var _star_focus := -1
var _gas_moon := -1
var _orbit_focus := -1
var _frame_focus := -1
var _forecast_cache: Dictionary[int, Dictionary] = {}
var _rendezvous_status: Dictionary = {}
var _rendezvous_gap := 150


func build() -> void:
	if is_instance_valid(_sheet):
		return
	layer = 9
	_sheet = Control.new()
	add_child(_sheet)
	_sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("07121b")
	_sheet.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_insets = MarginContainer.new()
	_sheet.add_child(_insets)
	_insets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	_insets.add_child(content)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	content.add_child(header)
	_title = _label(header, "Карта сектора", 32, TEXT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_here = _label(header, "", 17, MUTED)
	_here.clip_text = true
	_here.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_here.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_vicinity_button = _button(header, "Вблизи", 44)
	_vicinity_button.hide()
	_vicinity_button.pressed.connect(func() -> void: _refresh_vicinity(_chart.zoom_host < 0))
	_view_button = _button(header, "Сбоку", 44)
	_view_button.custom_minimum_size.x = 106
	_view_button.pressed.connect(_toggle_projection)
	_trajectory_button = _button(header, "Траектория", 44)
	_trajectory_button.custom_minimum_size.x = 138
	_trajectory_button.toggle_mode = true
	_trajectory_button.add_theme_stylebox_override("pressed", _panel_style(Color("35294b"), TRAJECTORY, 8, 9))
	_trajectory_button.pressed.connect(_toggle_trajectory)
	_rendezvous_button = _button(header, "Сближение", 44)
	_rendezvous_button.custom_minimum_size.x = 138
	_rendezvous_button.toggle_mode = true
	_rendezvous_button.add_theme_stylebox_override("pressed", _panel_style(Color("193952"), RENDEZVOUS, 8, 9))
	_rendezvous_button.pressed.connect(_toggle_rendezvous)
	_survey_button = _button(header, "Данные", 44)
	_survey_button.custom_minimum_size.x = 100
	_survey_button.toggle_mode = true
	_survey_button.pressed.connect(_toggle_survey)
	_close_button = _button(header, "Закрыть", 44)
	_close_button.custom_minimum_size.x = 122
	_close_button.pressed.connect(func() -> void: dismissed.emit())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(body)

	_chart = SectorChart.new()
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chart.gui_input.connect(_chart_mouse_input)
	body.add_child(_chart)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 344
	panel.add_theme_stylebox_override("panel", _panel_style(Color("0d1d28"), BORDER, 12, 14))
	body.add_child(panel)
	_navigation_panel = VBoxContainer.new()
	var list := _navigation_panel
	list.add_theme_constant_override("separation", 4)
	panel.add_child(list)
	_site_list = VBoxContainer.new()
	_site_list.add_theme_constant_override("separation", 4)
	list.add_child(_site_list)
	_build_solar_targets(list)
	_convoy_order = VBoxContainer.new()
	_convoy_order.add_theme_constant_override("separation", 3)
	list.add_child(_convoy_order)
	_convoy_order.add_child(HSeparator.new())
	_convoy_name = _label(_convoy_order, "", 19, MINT)
	_convoy_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_convoy_info = _label(_convoy_order, "", 16, MUTED)
	_convoy_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_convoy_order.hide()
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(spacer)
	_solar_targets.visibility_changed.connect(func() -> void: spacer.visible = not _solar_targets.visible)
	_detail_title = _label(list, "", 21, TEXT)
	_detail_title.clip_text = true
	_detail_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_haven_warning = _label(list, "В порту есть скупщик трофеев.\nВне зоны охраны могут ограбить.", 16, INTERCEPT)
	_haven_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_haven_warning.hide()
	_detail = _label(list, "", 16, MUTED)
	_detail.custom_minimum_size.y = 58.0
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_select_button = _button(list, "Проложить маршрут", 52)
	_select_button.add_theme_stylebox_override("normal", _panel_style(Color("164f4c"), MINT, 8, 9))
	_select_button.add_theme_stylebox_override("hover", _panel_style(Color("206760"), MINT, 8, 9))
	_select_button.pressed.connect(_apply)
	_build_trajectory_panel(panel)
	_build_rendezvous_panel(panel)
	_build_survey_panel(panel)
	get_viewport().size_changed.connect(_size_changed)
	_size_changed()
	hide()


func _build_solar_targets(parent: VBoxContainer) -> void:
	_solar_targets = VBoxContainer.new()
	_solar_targets.add_theme_constant_override("separation", 6)
	_solar_targets.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(_solar_targets)
	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 5)
	_solar_targets.add_child(search_row)
	_solar_search = LineEdit.new()
	_solar_search.placeholder_text = "Имя или №"
	_solar_search.max_length = 96
	_solar_search.custom_minimum_size.y = 44
	_solar_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solar_search.text_changed.connect(_filter_solar_sites)
	_solar_search.text_submitted.connect(_select_solar_match)
	search_row.add_child(_solar_search)
	_ports_filter = _button(search_row, "Порты", 44)
	_ports_filter.toggle_mode = true
	_ports_filter.tooltip_text = "Только действующие порты. Введите название порта или его планеты."
	_ports_filter.pressed.connect(func() -> void: _set_ports_filter(not _ports_only))
	_solar_clear = _button(search_row, "×", 44)
	_solar_clear.custom_minimum_size.x = 44
	_solar_clear.tooltip_text = "Очистить поиск"
	_solar_clear.pressed.connect(func() -> void:
		_solar_search.text = ""
		_set_ports_filter(false))
	_solar_scroll = ScrollContainer.new()
	_solar_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_solar_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_solar_targets.add_child(_solar_scroll)
	_solar_site_list = VBoxContainer.new()
	_solar_site_list.add_theme_constant_override("separation", 4)
	_solar_site_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_solar_scroll.add_child(_solar_site_list)
	_solar_empty = _label(_solar_site_list, "Объекты не найдены", 16, MUTED)
	_solar_empty.hide()
	_solar_targets.hide()


func _set_ports_filter(enabled: bool) -> void:
	_ports_only = enabled
	_ports_filter.set_pressed_no_signal(enabled)
	_solar_search.placeholder_text = "Порт или планета" if enabled else "Имя или №"
	_filter_solar_sites(_solar_search.text)


func _catalog_matches(query: String) -> Array[int]:
	# All results are actual local flight IDs. Only the original forty Sol
	# bodies have contiguous IDs and a numeric astronomical designation.
	var solar := int(_flight.system_id) == Sector.SOLAR_SYSTEM
	var key := Solar._identity_search_key(query)
	var matches: Array[int] = []
	var prefixes: Array[int] = []
	var parts: Array[int] = []
	var blank := query.strip_edges().is_empty()
	if not blank and key.is_empty():
		return matches
	var number := -1
	for prefix: String in ["№", "#", "dos", "дос"]:
		if key.begins_with(prefix) and key.trim_prefix(prefix).is_valid_int():
			number = key.trim_prefix(prefix).to_int()
			break
	if not solar and key.is_valid_int():
		number = key.to_int()
	if solar and not blank and number < 0 and not _ports_only:
		for index: int in Solar.search(query):
			var body := Sector.STREAMED_SITE_LIMIT + index
			if _site_buttons.has(body):
				matches.append(body)
	for id: int in _listed_targets:
		if (_ports_only and not _port_parents.has(id)) or id in matches:
			continue
		if blank:
			matches.append(id)
			continue
		if number >= 0:
			if number > 0 and int(Sector.site(id).get("dos_index", 0)) == number:
				matches.append(id)
			continue
		if key.is_valid_int():
			continue
		var rank := _match_rank(id, key)
		if _ports_only:
			rank = mini(rank, _match_rank(_port_parents[id], key))
		match rank:
			0: matches.append(id)
			1: prefixes.append(id)
			2: parts.append(id)
	matches.append_array(prefixes)
	matches.append_array(parts)
	return matches


func _match_rank(id: int, key: String) -> int:
	var rank := 3
	for alias: String in _search_terms.get(id, PackedStringArray()):
		if key == alias:
			return 0
		if alias.begins_with(key):
			rank = 1
		elif key in alias:
			rank = mini(rank, 2)
	# Role queries must not change partial matches for actual names.
	if rank == 3 and id == _chart.haven_site and key in ["пират", "пираты", "пиратскийпорт", "скупщик"]:
		return 0
	if rank == 3 and _chart.thargoid_ports.has(id) and key in ["таргоид", "таргоиды", "thargoid", "thargoids"]:
		return 0
	return rank


func _filter_solar_sites(query: String) -> void:
	_touches.clear()
	_scroll_touch = -1
	_solar_matches = _catalog_matches(query)
	_ports_filter.text = "Порты · %d" % (_solar_matches.size() if _ports_only else _port_parents.size())
	for site: int in _site_buttons:
		_site_buttons[site].visible = site in _solar_matches
	for rank in range(_solar_matches.size()):
		_solar_site_list.move_child(_site_buttons[_solar_matches[rank]], rank)
	_solar_clear.disabled = query.is_empty() and not _ports_only
	_solar_empty.visible = _solar_matches.is_empty()
	_solar_scroll.scroll_vertical = 0


func _select_solar_match(_query: String) -> void:
	if not _solar_matches.is_empty():
		_select_site(_solar_matches[0])


func _focus_solar_search() -> void:
	_solar_search.grab_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_show(_solar_search.text, _solar_search.get_global_rect(),
			DisplayServer.KEYBOARD_TYPE_DEFAULT, _solar_search.max_length, _solar_search.caret_column)


func _release_solar_search() -> void:
	if not is_instance_valid(_solar_search) or not _solar_search.has_focus():
		return
	_solar_search.release_focus()
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_hide()


func _build_trajectory_panel(parent: PanelContainer) -> void:
	_trajectory_panel = VBoxContainer.new()
	_trajectory_panel.add_theme_constant_override("separation", 8)
	parent.add_child(_trajectory_panel)
	_label(_trajectory_panel, "Траектория корабля", 21, TRAJECTORY)
	_focus_choices = HBoxContainer.new()
	_focus_choices.add_theme_constant_override("separation", 5)
	_trajectory_panel.add_child(_focus_choices)
	_companion_focus_choices = HBoxContainer.new()
	_companion_focus_choices.add_theme_constant_override("separation", 5)
	_trajectory_panel.add_child(_companion_focus_choices)
	_trajectory_scroll = ScrollContainer.new()
	_trajectory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_trajectory_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_trajectory_panel.add_child(_trajectory_scroll)
	var readout := VBoxContainer.new()
	readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	readout.add_theme_constant_override("separation", 4)
	_trajectory_scroll.add_child(readout)
	_orbit_state = _label(readout, "", 18, TEXT)
	_orbit_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_orbit_reference = _label(readout, "", 16, MUTED)
	_orbit_reference.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_forecast_horizon_button = _button(readout, "Прогноз: 3 мин · изменить", 44)
	_forecast_horizon_button.pressed.connect(_cycle_forecast_horizon)
	_gravity_model_button = _button(readout, "Поле: суммарное", 44)
	_gravity_model_button.tooltip_text = "В режиме главного тела при входе в сферу Хилла меняется центр тяготения. Действует в полёте по инерции и в прогнозе."
	_gravity_model_button.pressed.connect(_request_gravity_model)
	readout.add_child(HSeparator.new())
	_orbit_values = _build_metrics(readout, ORBIT_METRICS)
	readout.add_child(HSeparator.new())
	_forecast_summary = _label(readout, "", 16, TRAJECTORY)
	_forecast_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_orbit_window = _label(readout, "", 16, MUTED)
	_orbit_window.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_child(spacer)
	_orbit_note = _label(readout, "", 16, MUTED)
	_orbit_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame_label = _label(_trajectory_panel, "", 15, MINT)
	_frame_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 7)
	_trajectory_panel.add_child(actions)
	_frame_button = _button(actions, "Кадр системы", 52)
	_frame_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_button.add_theme_font_size_override("font_size", 16)
	_frame_button.pressed.connect(_request_frame)
	_frame_rotation_button = _button(actions, "По вращению", 52)
	_frame_rotation_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame_rotation_button.add_theme_font_size_override("font_size", 16)
	_frame_rotation_button.tooltip_text = "Кадр вращающейся поверхности или станции"
	_frame_rotation_button.pressed.connect(_request_rotating_frame)
	_orbit_button = _button(actions, "Круговая орбита", 52)
	_orbit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_orbit_button.add_theme_font_size_override("font_size", 16)
	_orbit_button.add_theme_stylebox_override("normal", _panel_style(Color("35294b"), TRAJECTORY, 8, 9))
	_orbit_button.add_theme_stylebox_override("hover", _panel_style(Color("53416b"), TRAJECTORY, 8, 9))
	_orbit_button.pressed.connect(_request_orbit)
	_trajectory_panel.hide()


func _build_rendezvous_panel(parent: PanelContainer) -> void:
	_rendezvous_panel = VBoxContainer.new()
	_rendezvous_panel.add_theme_constant_override("separation", 8)
	parent.add_child(_rendezvous_panel)
	_label(_rendezvous_panel, "План сближения", 21, RENDEZVOUS)
	_rendezvous_target = _label(_rendezvous_panel, "", 21, TEXT)
	_rendezvous_target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rendezvous_stage = _label(_rendezvous_panel, "", 16, MUTED)
	_rendezvous_panel.add_child(HSeparator.new())
	_label(_rendezvous_panel, "Отступ от расчётного контура", 16, MUTED)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 5)
	_rendezvous_panel.add_child(choices)
	for gap: int in Rendezvous.GAPS:
		var button := _button(choices, "%d м" % gap, 43)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.add_theme_stylebox_override("pressed", _panel_style(Color("193952"), RENDEZVOUS, 8, 8))
		button.pressed.connect(_select_rendezvous_gap.bind(gap))
		_rendezvous_gap_buttons[gap] = button
	_rendezvous_panel.add_child(HSeparator.new())
	_rendezvous_values = _build_metrics(_rendezvous_panel, RENDEZVOUS_METRICS)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rendezvous_panel.add_child(spacer)
	_rendezvous_hint = _label(_rendezvous_panel, "", 16, MUTED)
	_rendezvous_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rendezvous_finish = _button(_rendezvous_panel, "Передать на стыковку", 48)
	_rendezvous_finish.add_theme_stylebox_override("normal", _panel_style(Color("174455"), MINT, 8, 9))
	_rendezvous_finish.pressed.connect(_request_rendezvous_finish)
	_rendezvous_action = _button(_rendezvous_panel, "Начать сближение", 52)
	_rendezvous_action.add_theme_stylebox_override("normal", _panel_style(Color("193952"), RENDEZVOUS, 8, 9))
	_rendezvous_action.add_theme_stylebox_override("hover", _panel_style(Color("264f6e"), RENDEZVOUS, 8, 9))
	_rendezvous_action.pressed.connect(_request_rendezvous)
	_rendezvous_panel.hide()


func _build_survey_panel(parent: PanelContainer) -> void:
	_survey_panel = VBoxContainer.new()
	_survey_panel.add_theme_constant_override("separation", 8)
	parent.add_child(_survey_panel)
	_survey_target = _label(_survey_panel, "", 22, TEXT)
	_survey_target.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_survey_state = _label(_survey_panel, "", 17, MINT)
	_survey_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_survey_panel.add_child(HSeparator.new())
	_survey_approach = _label(_survey_panel, "", 16, MUTED)
	_survey_approach.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_survey_scroll = ScrollContainer.new()
	_survey_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_survey_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_survey_panel.add_child(_survey_scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 7)
	_survey_scroll.add_child(content)
	_survey_identity = _label(content, "", 16, TEXT)
	_survey_identity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_survey_identity.hide()
	_survey_scale = _label(content, "Размеры, время и гравитация в масштабе модели.", 15, MUTED)
	_survey_scale.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for metric: Array in SURVEY_METRICS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		content.add_child(row)
		var caption := _label(row, metric[1], 16, MUTED)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.size_flags_stretch_ratio = 0.90
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_survey_captions[metric[0]] = caption
		var value := _label(row, "", 16, TEXT)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_survey_values[metric[0]] = value
	_survey_note = _label(_survey_panel, "", 16, MUTED)
	_survey_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scan_button = _button(_survey_panel, "Сканировать", 52)
	_scan_button.add_theme_stylebox_override("normal", _panel_style(Color("164f4c"), MINT, 8, 9))
	_scan_button.add_theme_stylebox_override("hover", _panel_style(Color("206760"), MINT, 8, 9))
	_scan_button.pressed.connect(_request_survey)
	_survey_panel.hide()


static func _build_metrics(parent: Container, metrics: Array) -> Dictionary[String, Label]:
	var result: Dictionary[String, Label] = {}
	var values := GridContainer.new()
	values.columns = 2
	values.add_theme_constant_override("h_separation", 10)
	values.add_theme_constant_override("v_separation", 4)
	parent.add_child(values)
	for metric: Array in metrics:
		var caption := _label(values, metric[1], 16, MUTED)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := _label(values, "", 16, TEXT)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		result[metric[0]] = value
	return result


func _add_focus_button(parent: Container, id: int, caption: String) -> void:
	var button := _button(parent, caption, 43)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("pressed", _panel_style(Color("35294b"), TRAJECTORY, 8, 8))
	button.pressed.connect(_select_orbit_focus.bind(id))
	_focus_buttons[id] = button


func open(sim: RefCounted) -> void:
	if not is_instance_valid(_sheet):
		build()
	_flight = sim
	_forecast_cache.clear()
	_rendezvous_status.clear()
	_rendezvous_gap = 150
	_chart.rendezvous = {}
	_chart.forecast = PackedVector3Array()
	_chart.system_forecast = PackedVector3Array()
	_chart.forecast_impact = -1
	_touches.clear()
	_touch_sites.clear()
	_scroll_touch = -1
	_solar_search_touch = -1
	_trajectory_scroll.scroll_vertical = 0
	_survey_scroll.scroll_vertical = 0
	var system_id: int = sim.system_id
	_star_focus = Sector.star_for(system_id)
	_orbit_focus = int(sim.orbit_maneuver_focus) if sim.orbit_maneuver and sim.orbit_maneuver_focus >= 0 else _star_focus
	_frame_focus = -1
	_title.tooltip_text = "Карта системы «%s»" % Sector.system(system_id).name
	_title.text = str(Sector.system(system_id).name) if Sector.has_dos_system(system_id) else _title.tooltip_text
	var here := _current_site()
	_here.text = "В полёте" if here < 0 else str(Sector.site(here).name)
	_here.tooltip_text = _here.text
	var targets: Array = sim.local_targets()
	_chart.haven_site = Havens.port_for(system_id)
	# Only commissioned flight targets get an icon. The colony catalogue
	# also holds future sites which must not appear in navigation.
	_chart.thargoid_ports.clear()
	_chart.border_alerts.clear()
	for id: int in targets:
		if Sector.is_thargoid_port(id):
			_chart.thargoid_ports[id] = sim.thargoid_level(id)
			if sim.diplomacy.contested(id):
				_chart.border_alerts[id] = sim.diplomacy.border_notice(id)
	var stellar_ids := Sector.stars_for(system_id)
	var multiple_stars := stellar_ids.size() > 1
	_refresh_target_buttons(system_id, targets, stellar_ids)
	if _solar_targets.visible:
		_solar_search.text = ""
		_set_ports_filter(false)
	_chart.center_of_mass = Sector.system(system_id).get("barycenter", Vector3.INF)
	_chart.inner_centers.clear()
	for frame: Dictionary in Sector.system(system_id).get("dos_frames", {}).values():
		if frame.outer.is_empty():
			_chart.center_of_mass = frame.origin
		else:
			_chart.inner_centers[frame.id] = Orbit.frame_sample(frame, float(sim.orbit_time)).position
	_chart.stellar_orbits.clear()
	if multiple_stars:
		for star_id: int in stellar_ids:
			_chart.stellar_orbits[star_id] = Orbit.orbit_points(star_id, float(sim.orbit_time))
	_chart.ship_position = sim.position
	_chart.ship_heading = sim.forward()
	var star_center: Vector3 = sim.target_position(_star_focus)
	_chart.star_plane_y = _chart.center_of_mass.y if _chart.center_of_mass.is_finite() else star_center.y
	var height := _chart.ship_position.y - _chart.star_plane_y
	var height_sign := "+" if height >= 0.5 else "−" if height <= -0.5 else ""
	_chart.ship_height = height_sign + _distance_label(absf(height))
	_chart.centers.clear()
	_chart.zoom_host = -1
	_chart.zoom_sites.clear()
	for id: int in targets:
		_chart.centers[id] = sim.target_position(id)
	_chart.traffic = sim.traffic_contacts()
	_set_convoy_order(sim.convoy_status())
	var patrol: Dictionary = sim.patrol_status()
	if patrol.get("phase") == Patrol.OUTBOUND and patrol.get("same_system", false):
		_chart.traffic.append({"role": "signal", "position": patrol.point})
	var frontier: Dictionary = sim.frontier_status()
	if frontier.get("phase") == Expedition.BUILD and frontier.get("system") == system_id and frontier.get("has_point", false):
		_chart.traffic.append({"role": "worksite", "position": frontier.point})
	var planned: int = sim.planned_target
	_chart.active_site = planned if targets.has(planned) else int(sim.target)
	if not targets.has(_chart.active_site):
		_chart.active_site = targets[0] if not targets.is_empty() else -1
	_chart.freight_contact = ""
	_chart.freight_peer = -1
	show()
	_select_site(_chart.active_site)
	if _chart.forecast_visible:
		_refresh_trajectory()


func _set_convoy_order(order: Dictionary) -> void:
	_convoy_order.visible = order.get("active", false) and order.get("local", false) and order.get("has_point", false)
	_chart.order_convoy = str(order.id) if _convoy_order.visible else ""
	if not _convoy_order.visible:
		return
	var intercept: bool = order.kind == "intercept"
	_chart.order_color = INTERCEPT if intercept else MINT
	_convoy_name.add_theme_color_override("font_color", _chart.order_color)
	_convoy_name.text = str(order.name)
	var objective := "Перехват" if intercept else ("Под охраной" if order.phase == "escorted" else "Сопровождение")
	var remaining := maxi(0, ceili(float(order.remaining)))
	var time := "%d:%02d" % [floori(remaining / 60.0), remaining % 60]
	_convoy_info.text = "%s · %s\nДо цели %s (3D)" % [objective, time, _distance_label(float(order.distance))]


func open_atlas(sim: RefCounted, site: int) -> void:
	open(sim)
	_select_site(site)
	_set_panel("survey")


func close() -> void:
	_touches.clear()
	_touch_sites.clear()
	_scroll_touch = -1
	_solar_search_touch = -1
	_release_solar_search()
	_survey_status.clear()
	_flight = null
	hide()


func is_open() -> bool:
	return is_instance_valid(_sheet) and visible


func _refresh_target_buttons(system_id: int, targets: Array, stellar_ids: Array) -> void:
	var compact_ports: bool = system_id == Sector.HOME_SYSTEM and _flight.freight.frontier_active(Sector.LUNAR_OUTPOST_SYSTEM)
	if _listed_targets == targets and _compact_home_ports == compact_ports:
		return
	_listed_targets = targets.duplicate()
	_compact_home_ports = compact_ports
	_site_buttons.clear()
	_focus_buttons.clear()
	_search_terms.clear()
	_port_parents.clear()
	var gas_moon := int(Sector.system(system_id).get("gas_moon", -1))
	_gas_moon = gas_moon if targets.has(gas_moon) and targets.has(Orbit.orbit_parent(gas_moon)) else -1
	for container: Container in [_site_list, _solar_site_list, _focus_choices, _companion_focus_choices]:
		for child in container.get_children():
			if child != _solar_empty:
				container.remove_child(child)
				child.queue_free()
	var searchable := system_id == Sector.SOLAR_SYSTEM or Sector.has_dos_system(system_id) or not _chart.thargoid_ports.is_empty()
	_site_list.visible = not searchable
	_solar_targets.visible = searchable
	if searchable:
		for id: int in targets:
			_add_catalog_site(id)
		_ports_filter.visible = not _port_parents.is_empty()
	else:
		_add_sector_sites(system_id, targets, stellar_ids, compact_ports)

	var multiple_stars := stellar_ids.size() > 1
	_companion_focus_choices.visible = multiple_stars
	_add_focus_button(_focus_choices, -1, str(Sector.site(_star_focus).name) if multiple_stars else "Звезда")
	for id: int in stellar_ids.slice(1):
		_add_focus_button(_focus_choices, id, str(Sector.site(id).name))
	var body_focuses := _companion_focus_choices if multiple_stars else _focus_choices
	for id: int in targets:
		var body := Sector.site(id)
		if Sector.is_streamed_gas_giant(id) or id == _gas_moon:
			_companion_focus_choices.show()
			_add_focus_button(_companion_focus_choices, id, _site_buttons[id].text)
			_focus_buttons[id].tooltip_text = str(body.name)
		elif body.kind in ["planet", "moon", "gas"]:
			_add_focus_button(body_focuses, id, str(body.name))
	if searchable:
		for button: Button in _focus_buttons.values():
			button.clip_text = true
			button.tooltip_text = button.text


func _add_catalog_site(id: int) -> void:
	var entry := Sector.site(id)
	var number := int(entry.get("dos_index", 0))
	var original := str(entry.get("dos_name", ""))
	var identity: Dictionary = entry.get("identity", {})
	var name := str(entry.name)
	var caption := name
	var aliases := PackedStringArray([Solar._identity_search_key(name), Solar._identity_search_key(original)])
	if not identity.is_empty():
		aliases.append(Solar._identity_search_key(identity.official_name))
		caption += " · " + str(identity.official_name)
	elif number > 0:
		# A stable row number also disambiguates parents with the same name.
		caption = "№%d · %s" % [number, name]
	if entry.kind == "port":
		var parent := int(entry.get("ground_body", entry.get("orbit_parent", -1)))
		_port_parents[id] = parent
		if parent >= 0:
			caption += " · " + str(Sector.site(parent).name)
	elif original != name and not original.is_empty() and identity.is_empty():
		caption += " · " + original
	_search_terms[id] = aliases
	var tooltip := caption if original in caption else "%s · %s" % [caption, original]
	if id == _chart.haven_site:
		caption = "Пираты · №%d · %s" % [number, name]
		tooltip = "Пиратский порт · " + tooltip
	elif _chart.thargoid_ports.has(id):
		caption = "Таргоиды · " + name
		tooltip = "Таргоиды · " + tooltip
	_add_site(_solar_site_list, id, caption)
	var button := _site_buttons[id]
	button.tooltip_text = tooltip
	if id == _chart.haven_site:
		button.add_theme_color_override("font_color", INTERCEPT)
		button.add_theme_color_override("font_pressed_color", INTERCEPT)
		button.add_theme_stylebox_override("pressed", _panel_style(Color("462c25"), INTERCEPT, 8, 9))
	elif _chart.thargoid_ports.has(id):
		button.add_theme_color_override("font_color", THARGOID)
		button.add_theme_color_override("font_pressed_color", THARGOID)
		button.add_theme_stylebox_override("pressed", _panel_style(Color("233f34"), THARGOID, 8, 9))
	# The 344 px sidebar leaves 288 px after padding and the scrollbar.
	var width := button.get_theme_font("font").get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	button.add_theme_font_size_override("font_size", 15 if width > 288 else 16)
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _add_sector_sites(system_id: int, targets: Array, stellar_ids: Array, compact_ports: bool) -> void:
	var ports: Container = _site_list
	if compact_ports:
		ports = HBoxContainer.new()
		ports.add_theme_constant_override("separation", 4)
		_site_list.add_child(ports)
	for id: int in Sector.ports_for(system_id):
		if targets.has(id):
			_add_site(ports, id)
			if compact_ports:
				_site_buttons[id].clip_text = false
	for id: int in Sector.mines_for(system_id):
		if id != _gas_moon and targets.has(id):
			_add_site(_site_list, id)
	var flyby: int = _flight.local_flyby()
	if targets.has(flyby):
		_add_site(_site_list, flyby)
	if system_id == Sector.HOME_SYSTEM:
		var scoop_sites := HBoxContainer.new()
		scoop_sites.add_theme_constant_override("separation", 4)
		_site_list.add_child(scoop_sites)
		_add_site(scoop_sites, _star_focus)
		_add_site(scoop_sites, Sector.GAS_GIANT_ID)
	else:
		for id: int in stellar_ids:
			_add_site(_site_list, id)
		for id: int in Sector.gas_giants_for(system_id):
			if targets.has(id) and Sector.is_streamed_gas_giant(id):
				if _gas_moon >= 0 and Orbit.orbit_parent(_gas_moon) == id:
					var paired_sites := HBoxContainer.new()
					paired_sites.add_theme_constant_override("separation", 4)
					_site_list.add_child(paired_sites)
					_add_site(paired_sites, id, "Гигант")
					_add_site(paired_sites, _gas_moon, "Ледяная луна")
				else:
					_add_site(_site_list, id)


func _add_site(parent: Container, id: int, short_name := "") -> void:
	var name := str(Sector.site(id).name)
	var button := _button(parent, name if short_name.is_empty() else short_name, 39)
	if not short_name.is_empty():
		button.tooltip_text = name
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.pressed.connect(_select_site.bind(id))
	_site_buttons[id] = button


func _thargoid_caption(id: int) -> String:
	var level: int = _chart.thargoid_ports[id]
	var header := "Таргоиды · %s · %d/%d" % [Thargoids.LEVELS[level], level, Thargoids.MAX_LEVEL]
	if _chart.border_alerts.has(id):
		header += " · " + _chart.border_alerts[id]
	return header


func _select_site(id: int) -> void:
	if _flight == null or not _chart.centers.has(id):
		return
	if _rendezvous_panel.visible and _rendezvous_status.get("active", false):
		return
	var is_flyby := Sector.is_flyby(id)
	var flyby: Dictionary = _flight.flyby_status(id) if is_flyby else {}
	if is_flyby and flyby.is_empty():
		return
	_release_solar_search()
	if _candidate != id:
		_survey_scroll.scroll_vertical = 0
	_candidate = id
	_refresh_vicinity(_chart.zoom_host >= 0)
	_update_solar_focus_choices()
	_chart.selected_site = id
	_chart.freight_contact = ""
	_chart.freight_peer = -1
	_chart.orbit = Orbit.orbit_points(id, float(_flight.orbit_time))
	_chart.orbit_caption = ""
	if not _chart.orbit.is_empty():
		var orbital_velocity: Vector3 = _flight.target_velocity(id)
		var parent := Orbit.orbit_parent(id)
		var reference := "Траектория пролёта" if is_flyby else "Орбита цели"
		if parent >= 0 and not is_flyby:
			orbital_velocity -= _flight.target_velocity(parent)
			reference = "Вокруг «%s»" % Sector.site(parent).name
		elif Sector.site(id).has("dos_frame"):
			var frame: Dictionary = Sector.site(id).dos_frame
			orbital_velocity -= Orbit.frame_sample(frame, float(_flight.orbit_time)).velocity
			reference = "Центр масс №%d" % frame.id
		_chart.orbit_caption = "%s · %s м/с" % [reference, ("%.1f" % orbital_velocity.length()).replace(".", ",")]
	for key: int in _site_buttons:
		_site_buttons[key].set_pressed_no_signal(key == id)
	var entry = Sector.site(id)
	_haven_warning.visible = id == _chart.haven_site
	_detail_title.text = "№%d · %s" % [entry.dos_index, entry.name] if Sector.is_dos_site(id) else str(entry.name)
	_detail_title.tooltip_text = _detail_title.text
	var distance := _distance_label(_flight.position.distance_to(_chart.centers[id]))
	var category := str(Sector.kind_name(entry.kind))
	if is_flyby:
		category = "Пролётный астероид"
	elif Ground.is_port(id):
		var parent_name: String = Sector.site(Ground.body(id)).name
		var berth := "Ангар" if Ground.is_hangar(id) else "Открытая площадка"
		if Sector.is_streamed_surface_port(id):
			category = "%s на «%s»" % [berth, parent_name]
		else:
			category = "%s · %s" % [berth, parent_name]
	elif Sector.is_port(id) and (Sector.is_dos_site(id) or _chart.thargoid_ports.has(id)) and int(entry.get("orbit_parent", -1)) >= 0:
		category = "Орбита · %s" % Sector.site(entry.orbit_parent).name
	elif entry.get("rings", false) and Sector.is_streamed_gas_giant(id):
		category = "Газовый гигант с кольцами"
	elif id == _gas_moon:
		category = "Ледяная луна"
	var here := id == _current_site()
	_detail.text = "%s · текущая стоянка" % category if here else "%s · %s (3D)" % [category, distance]
	if _chart.thargoid_ports.has(id):
		_detail.text = _thargoid_caption(id) + "\n" + _detail.text
	if entry.kind == "port":
		var procedural := Sector.is_procedural_port(id)
		if not procedural:
			var quote: int = _flight.mining.sale_quote(id)
			if quote > 0:
				_detail.text += " · за груз %d кр." % quote
		var market_profile: Dictionary = _flight.market_profile(id) if procedural else {}
		var prices: Array[int] = []
		for good: String in Sector.RESOURCES:
			var price: int = _flight.market.trade_value(id, good, "sell", 1, market_profile) if procedural else Sector.price(id, good)
			prices.append(price)
		prices.append(Sector.refuel_price(id))
		_detail.text += "\nРуда %d · кристаллы %d · лёд %d кр.\nТопливо %d кр./ед." % prices
		_show_port_freight(id)
	elif entry.kind == "star":
		_detail.text += "\nСбор в %d–%d м от центра\nХод у звезды %d–%d м/с" % [
			Sector.SCOOP_INNER, Sector.SCOOP_OUTER, Sector.SCOOP_MIN_SPEED, Sector.SCOOP_SPEED,
		]
	elif Sector.is_gas_giant(id):
		var atmosphere := Atmosphere.profile(id)
		_detail.text += "\nСбор H₂ · %d–%d м/с относительно облаков" % [Sector.SCOOP_MIN_SPEED, Sector.GAS_SCOOP_SPEED]
		if not atmosphere.is_empty():
			_detail.text += "\nТолщина атмосферы · %d м" % roundi(float(atmosphere.height))
		if _gas_moon >= 0 and Orbit.orbit_parent(_gas_moon) == id:
			_detail.text += "\nСпутник «%s»" % Sector.site(_gas_moon).name
	else:
		var remaining: int = _flight.mining.reserve_at(id)
		_detail.text += "\n%s · %d ед. в залежи" % [Sector.resource_name(entry.resource), remaining]
		if id == _gas_moon:
			_detail.text += "\nОрбита вокруг «%s»" % Sector.site(Orbit.orbit_parent(id)).name
		if is_flyby:
			_detail.text += "\nУдаляется" if flyby.receding else "\nОкно сближения · %s" % _duration_label(ceilf(float(flyby.remaining)))
		if entry.kind == "planet":
			_detail.text += "\nТвёрдая поверхность"
			var atmosphere := Atmosphere.profile(id)
			if not atmosphere.is_empty():
				_detail.text += "\nТолщина атмосферы · %d м" % roundi(float(atmosphere.height))
				_detail.text += "\nОтн. плотность у поверхности · %s" % ("%.2f" % float(atmosphere.density)).replace(".", ",")
	_select_button.disabled = here
	_chart.queue_redraw()
	if _rendezvous_panel.visible:
		_refresh_rendezvous()
	elif _survey_panel.visible:
		refresh_survey()


func _show_port_freight(port: int) -> void:
	for route: Dictionary in _flight.freight_status(port):
		var lunar: bool = route.id == Freight.LUNAR_ROUTE_ID
		if not lunar and not route.get("planetary", false):
			continue
		var incoming := int(route.destination) == port
		var peer := int(route.origin) if incoming else int(route.destination)
		if lunar:
			_show_interstellar_freight(route, peer, incoming)
			return
		if not _chart.centers.has(peer):
			continue
		_chart.freight_contact = str(route.id)
		_chart.freight_peer = peer
		var wait := float(route.arrival_eta) if route.in_transit else float(route.departure_eta)
		_detail.text += "\nШаттл %s «%s» · %s через %s" % ["←" if incoming else "→",
			Sector.site(peer).name, "прибытие" if route.in_transit else "вылет", _duration_label(ceilf(wait))]
		return


func _show_interstellar_freight(route: Dictionary, peer: int, incoming: bool) -> void:
	var peer_system := Sector.system_of_site(peer)
	var awaits_delivery: bool = incoming or route.in_transit
	var wait := float(route.arrival_eta) if awaits_delivery else float(route.departure_eta)
	var event := "Прибытие" if incoming else "Доставка" if awaits_delivery else "Вылет"
	var amount := int(route.amount)
	var cargo := "%s ×%d" % [Economy.good_name(str(route.good)), amount] if amount > 0 else "без груза"
	_detail.text += "\n%s %s %s · %s\n%s через %s · %s" % [route.name, "←" if incoming else "→",
		Sector.site(peer).name, Sector.system(peer_system).name, event, _duration_label(ceilf(wait)), cargo]
	for contact: Dictionary in _chart.traffic:
		if contact.get("id", "") == route.id:
			_chart.freight_contact = str(route.id)
			break


func _apply() -> void:
	if _flight != null and _chart.centers.has(_candidate) and _candidate != _current_site():
		if Sector.is_flyby(_candidate) and int(_flight.local_flyby()) != _candidate:
			return
		if _chart.thargoid_ports.has(_candidate) and not _flight.station_operational(_candidate):
			return
		destination_selected.emit(_candidate)


func _toggle_projection() -> void:
	_touch_sites.clear()
	_chart.side_view = not _chart.side_view
	_view_button.text = "Сверху" if _chart.side_view else "Сбоку"
	_chart.queue_redraw()


func _refresh_vicinity(enabled: bool) -> void:
	# Keep the full set of positions for routing. The close view draws and
	# hit-tests only the host and the children of the selected orbital level.
	_touch_sites.clear()
	_chart.zoom_host = -1
	_chart.zoom_sites.clear()
	_vicinity_button.hide()
	_here.show()
	_chart.queue_redraw()
	if not _solar_targets.visible or not _navigation_panel.visible or not _chart.centers.has(_candidate):
		return
	var host := int(_port_parents.get(_candidate, _candidate))
	if host < 0 or Sector.is_star(host):
		return
	var surface := Ground.is_port(_candidate)
	var children: Array[int] = []
	for id: int in _listed_targets:
		if surface and not Ground.is_port(id):
			continue
		if Orbit.orbit_parent(id) == host:
			children.append(id)
	if children.is_empty():
		return
	_vicinity_button.show()
	_here.hide()
	_vicinity_button.text = "Вся система" if enabled else "Вблизи"
	_vicinity_button.tooltip_text = "Показать систему" if enabled else "Приблизить «%s»" % Sector.site(host).name
	if enabled:
		_chart.zoom_host = host
		_chart.zoom_sites[host] = _chart.centers[host]
		for id: int in children:
			_chart.zoom_sites[id] = _chart.centers[id]


func _toggle_trajectory() -> void:
	_set_panel("navigation" if _trajectory_panel.visible else "trajectory")


func _toggle_rendezvous() -> void:
	_set_panel("navigation" if _rendezvous_panel.visible else "rendezvous")


func _toggle_survey() -> void:
	_set_panel("navigation" if _survey_panel.visible else "survey")


func _set_panel(panel: String) -> void:
	_touch_sites.clear()
	_scroll_touch = -1
	_solar_search_touch = -1
	if panel != "navigation":
		_release_solar_search()
	_navigation_panel.visible = panel == "navigation"
	_trajectory_panel.visible = panel == "trajectory"
	_rendezvous_panel.visible = panel == "rendezvous"
	_survey_panel.visible = panel == "survey"
	_chart.forecast_visible = _trajectory_panel.visible
	_chart.rendezvous_visible = _rendezvous_panel.visible
	_trajectory_button.set_pressed_no_signal(_trajectory_panel.visible)
	_rendezvous_button.set_pressed_no_signal(_rendezvous_panel.visible)
	_survey_button.set_pressed_no_signal(_survey_panel.visible)
	_refresh_vicinity(false)
	if _trajectory_panel.visible:
		_refresh_trajectory()
	elif _rendezvous_panel.visible:
		_refresh_rendezvous()
	elif _survey_panel.visible:
		refresh_survey()
	_chart.queue_redraw()


func refresh_survey() -> void:
	if not is_open() or _flight == null or not _survey_panel.visible:
		return
	_survey_status = _flight.body_dossier(_candidate)
	var known := bool(_survey_status.get("known", false))
	var catalog_known := bool(_survey_status.get("catalog_known", false))
	var flyby := bool(_survey_status.get("flyby", false))
	var can_scan := bool(_survey_status.get("can_scan", false))
	var range_to_center := float(_survey_status.get("range", -1.0))
	var relative_speed := float(_survey_status.get("relative_speed", -1.0))
	_survey_target.text = str(_survey_status.get("name", "Цель не выбрана"))
	var entry := Sector.site(_candidate)
	var identity: Dictionary = entry.get("identity", {})
	var number := int(entry.get("dos_index", 0))
	_survey_identity.visible = not identity.is_empty() or number > 0
	_survey_identity.text = ""
	_survey_identity.tooltip_text = ""
	if _chart.thargoid_ports.has(_candidate):
		_survey_identity.show()
		_survey_identity.text = _thargoid_caption(_candidate)
	elif not identity.is_empty():
		var designations := " · ".join(identity.designations)
		_survey_identity.text = str(identity.official_name)
		if not designations.is_empty():
			_survey_identity.text += " · " + designations
		if not str(identity.get("source", "")).is_empty():
			_survey_identity.text += "\n" + str(identity.source)
		_survey_identity.tooltip_text = str(identity.get("source_url", ""))
	if number > 0:
		if not _survey_identity.text.is_empty():
			_survey_identity.text += "\n"
		_survey_identity.text += "Архив DOS · №%d · %s" % [number, entry.dos_name]
		_survey_identity.text += "\n" + str(Sector.DosFlight.Profile.TYPES[entry.dos_type])
		var parent_row := int(entry.dos_parent)
		if parent_row > 0:
			# Historical binary systems contain centres of mass, which do not
			# appear as selectable destinations in the local flight model.
			var parent := Sector.dos_target(_flight.system_id, parent_row)
			var name := str(Sector.site(parent).name) if parent >= 0 else "Центр масс · %s" % entry.dos_frame.name
			_survey_identity.text += "\nРодитель · №%d · %s" % [parent_row, name]
	_survey_state.text = "Наблюдение сохранено" if known else "Данных наблюдения пока нет"
	if catalog_known and not known:
		_survey_state.text = "Каталожные данные · личное наблюдение не записано"
	if not known and can_scan:
		_survey_state.text = "Сканирование доступно"
	if flyby:
		_survey_state.text = "Данные слежения"
	_survey_state.add_theme_color_override("font_color", MINT if known or can_scan else MUTED)
	_survey_approach.visible = not known and range_to_center >= 0.0 and relative_speed >= 0.0
	if _survey_approach.visible:
		_survey_approach.text = "До центра %s\nОтносительная скорость %s" % [
			_distance_label(range_to_center).replace(".", ","), _number_label(relative_speed, "м/с"),
		]
		if _survey_status.has("scanner_extension"):
			_survey_approach.text += "\nДальность орбитального сканера · %d м" % roundi(float(_survey_status.scan_limit))
	_survey_note.text = str(_survey_status.get("reason", "Выберите объект на карте."))
	if known:
		_survey_note.text = "Время наблюдения · %s" % _duration_label(float(_survey_status.recorded_at))
	elif can_scan:
		_survey_note.text = ""
	_survey_note.visible = not _survey_note.text.is_empty()
	_scan_button.visible = not known and not flyby
	_scan_button.disabled = not can_scan
	_show_survey_values(_survey_status.get("data", {}) if known or catalog_known or flyby else {})
	var cloud: Dictionary = _survey_status.get("cloud_scan", {})
	if not cloud.is_empty():
		var density: Array = cloud.density
		var spectrum := " · обнаружен водород" if cloud.hydrogen else ""
		var reading := "Спектрометр%s. Плотность верхнего, среднего и нижнего слоёв: %.2f / %.2f / %.2f.\n" % [
			spectrum, density[0], density[1], density[2]]
		reading += "Тепловой коридор при %.0f м/с: %.0f–%.0f м над номинальным радиусом." % [
			cloud.relative_speed, cloud.boundary_low, cloud.boundary_high]
		_survey_note.text = (_survey_note.text + "\n" + reading).strip_edges()
		_survey_note.show()


func _show_survey_values(data: Dictionary) -> void:
	_survey_scale.visible = not data.is_empty()
	_survey_scale.text = "Размеры, время и гравитация в масштабе модели."
	for metric: Array in SURVEY_METRICS:
		_survey_captions[metric[0]].text = str(metric[1])
	var physical: Array = data.get("physical_fields", [])
	if data.get("physical_catalog", false):
		_survey_scale.text = str(data.get("scale_notice", "Справочные данные приведены в физических единицах."))
		var notice := str(data.get("ephemeris_notice", ""))
		if not notice.is_empty():
			_survey_scale.text += "\n" + notice
		var names := {"radius": "Справочный радиус", "diameter": "Справочный диаметр", "mass_kg": "Масса", "gravity": "Притяжение GM/R²", "gravity_parameter": "Физический параметр GM", "temperature_k": "Температура из каталога"}
		for key: String in names:
			if key in physical:
				_survey_captions[key].text = str(names[key])
		if not "spin_period" in physical:
			_survey_captions.spin_period.text = "Период вращения модели"
			_survey_captions.spin.text = "Угловая скорость модели"
		_survey_captions.atmosphere_height.text = "Атмосферный слой модели"
		_survey_captions.contact.text = "Касание грунта в модели"
	for key: String in ["radius", "diameter", "periapsis", "apoapsis", "semimajor"]:
		var distance := float(data.get(key, 0.0))
		_set_survey_value(key, _distance_label(distance).replace(".", ",") if distance > 0.0 else "")
	for key: String in ["period", "spin_period"]:
		var seconds := float(data.get(key, 0.0))
		_set_survey_value(key, (_physical_duration_label(seconds) if key in physical else _duration_label(seconds)) if seconds > 0.0 else "")
	var surface := str(data.get("surface_class", ""))
	var link := str(data.get("ground_reference", ""))
	var center := str(data.get("orbit_reference", ""))
	var mu := float(data.get("gravity_parameter", 0.0))
	var temperature := float(data.get("temperature_k", 0.0))
	_set_survey_value("mass_kg", _mass_survey(float(data.get("mass_kg", 0.0))))
	_set_survey_value("temperature_k", "%d К · %s" % [roundi(temperature),
		"справочное значение" if "temperature_k" in physical else ("фотосфера по классу звезды" if surface == "star" else "равновесная в модели")] if temperature > 0.0 else "")
	var types := {"star": "Звезда", "planet": "Планета", "terrestrial_planet": "Планета земной группы", "gas_giant": "Газовый гигант", "ice_giant": "Ледяной гигант", "dwarf_planet": "Карликовая планета", "moon": "Естественный спутник", "comet": "Комета"}
	var body_type := str(data.get("physical_type", ""))
	_set_survey_value("physical_type", str(types.get(body_type, body_type)))
	_set_survey_value("astronomy_epoch", str(data.get("astronomy_epoch", "")))
	_set_survey_value("eccentricity", ("%.6f" % float(data.eccentricity)).replace(".", ",") if data.has("eccentricity") else "")
	_set_survey_value("ground_reference", link)
	var port_names := PackedStringArray()
	for port: int in data.get("associated_ports", []):
		port_names.append(Sector.site(port).name)
	_set_survey_value("associated_ports", " · ".join(port_names))
	_set_survey_value("orbit_reference", center if not center.is_empty() or surface != "star" else "Неподвижна в системе")
	_gravity_survey(surface, mu, float(data.get("gravity", 0.0)))
	if "gravity_parameter" in physical and mu > 0.0:
		var exponent := floori(log(mu) / log(10.0))
		_set_survey_value("gravity_parameter", "%s × 10^%d м³/с²" % [("%.4f" % (mu / pow(10.0, exponent))).replace(".", ","), exponent])
	var spin := float(data.get("spin", 0.0))
	_set_survey_value("spin", _number_label(rad_to_deg(spin), "°/с", true) if spin != 0.0 else "")
	_set_survey_value("surface", _surface_survey(surface, spin))
	var contact := ""
	if surface == "solid":
		contact = "Уклон до %d° · зазор от грунта %d м · выпустите шасси" % [
			roundi(float(data.landing_max_slope)), roundi(float(data.contact_clearance)),
		]
	_set_survey_value("contact", contact)
	var atmosphere := float(data.get("atmosphere_height", 0.0))
	var atmosphere_text := _distance_label(atmosphere).replace(".", ",") if atmosphere > 0.0 else ""
	if atmosphere_text.is_empty() and surface in ["solid", "ground_pad", "ground_hangar"]:
		atmosphere_text = "Профиля нет"
	_set_survey_value("atmosphere_height", atmosphere_text)
	_set_survey_value("atmosphere_density", ("%.2f" % float(data.get("atmosphere_density", 0.0))).replace(".", ",") if atmosphere > 0.0 else "")
	_set_survey_value("scoop", _scoop_survey(str(data.get("scoop_kind", ""))))
	var resource := str(data.get("resource_name", ""))
	_set_survey_value("resource", "%s · %d ед." % [resource, int(data.get("reserve", 0))] if not resource.is_empty() else "")


static func _mass_survey(mass: float) -> String:
	if mass <= 0.0:
		return ""
	var exponent := floori(log(mass) / log(10.0))
	var quantity := ("%.2f" % (mass / pow(10.0, exponent))).replace(".", ",")
	return "%s × 10^%d кг" % [quantity, exponent]


func _gravity_survey(surface: String, mu: float, gravity: float) -> void:
	var value := ""
	if mu > 0.0:
		value = ("%.3f м/с²" % gravity).replace(".", ",")
	elif surface == "solid":
		value = "Собственного поля в модели нет"
	_set_survey_value("gravity", value)
	_set_survey_value("gravity_parameter", _number_label(mu, "м³/с²") if mu > 0.0 else "")


static func _surface_survey(surface: String, spin: float) -> String:
	match surface:
		"solid": return "Твёрдый грунт · уравняйте скорость с поверхностью"
		"ground_pad": return "Открытая площадка · заход вместе с поверхностью"
		"ground_hangar": return "Ангар · заход вместе с поверхностью"
		"orbital_port": return "Синхронизируйте крен с доком" if spin != 0.0 else "Заход через створ дока"
		"gas": return "Газ · посадки нет"
		"star": return "Посадки нет"
		_: return ""


static func _scoop_survey(kind: String) -> String:
	match kind:
		"star": return "%d–%d м от центра · %d–%d м/с · нужен сборщик" % [
			Sector.SCOOP_INNER, Sector.SCOOP_OUTER, Sector.SCOOP_MIN_SPEED, Sector.SCOOP_SPEED,
		]
		"gas": return "Верхние облака · %d–%d м/с · нужен сборщик" % [Sector.SCOOP_MIN_SPEED, Sector.GAS_SCOOP_SPEED]
		_: return ""


func _set_survey_value(key: String, value: String) -> void:
	var label := _survey_values[key]
	label.get_parent().visible = not value.is_empty()
	label.text = value


func _request_survey() -> void:
	if is_open() and _survey_panel.visible and not _scan_button.disabled:
		survey_requested.emit(_candidate)


func _refresh_rendezvous() -> void:
	_rendezvous_status = _flight.rendezvous_status(_candidate, _rendezvous_gap)
	var status := _rendezvous_status
	var site: int = status.site
	var active: bool = status.active
	var supported := _chart.centers.has(site) and Rendezvous.supports(site)
	var has_point: bool = supported and status.has_point
	_chart.rendezvous = status if has_point else {}
	_rendezvous_target.text = str(Sector.site(site).name) if _chart.centers.has(site) else "Цель не выбрана"
	_rendezvous_stage.text = "Удержание позиции" if status.phase == "hold" else "Автосближение" if active else "Предварительный расчёт"
	var selected_gap: int = status.gap if active else _rendezvous_gap
	for gap: int in _rendezvous_gap_buttons:
		var button := _rendezvous_gap_buttons[gap]
		button.disabled = active or not supported
		button.set_pressed_no_signal(gap == selected_gap)
	_rendezvous_values["eta"].text = _duration_label(float(status.eta)) if has_point else "—"
	_rendezvous_values["distance"].text = _distance_label(float(status.distance)).replace(".", ",") if has_point else "—"
	_rendezvous_values["relative_speed"].text = _number_label(float(status.relative_speed), "м/с") if supported else "—"
	var shift: float = status.point.distance_to(status.predicted) if has_point else 0.0
	_rendezvous_values["shift"].text = _distance_label(shift).replace(".", ",") if has_point and status.eta >= 0.0 else "—"
	_rendezvous_hint.text = str(status.reason)
	_rendezvous_action.text = "Отменить сближение" if active else "Начать сближение"
	_rendezvous_action.disabled = not active and (not supported or not status.allowed)
	_rendezvous_finish.visible = active and status.can_finish
	_rendezvous_finish.text = "Передать на стыковку" if Sector.is_port(site) and not Ground.is_port(site) else "Передать на посадку"
	_chart.queue_redraw()


func _select_rendezvous_gap(gap: int) -> void:
	if not is_open() or not _rendezvous_panel.visible or not _rendezvous_gap_buttons.has(gap):
		return
	if not _rendezvous_gap_buttons[gap].disabled:
		_rendezvous_gap = gap
		_refresh_rendezvous()


func _request_rendezvous() -> void:
	if is_open() and _rendezvous_panel.visible and not _rendezvous_action.disabled:
		rendezvous_requested.emit(int(_rendezvous_status.site), int(_rendezvous_status.gap))


func _request_rendezvous_finish() -> void:
	if is_open() and _rendezvous_finish.is_visible_in_tree() and _rendezvous_status.get("can_finish", false):
		rendezvous_finish_requested.emit()


func _cycle_forecast_horizon() -> void:
	var horizons := [180.0, 600.0, 900.0]
	_forecast_horizon = horizons[(horizons.find(_forecast_horizon) + 1) % horizons.size()]
	_forecast_horizon_button.text = "Прогноз: %d мин · изменить" % roundi(_forecast_horizon / 60.0)
	_forecast_cache.clear()
	_refresh_trajectory()


func _request_gravity_model() -> void:
	if is_open() and _trajectory_panel.visible and not _gravity_model_button.disabled:
		# Sum → DOS (when available) → Hill → Sum. Old saves keep their mode.
		var available := Sector.has_dos_system(_flight.system_id)
		var historical: bool = available and not _flight.local_gravity
		gravity_model_requested.emit(not _flight.local_gravity or (available and _flight.dos_coast != null), historical)


func refresh_gravity_model() -> void:
	_forecast_cache.clear()
	_refresh_trajectory()


func _update_solar_focus_choices() -> void:
	if not _solar_targets.visible:
		return
	# Choose a body on the chart or in the searchable list before using it as a reference.
	for id: int in _focus_buttons:
		_focus_buttons[id].visible = id in [-1, _candidate, _orbit_focus]


func _refresh_trajectory() -> void:
	if _flight == null:
		return
	_update_solar_focus_choices()
	if not _forecast_cache.has(_orbit_focus):
		_forecast_cache[_orbit_focus] = {
			"status": _flight.orbit_status(_orbit_focus),
			"forecast": _flight.orbit_forecast(_orbit_focus, _forecast_horizon),
		}
	var entry := _forecast_cache[_orbit_focus]
	var status: Dictionary = entry.status
	var forecast: Dictionary = entry.forecast
	var stellar := Sector.is_star(_orbit_focus)
	var moving_reference := Orbit.period(_orbit_focus) > 0.0
	_chart.orbit_focus = _orbit_focus
	_chart.forecast = forecast.relative_points if moving_reference else forecast.points
	_chart.system_forecast = forecast.points if moving_reference else PackedVector3Array()
	_chart.forecast_impact = int(forecast.impact)
	var maneuver: bool = status.maneuver
	_gravity_model_button.text = "Поле: главное тело" if _flight.local_gravity else "Поле: суммарное"
	if _flight.dos_coast != null and Sector.has_dos_system(_flight.system_id):
		_gravity_model_button.text = "Поле: DOS"
	_gravity_model_button.disabled = maneuver or _flight.jump_seconds_left > 0.0
	for id: int in _focus_buttons:
		var button := _focus_buttons[id]
		button.disabled = maneuver
		button.set_pressed_no_signal(id == _orbit_focus or (id == -1 and _orbit_focus == _star_focus))
	match str(status.classification):
		"bound": _orbit_state.text = "Связанная орбита"
		"escape": _orbit_state.text = "Незамкнутая траектория"
		_: _orbit_state.text = "Орбита не рассчитана"
	_orbit_reference.text = ("Радиусы от центра звезды «%s»" if stellar else "Радиусы от центра тела «%s»") % status.name
	if int(forecast.gravity_body) >= 0:
		_orbit_reference.text += "\nГлавное тело — %s" % Sector.site(forecast.gravity_body).name
	var measurable: bool = status.classification != "unavailable"
	for key: String in ["radius", "periapsis", "apoapsis"]:
		var radius := float(status[key])
		var show_radius := (key == "radius" or measurable) and radius >= 0.0 and is_finite(radius)
		_orbit_values[key].text = _distance_label(radius).replace(".", ",") if show_radius else "—"
	_orbit_values["radial_speed"].text = _number_label(float(status.radial_speed), "м/с", true) if measurable else "—"
	_orbit_values["relative_speed"].text = _number_label(float(status.relative_speed), "м/с") if measurable else "—"
	_orbit_values["circular_speed"].text = _number_label(float(status.circular_speed), "м/с")
	var eccentricity := float(status.eccentricity)
	_orbit_values["eccentricity"].text = ("%.3f" % eccentricity).replace(".", ",") if measurable and eccentricity >= 0.0 and is_finite(eccentricity) else "—"
	_orbit_values["period"].text = _duration_label(float(status.period)) if measurable else "—"
	_forecast_summary.add_theme_color_override("font_color", INTERCEPT if _chart.forecast_impact >= 0 else TRAJECTORY)
	_forecast_summary.text = "Прогноз без тяги недоступен"
	if _chart.forecast.size() >= 2 or _chart.forecast_impact >= 0:
		var duration := _duration_label(float(forecast.seconds))
		_forecast_summary.text = "Прогноз без тяги · %s" % duration
		if forecast.get("dos_active", false):
			_forecast_summary.text += ("\nDOS · отключите стабилизацию" if _flight.flight_assist
				else "\nИнерционный полёт по модели DOS")
		elif _flight.dos_coast != null and Sector.has_dos_system(_flight.system_id):
			_forecast_summary.text += "\nЗдесь действует местное поле"
		elif forecast.integration_policy == "hill_frame_f603_verlet_v3" and forecast.gravity_body >= 0 \
				and (int(Sector.site(forecast.gravity_body).get("dos_gravity", 0)) & 0x7fff) > 0:
			_forecast_summary.text += "\nТяготение по DOS в масштабе полёта"
		if float(forecast.gravity_radius) > 0.0:
			_forecast_summary.text += "\nРадиус области тяготения · %s" % _distance_label(forecast.gravity_radius).replace(".", ",")
		if int(forecast.next_gravity_body) >= 0:
			_forecast_summary.text += "\nПереход к «%s» через %s" % [
				Sector.site(forecast.next_gravity_body).name, _duration_label(forecast.next_gravity_seconds)]
		if _chart.forecast_impact >= 0:
			_forecast_summary.text += "\nСтолкновение с объектом «%s»" % Sector.site(_chart.forecast_impact).name
		if moving_reference and float(forecast.closest_seconds) > 0.01 and _chart.forecast_impact != _orbit_focus:
			var distance := _distance_label(float(forecast.closest_distance)).replace(".", ",")
			var time := _duration_label(float(forecast.closest_seconds))
			_forecast_summary.text += "\nБлиже всего к центру · %s через %s" % [distance, time]
	var approach_min := float(status.approach_min)
	var approach_max := float(status.approach_max)
	_orbit_window.visible = not stellar and approach_min >= 0.0 and approach_max > approach_min and is_finite(approach_max)
	if _orbit_window.visible:
		_orbit_window.text = "Радиус манёвра · %d–%d м" % [ceili(approach_min), floori(approach_max)]
	_orbit_button.text = "Отменить манёвр" if maneuver else "Круговая орбита"
	_orbit_button.disabled = not maneuver and not status.allowed
	_orbit_note.text = str(status.reason) if _orbit_button.disabled else "Нужно Δv %s" % _number_label(float(status.delta_v), "м/с")
	if maneuver:
		_orbit_note.text = "Разворот на манёвр" if status.maneuver_phase == "turn" else "Корректируем скорость"
	_refresh_frame()
	_chart.queue_redraw()


func _refresh_frame() -> void:
	var frame: Dictionary = _flight.frame_status()
	var name := "система" if int(frame.reference) < 0 else "«%s»" % frame.name
	if frame.surface:
		name = "поверхность %s" % name
	if frame.rotating:
		name = "вращение «%s»" % frame.name
	if frame.mode == "auto":
		name = "Авто · %s" % name
	elif frame.mode == "system":
		name = "Система"
	_frame_label.text = "Кадр полёта · %s" % name
	_frame_button.text = "Кадр системы" if _frame_focus < 0 else "Кадр тела"
	_frame_button.disabled = not frame.available or (int(frame.choice) == _frame_focus and not frame.rotating)
	_frame_rotation_button.visible = _flight.can_rotate_reference(_frame_focus)
	_frame_rotation_button.disabled = not frame.available or (int(frame.choice) == _frame_focus and frame.rotating)
	var proposed := "системы" if _frame_focus < 0 else "«%s»" % _flight.target_name(_frame_focus)
	_frame_button.tooltip_text = "Использовать кадр %s для ручного пилотирования" % proposed if frame.available else "Кадр можно переключить в полёте"


func _select_orbit_focus(id: int) -> void:
	if not is_open() or not _trajectory_panel.visible or _flight.orbit_maneuver:
		return
	var body := _star_focus if id == -1 else id
	if not _focus_buttons.has(id) or not _chart.centers.has(body):
		return
	_orbit_focus = body
	_frame_focus = body
	_trajectory_scroll.scroll_vertical = 0
	_refresh_trajectory()


func _request_frame() -> void:
	if is_open() and _trajectory_panel.visible and not _frame_button.disabled:
		frame_selected.emit(_frame_focus)
		if is_open():
			_refresh_frame()


func _request_rotating_frame() -> void:
	if is_open() and _trajectory_panel.visible and _frame_rotation_button.visible and not _frame_rotation_button.disabled:
		frame_rotation_selected.emit(_frame_focus)
		if is_open():
			_refresh_frame()


func _request_orbit() -> void:
	if is_open() and _trajectory_panel.visible and not _orbit_button.disabled:
		orbit_requested.emit(_orbit_focus)


func _current_site() -> int:
	if _flight.docked >= 0:
		return _flight.docked
	return _flight.landed_site


func _chart_mouse_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT or event.pressed:
		return
	var site_id := _chart.site_at(event.position)
	if site_id != -1:
		_select_site(site_id)


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	var scroll := _survey_scroll if _survey_panel.visible else _trajectory_scroll
	if _solar_targets.is_visible_in_tree():
		scroll = _solar_scroll
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if _solar_search_input(touch):
			get_viewport().set_input_as_handled()
			return
		if touch.pressed and not touch.canceled:
			var button := _button_at(touch.position)
			if scroll == _solar_scroll and _scroll_touch < 0 and scroll.get_global_rect().has_point(touch.position):
				_scroll_touch = touch.index
				_solar_scroll_origin = touch.position.y
				_solar_scroll_start = scroll.scroll_vertical
				_solar_scroll_dragged = false
			if button != null:
				_touches[touch.index] = button
			elif _scroll_touch < 0 and scroll.is_visible_in_tree() and scroll.get_global_rect().has_point(touch.position):
				_scroll_touch = touch.index
			elif _chart.get_global_rect().has_point(touch.position):
				var id := _chart_site_at(touch.position)
				if id != -1:
					_touch_sites[touch.index] = id
		else:
			var button: Button = _touches.get(touch.index)
			var id: int = _touch_sites.get(touch.index, -1)
			_touches.erase(touch.index)
			_touch_sites.erase(touch.index)
			if touch.index == _scroll_touch:
				_scroll_touch = -1
			if not touch.canceled:
				if button != null and button == _button_at(touch.position):
					button.pressed.emit()
				elif id != -1 and id == _chart_site_at(touch.position):
					_select_site(id)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _solar_search_touch and not _solar_search.get_global_rect().has_point(event.position):
			_solar_search_touch = -1
		if event.index == _scroll_touch and scroll.is_visible_in_tree():
			if scroll == _solar_scroll:
				var offset: float = _solar_scroll_origin - event.position.y
				_solar_scroll_dragged = _solar_scroll_dragged or absf(offset) > SOLAR_SCROLL_THRESHOLD
				if _solar_scroll_dragged:
					_touches.erase(event.index)
					scroll.scroll_vertical = maxi(0, _solar_scroll_start + roundi(offset))
			else:
				scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - roundi(event.relative.y))
		get_viewport().set_input_as_handled()


func _solar_search_input(touch: InputEventScreenTouch) -> bool:
	var over_search := _solar_search.is_visible_in_tree() and _solar_search.get_global_rect().has_point(touch.position)
	if touch.pressed and not touch.canceled and over_search and _solar_search_touch < 0:
		_solar_search_touch = touch.index
		return true
	if touch.index == _solar_search_touch and not touch.pressed:
		_solar_search_touch = -1
		if over_search and not touch.canceled:
			_focus_solar_search()
		return true
	if touch.pressed and not over_search:
		_release_solar_search()
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_touches.clear()
		_touch_sites.clear()
		_scroll_touch = -1
		_solar_search_touch = -1


func _button_at(point: Vector2) -> Button:
	for button: Button in [
		_select_button, _frame_button, _frame_rotation_button, _orbit_button, _rendezvous_action, _rendezvous_finish,
		_scan_button, _view_button, _vicinity_button, _trajectory_button, _rendezvous_button, _survey_button, _close_button,
		_forecast_horizon_button, _gravity_model_button, _solar_clear, _ports_filter,
	]:
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point):
			return button
	for button: Button in _focus_buttons.values():
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point):
			return button
	for button: Button in _rendezvous_gap_buttons.values():
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point):
			return button
	if _solar_targets.is_visible_in_tree() and not _solar_scroll.get_global_rect().has_point(point):
		return null
	for button: Button in _site_buttons.values():
		if button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return button
	return null


func _chart_site_at(point: Vector2) -> int:
	var local := _chart.get_global_transform_with_canvas().affine_inverse() * point
	return _chart.site_at(local)


func _size_changed() -> void:
	var safe_insets := Vector4(24, 20, 24, 20)
	if OS.get_name() == "Android":
		var window_size := Vector2(DisplayServer.window_get_size())
		var map_size := get_viewport().get_visible_rect().size
		var safe_area := DisplayServer.get_display_safe_area()
		if window_size.x > 0 and window_size.y > 0 and safe_area.has_area():
			var scale := map_size / window_size
			safe_insets.x += maxf(0.0, safe_area.position.x * scale.x)
			safe_insets.y += maxf(0.0, safe_area.position.y * scale.y)
			safe_insets.z += maxf(0.0, (window_size.x - safe_area.end.x) * scale.x)
			safe_insets.w += maxf(0.0, (window_size.y - safe_area.end.y) * scale.y)
	_insets.add_theme_constant_override("margin_left", int(safe_insets.x))
	_insets.add_theme_constant_override("margin_top", int(safe_insets.y))
	_insets.add_theme_constant_override("margin_right", int(safe_insets.z))
	_insets.add_theme_constant_override("margin_bottom", int(safe_insets.w))
	var compact := get_viewport().get_visible_rect().size.x <= 1000
	_here.custom_minimum_size.x = 78 if compact else 178
	_title.add_theme_font_size_override("font_size", 19 if compact else 32)
	for button: Button in [_vicinity_button, _view_button, _trajectory_button, _rendezvous_button, _survey_button, _close_button]:
		button.add_theme_font_size_override("font_size", 15 if compact else 17)
		button.custom_minimum_size.x = 75 if compact else 106
	_chart.queue_redraw()


static func _distance_label(meters: float) -> String:
	return "%d м" % roundi(meters) if meters < 1000.0 else "%.1f км" % (meters / 1000.0)


static func _number_label(value: float, units: String, signed := false) -> String:
	if not is_finite(value) or (value < 0.0 and not signed):
		return "—"
	var prefix := "+" if signed and value >= 0.05 else "−" if value <= -0.05 else ""
	return prefix + ("%.1f" % absf(value)).replace(".", ",") + " " + units


static func _duration_label(seconds: float) -> String:
	if seconds < 0.0 or not is_finite(seconds):
		return "—"
	if seconds >= 3600.0:
		return ("%.1f ч" % (seconds / 3600.0)).replace(".", ",")
	var whole := roundi(seconds)
	return "%d мин %02d с" % [floori(whole / 60.0), whole % 60] if whole >= 60 else "%d с" % whole


static func _physical_duration_label(seconds: float) -> String:
	if seconds >= 2.0 * 365.25 * 86400.0:
		return ("%.3f" % (seconds / (365.25 * 86400.0))).replace(".", ",") + " г."
	if seconds >= 86400.0:
		return ("%.3f сут" % (seconds / 86400.0)).replace(".", ",")
	return _duration_label(seconds)


static func _label(parent: Container, caption: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


static func _button(parent: Container, caption: String, height: float) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = height
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_pressed_color", MINT)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _panel_style(Color("102632"), Color("21404e"), 8, 9))
	button.add_theme_stylebox_override("hover", _panel_style(Color("163743"), BORDER, 8, 9))
	button.add_theme_stylebox_override("pressed", _panel_style(Color("1b454d"), MINT, 8, 9))
	button.add_theme_stylebox_override("disabled", _panel_style(Color("0e2630"), BORDER, 8, 9))
	parent.add_child(button)
	return button


static func _panel_style(fill: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding / 2.0
	style.content_margin_bottom = padding / 2.0
	return style


class SectorChart extends Control:
	const GRID := Color("233c48")
	const EDGE := Color("426775")
	const CHART_BACKGROUND := Color("0b1a25")
	const ORBIT_COLOR := Color("78b0daae")
	const SYSTEM_FORECAST_COLOR := Color("a1b2be")
	const STAR_PLANE_COLOR := Color("496879")
	const PLOT_MARGIN := Vector2(63, 42)
	const CONTACT_COLORS := {
		"trader": Color("8fe9db"),
		"patrol": Color("90c6ff"),
		"raider": Color("ff978c"),
		"convoy": Color("ffd081"),
		"signal": Color("ffd396"),
		"worksite": Color("ffc077"),
	}

	var ship_position := Vector3.ZERO
	var ship_heading := Vector3.FORWARD
	var ship_height := ""
	var star_plane_y := 0.0
	var center_of_mass := Vector3.INF
	var inner_centers := {}
	var stellar_orbits: Dictionary[int, PackedVector3Array] = {}
	var side_view := false
	var centers: Dictionary[int, Vector3] = {}
	var zoom_host := -1
	var zoom_sites: Dictionary[int, Vector3] = {}
	var active_site := -1
	var selected_site := -1
	var haven_site := -1
	var thargoid_ports: Dictionary[int, int] = {}
	var border_alerts: Dictionary[int, String] = {}
	var orbit := PackedVector3Array()
	var orbit_caption := ""
	var orbit_focus := -1
	var forecast := PackedVector3Array()
	var system_forecast := PackedVector3Array()
	var forecast_visible := false
	var forecast_impact := -1
	var rendezvous_visible := false
	var rendezvous: Dictionary = {}
	var traffic: Array[Dictionary] = []
	var order_convoy := ""
	var order_color := MINT
	var freight_contact := ""
	var freight_peer := -1

	func _ready() -> void:
		clip_contents = true
		resized.connect(queue_redraw)

	func _plot_bounds() -> Rect2:
		return Rect2(PLOT_MARGIN, (size - 2.0 * PLOT_MARGIN).max(Vector2.ONE))

	func _bounds_xz() -> Rect2:
		return _bounds_for_plane(false)

	func _bounds() -> Rect2:
		return _bounds_for_plane(true) if side_view else _bounds_xz()

	func _bounds_for_plane(side: bool) -> Rect2:
		if zoom_host >= 0:
			var host := centers[zoom_host]
			var radius := float(Sector.site(zoom_host).radius) * 1.20
			for point: Vector3 in zoom_sites.values():
				radius = maxf(radius, point.distance_to(host))
			if zoom_host != selected_site:
				for point: Vector3 in orbit:
					radius = maxf(radius, point.distance_to(host))
			return Rect2(_plane_point(host, side) - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		var minimum := Vector2(INF, INF)
		var maximum := Vector2(-INF, -INF)
		var positions: Array[Vector3] = centers.values()
		if side:
			positions.append(ship_position)
		if side or center_of_mass.is_finite() or Sector.is_streamed_gas_moon(selected_site) or Sector.is_strategy_port(selected_site) \
			or Sector.is_dos_site(selected_site) \
			or (selected_site >= 0 and Sector.is_astronomical_system(Sector.system_of_site(selected_site))):
			for orbit_point: Vector3 in orbit:
				positions.append(orbit_point)
		for points: PackedVector3Array in stellar_orbits.values():
			for orbit_point: Vector3 in points:
				positions.append(orbit_point)
		if rendezvous_visible and not rendezvous.is_empty():
			positions.append(rendezvous.point)
			if rendezvous.eta >= 0.0:
				positions.append(rendezvous.predicted)
		for contact: Dictionary in traffic:
			if side or contact.role in ["signal", "worksite"] or (not freight_contact.is_empty() and contact.get("id", "") == freight_contact):
				positions.append(contact.position)
			if contact.role == "convoy":
				positions.append(contact.route_start)
				positions.append(contact.route_end)
		for position_3d: Vector3 in positions:
			var point := _plane_point(position_3d, side)
			minimum = minimum.min(point)
			maximum = maximum.max(point)
		var atmosphere := _atmosphere_outline()
		if not atmosphere.is_empty():
			var center := _plane_point(centers[atmosphere.site], side)
			var radius := Vector2.ONE * float(atmosphere.outer_radius)
			minimum = minimum.min(center - radius)
			maximum = maximum.max(center + radius)
		return Rect2(minimum, (maximum - minimum).max(Vector2.ONE))

	func _atmosphere_outline() -> Dictionary:
		var site := selected_site
		if forecast_visible and not Atmosphere.profile(orbit_focus).is_empty():
			site = orbit_focus
		elif rendezvous_visible and not rendezvous.is_empty():
			site = int(rendezvous.site)
		if not centers.has(site):
			return {}
		var atmosphere := Atmosphere.profile(site)
		if atmosphere.is_empty():
			return {}
		var radius := float(Sector.site(site).radius)
		var tint: Color = atmosphere.color
		return {
			"site": site, "inner_radius": radius, "outer_radius": radius + float(atmosphere.height),
			"color": tint.lightened(0.24),
		}

	static func _plane_point(position_3d: Vector3, side: bool) -> Vector2:
		# East points right in both views. The side view replaces north with elevation.
		return Vector2(position_3d.x, -position_3d.y if side else position_3d.z)

	func _project(position_3d: Vector3, plot: Rect2, bounds: Rect2) -> Vector2:
		var ratio := minf(plot.size.x / bounds.size.x, plot.size.y / bounds.size.y)
		return plot.get_center() + (_plane_point(position_3d, side_view) - bounds.get_center()) * ratio

	func site_at(point: Vector2) -> int:
		if centers.is_empty() or not Rect2(Vector2.ZERO, size).has_point(point):
			return -1
		var best := -1
		var distance := 30.0
		var plot := _plot_bounds()
		var bounds := _bounds()
		for id: int in (zoom_sites if zoom_host >= 0 else centers):
			var marker := _project(centers[id], plot, bounds)
			var separation := point.distance_to(marker)
			if separation < distance:
				best = id
				distance = separation
		return best

	func _draw() -> void:
		var area := Rect2(Vector2.ZERO, size)
		draw_rect(area, CHART_BACKGROUND)
		if centers.is_empty():
			return
		draw_rect(area.grow(-0.5), EDGE, false, 1.0)
		for x in range(28, int(size.x), 48):
			draw_line(Vector2(x, 1), Vector2(x, size.y - 1), GRID)
		for y in range(24, int(size.y), 48):
			draw_line(Vector2(1, y), Vector2(size.x - 1, y), GRID)
		var font := ThemeDB.fallback_font
		var plot := _plot_bounds()
		var bounds := _bounds()
		var zoomed := zoom_host >= 0
		var points := zoom_sites if zoomed else centers
		if zoomed:
			var body := Sector.site(zoom_host)
			var center := _project(centers[zoom_host], plot, bounds)
			var radius := float(body.radius) * minf(plot.size.x, plot.size.y) / bounds.size.x
			draw_circle(center, radius, Color(body.accent, 0.13), true, -1.0, true)
			draw_arc(center, radius, 0.0, TAU, 96, Color(body.accent, 0.70), 1.4, true)
		var plane_y := _project(Vector3(0.0, star_plane_y, 0.0), plot, bounds).y
		if side_view and not zoomed:
			draw_dashed_line(Vector2(1.0, plane_y), Vector2(size.x - 1.0, plane_y), STAR_PLANE_COLOR, 1.2, 7.0, true, true)
		var atmosphere := _atmosphere_outline()
		if not atmosphere.is_empty():
			_draw_atmosphere(atmosphere, plot, bounds)
		for id: int in stellar_orbits:
			if not zoomed and id != selected_site:
				_draw_orbit(stellar_orbits[id], plot, bounds, Color(Sector.site(id).accent, 0.48), 1.2)
		if selected_site != zoom_host:
			_draw_orbit(orbit, plot, bounds, ORBIT_COLOR, 1.7)
		if forecast_visible:
			if not system_forecast.is_empty():
				_draw_forecast(system_forecast, plot, bounds, SYSTEM_FORECAST_COLOR, true)
			if not forecast.is_empty():
				_draw_forecast(forecast, plot, bounds, TRAJECTORY, system_forecast.is_empty())
		var ship := _project(ship_position, plot, bounds)
		var ship_visible := not zoomed or area.grow(-12.0).has_point(ship)
		ship = ship.clamp(Vector2(18, 35), size - Vector2(18, 28))
		if side_view and not zoomed:
			draw_line(ship, Vector2(ship.x, plane_y), Color(STAR_PLANE_COLOR, 0.72), 1.0, true)
		var has_rendezvous := rendezvous_visible and not rendezvous.is_empty()
		if has_rendezvous:
			_draw_rendezvous(plot, bounds, ship)
		if not has_rendezvous and ship_visible and points.has(active_site):
			_draw_course(ship, _project(centers[active_site], plot, bounds), Color("4d928c"), 1.5)
		if not has_rendezvous and ship_visible and points.has(selected_site) and selected_site != active_site:
			_draw_course(ship, _project(centers[selected_site], plot, bounds), Color("d9a569"), 1.8)
		var view_caption := "ВИД СБОКУ · XY" if side_view else "ВИД СВЕРХУ · XZ"
		var ship_caption := "▲  Корабль" if ship_visible else "Корабль за рамкой"
		if side_view and not zoomed:
			ship_caption += " · Высота %s" % ship_height
		var ship_legend_width := font.get_string_size(ship_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 22.0
		var label_boxes: Array[Rect2] = [Rect2(11, 10, 148, 24), Rect2(11, size.y - 32, ship_legend_width, 24)]
		for box: Rect2 in label_boxes:
			draw_rect(box, CHART_BACKGROUND)
		draw_string(font, Vector2(18, 28), view_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, EDGE.lightened(0.32))
		draw_string(font, Vector2(18, size.y - 14), ship_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
		if forecast_visible and forecast.size() >= 2:
			var relative := not system_forecast.is_empty()
			var caption := "Относительно тела" if relative else "Прогноз без тяги"
			var legend := _draw_line_legend(font, 165.0, caption, TRAJECTORY)
			label_boxes.append(legend)
			if relative:
				label_boxes.append(_draw_line_legend(font, legend.end.x + 6.0, "В системе", SYSTEM_FORECAST_COLOR))
		elif has_rendezvous:
			label_boxes.append(_draw_rendezvous_legend(font, 165.0, "Точка сейчас", SYSTEM_FORECAST_COLOR, false))
			if rendezvous.eta >= 0.0:
				label_boxes.append(_draw_rendezvous_legend(font, label_boxes[-1].end.x + 6.0, "Точка встречи", RENDEZVOUS, true))
		if not atmosphere.is_empty():
			var y := 37.0 if forecast_visible or has_rendezvous else 10.0
			var caption := "Граница атмосферы · %s" % Sector.site(atmosphere.site).name
			label_boxes.append(_draw_line_legend(font, 165.0, caption, atmosphere.color, y))
		if side_view and not zoomed:
			var plane_label_y := plane_y - 30.0 if plane_y >= 66.0 else plane_y + 6.0
			var plane_caption := "Плоскость барицентра" if center_of_mass.is_finite() else "Плоскость звезды"
			var plane_legend := Rect2(11.0, plane_label_y, 185.0 if center_of_mass.is_finite() else 145.0, 24.0)
			label_boxes.append(plane_legend)
			draw_rect(plane_legend, CHART_BACKGROUND)
			draw_string(font, plane_legend.position + Vector2(7, 17), plane_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
		if not orbit_caption.is_empty() and selected_site != zoom_host:
			var width := font.get_string_size(orbit_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 40.0
			var legend := Rect2(size.x - width - 11.0, 10, width, 24)
			label_boxes.append(legend)
			draw_rect(legend, CHART_BACKGROUND)
			var swatch := legend.position + Vector2(6, 12)
			draw_line(swatch, swatch + Vector2(20, 0), ORBIT_COLOR, 1.7, true)
			draw_string(font, legend.position + Vector2(32, 17), orbit_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
		if points.has(selected_site) and points.has(freight_peer):
			_draw_course(_project(centers[selected_site], plot, bounds), _project(centers[freight_peer], plot, bounds), Color(MINT, 0.48), 1.35)
		if not zoomed:
			_draw_traffic(font, plot, bounds, ship, label_boxes)
		for center: Vector3 in points.values():
			var point := _project(center, plot, bounds)
			label_boxes.append(Rect2(point - Vector2(15, 15), Vector2(30, 30)))
		if not zoomed and center_of_mass.is_finite():
			var mass_marker := _project(center_of_mass, plot, bounds)
			draw_line(mass_marker - Vector2(5, 0), mass_marker + Vector2(5, 0), MUTED, 1.5, true)
			draw_line(mass_marker - Vector2(0, 5), mass_marker + Vector2(0, 5), MUTED, 1.5, true)
			_draw_site_label(font, "Барицентр", mass_marker, label_boxes)
			for index: int in inner_centers:
				var marker := _project(inner_centers[index], plot, bounds)
				draw_circle(marker, 4.0, MUTED, false, 1.5, true)
				_draw_site_label(font, "ЦМ №%d" % index, marker, label_boxes)
		# Whole-system views can place several moons and ports in one pixel.
		# Give the selected label first choice of space and its marker the top layer.
		var draw_order := points.keys()
		if centers.size() > 10 and centers.has(selected_site):
			draw_order.erase(selected_site)
			draw_order.append(selected_site)
			_draw_site_label(font, str(Sector.site(selected_site).name), _project(centers[selected_site], plot, bounds), label_boxes, true)
		for id: int in draw_order:
			var entry = Sector.site(id)
			var marker := _project(centers[id], plot, bounds)
			var tint: Color = entry.accent
			if has_rendezvous and rendezvous.site == id:
				draw_arc(marker, 28.0, 0.0, TAU, 36, RENDEZVOUS, 1.7, true)
			if forecast_visible and orbit_focus == id:
				for quarter in range(4):
					var start_angle := quarter * TAU / 4.0 + 0.14
					draw_arc(marker, 28.0, start_angle, start_angle + 1.29, 12, TRAJECTORY, 1.7, true)
			if active_site == id:
				draw_arc(marker, 17, 0, TAU, 32, MINT, 1.2, true)
			if selected_site == id:
				draw_arc(marker, 23, 0, TAU, 32, Color("f5ca8d"), 1.7, true)
			if id == haven_site:
				draw_colored_polygon(PackedVector2Array([marker + Vector2(0, -13),
					marker + Vector2(13, 10), marker + Vector2(-13, 10)]), INTERCEPT)
				draw_line(marker - Vector2(0, 5), marker + Vector2(0, 2), CHART_BACKGROUND, 2.5, true)
				draw_circle(marker + Vector2(0, 6), 1.5, CHART_BACKGROUND, true, -1.0, true)
			elif thargoid_ports.has(id):
				draw_circle(marker, 10.0, CHART_BACKGROUND, true, -1.0, true)
				var ring := INTERCEPT if border_alerts.has(id) else THARGOID
				draw_arc(marker, 11.0, PI / 8.0, TAU + PI / 8.0, 9, ring, 2.0, true)
				if border_alerts.has(id):
					draw_line(marker + Vector2(0, -19), marker + Vector2(0, -14), INTERCEPT, 3.0, true)
				draw_circle(marker, 4.0, THARGOID, true, -1.0, true)
			elif Ground.is_port(id):
				var deck := Rect2(marker - Vector2(7, 6), Vector2(14, 12))
				var enclosed := Ground.is_hangar(id)
				draw_rect(deck, tint, enclosed, -1.0 if enclosed else 1.8, not enclosed)
				draw_line(marker - Vector2(2.5, 0.0), marker + Vector2(2.5, 0.0), CHART_BACKGROUND if enclosed else tint, 1.5, true)
			elif entry.kind == "port":
				draw_rect(Rect2(marker - Vector2(7, 7), Vector2(14, 14)), tint)
			elif entry.kind == "star":
				draw_circle(marker, 7.0, tint, true, -1.0, true)
				for ray in range(8):
					var direction := Vector2.from_angle(ray * TAU / 8.0)
					draw_line(marker + direction * 10.0, marker + direction * 14.0, tint, 1.7, true)
			elif entry.kind == "comet":
				draw_line(marker - Vector2(16, -10), marker, tint, 2.0, true)
				draw_circle(marker, 7.0, tint, true, -1.0, true)
			elif entry.kind == "moon":
				draw_circle(marker, 9.0, tint, true, -1.0, true)
			elif entry.kind == "planet":
				draw_circle(marker, 12.0, tint, true, -1.0, true)
				draw_line(marker + Vector2(-10, 4), marker + Vector2(10, -4), tint.darkened(0.34), 2.5, true)
				draw_arc(marker, 12.0, 0.0, TAU, 32, tint.lightened(0.38), 1.4, true)
			elif entry.kind == "gas":
				var ringed: bool = entry.get("rings", false) and Sector.is_streamed_gas_giant(id)
				if ringed:
					_draw_ring_half(marker, tint, PI)
				draw_circle(marker, 13.0, tint, true, -1.0, true)
				for stripe: int in [-5, 0, 5]:
					draw_line(marker + Vector2(-11, stripe), marker + Vector2(11, stripe), tint.darkened(0.34), 1.7, true)
				draw_arc(marker, 13.0, 0.0, TAU, 36, tint.lightened(0.32), 1.4, true)
				if ringed:
					_draw_ring_half(marker, tint, 0.0)
			else:
				draw_colored_polygon(PackedVector2Array([marker + Vector2(-8, 3), marker + Vector2(-3, -8), marker + Vector2(7, -3), marker + Vector2(6, 7)]), tint)
			if centers.size() <= 10 or id != selected_site:
				_draw_site_label(font, str(entry.name), marker, label_boxes)
		for contact: Dictionary in traffic:
			var contact_id := str(contact.get("id", ""))
			if not zoomed and not contact_id.is_empty() and (contact_id == order_convoy or contact_id == freight_contact):
				var point := _project(contact.position, plot, bounds)
				_draw_site_label(font, str(contact.name), point, label_boxes)
		if ship_visible:
			_draw_ship(ship)

	func _draw_ring_half(marker: Vector2, tint: Color, start: float) -> void:
		draw_set_transform(marker, -0.25, Vector2(1.0, 0.34))
		draw_arc(Vector2.ZERO, 19.0, start, start + PI, 20, tint.lightened(0.44), 2.2, true)
		draw_set_transform(Vector2.ZERO)

	func _draw_orbit(points: PackedVector3Array, plot: Rect2, bounds: Rect2, color: Color, width: float) -> void:
		if points.size() < 2:
			return
		var track := PackedVector2Array()
		track.resize(points.size())
		for index in points.size():
			track[index] = _project(points[index], plot, bounds)
		draw_polyline(track, color, width, true)

	func _draw_atmosphere(atmosphere: Dictionary, plot: Rect2, bounds: Rect2) -> void:
		var center: Vector3 = centers[atmosphere.site]
		var marker := _project(center, plot, bounds)
		var inner := _project(center + Vector3.RIGHT * float(atmosphere.inner_radius), plot, bounds).distance_to(marker)
		var outer := _project(center + Vector3.RIGHT * float(atmosphere.outer_radius), plot, bounds).distance_to(marker)
		var tint: Color = atmosphere.color
		draw_arc(marker, (inner + outer) * 0.5, 0.0, TAU, 64, Color(tint, 0.12), outer - inner, true)
		draw_arc(marker, outer, 0.0, TAU, 64, tint, 1.6, true)

	func _draw_line_legend(font: Font, x: float, caption: String, color: Color, y := 10.0) -> Rect2:
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 40.0
		var legend := Rect2(x, y, width, 24.0)
		draw_rect(legend, CHART_BACKGROUND)
		draw_line(legend.position + Vector2(7, 12), legend.position + Vector2(25, 12), color, 2.0, true)
		draw_string(font, legend.position + Vector2(32, 17), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
		return legend

	func _draw_rendezvous(plot: Rect2, bounds: Rect2, ship: Vector2) -> void:
		var current := _project(rendezvous.point, plot, bounds)
		if rendezvous.eta < 0.0:
			_draw_rendezvous_point(current, SYSTEM_FORECAST_COLOR, false)
			return
		var predicted := _project(rendezvous.predicted, plot, bounds)
		if current.distance_squared_to(predicted) > 16.0:
			draw_dashed_line(current, predicted, SYSTEM_FORECAST_COLOR, 1.4, 5.0, true, true)
			_draw_rendezvous_point(current, SYSTEM_FORECAST_COLOR, false)
		_draw_course(ship, predicted, RENDEZVOUS, 1.9)
		_draw_rendezvous_point(predicted, RENDEZVOUS, true)

	func _draw_rendezvous_legend(font: Font, x: float, caption: String, color: Color, filled: bool) -> Rect2:
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 32.0
		var legend := Rect2(x, 10.0, width, 24.0)
		draw_rect(legend, CHART_BACKGROUND)
		_draw_rendezvous_point(legend.position + Vector2(12.0, 12.0), color, filled)
		draw_string(font, legend.position + Vector2(24.0, 17.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
		return legend

	func _draw_rendezvous_point(point: Vector2, color: Color, filled: bool) -> void:
		var mark := PackedVector2Array([
			point + Vector2.UP * 6.0, point + Vector2.RIGHT * 6.0,
			point + Vector2.DOWN * 6.0, point + Vector2.LEFT * 6.0,
		])
		if filled:
			draw_colored_polygon(mark, color)
		else:
			mark.append(mark[0])
			draw_polyline(mark, color, 1.5, true)

	func _draw_forecast(points: PackedVector3Array, plot: Rect2, bounds: Rect2, color: Color, mark_impact: bool) -> void:
		var track := PackedVector2Array()
		track.resize(points.size())
		for index in points.size():
			track[index] = _project(points[index], plot, bounds)
		if track.size() >= 2:
			draw_polyline(track, color, 2.0, true)
		var finish := track[track.size() - 1]
		if not Rect2(Vector2.ZERO, size).grow(-5.0).has_point(finish):
			return
		if not mark_impact or forecast_impact < 0:
			draw_circle(finish, 3.5, color, true, -1.0, true)
		else:
			draw_line(finish - Vector2(4, 4), finish + Vector2(4, 4), INTERCEPT, 2.0, true)
			draw_line(finish - Vector2(4, -4), finish + Vector2(4, -4), INTERCEPT, 2.0, true)

	func _draw_ship(position_2d: Vector2) -> void:
		var heading := _plane_point(ship_heading, side_view)
		if heading.length_squared() < 0.001:
			draw_arc(position_2d, 6.0, 0.0, TAU, 18, TEXT, 1.5, true)
			draw_circle(position_2d, 2.0, TEXT, true, -1.0, true)
			return
		var ahead := heading.normalized()
		var right := ahead.orthogonal()
		draw_colored_polygon(PackedVector2Array([
			position_2d + ahead * 9.0,
			position_2d - ahead * 6.0 + right * 6.0,
			position_2d - ahead * 3.0,
			position_2d - ahead * 6.0 - right * 6.0,
		]), TEXT)

	func _draw_traffic(font: Font, plot: Rect2, bounds: Rect2, ship: Vector2, label_boxes: Array[Rect2]) -> void:
		var roles: Dictionary[String, String] = {
			"trader": "Торговец", "patrol": "Патруль", "raider": "Рейдер", "signal": "Сигнал",
			"convoy": "Конвой", "worksite": "Стройплощадка",
		}
		var visible_roles: Array[String] = []
		var limits := Rect2(Vector2(16, 36), (size - Vector2(32, 77)).max(Vector2.ONE))
		for contact: Dictionary in traffic:
			var point := _project(contact.position, plot, bounds)
			if not limits.has_point(point) or not roles.has(contact.role):
				continue
			if contact.role == "convoy":
				var arrival := _project(contact.route_end, plot, bounds)
				if contact.id == order_convoy:
					_draw_course(ship, point, order_color, 1.8)
					_draw_course(point, arrival, Color(order_color, 0.66), 1.5)
					draw_arc(point, 13.0, 0.0, TAU, 24, order_color, 1.7, true)
				else:
					_draw_course(point, arrival, Color("ffd08191"), 1.3)
			if not freight_contact.is_empty() and contact.get("id", "") == freight_contact:
				draw_arc(point, 11.0, 0.0, TAU, 24, MINT, 1.5, true)
			_draw_contact(point, contact.role)
			if not visible_roles.has(contact.role):
				visible_roles.append(contact.role)
		if visible_roles.is_empty():
			return
		var width := 10.0
		for role: String in visible_roles:
			width += 29.0 + font.get_string_size(roles[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var legend := Rect2(size.x - width - 11.0, size.y - 32.0, width, 24.0)
		label_boxes.append(legend)
		draw_rect(legend, CHART_BACKGROUND)
		var left := legend.position + Vector2(12, 12)
		for role: String in visible_roles:
			_draw_contact(left, role)
			draw_string(font, left + Vector2(12, 5), roles[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MUTED)
			left.x += 29.0 + font.get_string_size(roles[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x

	func _draw_contact(point: Vector2, role: String) -> void:
		var color: Color = CONTACT_COLORS[role]
		match role:
			"trader":
				draw_arc(point, 5.5, 0.0, TAU, 20, color, 1.4, true)
			"patrol":
				draw_rect(Rect2(point - Vector2(5, 5), Vector2(10, 10)), color, false, 1.4)
			"convoy":
				draw_rect(Rect2(point - Vector2(8, 4), Vector2(16, 8)), color, false, 1.4)
				draw_line(point - Vector2(0, 4), point + Vector2(0, 4), color, 1.4, true)
			"worksite":
				draw_arc(point, 8.0, 0.0, TAU, 24, color, 1.4, true)
				draw_line(point - Vector2(4, 0), point + Vector2(4, 0), color, 1.4, true)
				draw_line(point - Vector2(0, 4), point + Vector2(0, 4), color, 1.4, true)
			_:
				var radius := 7.0 if role == "raider" else 5.0
				var diamond := PackedVector2Array([
					point + Vector2.UP * radius, point + Vector2.RIGHT * radius,
					point + Vector2.DOWN * radius, point + Vector2.LEFT * radius,
					point + Vector2.UP * radius,
				])
				draw_polyline(diamond, color, 1.5, true)

	func _draw_course(start: Vector2, finish: Vector2, color: Color, width: float) -> void:
		if start.distance_squared_to(finish) > 100.0:
			draw_dashed_line(start, finish, color, width, 9.0, true, true)

	func _draw_site_label(font: Font, caption: String, marker: Vector2, used: Array[Rect2], priority := false) -> void:
		const FONT_SIZE := 16
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		var size_px := Vector2(width + 10, 22)
		var gap := 27 if priority else 17
		var positions := [
			marker + Vector2(gap, -10),
			marker + Vector2(-size_px.x - gap, -10),
			marker + Vector2(-size_px.x / 2.0, gap),
			marker + Vector2(-size_px.x / 2.0, -size_px.y - gap),
		]
		var box := Rect2()
		for label_position: Vector2 in positions:
			var proposed := Rect2(label_position.clamp(Vector2.ONE, size - size_px - Vector2.ONE), size_px)
			var free := true
			for other: Rect2 in used:
				if other.intersects(proposed):
					free = false
					break
			if free:
				box = proposed
				break
		if not box.has_area():
			if centers.size() > 10 and not priority:
				return
			box = Rect2(positions[0].clamp(Vector2.ONE, size - size_px - Vector2.ONE), size_px)
		used.append(box)
		draw_rect(box, CHART_BACKGROUND.lightened(0.022))
		draw_string(font, box.position + Vector2(5, 16), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)
