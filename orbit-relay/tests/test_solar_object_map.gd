extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Solar := preload("res://scripts/solar_system.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const LocalMap := preload("res://scripts/sector_map.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var map := LocalMap.new()
	viewport.add_child(map)
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var cartography := pilot.cartography.snapshot()
	var destinations: Array[int] = []
	map.destination_selected.connect(func(site: int) -> void: destinations.append(site))
	map.open(pilot)
	await process_frame
	await process_frame
	var targets := Catalog.targets_for(Catalog.SOLAR_SYSTEM)
	_expect(map._site_buttons.size() == targets.size() and targets.size() == Solar.SITE_COUNT + 20
		and map._solar_matches == targets
		and Catalog.gas_giants_for(Catalog.SOLAR_SYSTEM).all(func(site: int) -> bool: return map._site_buttons.has(site)),
		"The normal local map lists the original 40 Solar bodies plus two moons and eighteen ports")
	var view := Rect2(Vector2.ZERO, Vector2(viewport.size))
	var list_rect := map._solar_scroll.get_global_rect()
	_expect(view.encloses(list_rect) and list_rect.size.y >= 82.0 and view.encloses(map._select_button.get_global_rect()),
		"The search results scroll independently and the route button stays reachable at 854×480")
	var end_site := int(targets.back())
	_expect(not list_rect.intersects(map._site_buttons[end_site].get_global_rect())
		and map._button_at(map._site_buttons[end_site].get_global_rect().get_center()) == null,
		"A clipped result cannot accept touches outside the scroll viewport")
	var previous := map._candidate
	var start := map._site_buttons[int(targets[2])].get_global_rect().intersection(list_rect).get_center()
	var finish := start - Vector2(0, 100)
	_touch(viewport, start, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = finish
	drag.relative = finish - start
	viewport.push_input(drag, true)
	_touch(viewport, finish, false)
	await process_frame
	_expect(map._solar_scroll.scroll_vertical >= 90 and map._candidate == previous,
		"A vertical swipe starting on a body row scrolls without selecting it")
	map._solar_scroll.scroll_vertical = int(map._solar_scroll.get_v_scroll_bar().max_value)
	await process_frame
	var visible_end := map._site_buttons[end_site].get_global_rect().intersection(list_rect)
	if _expect(visible_end.has_area(), "The final catalog entry is reachable at the end of the compact list"):
		_tap_at(viewport, visible_end.get_center())
		_expect(map._candidate == end_site, "The final row selects its stable destination ID via touch")
	_tap_at(viewport, map._solar_search.get_global_rect().get_center())
	_expect(map._solar_search.has_focus(), "Touching the search field focuses the text editor")
	for code in "1P/Halley":
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = code.unicode_at(0)
		viewport.push_input(key, true)
	await process_frame
	var halley := Catalog.STREAMED_SITE_LIMIT + Solar.SITE_COUNT - 1
	_expect(map._solar_search.text == "1P/Halley" and map._solar_matches == [halley],
		"Entering the real comet designation through the text editor filters the list")
	_search(map, "Neptune")
	await process_frame
	var neptune := Catalog.STREAMED_SITE_LIMIT + 27
	_expect(map._solar_matches == [neptune] and map._site_buttons[neptune].visible
		and not map._site_buttons[end_site].visible,
		"Searching the English name resolves the original Neptune target")
	_tap_at(viewport, map._site_buttons[neptune].get_global_rect().get_center())
	_tap_at(viewport, map._survey_button.get_global_rect().get_center())
	await process_frame
	_expect(map._candidate == neptune and map._survey_target.text == "Нептун"
		and map._survey_identity.visible and "Neptune" in map._survey_identity.text
		and Solar.identity_at(27).source in map._survey_identity.text,
		"The selected body's Data panel shows the Russian label, official name and source")
	_tap_at(viewport, map._survey_button.get_global_rect().get_center())
	await process_frame
	_tap_at(viewport, map._trajectory_button.get_global_rect().get_center())
	await process_frame
	await process_frame
	var visible_foci := 0
	for button: Button in map._focus_buttons.values():
		visible_foci += int(button.is_visible_in_tree())
	_expect(visible_foci == 2 and view.encloses(map._trajectory_panel.get_global_rect())
		and map._chart.size.x > 150.0 and map._focus_buttons[neptune].is_visible_in_tree(),
		"The compact trajectory panel offers Sun and the chosen body without pushing the chart off screen")
	_tap_at(viewport, map._focus_buttons[neptune].get_global_rect().get_center())
	_expect(map._orbit_focus == neptune, "The chosen Solar body's moving reference remains usable")
	_tap_at(viewport, map._trajectory_button.get_global_rect().get_center())
	await process_frame
	_tap_at(viewport, map._select_button.get_global_rect().get_center())
	_expect(destinations == [neptune] and pilot.cartography.snapshot() == cartography,
		"Local routing still emits the true body ID and reading catalog data does not scan it")
	_search(map, "без такого имени")
	await process_frame
	_expect(map._solar_matches.is_empty() and map._solar_empty.is_visible_in_tree(),
		"Search with no match shows an empty-results state")
	_tap_at(viewport, map._solar_clear.get_global_rect().get_center())
	await process_frame
	_expect(map._solar_search.text.is_empty() and map._solar_matches == targets,
		"The touch clear button restores the catalog's order")
	map.close()
	map.open(Flight.new())
	await process_frame
	_expect(not map._solar_targets.visible and map._site_list.visible and map._site_buttons.has(0),
		"Other systems retain their existing station list without a Solar filter")
	viewport.queue_free()
	await process_frame
	print("Solar catalog target map: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(int(not _failures.is_empty()))


func _search(map: LocalMap, text: String) -> void:
	map._solar_search.text = text
	map._solar_search.text_changed.emit(text)


func _tap_at(viewport: SubViewport, point: Vector2) -> void:
	_touch(viewport, point, true)
	_touch(viewport, point, false)


func _touch(viewport: SubViewport, point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.position = point
	touch.pressed = pressed
	viewport.push_input(touch, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
