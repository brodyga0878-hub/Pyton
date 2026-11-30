extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Stars := preload("res://scripts/stellar_catalog.gd")
const Waypoint := preload("res://scripts/stellar_waypoint.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Map := preload("res://scripts/galaxy_map.gd")

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)
	return ok

func run() -> void:
	_test_resolution()
	await _test_actual_map()
	print("Stellar waypoint references: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))

func _test_resolution() -> void:
	var index := Stars.index_for_hyg(70666)
	var proxima := Catalog.FIRST_ASTRONOMICAL_STAR + index
	var saved := Catalog.system(proxima).duplicate(true)
	for text: String in ["HIP 70890", "HIP:70890", "HYG-4.1:70666", "Проксима", '{"catalog":"HIP","id":70890}', '{"catalog":"HYG-4.1","id":70666}']:
		var result := Waypoint.resolve(text)
		expect(result.status == "resolved" and result.system_ids == [proxima] and result.system_id == proxima,
			"An exact factual reference resolves the unchanged Proxima address: " + text)
		expect(Waypoint.resolve(result.canonical_reference).system_id == proxima
			and result.galactic_xyz_ly == Stars.metadata_at(index).galactic_xyz_ly,
			"Canonical references round-trip without importing foreign coordinates")
	var ambiguous := Waypoint.resolve("Альфа Центавра")
	var alpha: Array[int] = [Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(71456), Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(71453)]
	expect(ambiguous.status == "ambiguous" and ambiguous.system_ids == alpha and not ambiguous.has("system_id"),
		"A generic multiple-star name returns both existing components and no implicit target")
	for text: String in ['{"catalog":"HIP","id":70890,"xyz":[0,0,0]}', '{"catalog":"FFE","id":1}',
		'{"catalog":"HIP","id":true}', '{"catalog":"HIP","id":-1}', '{"catalog":"HIP","id":70890.5}',
		'{"catalog":"HIP","id":999999999999}', '[70890]', '{"catalog":"HIP"}', '{bad}',
		"HIP 70890.1", "HIP 7e4", "HIP 70890 extra", "HYG-4.1:-1", "HIP", "x".repeat(257)]:
		expect(Waypoint.resolve(text).status == "invalid", "Malformed or unsupported references are rejected: " + text.left(64))
	expect(Waypoint.resolve("HIP 2147483647").status == "not_found"
		and Waypoint.resolve("Prox").status == "not_found" and not Stars.search("Prox").is_empty(),
		"Unknown identifiers and incomplete names remain separate from successful exact resolution")
	expect(Waypoint.resolve("Sun").system_id == Catalog.SOLAR_SYSTEM
		and Waypoint.resolve("Sun").galactic_xyz_ly == [0.0, 0.0, 0.0], "Sol retains the existing origin and is never assigned a fabricated HYG row")
	var result := Waypoint.for_system(proxima)
	expect(result.epoch == "J2000.0" and "не перенесено" in result.footer and "CC BY-SA" in result.footer
		and result.right_ascension_hours == Stars.metadata_at(index).right_ascension_hours,
		"Facts preserve the source epoch, position precision and proper-motion limitation")
	expect(Catalog.system(proxima) == saved and Catalog.targets_for(proxima).size() == 1
		and Stars.COUNT == 4380, "Resolution preserves existing records and does not fabricate planets or systems")

func _test_actual_map() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1544, 720)
	root.add_child(view)
	var map := Map.new()
	view.add_child(map)
	var f := Flight.new()
	f.start_solar_voyage()
	var original := f.snapshot()
	map.open(f)
	var reference := '{"catalog":"HIP","id":70890}'
	map._star_search.text = reference
	map._star_search.text_changed.emit(reference)
	await process_frame
	var proxima := Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(70666)
	expect(map._listed_systems() == [proxima] and map._system_buttons.has(proxima),
		"The actual map imports the fact-only reference as a selectable existing catalogue target")
	map._select_system(proxima)
	expect(map._plan_button.disabled and "радиоскан" in map._star_reference.text
		and "HIP 70890" in map._star_reference.text and "J2000.0" in map._star_reference.text
		and "RA" in map._star_reference.text, "The compact panel shows factual identifiers and coordinates while preserving discovery restrictions")
	expect(f.snapshot() == original, "Reference import and target inspection never change fuel, time, discovery or the saved route")
	map._star_search.text = "Альфа Центавра"
	map._star_search.text_changed.emit(map._star_search.text)
	expect(map._listed_systems().size() == 2 and map._candidate == proxima
		and "несколько" in map._star_reference.text, "Ambiguous input lists both components without silently changing the selected destination")
	var alpha_a := Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(71456)
	map._select_system(alpha_a)
	expect(map._candidate == alpha_a and "Несколько компонентов; выбрана запись" in map._star_reference.text
		and f.snapshot() == original, "An explicit component selection shows its facts while retaining the multiple-component notice")
	map._star_search.text = "HIP 70890.1"
	map._star_search.text_changed.emit(map._star_search.text)
	expect(map._listed_systems().is_empty() and map._candidate == alpha_a
		and f.snapshot() == original, "Invalid numeric references do not fall back to a different normalized catalogue number")
	expect(f.scan_galaxy() and f.system_known(proxima), "The normal Solar radio scan independently opens the nearby real star")
	map._star_search.text = reference
	map._star_search.text_changed.emit(reference)
	map._select_system(proxima)
	var scanned := f.snapshot()
	expect(not map._plan_button.disabled and f.route_preview(proxima).available
		and "доступна" in map._star_reference.text and f.snapshot() == scanned,
		"The now-known reference reaches the real existing route planner through read-only preview")
	var calls: Array[int] = []
	map.destination_selected.connect(func(id: int) -> void:
		calls.append(id)
		f.plan_route(id))
	map._plan_route()
	expect(calls == [proxima] and f.planned_route().goal == proxima
		and f.system_id == Catalog.SOLAR_SYSTEM and f.ship.jump_fuel == float(scanned.ship.jump_fuel),
		"Only the existing explicit plan command commits the resolved route, without teleportation or fuel consumption")
	view.queue_free()
	await process_frame
