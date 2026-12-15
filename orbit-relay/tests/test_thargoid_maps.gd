extends SceneTree
## Open the maps at controlled coordinates. The world calendar builds the
## stations. Pass a directory after -- on a graphical run for two PNGs.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const LocalMap := preload("res://scripts/sector_map.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const STAGES := ["", "Форпост", "Верфь", "Город-улей"]
const MIACKCE := 419885686

var _view: Viewport
var _galaxy := GalaxyMap.new()
var _local := LocalMap.new()
var _pilot := Flight.new()
var _captures := ""
var _selected: Array[int] = []
var _checks := 0
var _errors: Array[String] = []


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
		_captures = args[0]
	_view.add_child(_galaxy)
	_view.add_child(_local)
	_local.destination_selected.connect(func(id: int) -> void:
		if _pilot.select_target(id):
			_selected.append(id))
	var colonies := Catalog.thargoid_colonies()
	if _expect(colonies.size() == 6 and colonies[0].system == MIACKCE, "Six colony addresses, beginning in Miackce"):
		await _construction(colonies[0].port)
		await _exploration(colonies)
	if _view != root:
		_view.queue_free()
	else:
		_galaxy.queue_free()
		_local.queue_free()
	await process_frame
	print("Thargoid maps: %d checks, %d failures." % [_checks, _errors.size()])
	for line in _errors:
		printerr(line)
	quit(int(not _errors.is_empty()))


func _construction(port: int) -> void:
	_galaxy.open(_pilot)
	await _layout()
	_tap(_galaxy._directory_button)
	_find(_galaxy._campaign_search, "Miackce")
	_galaxy._select_system(MIACKCE)
	_expect(_galaxy._listed_systems().is_empty() and _galaxy._candidate != MIACKCE,
		"Knowing a DOS name does not discover an unknown sector")
	_galaxy.close()
	_at_system(MIACKCE)
	_local.open(_pilot)
	await _layout()
	_local._select_site(port)
	_expect(_pilot.thargoid_level(port) == 0 and not _local._chart.centers.has(port)
		and not _local._site_buttons.has(port) and _local._candidate != port
		and _local._catalog_matches("таргоид").is_empty(), "A planned address is not a flight target")
	_local.close()
	_galaxy.open(_pilot)
	await _layout()
	_tap(_galaxy._directory_button)
	_find(_galaxy._campaign_search, "таргоид")
	_expect(_galaxy._listed_systems().is_empty() and "Таргоиды" not in _galaxy._affiliation.text
		and Catalog.site(port).name not in _galaxy._description.text, "The map does not advertise an unbuilt colony")
	_pilot._advance_world_calendar(600.0)
	_galaxy.refresh()
	await _layout()
	_expect(_pilot.thargoid_level(port) == 1 and _galaxy._listed_systems() == [MIACKCE],
		"Commissioning updates an open directory without rediscovering the system")
	var seen: Array[int] = []
	for tick in range(60):
		var level := _pilot.thargoid_level(port)
		if level > 0 and level not in seen:
			seen.append(level)
			_galaxy.refresh()
			await _layout()
			_check_stage(port, level)
		if tick == 59:
			break
		_pilot._advance_world_calendar(600.0)
	_expect(seen == [1, 2, 3], "All three stages of the first colony appear on the map")
	_galaxy.close()


func _exploration(colonies: Array[Dictionary]) -> void:
	_galaxy.open(_pilot)
	_galaxy._toggle_directory()
	_find(_galaxy._campaign_search, "таргоиды")
	_expect(_galaxy._listed_systems() == [MIACKCE], "Completed but unobserved systems remain hidden")
	_galaxy.close()
	for colony: Dictionary in colonies:
		_pilot.cartography.mark_discovered(colony.system, _pilot.orbit_time)
	var prior := _pilot.snapshot()
	_galaxy.open(_pilot)
	_galaxy._toggle_directory()
	_find(_galaxy._campaign_search, " ТАРГОИД ")
	await _layout()
	_expect(_galaxy._listed_systems().size() == colonies.size(), "All known active colonies are searchable")
	for colony: Dictionary in colonies:
		var system: int = colony.system
		if not _expect(_galaxy._system_buttons.has(system), "Known colony in directory %d" % system):
			continue
		_tap(_galaxy._system_buttons[system])
		await _layout()
		var level := _pilot.thargoid_level(colony.port)
		_expect(_galaxy._candidate == system and level > 0, "Select system %d" % system)
		_check_stage(colony.port, level)
		_tap(_galaxy._dossier_button)
		await _layout()
		_expect("Таргоиды" in _galaxy._dossier_population.text and STAGES[level] in _galaxy._dossier_population.text
			and colony.name in _galaxy._dossier_ports.text, "Station and stage in the public dossier")
		_tap(_galaxy._dossier_button)
	_find(_galaxy._campaign_search, "Miackce")
	_expect(_galaxy._listed_systems() == [MIACKCE], "Original system name is still searchable")
	_galaxy._select_system(MIACKCE)
	_tap(_galaxy._directory_button)
	await _layout()
	_tap(_galaxy._scope_button)
	await _layout()
	await _capture("thargoid-galaxy")
	_galaxy._select_system(Catalog.HOME_SYSTEM)
	_expect("Таргоиды" not in _galaxy._affiliation.text and "Улей" not in _galaxy._description.text,
		"No stale faction when selecting a human system")
	_galaxy.close()
	_expect(_pilot.snapshot() == prior, "Map inspection leaves the save unchanged")
	for colony: Dictionary in colonies:
		await _local_station(colony)
	_local.open(Flight.new())
	await _layout()
	_expect(_local._chart.thargoid_ports.is_empty() and not _local._solar_targets.visible,
		"Ordinary systems keep their usual layout and symbols")
	_local.close()


func _at_system(system: int) -> void:
	_pilot.system_id = system
	_pilot.cartography.mark_discovered(system, _pilot.orbit_time)
	_pilot.docked = -1
	_pilot._port_account.leave()
	_pilot.target = Catalog.star_for(system)
	_pilot.position = _pilot.target_position(_pilot.target) + Vector3.BACK * 650.0


func _check_stage(port: int, level: int) -> void:
	_expect("Таргоиды" in _galaxy._affiliation.text and STAGES[level] in _galaxy._affiliation.text
		and "%d/3" % level in _galaxy._affiliation.text and Catalog.site(port).name in _galaxy._description.text
		and _visible(_galaxy._affiliation) and _visible(_galaxy._jump_button), "Visible affiliation, level and route controls")


func _local_station(colony: Dictionary) -> void:
	_at_system(colony.system)
	_local.open(_pilot)
	await _layout()
	var port: int = colony.port
	var level := _pilot.thargoid_level(port)
	if not _expect(_local._catalog_matches("таргоид") == [port] and _local._catalog_matches(colony.name) == [port]
		and _local._chart.thargoid_ports.get(port) == level, "Name and faction identify " + str(colony.name)):
		_local.close()
		return
	_tap(_local._ports_filter)
	_find(_local._solar_search, " ТАРГОИДЫ ")
	await _layout()
	var button := _local._site_buttons[port]
	_expect(_local._solar_matches == [port] and "Таргоиды" in button.text and colony.name in button.text,
		"Ports-only search keeps the station name")
	_tap(button)
	await _layout()
	_expect(_local._candidate == port and _local._chart.selected_site == port
		and "Таргоиды" in _local._detail.text and STAGES[level] in _local._detail.text and "%d/3" % level in _local._detail.text
		and _visible(_local._select_button) and _local._solar_scroll.size.y >= 45, "Route and search remain accessible")
	_tap(_local._survey_button)
	await _layout()
	_expect("Таргоиды" in _local._survey_identity.text and _local._survey_identity.visible,
		"Station affiliation is available on the Data tab")
	_tap(_local._survey_button)
	_tap(_local._solar_clear)
	await _layout()
	if colony.system == MIACKCE:
		await _capture("thargoid-station")
	_tap(_local._select_button)
	_expect(not _selected.is_empty() and _selected.back() == port and _pilot.target == port,
		"Route forwards the flight ID of " + str(colony.name))
	_local.close()


func _find(field: LineEdit, query: String) -> void:
	field.text = query
	field.text_changed.emit(query)


func _layout() -> void:
	await process_frame
	await process_frame


func _visible(control: Control) -> bool:
	return control.is_visible_in_tree() and control.get_global_rect().has_area() and _view.get_visible_rect().encloses(control.get_global_rect())


func _tap(control: Control) -> void:
	if not _expect(_visible(control), "Reachable button " + control.name):
		return
	for down: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.pressed = down
		touch.position = control.get_global_rect().get_center()
		_view.push_input(touch, true)


func _capture(label: String) -> void:
	if _captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var filename := "Elite-%s-%s.png" % [ProjectSettings.get_setting("application/config/version"), label]
	_expect(root.get_texture().get_image().save_png(_captures.path_join(filename)) == OK, "Save " + filename)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_errors.append(message)
	return condition
