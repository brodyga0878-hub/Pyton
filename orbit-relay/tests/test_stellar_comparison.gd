extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Waypoint := preload("res://scripts/stellar_waypoint.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Map := preload("res://scripts/galaxy_map.gd")

var checks := 0
var failures: Array[String] = []
var view: SubViewport
var map: Map


func _initialize() -> void:
	call_deferred("run")


func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)
	return ok


func run() -> void:
	_test_geometry()
	await _test_map()
	print("Stellar reference comparison: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _test_geometry() -> void:
	var proxima := int(Waypoint.resolve("HIP 70890").system_id)
	var sirius := int(Waypoint.resolve("HIP 32349").system_id)
	var alpha_a := int(Waypoint.resolve("HIP 71683").system_id)
	var alpha_b := int(Waypoint.resolve("HIP 71681").system_id)
	var neighbour := Waypoint.compare(Catalog.SOLAR_SYSTEM, proxima)
	# Expected values independently calculated from source equatorial XYZ using
	# the standard J2000 rotation. Distance is the norm before rotation in ly.
	expect(absf(float(neighbour.distance_ly) - 4.22619295497118) < 0.000000001
		and neighbour.epoch == "J2000.0" and not neighbour.same_hyg_group,
		"Sol–Proxima uses the length of the source position vector and the pinned J2000 epoch")
	expect(str(neighbour.origin.source_url).begins_with("https://nssdc.gsfc.nasa.gov/")
		and "8 планет" in str(neighbour.origin.composition)
		and "HYG-Database" in str(neighbour.target.source_url),
		"Composition compares NASA/JPL Solar facts with the HYG source record")
	var pair := Waypoint.compare(proxima, sirius)
	var expected := [-8.70113914261025, -3.196468456251644, -1.187067720959975]
	var reverse := Waypoint.compare(sirius, proxima)
	for axis in range(3):
		expect(absf(float(pair.delta_ly[axis]) - expected[axis]) < 0.000000001
			and is_equal_approx(float(pair.delta_ly[axis]), -float(reverse.delta_ly[axis])),
			"Signed Galactic displacement is in the correct direction and reverses")
	expect(absf(float(pair.distance_ly) - 9.345392594483183) < 0.000000001
		and is_equal_approx(float(pair.distance_ly), float(reverse.distance_ly)),
		"3D separation is projection independent, symmetric and distinct from a jump route")
	var group := Waypoint.compare(alpha_a, alpha_b)
	expect(group.same_hyg_group and group.origin.hyg_group == [71453, 71456]
		and absf(float(group.distance_ly) - 0.0004021919448871917) < 0.000000001
		and not Waypoint.compare(alpha_a, proxima).same_hyg_group,
		"Close records share a group only when linked by HYG and preserve small nonzero separations")
	for id in [-1, Catalog.HOME_SYSTEM, Catalog.GALAXY_CENTER_SYSTEM, Catalog.SYSTEM_ID_LIMIT, proxima]:
		expect(Waypoint.compare(proxima, id).is_empty() and Waypoint.compare(id, proxima).is_empty(),
			"Self, fictional and invalid addresses cannot enter a factual comparison")


func _test_map() -> void:
	view = SubViewport.new()
	view.size = Vector2i(854, 480)
	root.add_child(view)
	map = Map.new()
	view.add_child(map)
	var f := Flight.new()
	f.start_solar_voyage()
	var initial := f.snapshot()
	var proxima := int(Waypoint.resolve("HIP 70890").system_id)
	var alpha_a := int(Waypoint.resolve("HIP 71683").system_id)
	var alpha_b := int(Waypoint.resolve("HIP 71681").system_id)
	map.open(f)
	await process_frame
	await process_frame
	var button := map._star_compare_button
	expect(button.is_visible_in_tree() and button.get_global_rect().size.y >= 44.0,
		"The compact map shows the comparison as a full-size touch control")
	tap(button)
	expect(map._star_compare_origin == Catalog.SOLAR_SYSTEM and "Начало · Солнце" in map._star_reference.text,
		"Touch pins the displayed Solar origin")
	await query("Альфа Центавра")
	expect("несколько" in map._star_reference.text and not "ΔXYZ" in map._star_reference.text,
		"An ambiguous query retains the origin and shows no guessed second endpoint")
	await query("HIP 70890")
	tap(map._system_buttons[proxima])
	await process_frame
	expect("Солнце → Проксима Центавра · 4,226 св. л." in map._star_reference.text
		and "ΔXYZ +2,931 / -3,041 / -0,142" in map._star_reference.text
		and "NASA/JPL · звезда и 8 планет / HYG · одна звёздная запись" in map._star_reference.text,
		"An unscanned star compares actual positions and source composition")
	expect(map._plan_button.disabled and not f.system_known(proxima) and f.snapshot() == initial,
		"Comparing and selecting a catalog star does not grant discovery or a flight route")
	var before := map._star_reference.text
	tap(map._projection_button)
	await process_frame
	expect(map._star_reference.text == before and map._chart.get_global_rect().size.y > 0.0
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(map._star_reference.get_global_rect()),
		"The comparison and map both fit the 854px viewport and are independent of projection")
	tap(button)
	expect(map._star_compare_origin == -1 and "J2000.0" in map._star_reference.text
		and not "ΔXYZ" in map._star_reference.text, "Reset returns the reference facts")
	var point := button.get_global_rect().get_center()
	send(point, true, false)
	await query("HIP 32349")
	send(point, false, false)
	expect(map._star_compare_origin == -1, "Changing the reference while touching the button discards the stale press")
	send(point, true, false)
	map._star_search.text = "HIP 71683"
	send(point, false, false)
	expect(map._star_compare_origin == -1, "Release also detects a programmatic query change without a signal")
	send(point, true, false)
	send(point, false, true)
	expect(map._star_compare_origin == -1, "Cancelling a touch leaves comparison inactive")
	tap(button)
	expect(map._star_compare_origin == alpha_a, "A fresh touch pins the chosen A component")
	await query("Альфа Центавра")
	tap(map._system_buttons[alpha_b])
	await process_frame
	expect("0,000402 св. л." in map._star_reference.text and "общая каталожная группа, записей 2" in map._star_reference.text
		and "орбиты компонент не рассчитаны" in map._star_reference.tooltip_text,
		"Explicitly choosing the B component shows the tiny nonzero separation and provenance")
	view.size = Vector2i(1544, 720)
	await process_frame
	await process_frame
	expect(Rect2(Vector2.ZERO, Vector2(view.size)).encloses(button.get_global_rect())
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(map._star_reference.get_global_rect()),
		"The larger Android layout keeps the touch control and comparison in frame")
	map._toggle_astronomy()
	expect(not button.is_visible_in_tree(), "The factual comparison stays off the campaign map")
	map.close()
	map._toggle_star_comparison()
	map.open(f)
	await process_frame
	expect(map._star_compare_origin == -1 and f.snapshot() == initial,
		"Closing and reopening resets the comparison and leaves the saved voyage intact")
	view.queue_free()
	await process_frame


func query(text: String) -> void:
	map._star_search.text = text
	map._star_search.text_changed.emit(text)
	await process_frame


func tap(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	if not expect(map._button_at(point) == button and not button.disabled, "The comparison flow uses real map touch targets"):
		return
	send(point, true, false)
	send(point, false, false)


func send(point: Vector2, pressed: bool, canceled: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 62
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	view.push_input(event, true)
