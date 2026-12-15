extends SceneTree
## Supply a PNG directory after -- on a graphical run to capture the real
## Lave to Riedquat route. The remaining coverage uses six local map fixtures.
const Sector := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Start := preload("res://scripts/lave_voyage.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const LocalMap := preload("res://scripts/sector_map.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const RIEDQUAT := 949736
const STEP := 1.0 / 60.0

var _view: Viewport
var _galaxy := GalaxyMap.new()
var _local := LocalMap.new()
var _pilot: Flight
var _capture_dir := ""
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		var compact := SubViewport.new()
		compact.size = Vector2i(854, 480)
		root.add_child(compact)
		_view = compact
	else:
		_view = root
		_capture_dir = args[0]
	_view.add_child(_galaxy)
	_view.add_child(_local)
	_galaxy.destination_selected.connect(func(system: int) -> void:
		if _pilot.plan_jump(system):
			_galaxy.refresh())
	_local.destination_selected.connect(func(port: int) -> void: _pilot.select_target(port))
	await _route()
	await _catalog()
	if _view != root:
		_view.queue_free()
	else:
		_galaxy.queue_free()
		_local.queue_free()
	await process_frame
	print("Pirate map warnings: %d checks, %d failures." % [_checks, _failures.size()])
	for line in _failures:
		printerr(line)
	quit(int(not _failures.is_empty()))


func _route() -> void:
	_pilot = Start.create()
	if not _expect(_pilot != null and _pilot.scan_galaxy() and _pilot.system_known(RIEDQUAT), "Discover Riedquat from Lave"):
		return
	var before := _pilot.snapshot()
	_galaxy.open(_pilot)
	await _layout()
	_expect(not _galaxy._haven_warning.visible, "Lave has no warning")
	_tap(_galaxy._directory_button)
	_find(_galaxy._campaign_search, "Riedquat")
	await _layout()
	if not _expect(_galaxy._system_buttons.has(RIEDQUAT), "Select the discovered destination by its canonical name"):
		return
	_tap(_galaxy._system_buttons[RIEDQUAT])
	await _layout()
	_expect(_galaxy._candidate == RIEDQUAT and _warning_fits() and not _galaxy._plan_button.disabled
			and _pilot.snapshot() == before, "Read the warning before committing a course")
	_tap(_galaxy._plan_button)
	await _layout()
	if not _expect(_pilot.planned_route().get("next") == RIEDQUAT and _warning_fits(), "Warning survives route confirmation"):
		return
	_tap(_galaxy._directory_button)
	await _layout()
	_galaxy.close()
	if not _expect(_pilot.dock_action(), "Leave Lave Station"):
		return
	for frame in range(60 * 15):
		if _pilot.docked < 0:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_pilot.change_throttle(0.18)
	for frame in range(60 * 25):
		if _pilot.jump_status(RIEDQUAT).ok:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_galaxy.open(_pilot)
	await _layout()
	_tap(_galaxy._scope_button)
	await _layout()
	_expect(_warning_fits() and not _galaxy._jump_button.disabled and _inside(_galaxy._jump_button),
		"Reopening the saved course warns immediately above a reachable jump action")
	await _capture("pirate-route")
	_galaxy.close()
	if not _expect(_pilot.start_jump(), "Begin the planned jump"):
		return
	for frame in range(60 * 10):
		if _pilot.system_id == RIEDQUAT:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _expect(_pilot.system_id == RIEDQUAT, "Arrive in Riedquat"):
		return
	_local.open(_pilot)
	await _layout()
	_tap(_local._ports_filter)
	await _layout()
	_tap(_local._site_buttons[Havens.port_for(RIEDQUAT)])
	await _layout()
	_tap(_local._ports_filter)
	await _layout()
	if _local._vicinity_button.visible:
		_tap(_local._vicinity_button)
		_tap(_local._view_button)
		await _layout()
	_expect(_local._haven_warning.visible, "The selected orbiting station is a pirate haven")
	await _capture("pirate-port")
	_local.close()


func _catalog() -> void:
	_pilot = Start.create()
	for system: int in Havens.PORTS:
		_pilot.cartography.mark_discovered(system, 0.0)
	var before := _pilot.snapshot()
	_galaxy.open(_pilot)
	_galaxy._toggle_directory()
	_expect(Havens.PORTS.size() == 6, "Six designated systems")
	var surface := 0
	for system: int in Havens.PORTS:
		var port := Havens.port_for(system)
		var entry := Sector.site(port)
		var name := str(Sector.system(system).name)
		if entry.has("ground_body"):
			surface += 1
		_find(_galaxy._campaign_search, name)
		await _layout()
		if not _expect(_galaxy._system_buttons.has(system), "Name search kept " + name):
			continue
		_tap(_galaxy._system_buttons[system])
		await _layout()
		_expect(_galaxy._candidate == system and _galaxy._destination.text == name
			and str(entry.name) in _galaxy._haven_warning.text and _warning_fits(), "Named port warning in " + name)
		_expect(_inside(_galaxy._plan_button) and _inside(_galaxy._jump_button)
			and _galaxy._route_scroll.size.y >= 30, "Reachable route controls in " + name)
		_galaxy._route_scroll.scroll_vertical = 5000
		_tap(_galaxy._dossier_button)
		await _layout()
		_expect(_warning_fits() and _galaxy._dossier_scroll.visible, "Warning stays visible in dossier for " + name)
		_tap(_galaxy._dossier_button)
		_find(_galaxy._campaign_search, "Lave")
		await _layout()
		_tap(_galaxy._system_buttons[Sector.LAVE_SYSTEM])
		await _layout()
		_expect(not _galaxy._haven_warning.visible and _galaxy._haven_warning.text.is_empty()
			and not _galaxy._system_buttons[Sector.LAVE_SYSTEM].has_theme_color_override("font_color"),
			"Reused catalogue slot clears the pirate tint after " + name)
	_expect(surface == 3 and _pilot.snapshot() == before, "Three ground and three orbital havens. Browsing does not alter the save.")
	_galaxy._refresh_haven_warning(RIEDQUAT)
	_expect(_galaxy._haven_warning.visible and "Riedquat" in _galaxy._haven_warning.text,
		"An unsafe first leg warns even with a safe final destination")
	_galaxy.close()
	for system: int in Havens.PORTS:
		await _local_system(system)
	_local.open(Start.create())
	await _layout()
	_expect(_local._chart.haven_site == -1 and not _local._haven_warning.visible
		and _local._catalog_matches("пират").is_empty(), "A safe system does not inherit the previous marker")
	_local.close()


func _local_system(system: int) -> void:
	var port := Havens.port_for(system)
	var entry := Sector.site(port)
	var name := str(Sector.system(system).name)
	_pilot = Flight.new()
	_pilot.system_id = system
	_pilot.cartography.mark_discovered(system, 0.0)
	_pilot.docked = -1
	_pilot._port_account.leave()
	_pilot.target = Sector.star_for(system)
	_local.open(_pilot)
	await _layout()
	_expect(_local._chart.haven_site == port and not _local._haven_warning.visible
		and _local._catalog_matches("№%d" % entry.dos_index) == [port]
		and port in _local._catalog_matches(entry.dos_name) and port in _local._catalog_matches(entry.name),
		"Keep local name, original name, row number and marker in " + name)
	_expect(_local._catalog_matches("пират") == [port], "Role search in the full list for " + name)
	_tap(_local._ports_filter)
	_find(_local._solar_search, " ПИРАТ ")
	await _layout()
	if _expect(_local._solar_matches == [port], "Role search in ports for " + name):
		var button := _local._site_buttons[port]
		_expect("Пираты" in button.text and entry.name in button.text and entry.dos_name in button.tooltip_text,
			"Preserve both port names in " + name)
		_tap(button)
		await _layout()
		_expect(_local._candidate == port and _local._chart.selected_site == port and _inside(_local._haven_warning)
			and "скупщик" in _local._haven_warning.text and "ограб" in _local._haven_warning.text
			and _local._solar_scroll.size.y >= 45, "Warning and list remain visible at " + name)
		_tap(_local._select_button)
		_expect(_pilot.target == port, "Navigation keeps live port ID in " + name)
		_tap(_local._solar_clear)
		await _layout()
		for other: int in Sector.ports_for(system):
			if other != port:
				_local._select_site(other)
				_expect(not _local._haven_warning.visible and "Пираты" not in _local._site_buttons[other].text,
					"Ordinary stations stay neutral in " + name)
	_local.close()


func _warning_fits() -> bool:
	var warning := _galaxy._haven_warning
	return _inside(warning) and "Пираты" in warning.text and "ограбления" in warning.text \
		and warning.get_theme_font("font").get_string_size(warning.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			warning.get_theme_font_size("font_size")).x <= warning.size.x


func _layout() -> void:
	await process_frame
	await process_frame


func _find(field: LineEdit, text: String) -> void:
	field.text = text
	field.text_changed.emit(text)


func _inside(control: Control) -> bool:
	return control.is_visible_in_tree() and control.size.x > 0 and control.size.y > 0 \
		and _view.get_visible_rect().encloses(control.get_global_rect())


func _tap(control: Control) -> void:
	if not _expect(_inside(control), "Touchable control %s" % control.name):
		return
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.pressed = pressed
		touch.position = control.get_global_rect().get_center()
		_view.push_input(touch, true)


func _capture(label: String) -> void:
	if _capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var filename := "Elite-%s-%s.png" % [ProjectSettings.get_setting("application/config/version"), label]
	_expect(root.get_texture().get_image().save_png(_capture_dir.path_join(filename)) == OK, "Save " + filename)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
