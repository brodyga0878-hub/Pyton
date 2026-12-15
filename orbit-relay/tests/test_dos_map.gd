extends SceneTree
## The map must route to live site IDs, never to the row number in the DOS bank.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const LocalMap := preload("res://scripts/sector_map.gd")
const Names := preload("res://scripts/sector_names.gd")
const GATEWAY := Catalog.GATEWAY_SYSTEM
const SCREEN := Rect2(0, 0, 854, 480)

var _view: SubViewport
var _map: LocalMap
var _pilot: Flight
var _destinations: Array[int] = []
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(SCREEN.size)
	root.add_child(_view)
	_map = LocalMap.new()
	_view.add_child(_map)
	_map.destination_selected.connect(func(id: int) -> void:
		if _pilot.select_target(id):
			_destinations.append(id))
	await _solar()
	await _gateway()
	await _lave()
	await _listed_systems()
	_view.queue_free()
	await process_frame
	print("DOS system map: %d checks, %d failures." % [_checks, _failures.size()])
	for message in _failures:
		printerr(message)
	quit(int(not _failures.is_empty()))


func _open(system: int) -> void:
	if _map.is_open():
		_map.close()
	_pilot = Flight.new()
	if system == Catalog.SOLAR_SYSTEM:
		_pilot.start_solar_voyage()
	else:
		_pilot.system_id = system
		_pilot.cartography.mark_discovered(system, 0.0)
		_pilot.docked = -1
		_pilot._port_account.leave()
		_pilot.target = Catalog.star_for(system)
	_map.open(_pilot)
	await process_frame
	await process_frame


func _solar() -> void:
	await _open(Catalog.SOLAR_SYSTEM)
	var here := _pilot.cartography.snapshot()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	var station := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 14)
	var amalthea := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 27)
	_expect(_map._solar_matches.size() == 60 and _map._ports_filter.is_visible_in_tree()
		and SCREEN.encloses(_map._ports_filter.get_global_rect()), "Sixty solar targets and a reachable ports toggle")
	_tap(_map._ports_filter)
	await process_frame
	_expect(_map._ports_only and _map._solar_matches.size() == 18
		and _map._solar_matches.all(Catalog.is_port), "Tap filters the list to the eighteen active ports")
	_tap(_map._solar_search)
	for letter in "Earth":
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = letter.unicode_at(0)
		_view.push_input(key, true)
	await process_frame
	_expect(_map._solar_matches.size() == 10 and london in _map._solar_matches and station in _map._solar_matches,
		"Earth search in ports mode finds both kinds of berth")
	await _find("London")
	if _expect(_map._solar_matches == [london], "Original spelling finds the Russian London button"):
		_tap(_map._site_buttons[london])
		await process_frame
		_expect(_map._candidate == london and "Земля" in _map._detail.text and SCREEN.encloses(_map._select_button.get_global_rect()),
			"Ground berth names its host and keeps route action on screen")
		_tap(_map._vicinity_button)
		await process_frame
		await process_frame
		var chart := _map._chart
		_expect(chart.zoom_host == Catalog.SOLAR_EARTH and chart.zoom_sites.size() == 8
			and not chart.zoom_sites.has(station) and chart._bounds().size.x < 210.0
			and SCREEN.encloses(_map._close_button.get_global_rect()), "Surface zoom shows only the seven Earth cities and their host")
		var paris := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 7)
		var pixel := chart._project(chart.centers[paris], chart._plot_bounds(), chart._bounds())
		_press(chart.get_global_transform_with_canvas() * pixel)
		await process_frame
		_expect(_map._candidate == paris and chart.zoom_host == Catalog.SOLAR_EARTH, "Tap a nearby city on the enlarged map")
		_tap(_map._view_button)
		await process_frame
		_expect(chart.side_view and chart.zoom_host == Catalog.SOLAR_EARTH, "Side view retains the enlarged local map")
		_tap(_map._view_button)
		_tap(_map._vicinity_button)
		await process_frame
		_expect(chart.zoom_host < 0 and chart.zoom_sites.is_empty(), "Whole system view restores the complete field")
		_tap(_map._site_buttons[london])
		await process_frame
		_tap(_map._select_button)
		_expect(_pilot.target == london and _destinations == [london], "Touch sends the London site ID to the flight simulator")
	await _find("М Горбачев")
	_expect(_map._solar_matches == [station], "Search normalizes punctuation and ё in a station name")
	_tap(_map._solar_clear)
	await process_frame
	_expect(not _map._ports_only and _map._solar_matches == _pilot.local_targets(), "Clear restores the full solar list")
	await _find("Amalthea")
	if _expect(_map._solar_matches == [amalthea], "New moon can be found by original name"):
		_tap(_map._site_buttons[amalthea])
		_tap(_map._survey_button)
		await process_frame
		_expect("№27" in _map._survey_identity.text and "Amalthea" in _map._survey_identity.text
			and "Юпитер" in _map._survey_identity.text, "Survey panel identifies a DOS moon and its parent")
		_tap(_map._survey_button)
		await process_frame
	_expect(_pilot.cartography.snapshot() == here, "Map inspection never fabricates a personal survey")


func _gateway() -> void:
	await _open(GATEWAY)
	var first := Catalog.dos_target(GATEWAY, 14)
	var second := Catalog.dos_target(GATEWAY, 23)
	_expect(_map._solar_search.text.is_empty() and _map._solar_matches == _pilot.local_targets(),
		"Switching systems discards previous search results")
	await _find("Sarajevo")
	if _expect(_map._solar_matches.size() == 2 and first != second and first in _map._solar_matches and second in _map._solar_matches,
			"Both identically named Gateway ports are selectable"):
		var label_one := _map._site_buttons[first].text
		var label_two := _map._site_buttons[second].text
		_expect("№14" in label_one and "№23" in label_two and "Gupta" in label_one and "Gupta" in label_two,
			"Duplicate names and duplicate hosts are disambiguated by the archive row")
		_tap(_map._site_buttons[second])
		await process_frame
		_tap(_map._select_button)
		_expect(_pilot.target == second and "№23" in _map._detail_title.text, "Second duplicate routes to the second port")
		_tap(_map._survey_button)
		await process_frame
		_expect("№22" in _map._survey_identity.text, "The second duplicate uses the second parent")
		_tap(_map._survey_button)
		await process_frame
	await _find("№14")
	_expect(_map._solar_matches == [first], "Explicit archive number does not use a partial name match")
	await _find("Turner")
	_expect(_map._solar_matches == [Catalog.dos_target(GATEWAY, 10), Catalog.dos_target(GATEWAY, 11)],
		"Exact name precedes longer prefix matches")


func _lave() -> void:
	await _open(Catalog.LAVE_SYSTEM)
	var station := Catalog.dos_target(Catalog.LAVE_SYSTEM, 3)
	await _find("Lave Station")
	if _expect(_map._solar_matches == [station], "Station found independently from the similarly named planet"):
		_tap(_map._site_buttons[station])
		await process_frame
		_expect(_map._candidate == station and not _map._chart.orbit.is_empty()
			and _map._chart.selected_site == station and SCREEN.encloses(_map._select_button.get_global_rect()),
			"Lave Station has a visible orbit and reachable route action")
		_tap(_map._select_button)
		_expect(_pilot.target == station and _destinations.back() == station, "Lave route is a live station ID")
	_tap(_map._ports_filter)
	_map.close()
	_map.open(Flight.new())
	await process_frame
	_expect(not _map._solar_targets.is_visible_in_tree() and _map._site_list.is_visible_in_tree(),
		"Ordinary home system retains the compact local controls")


func _listed_systems() -> void:
	var addresses := Names.exact_names().keys()
	addresses.append(Names.GATEWAY_ID)
	addresses.append(4096 | (4096 << 13))
	_expect(addresses.size() == 119, "Every named system, Gateway and the central system are covered")
	for address: int in addresses:
		var cell := Vector2i(address & 8191, (address >> 13) & 8191) - Catalog.Density.OFFSET
		var system := Catalog.SOLAR_SYSTEM if address == (5912 | (5412 << 13)) else Catalog.SYSTEM_COUNT + Catalog.StreamedGalaxy.sector_ordinals(cell)[address >> 26]
		if not _expect(Catalog.has_dos_system(system), "Missing active map for %d" % address):
			continue
		await _open(system)
		var targets := _pilot.local_targets()
		_expect(_map._solar_matches == targets and _map._site_buttons.size() == targets.size()
			and _map._chart.centers.size() == targets.size() and _map._solar_scroll.size.y >= 45.0
			and SCREEN.encloses(_map._select_button.get_global_rect()), "All local objects and route controls fit in %d" % system)
		for id: int in targets:
			var entry := Catalog.site(id)
			var row := int(entry.get("dos_index", 0))
			if row > 0:
				_expect(_map._catalog_matches("№%d" % row) == [id] and Catalog.dos_target(system, row) == id
					and id in _map._catalog_matches(str(entry.dos_name)), "Search by number and original label at %d / %d" % [system, row])


func _find(query: String) -> void:
	_map._solar_search.text = query
	_map._solar_search.text_changed.emit(query)
	await process_frame
	await process_frame


func _tap(control: Control) -> void:
	var rect := control.get_global_rect()
	if control.get_parent() == _map._solar_site_list:
		rect = rect.intersection(_map._solar_scroll.get_global_rect())
	if not _expect(control.is_visible_in_tree() and rect.has_area() and SCREEN.encloses(rect), "Button accessible: %s" % control.name):
		return
	_press(rect.get_center())


func _press(at: Vector2) -> void:
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.position = at
		touch.pressed = down
		_view.push_input(touch, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
