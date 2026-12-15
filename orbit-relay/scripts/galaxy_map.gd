extends CanvasLayer

signal destination_selected(system_id: int)
signal jump_requested()
signal emergency_jump_requested()
signal hyperspace_track_requested()
signal hyperspace_analysis_requested(id: String)
signal route_cancel_requested()
signal galaxy_scan_requested()
signal deep_scan_requested()
signal star_reference_exported(text: String, clipboard_copied: bool)
signal briefing_exported(text: String, clipboard_copied: bool)
signal dismissed()

const Sector := preload("res://scripts/sector_catalog.gd")
const Thargoids := preload("res://scripts/thargoid_civilization.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const GalaxyChart := preload("res://scripts/galaxy_chart.gd")
const StellarWaypoint := preload("res://scripts/stellar_waypoint.gd")
const Expedition := preload("res://scripts/expedition.gd")
const Economy := preload("res://scripts/port_economy.gd")
const SystemDossier := preload("res://scripts/system_dossier.gd")
const NamedSystems := preload("res://scripts/named_systems.gd")
const FactionFronts := preload("res://scripts/faction_fronts.gd")
const TEXT := Color("e8f4fa")
const MUTED := Color("a5bac7")
const MINT := Color("9debd7")
const AMBER := Color("f3c991")
const DANGER := Color("ffb18e")
const BORDER := Color("365561")
const SYSTEMS_PER_PAGE := 6
const CHART_MOUSE := -2
const DRAG_THRESHOLD := 12.0

enum DossierPage { OVERVIEW, TRADE, ARCHIVE, BRIEFING }

var _insets: MarginContainer
var _chart: GalaxyChart
var _compact_layout := false
var _system_grid: GridContainer
var _system_pager: HBoxContainer
var _route_actions: HBoxContainer
var _current: Label
var _destination: Label
var _haven_warning: Label
var _affiliation: Label
var _coordinates: Label
var _source_star: Label
var _description: Label
var _distance: Label
var _cost: Label
var _fuel: Label
var _drive: Label
var _travel_time: Label
var _arrival: Label
var _itinerary: Label
var _budget: Label
var _leg_times: Label
var _status: Label
var _plan_button: Button
var _jump_button: Button
var _emergency_row: HBoxContainer
var _emergency_label: Label
var _emergency_button: Button
var _emergency_armed := false
var _echo_row: HBoxContainer
var _echo_label: Label
var _echo_track: Button
var _echo_analyze: Button
var _cancel_route_button: Button
var _close_button: Button
var _dossier_button: Button
var _scope_button: Button
var _atlas_button: Button
var _astronomy_button: Button
var _star_search: LineEdit
var _campaign_search: LineEdit
var _search_touch := -1
var _campaign_names := PackedStringArray()
var _dos_names := PackedStringArray()
var _star_reference: Label
var _star_search_row: HBoxContainer
var _star_copy_button: Button
var _star_compare_button: Button
var _star_compare_origin := -1
var _star_compare_candidate := -1
var _reference_explicit_system := -1
var _reference_explicit_query := ""
var _last_export_reference := ""
var _last_export_copied := false
var _sun_button: Button
var _mode_label: Label
var _projection_button: Button
var _drag_button: Button
var _ship_button: Button
var _core_button: Button
var _zoom_in_button: Button
var _zoom_out_button: Button
var _scan_button: Button
var _deep_scan_button: Button
var _bridge_button: Button
var _bridge_origin := -1
var _bridge_exits: Array[int] = []
var _deep_batch: Array[int] = []
var _deep_results: Array[int] = []
var _scope_label: Label
var _scan_label: Label
var _page_label: Label
var _previous_page_button: Button
var _next_page_button: Button
var _directory_button: Button
var _component_action_query := ""
var _route_scroll: ScrollContainer
var _route_details: VBoxContainer
var _dossier_layout: VBoxContainer
var _dossier_scroll: ScrollContainer
var _dossier_pages: Array[VBoxContainer] = []
var _dossier_tabs: Array[Button] = []
var _dossier_short: Label
var _dossier_operational_overview: VBoxContainer
var _dossier_stars: Label
var _dossier_population: Label
var _dossier_ports: Label
var _dossier_trade_actions: HBoxContainer
var _dossier_trade_previous: Button
var _dossier_trade_next: Button
var _dossier_trade_scope: Label
var _dossier_trade_profile: Label
var _dossier_trade_ports: Array[int] = []
var _dossier_trade_index := 0
var _dossier_trade_system := -1
var _dossier_customs: PanelContainer
var _dossier_customs_rule: Label
var _dossier_stock: Label
var _dossier_imports: Label
var _dossier_exports: Label
var _dossier_secondary: Label
var _dossier_observations: Label
var _dossier_dos: Label
var _dossier_archive_title: Label
var _dossier_archive_text: Label
var _dossier_briefing_source: Label
var _dossier_briefing_bodies: Label
var _dossier_briefing_environment: Label
var _dossier_briefing_support: Label
var _dossier_briefing_actions: HBoxContainer
var _dossier_briefing_copy: Button
var _dossier_briefing_feedback: Label
var _scroll_touch := -1
var _catalog_buttons: Array[Button] = []
var _system_buttons: Dictionary[int, Button] = {}
var _touches: Dictionary[int, Button] = {}
var _mouse_catalog_button: Button
var _chart_pointer := -1
var _pinch_pointer := -1
var _pinch_last_point := Vector2.ZERO
var _chart_press_point := Vector2.ZERO
var _chart_last_point := Vector2.ZERO
var _chart_pressed_system := -1
var _chart_dragged := false
var _rotate_drag := false
var _flight: RefCounted
var _candidate := -1
var _sector_focus := -1
var _atlas := false
var _legacy := false
var _astronomy := false
var _campaign_candidate := -1
var _campaign_atlas := false
var _directory := false
var _elevation := false
var _system_page := 0
var _last_scan_count := 0
var _known: Array[int] = []
var _known_lookup: Dictionary[int, bool] = {}
var _astronomy_by_distance: Array[int] = []


func build() -> void:
	if is_instance_valid(_insets):
		return
	layer = 9
	var backdrop := ColorRect.new()
	backdrop.color = Color("07121b")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_insets = MarginContainer.new()
	add_child(_insets)
	_insets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 12)
	_insets.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	page.add_child(header)
	var title := _label(header, "Галактическая карта", 32, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_stretch_ratio = 1.4
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_current = _label(header, "", 18, MINT)
	_current.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_current.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_current.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dossier_button = _button(header, "Досье", 48)
	_dossier_button.custom_minimum_size.x = 124
	_dossier_button.toggle_mode = true
	_dossier_button.pressed.connect(_toggle_dossier)
	_close_button = _button(header, "Закрыть", 48)
	_close_button.custom_minimum_size.x = 124
	_close_button.pressed.connect(func() -> void: dismissed.emit())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	_build_chart(body)

	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 410
	panel.add_theme_stylebox_override("panel", _style(Color("0d1d28"), BORDER, 12, 18))
	body.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 3)
	panel.add_child(details)
	var systems := GridContainer.new()
	_system_grid = systems
	systems.columns = 2
	systems.custom_minimum_size.y = 138
	systems.add_theme_constant_override("h_separation", 6)
	systems.add_theme_constant_override("v_separation", 3)
	details.add_child(systems)
	for _slot in range(SYSTEMS_PER_PAGE):
		var button := _button(systems, "", 44)
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.pressed.connect(_select_listed_system.bind(button))
		_catalog_buttons.append(button)
	_build_pager(details)
	details.add_child(HSeparator.new())
	_destination = _label(details, "", 26, TEXT)
	_destination.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_destination.max_lines_visible = 2
	# Keep the warning outside both scroll areas, including the dossier.
	_haven_warning = _label(details, "", 16, DANGER)
	_haven_warning.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_haven_warning.hide()
	_affiliation = _label(details, "", 16, MINT)
	_affiliation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coordinates = _label(details, "", 14, MUTED)
	_source_star = _label(details, "", 14, AMBER)
	_source_star.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_source_star.hide()
	var pages := Control.new()
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pages.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(pages)
	_route_scroll = _page_scroll(pages)
	_route_details = VBoxContainer.new()
	_route_details.add_theme_constant_override("separation", 3)
	_route_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_route_details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_route_scroll.add_child(_route_details)
	_description = _label(_route_details, "", 15, MUTED)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size.y = 47
	_distance = _metric(_route_details, "Длина пути")
	_cost = _metric(_route_details, "Расход пути")
	_fuel = _metric(_route_details, "Прыжковый запас")
	_drive = _metric(_route_details, "Привод")
	_travel_time = _metric(_route_details, "Время переходов")
	_arrival = _label(_route_details, "", 14, MUTED)
	_arrival.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_itinerary = _label(_route_details, "", 14, MINT)
	_itinerary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_budget = _label(_route_details, "", 14, MUTED)
	_budget.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_leg_times = _label(_route_details, "", 14, MUTED)
	_leg_times.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_route_details.add_child(space)

	_status = _label(_route_details, "", 14, AMBER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 27
	_status.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_build_dossier(pages)
	_emergency_row = HBoxContainer.new()
	_emergency_row.add_theme_constant_override("separation", 8)
	details.add_child(_emergency_row)
	_emergency_label = _label(_emergency_row, "", 14, AMBER)
	_emergency_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_emergency_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_emergency_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_emergency_button = _button(_emergency_row, "Аварийный прыжок", 44)
	_emergency_button.pressed.connect(_request_emergency_jump)
	_emergency_row.hide()
	var routes := HBoxContainer.new()
	_route_actions = routes
	routes.add_theme_constant_override("separation", 8)
	details.add_child(routes)
	_plan_button = _button(routes, "Проложить", 53)
	_plan_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plan_button.pressed.connect(_plan_route)
	_cancel_route_button = _button(routes, "Сброс", 53)
	_cancel_route_button.tooltip_text = "Удалить сохранённый маршрут без расхода топлива"
	_cancel_route_button.pressed.connect(_cancel_route)
	_jump_button = _button(routes, "Прыжок", 53)
	_jump_button.custom_minimum_size.x = 106
	_jump_button.add_theme_stylebox_override("normal", _style(Color("164f4c"), MINT, 8, 12))
	_jump_button.add_theme_stylebox_override("hover", _style(Color("206760"), MINT, 8, 12))
	_jump_button.pressed.connect(_start_jump)
	_show_dossier(false)
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func _build_chart(parent: HBoxContainer) -> void:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 7)
	parent.add_child(column)
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 7)
	column.add_child(modes)
	_astronomy_button = _button(modes, "Млечный Путь", 44)
	_astronomy_button.toggle_mode = true
	_astronomy_button.tooltip_text = "Переключить карту кампании и астрономический каталог окрестностей Солнца"
	_astronomy_button.pressed.connect(_toggle_astronomy)
	_sun_button = _button(modes, "Солнце", 44)
	_sun_button.tooltip_text = "Показать Солнце и соседние звёзды каталога HYG"
	_sun_button.pressed.connect(_focus_astronomy.bind(Sector.SOLAR_SYSTEM))
	_star_compare_button = _button(modes, "Сравнить", 44)
	_star_compare_button.pressed.connect(_toggle_star_comparison)
	_mode_label = _label(modes, "", 15, MUTED)
	_mode_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_campaign_search = LineEdit.new()
	_campaign_search.placeholder_text = "Открытые системы · название в игре или в DOS"
	_campaign_search.max_length = 80
	_campaign_search.custom_minimum_size.y = 42
	_campaign_search.clear_button_enabled = true
	_campaign_search.hide()
	column.add_child(_campaign_search)
	_campaign_search.text_changed.connect(func(_text: String) -> void:
		if not is_open() or not _directory or _astronomy:
			return
		_clear_touches()
		_system_page = 0
		refresh())
	_star_search_row = HBoxContainer.new()
	_star_search_row.add_theme_constant_override("separation", 7)
	column.add_child(_star_search_row)
	_star_search = LineEdit.new()
	_star_search.placeholder_text = "Имя звезды, HIP 70890 или GJ 551"
	_star_search.max_length = 256
	_star_search.custom_minimum_size.y = 42
	_star_search.clear_button_enabled = true
	_star_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_star_search_row.add_child(_star_search)
	_star_copy_button = _button(_star_search_row, "Копировать", 44)
	_star_copy_button.custom_minimum_size.x = 124
	_star_copy_button.tooltip_text = "Скопировать проверенную каталожную ссылку на показанную звезду"
	_star_copy_button.pressed.connect(_copy_star_reference)
	_star_search.text_changed.connect(func(_text: String) -> void:
		_reference_explicit_system = -1
		_reference_explicit_query = ""
		_last_export_reference = ""
		_sector_focus = -1
		_system_page = 0
		if _flight != null: refresh())
	_star_reference = _label(column, "", 12, MUTED)
	_star_reference.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_star_reference.mouse_filter = Control.MOUSE_FILTER_PASS
	var tools := HFlowContainer.new()
	tools.add_theme_constant_override("h_separation", 7)
	tools.add_theme_constant_override("v_separation", 5)
	column.add_child(tools)
	_scope_button = _button(tools, "Сектор", 44)
	_scope_button.custom_minimum_size.x = 110
	_scope_button.tooltip_text = "Переключить обзор и ближний вид выбранной системы"
	_scope_button.pressed.connect(_toggle_scope)
	_atlas_button = _button(tools, "Атлас", 44)
	_atlas_button.toggle_mode = true
	_atlas_button.tooltip_text = "Показать плотность всего звёздного каталога"
	_atlas_button.pressed.connect(_toggle_atlas)
	_projection_button = _button(tools, "Вид X/Y", 44)
	_projection_button.custom_minimum_size.x = 110
	_projection_button.tooltip_text = "Переключить горизонтальную и боковую проекции, сбросив поворот"
	_projection_button.pressed.connect(_toggle_projection)
	_ship_button = _button(tools, "К кораблю", 44)
	_ship_button.pressed.connect(_go_to_ship)
	_zoom_out_button = _button(tools, "−", 44)
	_zoom_out_button.custom_minimum_size.x = 44
	_zoom_out_button.tooltip_text = "Уменьшить масштаб карты"
	_zoom_out_button.pressed.connect(_zoom_chart.bind(1.0 / 1.5))
	_zoom_in_button = _button(tools, "+", 44)
	_zoom_in_button.custom_minimum_size.x = 44
	_zoom_in_button.tooltip_text = "Увеличить масштаб карты"
	_zoom_in_button.pressed.connect(_zoom_chart.bind(1.5))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tools.add_child(gap)
	_scan_button = _button(tools, "Радиоскан", 44)
	_scan_button.pressed.connect(_scan_galaxy)
	var scope := HBoxContainer.new()
	scope.add_theme_constant_override("separation", 7)
	column.add_child(scope)
	_scope_label = _label(scope, "", 15, MINT)
	_scope_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scope_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_scope_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_drag_button = _button(scope, "Поворот", 44)
	_drag_button.custom_minimum_size.x = 108
	_drag_button.toggle_mode = true
	_drag_button.pressed.connect(_toggle_drag_mode)
	_core_button = _button(scope, "К ядру", 44)
	_core_button.tooltip_text = "Показать ядро на атласе. Для полёта открывайте соседние системы радиосканом."
	_core_button.pressed.connect(_go_to_core)
	_chart = GalaxyChart.new()
	_chart.rotation_availability_changed.connect(_set_rotation_available)
	_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_chart)
	_chart.resized.connect(_refresh_atlas_caption)
	_set_rotation_available(true)
	var scan_row := HBoxContainer.new()
	scan_row.add_theme_constant_override("separation", 6)
	column.add_child(scan_row)
	_scan_label = _label(scan_row, "", 14, MUTED)
	_scan_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_scan_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scan_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_deep_scan_button = _button(scan_row, "Дальний поиск", 44)
	_deep_scan_button.add_theme_font_size_override("font_size", 15)
	_deep_scan_button.pressed.connect(_scan_deep_space)
	_bridge_button = _button(scan_row, "", 44)
	_bridge_button.add_theme_font_size_override("font_size", 15)
	_bridge_button.add_theme_color_override("font_color", GalaxyChart.BRIDGE)
	_bridge_button.pressed.connect(_next_deep_result)
	_bridge_button.hide()
	_echo_row = HBoxContainer.new()
	_echo_row.add_theme_constant_override("separation", 7)
	column.add_child(_echo_row)
	_echo_label = _label(_echo_row, "", 14, MINT)
	_echo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_echo_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_echo_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_echo_track = _button(_echo_row, "Навестись", 44)
	_echo_track.pressed.connect(_request_hyperspace_track)
	_echo_analyze = _button(_echo_row, "Анализ", 44)
	_echo_analyze.pressed.connect(_request_hyperspace_analysis)
	_echo_row.hide()


func _build_pager(parent: VBoxContainer) -> void:
	var pager := HBoxContainer.new()
	_system_pager = pager
	pager.add_theme_constant_override("separation", 8)
	parent.add_child(pager)
	_previous_page_button = _button(pager, "‹", 44)
	_previous_page_button.custom_minimum_size.x = 56
	_previous_page_button.add_theme_font_size_override("font_size", 24)
	_previous_page_button.tooltip_text = "Предыдущая страница систем"
	_previous_page_button.pressed.connect(_turn_page.bind(-1))
	_page_label = _label(pager, "", 15, MUTED)
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_next_page_button = _button(pager, "›", 44)
	_next_page_button.custom_minimum_size.x = 56
	_next_page_button.add_theme_font_size_override("font_size", 24)
	_next_page_button.tooltip_text = "Следующая страница систем"
	_next_page_button.pressed.connect(_turn_page.bind(1))
	_directory_button = _button(pager, "Именные", 44)
	_directory_button.toggle_mode = true
	_directory_button.pressed.connect(_toggle_directory)


func open(sim: RefCounted) -> void:
	build()
	_flight = sim
	_legacy = sim.legacy_galaxy()
	_chart.set_legacy_galaxy(_legacy)
	_emergency_armed = false
	var route: Dictionary = sim.planned_route()
	_candidate = int(route.goal) if route.get("available", false) else int(sim.system_id)
	_sector_focus = -1
	_atlas = false
	_astronomy = false
	_star_search.text = ""
	_campaign_search.text = ""
	_campaign_names.clear()
	_dos_names.clear()
	_star_compare_origin = -1
	_star_compare_candidate = -1
	_reference_explicit_system = -1
	_reference_explicit_query = ""
	_last_export_reference = ""
	_campaign_candidate = -1
	_campaign_atlas = false
	_directory = false
	_chart.reset_view()
	_last_scan_count = 0
	_deep_batch.clear()
	_collect_known_systems()
	# A large survey opens on its bounded density/sector atlas. The catalogue
	# still contains every discovery and the traditional view stays selectable.
	_atlas = _known.size() > Sector.SYSTEM_COUNT
	_page_for_candidate()
	_clear_touches()
	_route_scroll.scroll_vertical = 0
	_show_dossier(false)
	show()
	if Sector.is_astronomical_system(int(sim.system_id)) and Sector.is_astronomical_system(_candidate):
		_focus_astronomy(_candidate)
	else:
		refresh()


func refresh() -> void:
	if not is_open():
		return
	var current: int = _flight.system_id
	var plan: Dictionary = _flight.planned_route()
	var has_plan: bool = plan.get("available", false)
	var charging: bool = _flight.jump_seconds_left > 0.0
	var planned: int = int(plan.next) if has_plan else -1
	var goal: int = int(plan.goal) if has_plan else -1
	_collect_known_systems()
	if _astronomy and not Sector.is_astronomical_system(_candidate):
		_candidate = current if Sector.is_astronomical_system(current) else Sector.SOLAR_SYSTEM
		_page_for_candidate()
	elif not _astronomy and not _flight.system_known(_candidate):
		_candidate = current
		_page_for_candidate()
	var known: bool = _flight.system_known(_candidate)
	var selected := Sector.system(_candidate)
	var is_current := _candidate == current
	var is_planned := _candidate == goal
	# A committed route remains exact after refuelling or equipment changes.
	var preview: Dictionary = plan if is_planned else {}
	if known and not is_planned:
		preview = _flight.route_preview(_candidate)
	var available: bool = preview.get("available", false) and not preview.get("legs", []).is_empty()
	var drive: Dictionary = _flight.jump_drive_status()
	_chart.current = current
	_chart.planned = planned
	_chart.candidate = _candidate
	_chart.jump_capacity = float(drive.jump_capacity)
	_chart.jump_tariff = Callable(_flight, "jump_tariff")
	_chart.planned_path.assign(plan.path if has_plan else [])
	_chart.preview_path.assign(preview.path if available and not is_planned else [])
	_current.text = "Система «%s»" % Sector.system(current).name
	var contested: Array[int] = []
	for id: int in FactionFronts.FRONTIER_SYSTEMS:
		if _known_lookup.has(id) and _flight.factions.system_state(id).stage == "war":
			contested.append(id)
	_refresh_catalog(current, goal, planned)
	_refresh_scanner()
	_chart.contested = contested
	_chart.queue_redraw()

	_destination.text = str(selected.name)
	_refresh_haven_warning(int(preview.next) if available else -1)
	var position := Sector.system_position3(_candidate, _legacy)
	if _astronomy:
		position -= Sector.system_position3(Sector.SOLAR_SYSTEM)
		_affiliation.text = "Расстояние от Солнца · %s св. л." % _decimal(position.length())
	else:
		_affiliation.text = _flight.system_faction_name(_candidate)
	_coordinates.text = "X %s   Y %s   Z %s св. л." % [_decimal(position.x), _decimal(position.y), _decimal(position.z)]
	var source := Sector.sector_reference(_candidate, _legacy) if known and not _astronomy else {}
	_source_star.visible = not source.is_empty()
	_source_star.text = "" if source.is_empty() else "DOS · %s · %d / %d · №%d" % [source.name, source.x, source.y, source.slot + 1]
	_source_star.tooltip_text = "" if source.is_empty() else "Запись в секторе DOS · %s · ID %d" % [source.name, source.id]
	if contested.has(_candidate):
		_affiliation.text += " · Оспаривается"
	var frontier: Dictionary = _flight.frontier_status()
	if int(frontier.get("system", -1)) == _candidate:
		match int(frontier.get("phase", Expedition.LOCKED)):
			Expedition.SURVEY:
				_affiliation.text += " · Идёт обследование"
			Expedition.REPORT:
				_affiliation.text += " · Ожидается отчёт"
			Expedition.BUILD:
				_affiliation.text += " · Строится станция"
	_description.text = str(selected.description)
	if known and selected.has("thargoid_port"):
		var stage := _thargoid_stage(selected.thargoid_port)
		if not stage.is_empty():
			_affiliation.text += " · " + stage
			_description.text = "Орбитальная станция «%s». Откройте «Освоение» → «Таргоиды», чтобы узнать о поставках." % Sector.site(selected.thargoid_port).name
			var alert: String = _flight.diplomacy.border_notice(selected.thargoid_port)
			if not alert.is_empty():
				_description.text = "%s · %s. Снабжение ограничено. Стыковка открыта." % [Sector.site(selected.thargoid_port).name, alert]
	_distance.text = "%s св. л." % _decimal(float(preview.distance)) if available else "—"
	var jump_fuel: float = drive.reserve
	_fuel.text = "%s / %d ед." % [_decimal(jump_fuel), roundi(_chart.jump_capacity)]
	_cost.text = "%d ед." % int(preview.fuel) if available else "—"
	_drive.text = "%s · %s т · до %s св. л." % [
		drive.name, _decimal(float(drive.mass_t)), _decimal(float(drive.range_ly)),
	]
	_drive.tooltip_text = "Расчёт по текущей массе и запасу. При полном баке до %s св. л." % _decimal(float(drive.max_range_ly))
	_refresh_bridge_cost(preview)
	_refresh_travel_estimates(preview, available)
	_itinerary.visible = available
	_budget.visible = available
	if available:
		var names := PackedStringArray()
		for system: int in preview.path:
			names.append(str(Sector.system(system).name))
		var count: int = preview.legs.size()
		_itinerary.text = "%d %s · %s" % [count, "прыжок" if count == 1 else "прыжка" if count in [2, 3, 4] else "прыжков", " → ".join(names)]
		var first: Dictionary = preview.legs[0]
		var after_first := jump_fuel - float(first.fuel)
		var after_route := jump_fuel - float(preview.fuel)
		var first_balance := "остаток %s ед." % _decimal(after_first) if after_first >= 0.0 else "не хватает %s ед." % _decimal(-after_first)
		var route_balance := "После всего пути: %s ед." % _decimal(after_route) if after_route >= 0.0 else "На весь путь не хватает: %s ед." % _decimal(-after_route)
		_budget.text = "Далее %s: %d ед. · %s\n%s" % [Sector.system(int(preview.next)).name, int(first.fuel), first_balance, route_balance]
		_budget.add_theme_color_override("font_color", MINT if after_route >= 0.0 else AMBER)
	_plan_button.disabled = not known or is_current or is_planned or not available or charging
	_plan_button.text = "Сохранён" if is_planned else "Проложить"
	_cancel_route_button.disabled = not has_plan or charging
	var status: Dictionary = _flight.jump_status(planned) if has_plan else {}
	_jump_button.disabled = not is_planned or not status.get("ok", false) or charging
	_refresh_emergency_jump(is_planned, charging)
	_refresh_hyperspace_echo()
	var hint := "Выберите систему назначения."
	if not is_current:
		if not available:
			hint = str(preview.get("reason", "Нет доступного маршрута."))
		elif is_planned:
			hint = "Привод готов. Следующий переход — %s." % Sector.system(planned).name if status.get("ok", false) else str(status.get("reason", ""))
		else:
			hint = "Проложите маршрут. Каждый прыжок запускается вручную."
	if charging:
		hint = "Идёт межзвёздный переход." if _flight.jump_progress_status().is_transit else "Идёт зарядка прыжкового привода."
	elif _astronomy and not known:
		hint = "Координаты есть в каталоге. Радиоскан рядом с кораблём открывает системы для маршрута."
	_status.text = hint
	_status.add_theme_color_override("font_color", MINT if not _jump_button.disabled else MUTED if is_current else AMBER)
	if _dossier_scroll.visible:
		_refresh_dossier()


func _thargoid_stage(port: int) -> String:
	if not Sector.is_thargoid_port(port):
		return ""
	var level: int = _flight.thargoid_level(port)
	return "%s · уровень %d/%d" % [Thargoids.LEVELS[level], level, Thargoids.MAX_LEVEL] if level > 0 else ""


func _refresh_haven_warning(next_system: int) -> void:
	# A safe destination can still have a dangerous first leg.
	var port := Havens.port_for(_candidate)
	var via := next_system != _candidate and Havens.port_for(next_system) >= 0
	_haven_warning.visible = port >= 0 or via
	if via and port >= 0:
		_haven_warning.text = "Пираты в точке назначения и в %s" % Sector.system(next_system).name
	elif via:
		_haven_warning.text = "На пути пираты · %s · риск ограбления" % Sector.system(next_system).name
	elif port >= 0:
		_haven_warning.text = "Пираты · %s · риск ограбления" % Sector.site(port).name
	else:
		_haven_warning.text = ""


func _refresh_travel_estimates(preview: Dictionary, available: bool) -> void:
	var seconds := float(preview.get("seconds", 0.0)) if available else 0.0
	_travel_time.text = _duration(seconds) if seconds > 0.0 else "—"
	_arrival.visible = seconds > 0.0
	_leg_times.visible = seconds > 0.0
	if seconds <= 0.0:
		return
	_arrival.text = "Прибытие по расчёту · %s" % _flight.calendar_stamp(float(_flight.orbit_time) + seconds)
	var schedule := PackedStringArray()
	for leg: Dictionary in preview.legs:
		var origin := str(Sector.system(int(leg.origin)).name)
		var destination := str(Sector.system(int(leg.destination)).name)
		var kind := "Мост · " if Sector.is_deep_link(int(leg.origin), int(leg.destination), _legacy) else ""
		schedule.append("%s%s → %s · %s" % [kind, origin, destination, _duration(float(leg.seconds))])
	_leg_times.text = "\n".join(schedule)


func _refresh_emergency_jump(planned: bool, charging: bool) -> void:
	var status: Dictionary = _flight.emergency_jump_status()
	_emergency_row.visible = planned and not charging and bool(status.damage_eligible)
	_emergency_button.disabled = not bool(status.ok)
	if not _emergency_row.visible or _emergency_button.disabled:
		_emergency_armed = false
	_emergency_button.text = "Подтвердить" if _emergency_armed else "Аварийный прыжок"
	if int(status.destination) < 0 or not status.ok:
		_emergency_label.text = str(status.reason)
	else:
		var refuge := str(Sector.system(int(status.destination)).name)
		_emergency_label.text = "Выход в «%s» · %d ед." % [refuge, int(status.cost)]
		if status.fault_risk:
			_emergency_label.text += " · Привод потребует перезапуска"


func _refresh_hyperspace_echo() -> void:
	var echo: Dictionary = _flight.hyperspace_trail_status()
	_echo_row.visible = bool(echo.active)
	_echo_track.disabled = not bool(echo.targetable)
	_echo_track.text = "Следующий" if echo.tracking and int(echo.count) > 1 else "Навестись"
	_echo_analyze.disabled = not bool(echo.readable)
	if not echo.active:
		return
	var distance := "%d м" % roundi(float(echo.distance))
	if not echo.readable:
		_echo_label.text = "Гиперпространственный след · %s\n%s" % [distance, echo.reason]
		return
	var kind: String = {"departure": "Уходящий", "incoming": "Прибывающий", "residual": "Остаточный"}.get(echo.kind, "След")
	var origin := str(Sector.system(int(echo.origin)).name)
	var destination := str(Sector.system(int(echo.destination)).name)
	var timing := " · до выхода %s" % _duration(float(echo.eta)) if float(echo.eta) > 0.0 else ""
	_echo_label.text = "%s · %s · %s\n%s → %s · %s т%s" % [
		kind, echo.name, distance, origin, destination, _decimal(float(echo.mass)), timing]


func _collect_known_systems() -> void:
	var discovered: Array[int] = _flight.known_systems()
	if discovered == _known:
		return
	_known = discovered
	_campaign_names.clear()
	_dos_names.clear()
	_known_lookup.clear()
	for id in _known:
		_known_lookup[id] = true


func _scope_systems() -> Array[int]:
	if _astronomy:
		return Sector.astronomical_system_ids() if _sector_focus < 0 else Sector.astronomical_sector_system_ids(Sector.sector_coordinates(_sector_focus, _legacy))
	if _sector_focus < 0:
		return _known
	var coordinates := Sector.sector_coordinates(_sector_focus, _legacy)
	var systems: Array[int] = []
	for id: int in Sector.sector_system_ids(coordinates, _legacy):
		if _known_lookup.has(id):
			systems.append(id)
	systems.sort()
	return systems


func _page_for_candidate() -> void:
	var index := _listed_systems().find(_candidate)
	_system_page = maxi(0, floori(float(index) / SYSTEMS_PER_PAGE))


static func _name_key(value: String) -> String:
	return value.strip_edges().to_lower().replace("ё", "е")


func _campaign_matches(query: String) -> Array[int]:
	# Check only known, operational colonies. Do not retain a stale list
	# after the first station is completed in an already surveyed system.
	if query in ["таргоид", "таргоиды", "thargoid", "thargoids"]:
		var active: Array[int] = []
		for system: int in Sector.THARGOID_SYSTEMS:
			if _known_lookup.has(system) and _flight.thargoid_level(Sector.system(system).thargoid_port) > 0:
				active.append(system)
		return active
	# Index only discovered IDs and only on first search. Constructing whole
	# procedural systems here would generate thousands of unnecessary planets.
	if _campaign_names.is_empty():
		for id in _known:
			var label: String
			if Sector.is_extended_system(id):
				var ordinal := id - Sector.SYSTEM_COUNT
				label = Sector.StreamedGalaxy._name(ordinal, Sector.StreamedGalaxy._seed(ordinal))
			elif id >= Sector.FIRST_ASTRONOMICAL_STAR:
				label = Sector.StellarCatalog.name_at(id - Sector.FIRST_ASTRONOMICAL_STAR)
			else:
				label = str(Sector.system(id).name)
			_campaign_names.append(_name_key(label))
			_dos_names.append(_name_key(Sector.sector_reference(id, _legacy).get("name", "")))
	var exact: Array[int] = []
	var partial: Array[int] = []
	for i in range(_known.size()):
		if query == _campaign_names[i] or query == _dos_names[i]:
			exact.append(_known[i])
		elif _campaign_names[i].contains(query) or _dos_names[i].contains(query):
			partial.append(_known[i])
	exact.append_array(partial)
	return exact


func _listed_systems() -> Array[int]:
	if _astronomy and not _star_search.text.strip_edges().is_empty():
		var reference := StellarWaypoint.resolve(_star_search.text)
		if reference.status in ["resolved", "ambiguous", "group"]:
			var ids: Array[int] = []
			ids.assign(reference.system_ids)
			return ids
		if reference.get("is_reference", false) or reference.status == "invalid":
			return []
		return Sector.find_measured_systems(_star_search.text, 100)
	if _astronomy and _sector_focus < 0:
		if _astronomy_by_distance.is_empty():
			var solar := Sector.system_position3(Sector.SOLAR_SYSTEM)
			var distances: Dictionary[int, float] = {}
			_astronomy_by_distance.assign(Sector.astronomical_system_ids())
			for id in _astronomy_by_distance:
				distances[id] = Sector.system_position3(id).distance_squared_to(solar)
			_astronomy_by_distance.sort_custom(func(a: int, b: int) -> bool:
				return a < b if distances[a] == distances[b] else distances[a] < distances[b])
		return _astronomy_by_distance
	if _astronomy or not _directory:
		return _scope_systems()
	var query := _name_key(_campaign_search.text)
	if not query.is_empty():
		return _campaign_matches(query)
	var systems: Array[int] = []
	for id: int in NamedSystems.IDS:
		if _known_lookup.has(id):
			systems.append(id)
	for id: int in Sector.THARGOID_SYSTEMS:
		if _known_lookup.has(id):
			systems.append(id)
	systems.sort()
	return systems


func _refresh_catalog(current: int, goal: int, planned: int) -> void:
	var scoped := _scope_systems()
	var systems := _listed_systems()
	var pages := maxi(1, ceili(float(systems.size()) / SYSTEMS_PER_PAGE))
	_system_page = clampi(_system_page, 0, pages - 1)
	var first := _system_page * SYSTEMS_PER_PAGE
	var last := mini(first + SYSTEMS_PER_PAGE, systems.size())
	var listed := systems.slice(first, last)
	var query := _name_key(_campaign_search.text) if _directory and not _astronomy else ""
	if _system_buttons.keys() != listed:
		_clear_touches()
	_system_buttons.clear()
	for slot in range(_catalog_buttons.size()):
		var button := _catalog_buttons[slot]
		button.visible = slot < listed.size()
		if not button.visible:
			button.text = ""
			continue
		var id: int = listed[slot]
		_system_buttons[id] = button
		var suffix := ""
		if id == current:
			suffix = " · Корабль"
		elif id == goal:
			suffix = " · Цель"
		elif id == planned:
			suffix = " · Далее"
		elif _astronomy and not _known_lookup.has(id):
			suffix = " · каталог"
		var title := str(Sector.system(id).name)
		if not query.is_empty():
			var alias := str(Sector.sector_reference(id, _legacy).get("name", ""))
			if alias != title and _name_key(alias).contains(query):
				title = alias + " · " + title
		button.text = title + suffix
		var danger := Havens.port_for(id) >= 0
		var highlighted := button.has_theme_color_override("font_color")
		if danger and not highlighted:
			button.add_theme_color_override("font_color", DANGER)
			button.add_theme_color_override("font_pressed_color", DANGER)
		elif highlighted and not danger:
			button.remove_theme_color_override("font_color")
			button.add_theme_color_override("font_pressed_color", MINT)
		button.set_pressed_no_signal(id == _candidate)
	_previous_page_button.disabled = _system_page == 0
	_next_page_button.disabled = _system_page + 1 >= pages
	_page_label.text = "Нет совпадений" if systems.is_empty() else "%d–%d из %d" % [first + 1, last, systems.size()]
	if not _astronomy:
		_directory_button.set_pressed_no_signal(_directory)
		_directory_button.visible = true
		_directory_button.disabled = false
		_directory_button.text = "Все" if _directory else "Именные"
		_directory_button.tooltip_text = "Показать все открытые системы" if _directory else "Справочник и поиск открытых систем по названиям в игре и DOS"
	_scope_button.text = "Обзор" if _sector_focus >= 0 else "Сектор"
	_atlas_button.set_pressed_no_signal(_atlas)
	_astronomy_button.set_pressed_no_signal(_astronomy)
	_star_search.visible = _astronomy
	_campaign_search.visible = _directory and not _astronomy
	_star_search_row.visible = _astronomy
	_refresh_star_reference()
	if _astronomy:
		_mode_label.text = "Каталог HYG · окрестности Солнца"
		_mode_label.tooltip_text = "Положения и имена звёзд из HYG. Планетные орбиты и полёт моделируются игрой."
	elif _legacy:
		_mode_label.text = "Прежняя сетка · кампания"
		_mode_label.tooltip_text = "Рейс продолжается с прежними координатами и маршрутами. Обновлённая карта доступна в новом рейсе."
	else:
		_mode_label.text = "Кампания · %s систем" % _count_text(Sector.STREAMED_SYSTEM_LIMIT)
		_mode_label.tooltip_text = "Распределение систем кампании. Откройте «Млечный Путь» для звёздного каталога HYG."
	_core_button.text = "К центру" if _astronomy else "К ядру"
	_core_button.tooltip_text = "Показать положение центра Млечного Пути относительно Солнца" if _astronomy else "Показать ядро мира кампании на атласе"
	_projection_button.text = "Вид X/Z" if _elevation else "Вид X/Y"
	_chart.set_atlas(_atlas)
	_chart.set_astronomy(_astronomy)
	_chart.set_systems(_known, scoped, _sector_focus, _elevation)
	_scope_label.tooltip_text = ""
	if _astronomy:
		_refresh_astronomy_caption()
	elif _sector_focus >= 0:
		var sector := Sector.sector_coordinates(_sector_focus, _legacy)
		_scope_label.text = "Сектор %d / %d · Открыто %d из %d" % [
			sector.x, sector.y, scoped.size(), Sector.galaxy_sector_count(sector, _legacy)
		]
	elif _atlas:
		_refresh_atlas_caption()
	else:
		_scope_label.text = "Обзор · Известно систем: %d" % scoped.size()
	_update_zoom_buttons()


func _refresh_astronomy_caption() -> void:
	if _chart.showing_milky_way_center():
		var distance := Sector.GALACTIC_CENTER_LY.distance_to(Sector.system_position3(Sector.SOLAR_SYSTEM))
		_scope_label.text = "Солнце → центр Млечного Пути · ≈ %d св. л." % roundi(distance)
		_scope_label.tooltip_text = "Центр показан как астрономический ориентир. Кнопка «Солнце» возвращает местную карту."
	else:
		_scope_label.text = "Звёзды каталога: %d" % _scope_systems().size()
		_scope_label.tooltip_text = "Вы можете посмотреть координаты всех звёзд. Маршрут строится по открытым системам."


static func _count_text(total: int) -> String:
	var count := str(total)
	for index in range(count.length() - 3, 0, -3):
		count = count.insert(index, " ")
	return count


func _refresh_atlas_caption() -> void:
	if not _atlas:
		return
	if _chart.atlas_shows_cells():
		var sector := _chart.atlas_center_sector()
		var count := Sector.campaign_sector_count(sector, _legacy)
		var measured := Sector.astronomical_sector_system_ids(sector).size()
		var status := "Пусто" if count + measured == 0 else "Систем %d" % count
		if measured > 0:
			status += " · Каталог +%d" % measured
		var bridges := _chart.centered_bridge_count()
		if bridges > 0:
			status += " · Мостов %d" % bridges
		_scope_label.text = "Сектор %d / %d · %s" % [sector.x, sector.y, status]
		_scope_label.tooltip_text = "Сектор в центре экрана. Серые сигналы относятся к кампании, золотистые — к Солнцу и каталогу HYG."
		if bridges > 0:
			if _scope_label.size.x < 330:
				_scope_label.text = "Мостов %d · %d / %d" % [bridges, sector.x, sector.y]
			_scope_label.tooltip_text += " Ромб в углу сектора означает, что здесь есть мосты. В этом секторе выполните дальний поиск."
	else:
		var mode := "Профиль X/Z" if _elevation else "Атлас"
		_scope_label.text = "%s · Всего %s · Открыто %d" % [mode, _count_text(Sector.GALAXY_SYSTEM_COUNT), _known.size()]
		_scope_label.tooltip_text = "Всего с Солнцем и звёздами HYG. Фон показывает плотность систем кампании. Разведите пальцы, чтобы рассмотреть сектор."


func _refresh_star_reference() -> void:
	_star_reference.visible = _astronomy
	_star_copy_button.visible = _astronomy
	_star_compare_button.visible = _astronomy
	if not _astronomy:
		return
	var reference := _display_star_reference()
	var ambiguous_query: bool = reference.get("query_ambiguous", false)
	_refresh_reference_copy(reference)
	_refresh_component_button(reference)
	if reference.status != "resolved":
		_star_reference.text = str(reference.get("reason", "Уточните звёздную запись."))
		_star_reference.tooltip_text = 'Обозначения HIP, HD, HR, HYG и GJ или ссылка вида {"catalog":"HIP","id":70890}. Компоненты выбираются отдельно.'
		_refresh_star_comparison(reference)
		return
	var xyz: Array = reference.galactic_xyz_ly
	var coordinates := "Гал. XYZ %.3f / %.3f / %.3f св. л." % [float(xyz[0]), float(xyz[1]), float(xyz[2])]
	var equatorial := ""
	if reference.has("right_ascension_hours"):
		equatorial = " · RA %.5f ч · Dec %.5f°" % [float(reference.right_ascension_hours), float(reference.declination_degrees)]
	var id := int(reference.system_id)
	var readiness := "Выберите запись ниже для расчёта маршрута."
	if _candidate == id:
		readiness = "Запись доступна для расчёта маршрута." if _flight.system_known(id) else "Для маршрута откройте систему радиосканом возле корабля."
	var prefix := "Несколько компонентов; выбрана запись: " if ambiguous_query else ""
	if reference.has("group_anchor"):
		prefix = "HYG %s · " % reference.group_label
	_star_reference.text = prefix + "%s · %s\n%s · %.4f пк%s\nJ2000.0 · %s" % [reference.name, reference.identifier, coordinates, float(reference.distance_pc), equatorial, readiness]
	_star_reference.tooltip_text = str(reference.footer) + "\nСсылка на эту запись: " + str(reference.canonical_reference)
	_refresh_star_comparison(reference)


func _refresh_star_comparison(reference: Dictionary) -> void:
	var candidate := int(reference.get("system_id", -1))
	if candidate != _star_compare_candidate:
		var finger: Variant = _touches.find_key(_star_compare_button)
		if finger != null:
			_touches.erase(finger)
		_star_compare_candidate = candidate
	var pinned := _star_compare_origin >= 0
	_star_compare_button.disabled = not pinned and candidate < 0
	_star_compare_button.text = "Снять" if pinned else "Сравнить"
	_star_compare_button.tooltip_text = "Снять опорную звезду" if pinned else "Выбрать эту звезду началом сравнения"
	if not pinned:
		return
	var comparison := StellarWaypoint.compare(_star_compare_origin, candidate)
	if comparison.is_empty():
		var origin := StellarWaypoint.for_system(_star_compare_origin)
		_star_reference.text = "Начало · %s\n%s" % [origin.name, reference.get("reason", "Выберите другую звезду.")]
		return
	var origin: Dictionary = comparison.origin
	var target: Dictionary = comparison.target
	var delta: Array = comparison.delta_ly
	var distance := float(comparison.distance_ly)
	var distance_format := "%.6f" if distance < 0.001 else "%.3f"
	var delta_format := "%+.6f / %+.6f / %+.6f" if distance < 0.001 else "%+.3f / %+.3f / %+.3f"
	var composition := "%s / %s" % [origin.composition, target.composition]
	if comparison.same_hyg_group:
		composition = "HYG · общая каталожная группа, записей %d" % origin.hyg_group.size()
	_star_reference.text = "%s → %s · %s св. л.\nΔXYZ %s св. л. · %s\n%s" % [
		origin.name, target.name, (distance_format % distance).replace(".", ","),
		(delta_format % delta).replace(".", ","), comparison.epoch, composition,
	]
	_star_reference.tooltip_text = "Разность координат J2000.0. Для звёзд HYG планетных сведений нет, орбиты компонент не рассчитаны.\n"
	_star_reference.tooltip_text += str(origin.source_url)
	if target.source_url != origin.source_url:
		_star_reference.tooltip_text += "\n" + str(target.source_url)


func _toggle_star_comparison() -> void:
	if not is_open() or not _astronomy:
		return
	if _star_compare_origin >= 0:
		_star_compare_origin = -1
	else:
		var reference := _display_star_reference()
		if int(reference.get("system_id", -1)) != _star_compare_candidate or _validated_reference_text(reference).is_empty():
			_refresh_star_reference()
			return
		_star_compare_origin = int(reference.system_id)
	_clear_touches()
	_refresh_star_reference()


func _display_star_reference() -> Dictionary:
	var query := _star_search.text
	var reference := StellarWaypoint.for_system(_candidate) if query.strip_edges().is_empty() else StellarWaypoint.resolve(query)
	if (reference.status in ["ambiguous", "not_found", "group"] and _reference_explicit_system == _candidate
			and _reference_explicit_query == query and _listed_systems().has(_candidate)):
		var selected := StellarWaypoint.for_system(_candidate)
		selected["query_ambiguous"] = reference.status == "ambiguous"
		if reference.status == "group":
			selected["group_anchor"] = reference.group_anchor
			selected["group_label"] = reference.group_label
		return selected
	return reference


static func _component_query(reference: Dictionary) -> String:
	if reference.has("group_anchor"):
		var id := int(reference.get("system_id", reference.group_anchor))
		return str(StellarWaypoint.for_system(id).canonical_reference)
	var group := StellarWaypoint.group_for_system(int(reference.get("system_id", -1)))
	return str(group.get("group_query", ""))


func _refresh_component_button(reference: Dictionary) -> void:
	var action := _component_query(reference)
	if action != _component_action_query:
		var finger: Variant = _touches.find_key(_directory_button)
		if finger != null:
			_touches.erase(finger)
		_component_action_query = action
	var browsing := reference.has("group_anchor")
	_directory_button.set_pressed_no_signal(browsing)
	_directory_button.disabled = action.is_empty()
	_directory_button.visible = not action.is_empty()
	_directory_button.text = "Одна звезда" if browsing else "Компоненты"
	_directory_button.tooltip_text = "Вернуться к текущей звёздной записи" if browsing else "Показать связанные записи группы HYG"


static func _validated_reference_text(reference: Dictionary) -> String:
	if reference.get("status", "") != "resolved" or not reference.has("system_id"):
		return ""
	var text := str(reference.get("canonical_reference", ""))
	var verified := StellarWaypoint.resolve(text)
	return text if verified.status == "resolved" and verified.system_id == reference.system_id else ""


func _refresh_reference_copy(reference: Dictionary) -> void:
	var text := _validated_reference_text(reference)
	_star_copy_button.disabled = text.is_empty()
	_star_copy_button.text = "Скопировано" if not text.is_empty() and text == _last_export_reference and _last_export_copied else "Копировать"
	if text.is_empty():
		_star_copy_button.tooltip_text = "Сначала укажите точную запись или выберите компоненту из списка."
	elif text == _last_export_reference and not _last_export_copied:
		_star_copy_button.tooltip_text = "Буфер обмена недоступен. Ссылка на запись: " + text
	else:
		_star_copy_button.tooltip_text = "Скопировать ссылку без координат и игрового состояния: " + text


func _copy_star_reference() -> void:
	if not is_open() or not _astronomy:
		return
	# Recheck live input on release: a cached button must never copy a stale component.
	var reference := _display_star_reference()
	var text := _validated_reference_text(reference)
	if text.is_empty():
		_refresh_reference_copy(reference)
		return
	_clear_touches()
	var available := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if available:
		DisplayServer.clipboard_set(text)
	_last_export_reference = text
	_last_export_copied = available
	_refresh_reference_copy(reference)
	star_reference_exported.emit(text, available)


func _refresh_scanner() -> void:
	var scan: Dictionary = _flight.galaxy_scan_status()
	_scan_button.disabled = not scan.allowed
	_scan_button.tooltip_text = "Искать новые системы возле корабля" if scan.allowed else str(scan.reason)
	var result := "Новых сигналов: %d" % int(scan.unseen_count) if scan.allowed else str(scan.reason)
	if _last_scan_count > 0:
		result = "Открыто систем: %d · %s" % [_last_scan_count, result]
	_scan_label.text = "Радиус поиска %s св. л. · %s" % [_decimal(float(scan.range)), result]
	_refresh_deep_scanner(float(scan.range))


func _refresh_deep_scanner(radio_range: float) -> void:
	_bridge_origin = -1
	_bridge_exits.clear()
	_deep_results.clear()
	_bridge_button.hide()
	_deep_scan_button.visible = not (_astronomy or _legacy or Sector.is_astronomical_system(int(_flight.system_id)))
	if not _deep_scan_button.visible:
		_chart.set_local_bridges(-1, _bridge_exits)
		return
	var deep: Dictionary = _flight.deep_scan_status()
	_deep_scan_button.disabled = not deep.allowed
	_deep_scan_button.tooltip_text = ("Искать до %s св. л. и открывать мосты через пустые секторы" % _decimal(deep.range)
		if deep.allowed else str(deep.reason))
	if _known_lookup.has(int(deep.anchor)):
		_bridge_origin = int(deep.anchor)
		for id: int in deep.exits:
			if _known_lookup.has(id):
				_bridge_exits.append(id)
	_chart.set_local_bridges(_bridge_origin, _bridge_exits)
	# Keep bridge browsing stable across scans and reloads. Ordinary new
	# signals stay in the catalogue, including those from previous batches.
	_deep_results.assign(_bridge_exits)
	if _deep_results.is_empty():
		for id: int in _deep_batch:
			if _known_lookup.has(id):
				_deep_results.append(id)
	if not _deep_results.is_empty():
		_bridge_button.show()
		_bridge_button.disabled = _flight.jump_seconds_left > 0.0
		var index := _deep_results.find(_candidate)
		var caption := "Цель" if _bridge_exits.is_empty() else "Мост"
		var count := "%d/%d" % [index + 1, _deep_results.size()] if index >= 0 else str(_deep_results.size())
		_bridge_button.text = "%s %s ›" % [caption, count]
		_bridge_button.tooltip_text = "Перейти к следующей открытой цели дальнего поиска"
	if not deep.exits.is_empty():
		if _bridge_exits.is_empty():
			_scan_label.text = "Найдены мосты · запустите поиск" if _compact_layout else "Найдены мосты · нажмите «Дальний поиск»"
		elif _candidate in _bridge_exits and _bridge_origin != int(_flight.system_id):
			_scan_label.text = "Вход · %s" % Sector.system(_bridge_origin).name
		else:
			_scan_label.text = "Мостов · %d" % _bridge_exits.size() if _compact_layout else "Мостов в секторе · %d" % _bridge_exits.size()
	elif _compact_layout:
		_scan_label.text = "Открыто · %d" % _last_scan_count if _last_scan_count > 0 else "Радиоскан · %s св. л." % _decimal(radio_range)


func _refresh_bridge_cost(preview: Dictionary) -> void:
	if _candidate not in _bridge_exits:
		return
	var distance := Sector.jump_distance(_bridge_origin, _candidate)
	var fare: int = _flight.jump_tariff(_bridge_origin, _candidate)
	for leg: Dictionary in preview.get("legs", []):
		if leg.origin == _bridge_origin and leg.destination == _candidate:
			fare = int(leg.fuel)
			break
	var entry := str(Sector.system(_bridge_origin).name)
	var label := "Мост · %s св. л. · %d ед." % [_decimal(distance), fare]
	_description.text = "Вход в мост · %s. %s\n%s" % [entry, _affiliation.text, _description.text]
	_affiliation.text = label


func _toggle_scope() -> void:
	if is_open():
		_clear_touches()
		_atlas = false
		_sector_focus = _candidate if _sector_focus < 0 else -1
		_page_for_candidate()
		refresh()
		if _chart.showing_milky_way_center():
			_chart.focus_astronomy(_candidate)
			_refresh_astronomy_caption()
			_update_zoom_buttons()


func _toggle_atlas() -> void:
	if is_open():
		_clear_touches()
		var was_astronomy := _astronomy
		_leave_astronomy()
		_atlas = was_astronomy or not _atlas
		_sector_focus = -1
		_page_for_candidate()
		refresh()


func _toggle_astronomy() -> void:
	if not is_open():
		return
	if _astronomy:
		_leave_astronomy()
		_page_for_candidate()
		_clear_touches()
		refresh()
	else:
		_focus_astronomy(_candidate if Sector.is_astronomical_system(_candidate) else Sector.SOLAR_SYSTEM)


func _focus_astronomy(id: int) -> void:
	if not is_open():
		return
	if not _astronomy:
		_campaign_candidate = _candidate
		_campaign_atlas = _atlas
		_campaign_search.text = ""
	_astronomy = true
	_atlas = false
	_directory = false
	_sector_focus = -1
	_elevation = false
	_select_system(id)
	_chart.focus_astronomy(id)
	_refresh_astronomy_caption()
	_update_zoom_buttons()


func _leave_astronomy() -> void:
	if not _astronomy:
		return
	_astronomy = false
	_star_search.text = ""
	_atlas = _campaign_atlas
	_sector_focus = -1
	var route: Dictionary = _flight.planned_route()
	if not route.get("available", false) or int(route.goal) != _candidate:
		_candidate = _campaign_candidate if _flight.system_known(_campaign_candidate) else int(_flight.system_id)


func _toggle_projection() -> void:
	if is_open():
		_clear_touches()
		_elevation = not _elevation
		refresh()


func _toggle_drag_mode() -> void:
	if is_open() and not _drag_button.disabled:
		_clear_touches()
		_rotate_drag = not _rotate_drag
		_set_rotation_available(true)


func _set_rotation_available(available: bool) -> void:
	if not available:
		_rotate_drag = false
	_drag_button.disabled = not available
	_drag_button.set_pressed_no_signal(_rotate_drag)
	if not available:
		_drag_button.tooltip_text = "Атлас плотности поддерживает две проекции. Свободный поворот доступен в обзоре и секторе."
	elif _rotate_drag:
		_drag_button.tooltip_text = "Проведите по карте для поворота. Нажмите сюда для сдвига карты."
	else:
		_drag_button.tooltip_text = "Проведите по карте для сдвига. Нажмите сюда для поворота карты."


func _go_to_ship() -> void:
	if is_open():
		if _astronomy and Sector.is_astronomical_system(int(_flight.system_id)):
			_focus_astronomy(int(_flight.system_id))
			return
		_leave_astronomy()
		_atlas = false
		_chart.reset_view()
		_sector_focus = int(_flight.system_id)
		_select_system(_sector_focus)


func _go_to_core() -> void:
	if not is_open():
		return
	_clear_touches()
	if _astronomy:
		_sector_focus = -1
		_elevation = false
		_page_for_candidate()
		refresh()
		_chart.show_milky_way_center()
		_refresh_astronomy_caption()
		_update_zoom_buttons()
		return
	_atlas = true
	_sector_focus = -1
	_elevation = false
	_page_for_candidate()
	refresh()
	_chart.focus_atlas_core()
	_refresh_atlas_caption()
	_update_zoom_buttons()


func _zoom_chart(factor: float, anchor := Vector2.INF) -> void:
	if is_open():
		_clear_touches()
		_chart.zoom_by(factor, anchor if anchor.is_finite() else _chart.size * 0.5)
		_refresh_atlas_caption()
		_update_zoom_buttons()


func _update_zoom_buttons() -> void:
	_zoom_in_button.disabled = not _chart.can_zoom_in()
	_zoom_out_button.disabled = not _chart.can_zoom_out()


func _turn_page(delta: int) -> void:
	if is_open():
		_clear_touches()
		_system_page += delta
		refresh()


func _toggle_directory() -> void:
	if not is_open():
		return
	if _astronomy:
		var query := _component_query(_display_star_reference())
		if query.is_empty() or query != _component_action_query:
			_refresh_star_reference()
			return
		var reference := StellarWaypoint.resolve(query)
		var id := int(reference.get("group_anchor", reference.get("system_id", -1)))
		_star_search.text = query
		_last_export_reference = ""
		_sector_focus = -1
		_select_system(id)
		return
	_clear_touches()
	_directory = not _directory
	_campaign_search.text = ""
	_page_for_candidate()
	refresh()


func _scan_galaxy() -> void:
	if is_open() and not _scan_button.disabled:
		_clear_touches()
		var before := _known.size()
		galaxy_scan_requested.emit()
		if is_open():
			_collect_known_systems()
			_last_scan_count = maxi(0, _known.size() - before)
			_deep_batch.clear()
			refresh()


func _scan_deep_space() -> void:
	if not is_open() or not _deep_scan_button.is_visible_in_tree() or _deep_scan_button.disabled:
		return
	_clear_touches()
	var scan: Dictionary = _flight.deep_scan_status()
	if not scan.allowed:
		refresh()
		return
	var fresh: Array[int] = []
	for id: int in scan.targets:
		if not _known_lookup.has(id):
			fresh.append(id)
	deep_scan_requested.emit()
	if not is_open():
		return
	_collect_known_systems()
	_deep_batch.clear()
	for id in fresh:
		if _known_lookup.has(id):
			_deep_batch.append(id)
	_last_scan_count = _deep_batch.size()
	if _deep_batch.is_empty():
		refresh()
	else:
		_show_deep_result(_deep_batch[0])


func _next_deep_result() -> void:
	if not is_open() or not _bridge_button.is_visible_in_tree() or _bridge_button.disabled or _deep_results.is_empty():
		return
	var index := (_deep_results.find(_candidate) + 1) % _deep_results.size()
	_show_deep_result(_deep_results[index])


func _show_deep_result(id: int) -> void:
	if _astronomy or _legacy or not _flight.system_known(id):
		return
	_release_search()
	_directory = false
	_campaign_search.text = ""
	_sector_focus = -1
	_elevation = false
	_atlas = true
	_show_dossier(false)
	_select_system(id)
	var from_id := _bridge_origin if id in _bridge_exits else int(_flight.system_id)
	_chart.focus_scan_result(from_id, id)
	_refresh_atlas_caption()
	_update_zoom_buttons()


static func _page_scroll(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return scroll


func _build_dossier(parent: Control) -> void:
	_dossier_layout = VBoxContainer.new()
	_dossier_layout.add_theme_constant_override("separation", 6)
	parent.add_child(_dossier_layout)
	_dossier_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tabs := HBoxContainer.new()
	_dossier_layout.add_child(tabs)
	_dossier_trade_actions = HBoxContainer.new()
	_dossier_trade_actions.add_theme_constant_override("separation", 8)
	_dossier_layout.add_child(_dossier_trade_actions)
	_dossier_trade_previous = _button(_dossier_trade_actions, "‹", 44)
	_dossier_trade_previous.custom_minimum_size.x = 48
	_dossier_trade_previous.tooltip_text = "Предыдущий рынок"
	_dossier_trade_previous.pressed.connect(_change_trade_scope.bind(-1))
	_dossier_trade_scope = _label(_dossier_trade_actions, "", 15, MINT)
	_dossier_trade_scope.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_trade_scope.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dossier_trade_scope.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_dossier_trade_next = _button(_dossier_trade_actions, "›", 44)
	_dossier_trade_next.custom_minimum_size.x = 48
	_dossier_trade_next.tooltip_text = "Следующий рынок"
	_dossier_trade_next.pressed.connect(_change_trade_scope.bind(1))
	_dossier_scroll = ScrollContainer.new()
	_dossier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dossier_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_dossier_layout.add_child(_dossier_scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_scroll.add_child(pages)
	for title: String in ["Сведения", "Торговля", "Архив", "Сводка"]:
		var tab := _button(tabs, title, 44)
		tab.add_theme_font_size_override("font_size", 15)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.pressed.connect(_set_dossier_page.bind(_dossier_tabs.size()))
		_dossier_tabs.append(tab)
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 6)
		pages.add_child(page)
		_dossier_pages.append(page)

	var overview := _dossier_pages[DossierPage.OVERVIEW]
	_dossier_short = _dossier_text(overview)
	_dossier_operational_overview = VBoxContainer.new()
	_dossier_operational_overview.add_theme_constant_override("separation", 6)
	overview.add_child(_dossier_operational_overview)
	_label(_dossier_operational_overview, "Звёзды системы", 17, MINT)
	_dossier_stars = _dossier_text(_dossier_operational_overview)
	_label(_dossier_operational_overview, "Население и управление", 17, MINT)
	_dossier_population = _dossier_text(_dossier_operational_overview)
	_label(_dossier_operational_overview, "Действующие порты", 17, MINT)
	_dossier_ports = _dossier_text(_dossier_operational_overview)

	var trade := _dossier_pages[DossierPage.TRADE]
	_dossier_trade_profile = _dossier_text(trade)
	_dossier_customs = PanelContainer.new()
	_dossier_customs.add_theme_stylebox_override("panel", _style(Color("27241e"), Color("7a5f40"), 8, 9.0))
	trade.add_child(_dossier_customs)
	_dossier_customs_rule = _dossier_text(_dossier_customs)
	_dossier_customs_rule.add_theme_color_override("font_color", AMBER)
	_dossier_customs.hide()
	_label(trade, "Складские остатки по категориям", 17, MINT)
	_dossier_stock = _dossier_text(trade)
	_label(trade, "Импорт в пути", 17, MINT)
	_dossier_imports = _dossier_text(trade)
	_label(trade, "Экспорт в пути", 17, MINT)
	_dossier_exports = _dossier_text(trade)
	_label(trade, "Второстепенные потребности и производство", 17, MINT)
	_dossier_secondary = _dossier_text(trade)
	var archive := _dossier_pages[DossierPage.ARCHIVE]
	_dossier_archive_title = _label(archive, "", 20, MINT)
	_dossier_archive_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dossier_archive_text = _dossier_text(archive)
	_dossier_observations = _dossier_text(archive)
	_dossier_dos = _dossier_text(archive)
	var briefing := _dossier_pages[DossierPage.BRIEFING]
	_label(briefing, SystemDossier.BRIEFING_HEADERS.source, 17, MINT)
	_dossier_briefing_source = _dossier_text(briefing)
	_label(briefing, SystemDossier.BRIEFING_HEADERS.bodies, 17, MINT)
	_dossier_briefing_bodies = _dossier_text(briefing)
	_label(briefing, SystemDossier.BRIEFING_HEADERS.environment, 17, MINT)
	_dossier_briefing_environment = _dossier_text(briefing)
	_label(briefing, SystemDossier.BRIEFING_HEADERS.support, 17, MINT)
	_dossier_briefing_support = _dossier_text(briefing)
	_dossier_briefing_actions = HBoxContainer.new()
	_dossier_briefing_actions.add_theme_constant_override("separation", 8)
	_dossier_layout.add_child(_dossier_briefing_actions)
	_dossier_briefing_copy = _button(_dossier_briefing_actions, "Копировать сводку", 44)
	_dossier_briefing_copy.add_theme_font_size_override("font_size", 15)
	_dossier_briefing_copy.pressed.connect(_copy_briefing)
	_dossier_briefing_feedback = _label(_dossier_briefing_actions, "", 14, MINT)
	_dossier_briefing_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dossier_briefing_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dossier_briefing_feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _refresh_dossier() -> void:
	var system := SystemDossier.read(_flight, _candidate)
	var cards := SystemDossier.description_cards(_flight, system)
	_dossier_short.text = cards.short
	_dossier_operational_overview.visible = system.known
	_dossier_archive_title.text = cards.title
	_dossier_archive_title.visible = not cards.title.is_empty()
	_dossier_archive_text.text = cards.archive
	_dossier_observations.text = cards.surveys
	_dossier_observations.visible = not cards.surveys.is_empty()
	_dossier_dos.text = str(cards.get("dos", ""))
	_dossier_dos.visible = not _dossier_dos.text.is_empty()
	_refresh_briefing(system.get("briefing", {}))
	_refresh_dossier_trade(system)
	if not system.known:
		return
	_dossier_stars.text = _stellar_summary(system.stars)
	_dossier_population.text = SystemDossier.civic_description(system)
	var ports := PackedStringArray()
	for port: int in system.ports:
		var stage := _thargoid_stage(port)
		if not stage.is_empty():
			# The general dossier assumes human staffing and authorities.
			_dossier_population.text = "Принадлежность · %s\n%s\nЭкономика · %s" % [system.faction, stage, system.economy]
			if not system.briefing.settlement.base.is_empty():
				_dossier_population.text += "\n" + str(system.briefing.settlement.base)
		ports.append(str(Sector.site(port).name))
	_dossier_ports.text = " · ".join(ports) if not ports.is_empty() else "Действующих портов нет."


func _refresh_dossier_trade(system: Dictionary) -> void:
	if _dossier_trade_system != _candidate:
		_dossier_trade_system = _candidate
		_dossier_trade_index = 0
	var previous_port := _selected_trade_port()
	_dossier_trade_ports.assign(system.ports)
	_dossier_trade_index = _dossier_trade_ports.find(previous_port) + 1
	var port := _selected_trade_port()
	_dossier_trade_actions.visible = _dossier_pages[DossierPage.TRADE].visible and not _dossier_trade_ports.is_empty()
	_dossier_trade_previous.disabled = _dossier_trade_index == 0
	_dossier_trade_next.disabled = _dossier_trade_index >= _dossier_trade_ports.size()
	_dossier_trade_scope.text = "Все рынки системы" if port < 0 else str(Sector.site(port).name)
	var trade := SystemDossier.trade_card(_flight, system, _candidate, port)
	_dossier_customs_rule.text = trade.get("customs", "")
	_dossier_customs.visible = not _dossier_customs_rule.text.is_empty()
	_dossier_trade_profile.text = ""
	_dossier_trade_profile.hide()
	if trade.is_empty():
		for label: Label in [_dossier_stock, _dossier_imports, _dossier_exports, _dossier_secondary]:
			label.text = SystemDossier.UNKNOWN_DESCRIPTION
		return
	if not str(trade.specialty).is_empty():
		_dossier_trade_profile.text = "Специализация · %s" % trade.specialty
		if int(trade.rate_minutes) > 0:
			_dossier_trade_profile.text += "\nВ скобках указан расчётный баланс за %d игровых мин до учёта рейсов и пределов склада." % trade.rate_minutes
		_dossier_trade_profile.show()
	var stock := PackedStringArray()
	for group in range(Economy.GROUPS.size()):
		var items := PackedStringArray()
		for good: String in Economy.goods_for_group(group):
			if trade.goods.has(good):
				items.append("%s %d" % [Economy.good_name(good), int(trade.goods[good])])
		if not items.is_empty():
			stock.append("%s · %s" % [Economy.GROUPS[group], ", ".join(items)])
	_dossier_stock.text = "\n".join(stock) if not stock.is_empty() else "Действующих портовых рынков нет."
	_dossier_imports.text = _shipment_list(trade.imports, "origin")
	_dossier_exports.text = _shipment_list(trade.exports, "destination")
	var flows: Dictionary = trade.flows
	if not flows.imports.is_empty():
		_dossier_imports.text += "\nОсновной спрос · " + ", ".join(flows.imports)
	if not flows.exports.is_empty():
		_dossier_exports.text += "\nМестное производство · " + ", ".join(flows.exports)
	_dossier_secondary.text = "Потребности · %s\nПроизводство · %s" % [
		", ".join(flows.secondary_imports) if not flows.secondary_imports.is_empty() else "—",
		", ".join(flows.secondary_exports) if not flows.secondary_exports.is_empty() else "—",
	] if not system.ports.is_empty() else "Действующих портовых рынков нет."


func _selected_trade_port() -> int:
	return _dossier_trade_ports[_dossier_trade_index - 1] if _dossier_trade_index > 0 else -1


func _change_trade_scope(step: int) -> void:
	if not is_open() or not _dossier_trade_actions.is_visible_in_tree():
		return
	_dossier_trade_index = clampi(_dossier_trade_index + step, 0, _dossier_trade_ports.size())
	_refresh_dossier_trade(SystemDossier.read(_flight, _candidate))
	_dossier_scroll.scroll_vertical = 0


func _refresh_briefing(briefing: Dictionary) -> void:
	var sections := SystemDossier.briefing_sections(briefing)
	_dossier_briefing_source.text = sections.source
	_dossier_briefing_bodies.text = sections.bodies
	_dossier_briefing_environment.text = sections.environment
	_dossier_briefing_support.text = sections.support
	_dossier_briefing_copy.disabled = briefing.is_empty()
	_dossier_briefing_feedback.text = ""
	var finger: Variant = _touches.find_key(_dossier_briefing_copy)
	if finger is int:
		_touches.erase(finger)


func _copy_briefing() -> void:
	if not is_open() or not _dossier_briefing_copy.is_visible_in_tree() or _dossier_briefing_copy.disabled:
		return
	var dossier := SystemDossier.read(_flight, _candidate)
	var text := SystemDossier.portable_briefing(dossier.get("briefing", {}))
	if text.is_empty():
		_refresh_briefing({})
		return
	var copied := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	if copied:
		DisplayServer.clipboard_set(text)
	_dossier_briefing_feedback.text = "Скопировано" if copied else "Буфер недоступен"
	_dossier_briefing_feedback.add_theme_color_override("font_color", MINT if copied else MUTED)
	briefing_exported.emit(text, copied)


func _toggle_dossier() -> void:
	if is_open():
		_clear_touches()
		_show_dossier(not _dossier_scroll.visible)
		if _dossier_scroll.visible:
			_refresh_dossier()


func _show_dossier(shown: bool) -> void:
	_dossier_layout.visible = shown
	_dossier_scroll.visible = shown
	if not shown:
		_dossier_trade_index = 0
	_set_dossier_page(DossierPage.OVERVIEW)
	_route_scroll.visible = not shown
	_route_details.visible = not shown
	_dossier_button.text = "Маршрут" if shown else "Досье"
	_dossier_button.set_pressed_no_signal(shown)
	_fit_detail_panel()


func _fit_detail_panel() -> void:
	var browsing := not _compact_layout or not _dossier_layout.visible
	_system_grid.visible = browsing
	_system_pager.visible = browsing
	_route_actions.visible = browsing


func _set_dossier_page(index: int) -> void:
	for page in range(_dossier_pages.size()):
		_dossier_pages[page].visible = index == page
		_dossier_tabs[page].set_pressed_no_signal(index == page)
	_dossier_trade_actions.visible = index == DossierPage.TRADE and not _dossier_trade_ports.is_empty()
	_dossier_briefing_actions.visible = index == DossierPage.BRIEFING
	_dossier_briefing_feedback.text = ""
	_dossier_scroll.scroll_vertical = 0
	_scroll_touch = -1


static func _dossier_text(content: Container) -> Label:
	var label := _label(content, "", 15, TEXT)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


static func _stellar_summary(stars: Array[Dictionary]) -> String:
	var lines := PackedStringArray()
	match stars.size():
		1: lines.append("Одиночная звезда")
		2: lines.append("Двойная звезда")
		_: lines.append("Звёзд в системе: %d" % stars.size())
	for star in stars:
		var spectral := str(star.spectral_class)
		lines.append(str(star.name) if spectral.is_empty() else "%s · %s" % [star.name, spectral])
	return "\n".join(lines)


static func _shipment_list(shipments: Array[Dictionary], endpoint: String) -> String:
	var lines := PackedStringArray()
	for shipment in shipments:
		var port := int(shipment[endpoint])
		var system := Sector.system(Sector.system_of_site(port))
		lines.append("%s · %d ед. · %s, %s" % [shipment.good_name, int(shipment.amount), system.name, Sector.site(port).name])
	return "\n".join(lines) if not lines.is_empty() else "Межзвёздных грузов в пути нет."


func close() -> void:
	_release_search()
	_clear_touches()
	_flight = null
	hide()


func is_open() -> bool:
	return _flight != null and visible


func _select_listed_system(button: Button) -> void:
	var id: Variant = _system_buttons.find_key(button)
	if id is int:
		if _directory and not _astronomy and not _campaign_search.text.strip_edges().is_empty():
			_campaign_search.release_focus()
			if _sector_focus >= 0:
				_sector_focus = id
		_select_system(id)


func _select_system(id: int) -> void:
	if is_open() and (Sector.is_astronomical_system(id) if _astronomy else _flight.system_known(id)):
		if _candidate != id:
			_emergency_armed = false
			_dossier_scroll.scroll_vertical = 0
			_route_scroll.scroll_vertical = 0
		_candidate = id
		if _astronomy:
			_reference_explicit_system = id
			_reference_explicit_query = _star_search.text
		_page_for_candidate()
		_clear_touches()
		refresh()


func _plan_route() -> void:
	if is_open() and not _plan_button.disabled and _flight.system_known(_candidate):
		_clear_touches()
		destination_selected.emit(_candidate)


func _start_jump() -> void:
	if not is_open():
		return
	var route: Dictionary = _flight.planned_route()
	if _flight.jump_seconds_left <= 0.0 and route.get("available", false) and int(route.goal) == _candidate and _flight.jump_status(int(route.next)).ok:
		_clear_touches()
		jump_requested.emit()


func _request_emergency_jump() -> void:
	if not is_open() or not _emergency_row.visible or _emergency_button.disabled:
		return
	var status: Dictionary = _flight.emergency_jump_status()
	if not status.ok:
		refresh()
		return
	_clear_touches()
	if _emergency_armed:
		_emergency_armed = false
		emergency_jump_requested.emit()
	else:
		_emergency_armed = true
		_refresh_emergency_jump(true, false)


func _request_hyperspace_track() -> void:
	if is_open() and _echo_row.visible and not _echo_track.disabled:
		_clear_touches()
		hyperspace_track_requested.emit()


func _request_hyperspace_analysis() -> void:
	if is_open() and _echo_row.visible and not _echo_analyze.disabled:
		_clear_touches()
		hyperspace_analysis_requested.emit(str(_flight.hyperspace_trail_status().id))


func _cancel_route() -> void:
	if is_open() and not _cancel_route_button.disabled:
		_clear_touches()
		_candidate = int(_flight.system_id)
		if _astronomy and not Sector.is_astronomical_system(_candidate):
			_candidate = Sector.SOLAR_SYSTEM
		if _sector_focus >= 0:
			_sector_focus = _candidate
		_page_for_candidate()
		route_cancel_requested.emit()


func _release_search() -> void:
	for field: LineEdit in [_campaign_search, _star_search]:
		if is_instance_valid(field) and field.has_focus():
			field.release_focus()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_hide()


func _search_input(touch: InputEventScreenTouch) -> bool:
	# Mouse emulation is disabled on the phone. Keep a single text-field
	# touch separate from chart gestures and show the keyboard on release.
	var field := _star_search if _astronomy else _campaign_search
	var over := field.is_visible_in_tree() and field.get_global_rect().has_point(touch.position)
	if touch.pressed and not touch.canceled:
		if not over:
			_release_search()
		elif _search_touch < 0:
			_search_touch = touch.index
			return true
	if not touch.pressed and _search_touch == touch.index:
		_search_touch = -1
		if over and not touch.canceled:
			if field.clear_button_enabled and touch.position.x > field.get_global_rect().end.x - 40:
				field.clear()
			field.grab_focus()
			field.caret_column = field.text.length()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_show(field.text, field.get_global_rect(),
					DisplayServer.KEYBOARD_TYPE_DEFAULT, field.max_length, field.caret_column)
		return true
	return false


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	var scroll := _dossier_scroll if _dossier_scroll.visible else _route_scroll
	if event is InputEventScreenTouch:
		if _search_input(event):
			get_viewport().set_input_as_handled()
			return
		var button: Button = _touches.get(event.index)
		_touches.erase(event.index)
		if event.index == _scroll_touch:
			_scroll_touch = -1
		if not event.canceled:
			if event.pressed:
				var hit := _button_at(event.position)
				if hit != null:
					if hit not in _touches.values():
						_touches[event.index] = hit
				elif scroll.get_global_rect().has_point(event.position):
					if _scroll_touch < 0:
						_scroll_touch = event.index
				elif _chart.get_global_rect().has_point(event.position):
					_begin_chart_gesture(event.index, event.position)
			elif button != null and button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(event.position):
				button.pressed.emit()
		if not event.pressed and event.index in [_chart_pointer, _pinch_pointer]:
			_end_chart_gesture(event.position, event.canceled, event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _search_touch:
			var field := _star_search if _astronomy else _campaign_search
			if not field.get_global_rect().has_point(event.position):
				_search_touch = -1
		if _pinch_pointer >= 0 and event.index in [_chart_pointer, _pinch_pointer]:
			_move_pinch(event.index, event.position)
		elif event.index == _chart_pointer:
			_move_chart_gesture(event.position)
		elif event.index == _scroll_touch:
			scroll.scroll_vertical = maxi(0, scroll.scroll_vertical - roundi(event.relative.y))
		var button: Button = _touches.get(event.index)
		if button != null and not button.get_global_rect().has_point(event.position):
			_touches.erase(event.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _chart_pointer == CHART_MOUSE:
		_move_chart_gesture(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		_mouse_chart_event(event)


func _mouse_chart_event(event: InputEventMouseButton) -> void:
	var over_chart := _chart.get_global_rect().has_point(event.position)
	if event.pressed and over_chart and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom_chart(1.5 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.5, _chart_local(event.position))
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		# A physical button can show a different system after changing pages.
		var hit := _catalog_button_at(event.position)
		var held := _mouse_catalog_button
		_mouse_catalog_button = hit if event.pressed else null
		if not event.pressed and held != null and held == hit:
			hit.pressed.emit()
		if hit != null or held != null:
			get_viewport().set_input_as_handled()
		elif event.pressed and over_chart:
			_begin_chart_gesture(CHART_MOUSE, event.position)
			get_viewport().set_input_as_handled()
		if not event.pressed and _chart_pointer == CHART_MOUSE:
			_end_chart_gesture(event.position, false)
			get_viewport().set_input_as_handled()


func _begin_chart_gesture(pointer: int, point: Vector2) -> void:
	if _chart_pointer == -1:
		_chart_pointer = pointer
		_chart_press_point = _chart_local(point)
		_chart_last_point = _chart_press_point
		_chart_pressed_system = _chart.system_at(_chart_press_point)
		_chart_dragged = false
	elif pointer >= 0 and _chart_pointer >= 0 and pointer != _chart_pointer and _pinch_pointer < 0:
		_pinch_pointer = pointer
		_pinch_last_point = _chart_local(point)
		_chart_dragged = true
		_chart_pressed_system = -1


func _move_pinch(pointer: int, point: Vector2) -> void:
	var previous := _chart_last_point.distance_to(_pinch_last_point)
	var anchor := (_chart_last_point + _pinch_last_point) * 0.5
	if pointer == _pinch_pointer:
		_pinch_last_point = _chart_local(point)
	else:
		_chart_last_point = _chart_local(point)
	var current := _chart_last_point.distance_to(_pinch_last_point)
	if minf(previous, current) < DRAG_THRESHOLD:
		return
	_chart.zoom_by(current / previous, anchor, true)
	_chart.pan_by((_chart_last_point + _pinch_last_point) * 0.5 - anchor)
	_refresh_atlas_caption()
	_update_zoom_buttons()


func _move_chart_gesture(point: Vector2) -> void:
	var local := _chart_local(point)
	if not _chart_dragged and local.distance_to(_chart_press_point) < DRAG_THRESHOLD:
		return
	_chart_dragged = true
	var delta := local - _chart_last_point
	if _rotate_drag:
		_chart.rotate_by(delta)
	else:
		_chart.pan_by(delta)
		_refresh_atlas_caption()
	_chart_last_point = local


func _end_chart_gesture(point: Vector2, canceled: bool, pointer := CHART_MOUSE) -> void:
	if _pinch_pointer >= 0:
		# The remaining finger can pan but lifting it must never pick a star.
		if pointer == _chart_pointer:
			_chart_pointer = _pinch_pointer
			_chart_last_point = _pinch_last_point
		_pinch_pointer = -1
		return
	var keep := not canceled and not _chart_dragged and _chart_pressed_system >= 0
	var id := _chart_pressed_system
	_chart_pointer = -1
	if keep and _chart_system_at(point) == id:
		_select_system(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_release_search()
		_clear_touches()


func _clear_touches() -> void:
	_touches.clear()
	_search_touch = -1
	_scroll_touch = -1
	_mouse_catalog_button = null
	_chart_pointer = -1
	_pinch_pointer = -1


func _button_at(point: Vector2) -> Button:
	for tab in _dossier_tabs:
		if tab.is_visible_in_tree() and tab.get_global_rect().has_point(point):
			return tab
	for market_button: Button in [_dossier_trade_previous, _dossier_trade_next]:
		if (market_button.is_visible_in_tree() and not market_button.disabled
				and market_button.get_global_rect().has_point(point)):
			return market_button
	if (_dossier_briefing_copy.is_visible_in_tree() and not _dossier_briefing_copy.disabled
			and _dossier_briefing_copy.get_global_rect().has_point(point)):
		return _dossier_briefing_copy
	for button: Button in [
		_plan_button, _cancel_route_button, _jump_button, _emergency_button, _echo_track, _echo_analyze,
		_dossier_button, _close_button,
		_scope_button, _atlas_button, _astronomy_button, _sun_button, _projection_button, _drag_button, _ship_button, _core_button,
		_zoom_in_button, _zoom_out_button, _star_copy_button, _star_compare_button,
		_scan_button, _deep_scan_button, _bridge_button, _previous_page_button, _next_page_button, _directory_button
	]:
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point):
			return button
	return _catalog_button_at(point)


func _catalog_button_at(point: Vector2) -> Button:
	for button: Button in _system_buttons.values():
		if button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return button
	return null


func _chart_system_at(point: Vector2) -> int:
	return _chart.system_at(_chart_local(point))


func _chart_local(point: Vector2) -> Vector2:
	return _chart.get_global_transform_with_canvas().affine_inverse() * point


func _update_insets() -> void:
	var short_screen := get_viewport().get_visible_rect().size.y < 570.0
	var insets := Vector4(24, 10, 24, 10) if short_screen else Vector4(24, 20, 24, 20)
	if OS.has_feature("android"):
		var display := Vector2(DisplayServer.window_get_size())
		var safe := DisplayServer.get_display_safe_area()
		if display.x > 0.0 and display.y > 0.0 and safe.has_area():
			var scale := get_viewport().get_visible_rect().size / display
			insets.x += maxf(0.0, safe.position.x * scale.x)
			insets.y += maxf(0.0, safe.position.y * scale.y)
			insets.z += maxf(0.0, (display.x - safe.end.x) * scale.x)
			insets.w += maxf(0.0, (display.y - safe.end.y) * scale.y)
	_insets.add_theme_constant_override("margin_left", ceili(insets.x))
	_insets.add_theme_constant_override("margin_top", ceili(insets.y))
	_insets.add_theme_constant_override("margin_right", ceili(insets.z))
	_insets.add_theme_constant_override("margin_bottom", ceili(insets.w))
	_compact_layout = get_viewport().get_visible_rect().size.x - insets.x - insets.z < 960.0
	# Keep the six catalogue buttons and the route scroll reachable when
	# the historical name and jump details are both shown on a short screen.
	_system_grid.columns = 3 if short_screen else 2
	_system_grid.custom_minimum_size.y = 91 if short_screen else 138
	for button in _catalog_buttons:
		button.add_theme_font_size_override("font_size", 14 if short_screen else 17)
	_destination.add_theme_font_size_override("font_size", 21 if short_screen else 26)
	_fit_detail_panel()


static func _decimal(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


@warning_ignore("integer_division")
static func _duration(seconds: float) -> String:
	var rounded := ceili(maxf(0.0, seconds))
	return "%02d:%02d:%02d" % [rounded / 3600, rounded / 60 % 60, rounded % 60]


static func _metric(parent: Container, caption: String) -> Label:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_label(row, caption, 16, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var metric := _label(row, "", 18, TEXT)
	metric.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return metric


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
	button.add_theme_stylebox_override("normal", _style(Color("102632"), Color("21404e"), 8, 12))
	button.add_theme_stylebox_override("hover", _style(Color("163743"), BORDER, 8, 12))
	button.add_theme_stylebox_override("pressed", _style(Color("1b454d"), MINT, 8, 12))
	button.add_theme_stylebox_override("disabled", _style(Color("10202a"), BORDER, 8, 12))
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
	box.content_margin_top = padding * 0.65
	box.content_margin_bottom = padding * 0.65
	return box
