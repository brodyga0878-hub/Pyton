extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Stars := preload("res://scripts/stellar_catalog.gd")
const Data := preload("res://scripts/stellar_catalog_data.gd")
const Waypoint := preload("res://scripts/stellar_waypoint.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")

var checks := 0
var failures: Array[String] = []
var view: SubViewport
var map: GalaxyMap


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog()
	await _test_touch()
	print("Stellar group browsing: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _test_catalog() -> void:
	var star_ids := {}
	for index in range(Stars.COUNT):
		star_ids[int(Data.ROWS[index][Data.HYG_ID])] = Catalog.FIRST_ASTRONOMICAL_STAR + index
	var groups := {}
	var members := 0
	for index in range(Stars.COUNT):
		var id := Catalog.FIRST_ASTRONOMICAL_STAR + index
		var expected: Array = Data.ROWS[index][Data.GROUP_IDS]
		var group := Waypoint.group_for_system(id)
		if expected.size() < 2:
			_expect(group.is_empty(), "A single HYG record has no additional components")
			continue
		members += 1
		var addresses: Array[int] = []
		for hyg_id: int in expected:
			addresses.append(int(star_ids[hyg_id]))
		groups[addresses[0]] = addresses.size()
		var round_trip := Waypoint.resolve(str(group.get("group_query", "")))
		_expect(group.get("system_ids", []) == addresses and addresses.has(id)
			and round_trip == group and group.group_anchor == id,
			"Every multi-record HYG group returns its exact source members and round-trips")
	_expect(groups.size() == 333 and groups.values().count(3) == 29 and members == 695,
		"The pinned HYG catalogue contains 304 pairs and 29 triples")
	for text: String in ["Группа Sol", "Группа HIP 70890", 'Группа {"catalog":"HIP","id":32349,"xyz":[0,0,0]}',
		"Группа HIP 0", "Группа HIP 9999999", "Группа Группа HIP 32349", "Группа " + "x".repeat(256)]:
		_expect(Waypoint.resolve(text).status == "invalid", "A group must come from an existing multi-record source identity")
	var alpha := Waypoint.resolve("Группа Альфа Центавра")
	_expect(alpha.status == "group" and alpha.system_ids.size() == 2 and "Gl 559" in alpha.group_label
		and not alpha.system_ids.has(Waypoint.resolve("HIP 70890").system_id),
		"A common name with both unambiguous linked components finds the HYG group without inferring an extra member")
	_expect(Waypoint.group_for_system(Catalog.HOME_SYSTEM).is_empty() and Waypoint.resolve("HIP 32349").status == "resolved",
		"Group lookup cannot adopt campaign records or change exact individual references")


func _test_touch() -> void:
	view = SubViewport.new()
	view.size = Vector2i(854, 480)
	root.add_child(view)
	map = GalaxyMap.new()
	view.add_child(map)
	var flight := Flight.new()
	flight.start_solar_voyage()
	var before := flight.snapshot()
	var sirius_a := int(Waypoint.resolve("HIP 32349").system_id)
	var sirius_b := int(Waypoint.resolve("HYG-4.1:118441").system_id)
	map.open(flight)
	await process_frame
	await process_frame
	var group_button := map._directory_button
	_expect(not group_button.is_visible_in_tree(), "The Sun has no HYG components control")
	await _query("HIP 32349")
	_expect(map._listed_systems() == [sirius_a] and group_button.text == "Компоненты"
		and group_button.get_global_rect().size.y >= 44.0
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(group_button.get_global_rect()),
		"A unique HIP search shows a full touch target for hidden linked records")
	var point := group_button.get_global_rect().get_center()
	_send(point, true, false)
	await _query("HIP 71683")
	_send(point, false, false)
	_expect(map._listed_systems().size() == 1 and map._candidate == Catalog.SOLAR_SYSTEM,
		"A changed search between down and up cancels the group command")
	_send(point, true, false)
	map._star_search.text = "HIP 32349"
	_send(point, false, false)
	_expect(map._listed_systems() == [sirius_a] and map._candidate == Catalog.SOLAR_SYSTEM,
		"A programmatic search change without a signal cannot activate a stale command")
	_tap(group_button)
	await process_frame
	_expect(map._listed_systems() == [sirius_a, sirius_b] and group_button.text == "Одна звезда"
		and map._candidate == sirius_a and "Gl 244" in map._star_reference.text
		and map._plan_button.disabled,
		"The components button opens the real Sirius group and leaves undiscovered systems unavailable for flight")
	_tap(map._system_buttons[sirius_b])
	await process_frame
	_expect(map._candidate == sirius_b and "Сириус B" in map._star_reference.text and "HYG-4.1:118441" in map._star_reference.text
		and "Сириус B" in map._destination.text and not map._star_copy_button.disabled and map._plan_button.disabled,
		"Selecting B renders its factual coordinates, ID and current system details through the existing map")
	_tap(group_button)
	await process_frame
	_expect(map._listed_systems() == [sirius_b] and map._candidate == sirius_b
		and Waypoint.resolve(map._star_search.text).system_id == sirius_b,
		"Returning to one star retains the chosen B component instead of redirecting to the primary")
	await _query("Группа Альфа Центавра")
	_expect(map._listed_systems().size() == 2 and map._star_copy_button.disabled and "Выберите компоненту" in map._star_reference.text,
		"A typed group shows its real members and waits for a deliberate component selection before copying")
	await _query("Группа HYG-4.1:6442")
	_expect(map._system_buttons.size() == 3 and map._listed_systems().size() == 3,
		"The first measured triple fits in the existing system list without synthetic records")
	view.size = Vector2i(1544, 720)
	await process_frame
	await process_frame
	_tap(map._system_buttons[int(Waypoint.resolve("HYG-4.1:118070").system_id)])
	_expect("Gl 57.1C" in map._star_reference.text and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(group_button.get_global_rect()),
		"A selected tertiary component works at full-size landscape and fits the pager")
	_expect(flight.snapshot() == before and not flight.system_known(sirius_a) and not flight.system_known(sirius_b),
		"Group views and component selections leave discovery, fuel and persisted flight state intact")
	map._toggle_astronomy()
	_expect(group_button.text == "Именные" and group_button.is_visible_in_tree(),
		"Campaign mode retains its original named-systems directory")
	view.queue_free()
	await process_frame


func _query(value: String) -> void:
	map._star_search.text = value
	map._star_search.text_changed.emit(value)
	await process_frame


func _tap(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	if _expect(not button.disabled and map._button_at(point) == button, "Every command is invoked through the real touch target"):
		_send(point, true, false)
		_send(point, false, false)


func _send(point: Vector2, pressed: bool, canceled: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 63
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	view.push_input(event, true)


func _expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)
	return ok
