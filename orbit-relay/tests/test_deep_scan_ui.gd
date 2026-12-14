extends SceneTree

const Main := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const Expedition := preload("res://scripts/deep_expedition.gd")
const Session := preload("res://scripts/session_io.gd")

var _view: SubViewport
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(854, 480)
	_view.own_world_3d = true
	root.add_child(_view)
	await _test_start_and_jump()
	await _test_other_modes()
	_view.size = Vector2i(1280, 720)
	await _test_off_anchor()
	await _test_long_link()
	_view.queue_free()
	await process_frame
	print("Long-distance search and bridge touch: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _test_start_and_jump() -> void:
	var game := Main.instantiate()
	_view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._audio.set_level(0)
	var pilot := Expedition.create()
	game.flight = pilot
	game._update_display(0.0)
	var map: GalaxyMap = game._galaxy
	map.open(pilot)
	await process_frame
	await process_frame
	var scan := pilot.deep_scan_status()
	var exits: Array[int] = scan.exits
	if not _expect(scan.allowed and exits.size() == 2 and scan.anchor == pilot.system_id and not map._bridge_button.visible,
			"The exploration start has two unknown exits without a list of their IDs"):
		game.queue_free()
		return
	var before := pilot.snapshot()
	_expect(map._chart._bridge_exits.is_empty() and not map._system_buttons.has(exits[0]), "No unseen target is projected or listed")
	map._toggle_atlas()
	map._chart.focus_scan_result(pilot.system_id, pilot.system_id)
	map._refresh_atlas_caption()
	await process_frame
	_expect(map._chart.centered_bridge_count() == 2 and "Мостов 2" in map._scope_label.text
		and map._chart._bridge_exits.is_empty() and not map._chart._points.has(exits[0]) and before == pilot.snapshot(),
		"The atlas hints at two local bridges without revealing a route or marking any discovery")
	_touch(map._deep_scan_button, true)
	_touch(map._deep_scan_button, false, true)
	_expect(before == pilot.snapshot() and map._candidate == pilot.system_id, "Cancelled search cannot spend or discover")
	_tap(map._deep_scan_button)
	await process_frame
	await process_frame
	var cold := Flight.new()
	_expect(cold.restore(Session.load_state()) and cold.system_known(exits[0]) and cold.system_known(exits[1]),
		"The main scene persisted both scanned bridge exits before any route selection")
	_expect(map._chart._bridge_exits == exits and map._bridge_button.text.contains("1/2")
		and map._candidate == exits[0] and map._affiliation.text.contains("Мост")
		and map._affiliation.text.contains("11,3 св. л.") and map._affiliation.text.contains("%d ед." % pilot.jump_tariff(pilot.system_id, exits[0])),
		"First bridge is framed with its real distance and calculated fare")
	_expect(map._route_scroll.size.y >= 44 and map._chart.size.y >= 64 and map._system_buttons.has(exits[0]),
		"Both the route and the chart remain usable on 854×480")
	_expect(_visible_pair(map, pilot.system_id, exits[0]), "The two endpoints fit, despite distant known home systems")
	var scanned := pilot.snapshot()
	_tap(map._bridge_button)
	await process_frame
	_expect(map._candidate == exits[1] and map._bridge_button.text.contains("2/2")
		and map._affiliation.text.contains("17,9 св. л.") and map._leg_times.text.contains("Мост")
		and _visible_pair(map, pilot.system_id, exits[1]), "Tab to the longer bridge and show the actual leg")
	_tap(map._bridge_button)
	await process_frame
	_expect(map._candidate == exits[0] and pilot.snapshot() == scanned, "Looking through a loop of exits never commits a jump")
	map.close()
	map.open(pilot)
	await process_frame
	_tap(map._bridge_button)
	await process_frame
	_tap(map._bridge_button)
	await process_frame
	_expect(map._candidate == exits[1] and map._plan_button.disabled == false,
		"Previously scanned passages remain selectable after reopening without rescanning")
	_tap(map._plan_button)
	await process_frame
	_expect(pilot.planned_route().get("path") == [pilot.system_id, exits[1]] and pilot.ship.jump_fuel == 100.0,
		"Normal route planner commits only the chosen bridge, before fuel is charged")
	_tap(map._jump_button)
	await process_frame
	_expect(pilot.jump_seconds_left > 0.0 and pilot.jump_target == exits[1] and not map.is_open(),
		"An actual touch starts the selected long crossing and closes the chart")
	game.queue_free()
	await process_frame


func _test_other_modes() -> void:
	var map := GalaxyMap.new()
	_view.add_child(map)
	var pilot := Flight.new()
	map.deep_scan_requested.connect(func() -> void: pilot.scan_deep_space())
	map.open(pilot)
	await process_frame
	var scan := pilot.deep_scan_status()
	_tap(map._deep_scan_button)
	await process_frame
	_expect(scan.targets.size() == 3 and map._bridge_button.text.contains("Цель")
		and map._chart._bridge_exits.is_empty() and map._candidate == scan.targets[0],
		"Ordinary deep signals are displayed as targets, not bridges")
	_tap(map._bridge_button)
	await process_frame
	_expect(map._candidate == scan.targets[1], "Select another ordinary discovery in the last batch")
	var known := pilot.known_systems()
	_tap(map._astronomy_button)
	await process_frame
	_expect(not map._bridge_button.visible and not map._deep_scan_button.visible and map._chart._bridge_exits.is_empty(),
		"Astronomy mode hides the campaign link controls")
	map._deep_scan_button.pressed.emit()
	_expect(pilot.known_systems() == known, "Calling a hidden command never discovers a star")
	var former := Expedition.create().snapshot()
	former.erase("galaxy_layout")
	var legacy := Flight.new()
	if _expect(legacy.restore(former) and legacy.legacy_galaxy(), "A distant old discovery restores the old geometry"):
		map.open(legacy)
		await process_frame
		map._toggle_atlas()
		map._chart.focus_scan_result(legacy.system_id, legacy.system_id)
		_expect(not map._deep_scan_button.visible and not map._bridge_button.visible and map._chart._bridge_exits.is_empty()
			and map._chart._bridge_counts.is_empty(),
			"No stale anchors or scanner remain on legacy voyages")
	var solar := Flight.new()
	solar.start_solar_voyage()
	map.open(solar)
	map._toggle_astronomy()
	await process_frame
	_expect(not map._deep_scan_button.visible and not map._bridge_button.visible,
		"A ship in the HYG layer cannot scan campaign links by switching the view")
	map.queue_free()
	await process_frame


func _pilot_at(cell: Vector2i, slot: int) -> Flight:
	var pilot := Expedition.create()
	pilot.system_id = Catalog.SYSTEM_COUNT + Catalog.StreamedGalaxy.sector_ordinals(cell)[slot]
	pilot.cartography.mark_discovered(pilot.system_id, 0.0)
	pilot.target = Catalog.star_for(pilot.system_id)
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	return pilot


func _test_off_anchor() -> void:
	var pilot := _pilot_at(Vector2i(-330, 916), 1)
	var scan := pilot.deep_scan_status()
	var map := GalaxyMap.new()
	_view.add_child(map)
	map.deep_scan_requested.connect(func() -> void: pilot.scan_deep_space())
	map.open(pilot)
	await process_frame
	_tap(map._deep_scan_button)
	await process_frame
	_expect(map._candidate == scan.anchor and scan.anchor != pilot.system_id and "Мост" not in map._affiliation.text,
		"From a secondary star, scanning selects the entry system before the actual crossing")
	_tap(map._bridge_button)
	await process_frame
	var exit: int = scan.exits[0]
	var bridge := "Мост · %s св. л." % GalaxyMap._decimal(Catalog.jump_distance(scan.anchor, exit))
	_expect(map._candidate == exit and bridge in map._affiliation.text and "Вход" in map._scan_label.text,
		"Distance is measured from the named entry system, not from the secondary star")
	for step in range(100):
		if not pilot.scan_deep_space():
			break
	map.close()
	map.open(pilot)
	await process_frame
	_expect(map._deep_scan_button.disabled and map._bridge_button.visible, "All signals charted, bridge still selectable")
	_tap(map._bridge_button)
	await process_frame
	_expect(map._candidate == exit and not pilot.planned_route().get("available", false),
		"Reviewing an exhausted sector cannot silently plan a jump")
	map.queue_free()
	await process_frame


func _test_long_link() -> void:
	var pilot := _pilot_at(Vector2i(-2514, -4693), 0)
	var map := GalaxyMap.new()
	_view.add_child(map)
	map.deep_scan_requested.connect(func() -> void: pilot.scan_deep_space())
	map.open(pilot)
	await process_frame
	_tap(map._deep_scan_button)
	await process_frame
	var other := Catalog.SYSTEM_COUNT + Catalog.StreamedGalaxy.sector_ordinals(Vector2i(-2516, -4885))[0]
	for step in range(map._bridge_exits.size()):
		if map._candidate == other:
			break
		_tap(map._bridge_button)
		await process_frame
	_expect(map._candidate == other and "1536,1 св. л." in map._affiliation.text
		and _visible_pair(map, pilot.system_id, other), "Even the widest gap is framed legibly in the atlas")
	map.queue_free()
	await process_frame


func _visible_pair(map: GalaxyMap, a: int, b: int) -> bool:
	var chart := map._chart
	var start := chart.marker_position(a)
	var end := chart.marker_position(b)
	var rect := Rect2(Vector2.ZERO, chart.size).grow(-10)
	return rect.has_point(start) and rect.has_point(end) and start.distance_to(end) >= 30.0


func _tap(button: Button) -> void:
	if not _expect(button.is_visible_in_tree() and not button.disabled and button.size.y >= 44
			and Rect2(Vector2.ZERO, Vector2(_view.size)).encloses(button.get_global_rect()),
			"Available touch target %s" % button.text):
		return
	_touch(button, true)
	_touch(button, false)


func _touch(button: Button, pressed: bool, cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.pressed = pressed
	event.canceled = cancelled
	event.position = button.get_global_rect().get_center()
	_view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(message)
	return condition
