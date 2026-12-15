extends SceneTree
## Historical DOS archive and the campaign must remain independent.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Streamed := preload("res://scripts/streamed_galaxy.gd")
const Historical := preload("res://scripts/dos_dossier.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_unlocks()
	_test_solar()
	_test_tree()
	_test_legacy()
	await _test_mobile()
	print("DOS system dossiers: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


static func _target(x: int, y: int, slot: int) -> int:
	var cell := Vector2i(x, y) - Catalog.Density.OFFSET
	return Catalog.SYSTEM_COUNT + Streamed.sector_ordinals(cell)[slot]


func _test_unlocks() -> void:
	var pilot := Flight.new()
	var lave := _target(5909, 5406, 0)
	var unknown := Dossier.read(pilot, lave)
	_expect(not unknown.known and Dossier.description_cards(pilot, unknown).get("dos", "") == ""
		and not unknown.has("briefing"), "Hidden Lave has no archive")
	var public_solar := Dossier.read(pilot, Catalog.SOLAR_SYSTEM)
	_expect(not public_solar.known and not public_solar.briefing.has("dos") and
		not "DOS" in Dossier.portable_briefing(public_solar.briefing), "Public astronomy does not reveal DOS intelligence")
	var home := Dossier.read(pilot, Catalog.HOME_SYSTEM)
	_expect(home.known and not home.briefing.has("dos") and Dossier.description_cards(pilot, home).dos == "",
		"An authored campaign system without a DOS address retains its history")
	var extra := _target(5912, 5411, 0)
	pilot.cartography.mark_discovered(extra, 0.0)
	_expect(not Dossier.read(pilot, extra).briefing.has("dos"), "No invented data for an extra mobile slot")
	pilot.cartography.mark_discovered(lave, 0.0)
	var initial := pilot.snapshot()
	var dossier := Dossier.read(pilot, lave)
	var cards := Dossier.description_cards(pilot, dossier)
	if not _expect(dossier.briefing.has("dos") and dossier.briefing.dos.id == 44291861, "Discovered Lave uses DOS slot zero"):
		return
	_expect("Архив DOS · Lave" in cards.dos and "Сектор DOS 5909 / 5406 · запись 1" in cards.dos
		and "Planet Lave · планета (№1)" in cards.dos and "Lave Station · орбитальный порт (№2)" in cards.dos,
		"The original Lave station remains linked to its planet")
	_expect(dossier.ports == [Catalog.dos_target(lave, 3)] and dossier.briefing.support.size() == 1 and not "Lave Station" in cards.surveys
		and "Действующих портов в рейсе · 1" in cards.dos and pilot.snapshot() == initial,
		"The historical station offers services without creating observations or discoveries")
	var missing := Historical.read({"id": -1})
	_expect(missing.is_empty() and Historical.archive({}).is_empty(), "Missing profiles are omitted")


func _test_solar() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var state := pilot.snapshot()
	var solar := Dossier.read(pilot, Catalog.SOLAR_SYSTEM)
	var cards := Dossier.description_cards(pilot, solar)
	if not _expect(solar.briefing.has("dos") and solar.briefing.dos.id == 44341016, "Sol has the original address"):
		return
	# Independent counts from the 53 fixed entries in data/ffe_worlds.json.
	_expect("Звёзд 1 · спутников 24" in cards.dos and "Планет и малых тел 10" in cards.dos
		and "Портов на орбите 8 · на поверхности 10" in cards.dos and "Плутон и Церера" in cards.dos
		and "Объекты DOS · 53" in cards.dos, "Solar counts keep the DOS grouping distinct from the campaign")
	_expect("Меркурий / Mercury · планета (№1)" in cards.dos and "Орбита 0,387 а. е." in cards.dos
		and "Период 87,94 сут." in cards.dos and "Дедал / Daedalus · орбитальный порт (№2)" in cards.dos,
		"Mercury and its orbital station keep their original hierarchy and physics")
	_expect("Земля / Earth · планета (№1)" in cards.dos and "Лондон / London · наземный порт (№5)" in cards.dos
		and "Луна / Moon · спутник (№5)" in cards.dos and "Галилей / Galileo · орбитальный порт (№16)" in cards.dos,
		"Earth to Moon to Galileo uses the original parent numbers")
	_expect("В рейсе · звёзд 1 · планет 8 · спутников 27" in cards.dos and "Карликовых планет в рейсе · 5" in cards.dos
		and "Карликовых планет" not in cards.surveys and "jpl.nasa.gov" in cards.archive and solar.ports.size() == 18,
		"Campaign, NASA/JPL data and personal records stay distinct")
	var summary := Dossier.portable_briefing(solar.briefing)
	_expect("Архив DOS · Sol" in summary and "Сектор DOS 5912 / 5412 · запись 1" in summary
		and "Лондон / London" not in summary and "Галилей" in summary and "Лондон" in summary,
		"Portable briefing keeps concise source-qualified counts and campaign availability")
	var cold := Flight.new()
	_expect(cold.restore(state) and Dossier.description_cards(cold, Dossier.read(cold, Catalog.SOLAR_SYSTEM)) == cards
		and pilot.snapshot() == state, "Dossier rendering is deterministic across cold saves")


func _test_tree() -> void:
	var pilot := Flight.new()
	var alpha := _target(5912, 5412, 1)
	var gateway := _target(5911, 5416, 6)
	var core := Catalog.GALAXY_CENTER_SYSTEM
	for target: int in [alpha, gateway, core]:
		pilot.cartography.mark_discovered(target, 0.0)
	var centauri: String = Dossier.description_cards(pilot, Dossier.read(pilot, alpha)).dos
	_expect("Звёзд 3 · спутников 2" in centauri and "Центров масс в записи · 1" in centauri
		and "Proxima Centauri · звезда (№1)" in centauri and "Eden Station · орбитальный порт (№9)" in centauri,
		"Triple star hierarchy retains separate names and barycenter")
	var center: String = Dossier.description_cards(pilot, Dossier.read(pilot, core)).dos
	_expect("Архив DOS · Quena" in center and "Quena A · звезда (№1)" in center and "Quena B · звезда (№1)" in center
		and "В рейсе · звёзд 2 · планет 1" in center, "Quena now also has a pair of stars in flight")
	var data := Dossier.read(pilot, gateway)
	var text: String = Dossier.description_cards(pilot, data).dos
	_expect("Архив DOS · Gateway" in text and "Сектор DOS 5911 / 5416 · запись 7" in text
		and "газовый гигант" in text and "Объекты DOS · 27" in text, "Procedural Gateway has an actual archive")
	if data.briefing.has("dos"):
		for row: Dictionary in data.briefing.dos.rows:
			_expect(text.count("№%d  " % row.index) == 1, "Unique original record %d" % row.index)


func _test_legacy() -> void:
	var pilot := Flight.new()
	var state := pilot.snapshot()
	var core := Catalog.GALAXY_CENTER_SYSTEM
	state.erase("galaxy_layout")
	state.cartography["sector_systems"] = [[0.0, [core]]]
	_expect(pilot.restore(state) and pilot.legacy_galaxy() and not Dossier.read(pilot, core).briefing.has("dos"),
		"The legacy center is not assigned the new address")


func _test_mobile() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var before := pilot.snapshot()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var map := GalaxyMap.new()
	viewport.add_child(map)
	map.open(pilot)
	await process_frame
	_tap(viewport, map._dossier_button)
	await process_frame
	_tap(viewport, map._dossier_tabs[GalaxyMap.DossierPage.ARCHIVE])
	await process_frame
	await process_frame
	_expect(map._dossier_dos.is_visible_in_tree() and "Архив DOS · Sol" in map._dossier_dos.text
		and map._dossier_dos.get_global_rect().size.x <= map._dossier_scroll.size.x
		and map._dossier_observations.get_global_rect().end.y <= map._dossier_dos.get_global_rect().position.y,
		"Compact archive keeps the original observation log above the scrollable historical tree")
	var drag_start := map._dossier_scroll.get_global_rect().get_center()
	_drag(viewport, drag_start, Vector2(0, -180))
	await process_frame
	_expect(map._dossier_scroll.scroll_vertical > 0 and map._candidate == Catalog.SOLAR_SYSTEM,
		"An actual touch drag scrolls the archive and keeps the selected system")
	var bar := map._dossier_scroll.get_v_scroll_bar()
	map._dossier_scroll.scroll_vertical = ceili(bar.max_value)
	await process_frame
	_expect(map._dossier_scroll.scroll_vertical > 0 and "Харон" in map._dossier_dos.text
		and map._dossier_scroll.get_global_rect().intersects(map._dossier_dos.get_global_rect()),
		"The final moon in the original solar hierarchy can be reached by scrolling")
	_tap(viewport, map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING])
	await process_frame
	_expect(map._dossier_briefing_bodies.is_visible_in_tree() and "Архив DOS · Sol" in map._dossier_briefing_bodies.text
		and map._dossier_scroll.scroll_vertical == 0 and pilot.snapshot() == before,
		"Compact flight summary resets scroll and includes both catalogues without side effects")
	map.close()
	map.open(Flight.new())
	await process_frame
	_tap(viewport, map._dossier_button)
	await process_frame
	_tap(viewport, map._dossier_tabs[GalaxyMap.DossierPage.ARCHIVE])
	await process_frame
	_expect(not map._dossier_dos.visible and map._dossier_dos.text == "", "Switching pilots clears the previous archive")
	viewport.queue_free()
	await process_frame


static func _drag(viewport: SubViewport, start: Vector2, delta: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 4
	press.pressed = true
	press.position = start
	viewport.push_input(press, true)
	var drag := InputEventScreenDrag.new()
	drag.index = press.index
	drag.position = start + delta
	drag.relative = delta
	viewport.push_input(drag, true)
	press.pressed = false
	press.position = drag.position
	viewport.push_input(press, true)


static func _tap(viewport: SubViewport, button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		viewport.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr(message)
	return condition
