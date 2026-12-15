extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Streamed := preload("res://scripts/streamed_galaxy.gd")
const Outpost := preload("res://scripts/surface_outpost.gd")

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_ports()
	_territory()
	_fuel()
	_deposits()
	_personal_base()
	await _mobile()
	for error: String in failures:
		printerr(error)
	print("Settlement and fuel support: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _ports() -> void:
	var pilot := Flight.new()
	var distinguished := {}
	for index in range(Streamed.PORT_COUNT):
		var dock := Catalog.FIRST_STREAMED_PORT_SITE + index
		var ground := Catalog.FIRST_STREAMED_SURFACE_PORT_SITE + index
		var region := Catalog.system_of_site(dock)
		if not _expect(pilot.cartography.mark_discovered(region, pilot.orbit_time), "Discover destination %d" % region):
			continue
		var dossier := Dossier.read(pilot, region)
		var data: Dictionary = dossier.briefing.settlement
		var kind := "hangar" if Ground.is_hangar(ground) else "pad"
		var building := "ангаром" if kind == "hangar" else "площадка"
		var counts := {"orbit": 1, "pad": int(kind == "pad"), "hangar": int(kind == "hangar")}
		var reference := Catalog.sector_reference(region)
		if Catalog.has_dos_system(region):
			var source := Catalog.DosFlight.Profile.read(reference.id)
			counts.orbit += int(source.orbital_ports)
			counts.pad += int(source.surface_ports)
		_expect(data.sites == counts and building in dossier.population
			and dossier.population_range == Vector2i.ZERO and "Нет данных" in Dossier.civic_description(dossier),
			"Paired ports have a surface type without invented staffing counts in %d" % region)
		var summary := Dossier.portable_briefing(dossier.briefing)
		for port: int in [dock, ground]:
			var label := str(pilot.market_profile(port).label)
			_expect(label in dossier.economy and label in summary, "Show actual market profile at port %d" % port)
		distinguished[dossier.economy] = true
	_expect(distinguished.size() > 1, "The procedural market profiles support more than one economic mix")
	var moon := Catalog.system_of_site(Catalog.FIRST_RECURSIVE_PORT_SITE)
	pilot.cartography.mark_discovered(moon, pilot.orbit_time)
	var lunar := Dossier.read(pilot, moon)
	_expect("наземное поселение" in lunar.population and lunar.population_range == Vector2i(18, 36)
		and lunar.briefing.settlement.sites.orbit == 0, "A staffed lunar terminal is not an orbital settlement")


func _territory() -> void:
	var pilot := Flight.new()
	var project: Dictionary = Catalog.STRATEGY_COLONIES[0]
	var region := int(project.system)
	_expect(not Dossier.read(pilot, region).has("briefing"), "Hidden systems expose no local services")
	var public_data := Dossier.read(pilot, Catalog.SOLAR_SYSTEM)
	_expect(not public_data.known and not public_data.briefing.has("settlement")
		and not "канистр" in Dossier.portable_briefing(public_data.briefing), "Public astronomical data gives no local supply information")
	pilot.cartography.mark_discovered(region, pilot.orbit_time)
	var closed := Dossier.read(pilot, region)
	_expect(closed.ports.is_empty() and closed.briefing.settlement.refuel == 0 and closed.briefing.settlement.price == 0
		and not str(project.name) in Dossier.portable_briefing(closed.briefing), "Unfinished ports offer no trades or services")
	pilot._advance_world_calendar(7200.0)
	var open := Dossier.read(pilot, region)
	_expect(open.ports.has(project.port) and open.briefing.settlement.refuel == 1
		and open.briefing.settlement.upgrades == 1 and "модернизировано" in Dossier.portable_briefing(open.briefing)
		and "Модернизировано станций · 1" in Dossier.civic_description(open), "Completed and upgraded stations change the dossier")
	var copy := Flight.new()
	_expect(copy.restore(pilot.snapshot()) and Dossier.read(copy, region).briefing == open.briefing,
		"The same operational services and market quotes survive a cold restart")
	pilot.start_solar_voyage()
	var solar := Dossier.read(pilot, Catalog.SOLAR_SYSTEM)
	_expect(solar.briefing.settlement.atmospheric_surfaces == 4 and "Твёрдые тела с атмосферным входом · 4" in Dossier.portable_briefing(solar.briefing),
		"Venus, Earth, Mars and Titan count as solid atmospheric bodies and no giant is counted")


func _fuel() -> void:
	var pilot := Flight.new()
	var data: Dictionary = Dossier.read(pilot, Catalog.HOME_SYSTEM).briefing.settlement
	_expect(data.refuel == 3 and data.price == 13 and data.stock == 44 and data.seller == Catalog.site(3).name,
		"The lowest nonempty market quote differs from the refuel service fee")
	for port: int in [3, 0, 1]:
		_expect(pilot.market.change_stock(port, Economy.HYDROGEN, -pilot.market.stock(port, Economy.HYDROGEN)), "Exhaust local stock")
		data = Dossier.read(pilot, Catalog.HOME_SYSTEM).briefing.settlement
		_expect(data.seller != Catalog.site(port).name and data.refuel == 3, "Out-of-stock canisters do not shut down refuelling")
	_expect(data.price == 0 and "нет канистр" in Dossier.portable_briefing(Dossier.read(pilot, Catalog.HOME_SYSTEM).briefing),
		"An exhausted market never advertises a purchase")
	var region := Catalog.BINARY_SYSTEM
	pilot.cartography.mark_discovered(region, pilot.orbit_time)
	var empty := Dossier.read(pilot, region)
	_expect("Заправочных портов нет" in empty.briefing.settlement.fuel and "собрать водород" in empty.briefing.settlement.fuel,
		"An equipped ship can skim in an uninhabited binary system")
	pilot.mining.insert_cargo("ore", pilot.mining.free_capacity())
	_expect("освободите место" in Dossier.read(pilot, region).briefing.settlement.fuel, "Do not promise immediate collection into a full hold")
	pilot.ship.hydrogen_scoop = false
	_expect("снят" in Dossier.read(pilot, region).briefing.settlement.fuel, "An absent intake is reported")
	pilot.ship.military_drive = true
	pilot.ship.select_drive(Ship.DRIVE_MILITARY)
	_expect("специальное топливо" in Dossier.read(pilot, region).briefing.settlement.fuel, "The military tank cannot refill from ordinary H2")
	var unsupported := Flight.new()
	for id: String in Ship.hull_ids():
		if not Ship.mounts_module_for(id, "hydrogen_scoop") and unsupported._activate_yard_hull(id):
			break
	_expect("корпус не поддерживает" in Dossier.read(unsupported, Catalog.HOME_SYSTEM).briefing.settlement.fuel,
		"A hull without an intake mount is distinguished from a removed module")


func _deposits() -> void:
	var pilot := Flight.new()
	var cards := Dossier.description_cards(pilot, Dossier.read(pilot, Catalog.HOME_SYSTEM))
	_expect("остаток залежи" not in cards.surveys, "An unexplored deposit has no reported reserve")
	var asteroid := 2
	if not _expect(pilot.cartography.record(asteroid, pilot.orbit_time), "Record the deposit"):
		return
	cards = Dossier.description_cards(pilot, Dossier.read(pilot, Catalog.HOME_SYSTEM))
	_expect("Руда · остаток залежи 120 ед." in cards.surveys, "Archive shows the scanned reserve and its cargo type")
	pilot.mining.extract_remote(asteroid, 8)
	cards = Dossier.description_cards(pilot, Dossier.read(pilot, Catalog.HOME_SYSTEM))
	_expect("Руда · остаток залежи 112 ед." in cards.surveys, "Archive reflects withdrawals without a second scan")


func _personal_base() -> void:
	var pilot := Flight.new()
	var body := Catalog.GROUND_BODY
	var point := Vector3.ZERO
	for index in range(96):
		var angle := TAU * float(index) / 96.0
		point = Vector3(cos(angle), sin(angle) * 0.4, -0.75).normalized()
		if Outpost.placement_status(body, point).allowed:
			break
	if not _expect(pilot.mining.insert_cargo("ore", 15) and pilot.mining.insert_cargo("circuits", 6)
			and pilot._outpost.build_beacon(pilot.mining, body, point)
			and pilot._outpost.build_warehouse(pilot.mining) and pilot._outpost.store(pilot.mining, "ore", 3),
			"Build an actual warehouse with stored ore"):
		return
	var velar := Dossier.read(pilot, Catalog.VELAR_SYSTEM)
	_expect("Ваша база" in Dossier.civic_description(velar) and "занято 3 из 96" in Dossier.civic_description(velar)
		and velar.briefing.support.size() == 4, "A personal warehouse is visible without inventing a public port")
	_expect(not "Ваша база" in Dossier.civic_description(Dossier.read(pilot, Catalog.HOME_SYSTEM)),
		"Personal facilities never appear in unrelated systems")


func _mobile() -> void:
	var pilot := Flight.new()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var map := GalaxyMap.new()
	viewport.add_child(map)
	var before := pilot.snapshot()
	map.open(pilot)
	await process_frame
	_tap(viewport, map._dossier_button)
	await process_frame
	_expect(map._dossier_short.is_visible_in_tree() and "Заправочных портов · 3" in map._dossier_short.text,
		"A pilot can see fuel planning on the first compact dossier page")
	_tap(viewport, map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING])
	await process_frame
	_expect(map._dossier_briefing_support.is_visible_in_tree() and "канистру H₂ · 13 кр." in map._dossier_briefing_support.text
		and "Перевал · в наличии 44" in map._dossier_briefing_support.text
		and viewport.get_visible_rect().encloses(map._dossier_briefing_copy.get_global_rect()),
		"The compact briefing shows the cheapest seller and the copy button remains on screen")
	_expect(pilot.snapshot() == before, "Inspecting services leaves markets, ships, clocks and discoveries unchanged")
	viewport.queue_free()
	await process_frame


static func _tap(viewport: SubViewport, button: Button) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		viewport.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures.append(message)
	return condition
