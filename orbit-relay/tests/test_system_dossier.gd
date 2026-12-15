extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Expedition := preload("res://scripts/expedition.gd")
const Factions := preload("res://scripts/faction_fronts.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const HOME := Catalog.HOME_SYSTEM
const VELAR := Catalog.VELAR_SYSTEM
const FRINGE := Catalog.FRINGE_SYSTEM
const HEATHER := Catalog.HEATHER_SYSTEM
const BINARY := Catalog.BINARY_SYSTEM

var _viewport: SubViewport
var _checks := 0
var _failures := 0
var _exports: Array[Dictionary] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var flight := Flight.new()
	var hidden := Dossier.read(flight, BINARY)
	var hidden_cards := Dossier.description_cards(flight, hidden)
	_expect(not hidden.known and not hidden.has("stars") and not hidden.has("population")
		and not hidden.has("authority") and not hidden.has("briefing") and hidden.goods.is_empty()
		and Dossier.portable_briefing(hidden.get("briefing", {})).is_empty()
		and hidden_cards.short == Dossier.UNKNOWN_DESCRIPTION and hidden_cards.title.is_empty()
		and hidden_cards.archive == Dossier.UNKNOWN_DESCRIPTION and hidden_cards.surveys.is_empty(),
		"The hidden campaign system keeps its components, briefing and political profile private")
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	root.add_child(_viewport)
	var map := GalaxyMap.new()
	_viewport.add_child(map)
	map.briefing_exported.connect(func(text: String, copied: bool) -> void:
		_exports.append({"text": text, "copied": copied}))
	map.open(flight)
	await process_frame
	await _test_known_systems(flight, map)
	await _test_frontier_trade(flight, map)
	await _test_description_cards(map)
	await _test_briefing(map)
	_viewport.size = Vector2i(854, 480)
	await process_frame
	await _test_briefing(map)
	await _test_compact_market(map)
	_viewport.queue_free()
	await process_frame
	print("System dossier integration: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _test_known_systems(flight: Flight, map: GalaxyMap) -> void:
	_tap(map._dossier_button, "Open the dossier with touch")
	await process_frame
	_expect(map._dossier_stars.is_visible_in_tree() and "Одиночная звезда" in map._dossier_stars.text
		and "G V" in map._dossier_stars.text and "орбитальные поселения" in map._dossier_population.text,
		"Helion lists its actual single star, authored spectral class and settlement profile")
	map._select_system(BINARY)
	_expect(map._candidate == HOME, "Trying to select a hidden system keeps the previous dossier")
	flight.credits = 1000
	_expect(flight.market_trade("medical", "buy", 5), "Load actual regulated medical cargo at Helion")
	_tap(map._system_buttons.get(VELAR), "Select the remote Velar system by touch")
	await process_frame
	_expect(map._candidate == VELAR and "A V" in map._dossier_stars.text
		and "Лазури" in map._dossier_population.text and "Принадлежность · Веларская лига" in map._dossier_population.text
		and "Управление · Концессионная администрация Лиги" in map._dossier_population.text
		and "Экономика · Торговые порты и ремонтные мастерские" in map._dossier_population.text
		and "Постоянные вахты по реестру портов · 1268–2184 человек" in map._dossier_population.text,
		"Velar gives its own stellar and settlement data and current political authority while the player is away")
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.TRADE], "Open the separate trade page with touch")
	await process_frame
	var velar := flight.system_dossier(VELAR)
	var velar_brief: Dictionary = Dossier.read(flight, VELAR).briefing
	var ground: Array = velar_brief.support.filter(func(port: Dictionary) -> bool:
		return port.kind in ["pad", "hangar"] and port.parent == "Лазурь" and port.refuel and port.repair)
	_expect(velar_brief.source == "authored" and velar_brief.support.size() == velar.ports.size() and ground.size() == 2,
		"The briefing reports both actual ground approaches and their supported services")
	_expect(Economy.GOODS.all(func(good: String) -> bool:
		return "%s %d" % [Economy.good_name(good), int(velar.goods[good])] in map._dossier_stock.text),
		"The trade dossier displays all supported public-market commodities and stocks")
	var flows: Dictionary = Dossier.trade_card(flight, velar, VELAR).flows
	_expect(map._dossier_secondary.is_visible_in_tree()
		and not flows.secondary_imports.is_empty() and not flows.secondary_exports.is_empty()
		and "%s" % flows.secondary_imports[0] in map._dossier_secondary.text
		and "%s" % flows.secondary_exports[0] in map._dossier_secondary.text,
		"Lesser demand and production are shown separately from the top trade flows")
	_expect(map._dossier_stock.is_visible_in_tree() and not map._dossier_stars.is_visible_in_tree()
		and "Медикаменты %d" % int(velar.goods.medical) in map._dossier_stock.text
		and map._dossier_customs_rule.is_visible_in_tree() and "До 4 ед." in map._dossier_customs_rule.text
		and "изымут 1 ед." in map._dossier_customs_rule.text and flight.system_id == HOME,
		"The remote trade page displays current stock, the live limit and the player's actual excess cargo")
	await _test_port_market(flight, map, velar)
	_expect(flight.scan_galaxy() and flight.system_known(BINARY), "Discover the binary system through the standard scanner")
	map.refresh()
	map._select_system(BINARY)
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.OVERVIEW], "Switch back to overview with touch")
	await process_frame
	var binary := Dossier.read(flight, BINARY)
	_expect(map._dossier_stars.is_visible_in_tree() and "Двойная звезда" in map._dossier_stars.text
		and binary.stars.size() == Catalog.stars_for(BINARY).size()
		and "Элиора A · G V" in map._dossier_stars.text and "Элиора B · K V" in map._dossier_stars.text
		and "не зарегистрированы" in map._dossier_population.text,
		"Discovering Eliora reveals both actual components and an unoccupied profile")
	var spectra := {}
	for system in flight.known_systems():
		if Catalog.is_generated_system(system) and system != BINARY:
			var first: Dictionary = Dossier.read(flight, system).stars[0]
			spectra[first.spectral_class] = true
			_expect(not str(first.spectral_class).is_empty() and Dossier.read(flight, system).stars[0] == first,
				"A discovered procedural system has a stable catalog class")
	_expect(spectra.size() > 1, "The generator's discovered systems exhibit distinct recorded spectral classes")
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING], "Open the binary flight briefing")
	await process_frame
	var before := _exports.size()
	var position := map._dossier_briefing_copy.get_global_rect().get_center()
	_touch_at(position, true)
	map._select_system(HOME)
	_touch_at(position, false)
	_expect(_exports.size() == before and map._dossier_briefing_feedback.text.is_empty(),
		"A held copy action is discarded if the selected briefing changes")
	var authored := _copy_from_map(map, "Copy the newly selected campaign system")
	_expect(authored.begins_with("Сводка системы · Гелион") and "заправка и ремонт" in authored
		and "Маяк-7" in authored and "HYG Database" not in authored and "Элиора" not in authored,
		"The copied flight briefing belongs to the current selection and lists the actual services")
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.OVERVIEW], "Return from the briefing to overview")
	await process_frame
	var exports_before_close := _exports.size()
	map._copy_briefing()
	_expect(not map._dossier_briefing_copy.is_visible_in_tree() and _exports.size() == exports_before_close,
		"Only the briefing tab can export its text")


func _test_frontier_trade(flight: Flight, map: GalaxyMap) -> void:
	if not _expect(flight.project_action(), "Accept the real prospecting contract to reveal Heather"):
		return
	map._select_system(HEATHER)
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.TRADE], "Open the frontier trade page by touch")
	await process_frame
	_expect(map._dossier_stock.is_visible_in_tree() and "рынков нет" in map._dossier_stock.text
		and not map._dossier_customs_rule.is_visible_in_tree() and Dossier.read(flight, HEATHER).briefing.support.is_empty(),
		"A known unfinished system has no operative market, customs or advertised station support")
	var projects := flight.expedition.snapshot()
	projects.projects[0].phase = Expedition.COMPLETE
	projects.projects[0].scan_index = Expedition.SURVEY_TOTAL
	projects.projects[0].build_index = Expedition.BUILD_TOTAL
	if not _expect(flight.expedition.restore(projects) and flight.factions.commission(HEATHER, 0, flight.orbit_time)
		and flight.freight.activate_frontier(HEATHER, flight.orbit_time), "Seed the legitimate commissioned market and its freight schedule"):
		return
	var pre_stock := flight.market.stock(Catalog.HEATHER_PORT, "medical")
	flight.update(29.0, Vector2.ZERO, 0.0, false, false)
	map.refresh()
	var imports: Array = flight.system_dossier(HEATHER).imports
	if not _expect(imports.size() == 1 and imports[0].good == "medical", "The real scheduled frontier freighter loaded its medical shipment"):
		return
	var amount := int(imports[0].amount)
	var shipment := "%s · %d ед." % [Economy.good_name("medical"), amount]
	_expect(shipment in map._dossier_imports.text and "Свод" in map._dossier_imports.text
		and shipment not in map._dossier_exports.text and "Медикаменты %d" % pre_stock in map._dossier_stock.text,
		"The destination lists an incoming shipment from its real origin and leaves stock unchanged in transit")
	map._select_system(FRINGE)
	_expect(shipment in map._dossier_exports.text and "Форпост Вереска" in map._dossier_exports.text
		and shipment not in map._dossier_imports.text, "The origin lists the same cargo separately as exports to the real destination")
	var fringe := flight.system_dossier(FRINGE)
	for port: int in fringe.ports:
		_tap(map._dossier_trade_next, "Cycle through the cargo's real origin and the other Fringe port")
		await process_frame
		_expect((shipment in map._dossier_exports.text) == (int(imports[0].origin) == port),
			"A shipment appears in only the export list of its actual origin port")
	flight.update(50.0, Vector2.ZERO, 0.0, false, false)
	map._select_system(HEATHER)
	_expect(shipment not in map._dossier_imports.text and "Медикаменты %d" % (pre_stock + amount) in map._dossier_stock.text,
		"Arrival removes the in-transit row and updates the market total")
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.OVERVIEW], "Inspect the commissioned outpost overview")
	await process_frame
	_expect("орбитальный форпост" in map._dossier_population.text and "Администрация форпоста" in map._dossier_population.text,
		"The new settlement profile describes the actual commissioned outpost")
	var support: Array = Dossier.read(flight, HEATHER).briefing.support
	_expect(support.size() == 1 and support[0].id == Catalog.HEATHER_PORT and support[0].refuel and support[0].repair,
		"Commissioning exposes exactly the real orbital berth and its refuel and repair services")
	flight.update(Factions.FOUNDING_GRACE - flight.orbit_time + 1.0, Vector2.ZERO, 0.0, false, false)
	map.refresh()
	_expect("Принадлежность · Содружество Маяков" in map._dossier_population.text
		and "Контроль удерживает Содружество Маяков" in map._dossier_population.text
		and "Оспаривает Веларская лига" in map._dossier_population.text,
		"The live war changes political status and names both the incumbent and challenger")


func _test_briefing(map: GalaxyMap) -> void:
	var flight := Flight.new()
	var red_planet := Catalog.FIRST_STREAMED_RED_FAMILY_SITE + 16 * 2 + 1
	var red_system := Catalog.system_of_site(red_planet)
	_expect(not Dossier.read(flight, red_system).has("briefing")
		and flight.cartography.mark_discovered(red_system, flight.orbit_time),
		"A procedural climate stays private before the system is discovered")
	var red: Dictionary = Dossier.read(flight, red_system).briefing
	var atmosphere: Dictionary = Atmosphere.profile(red_planet)
	_expect(red.source == "generated" and red.catalog.is_empty()
		and red.climates.size() == 1 and red.climates[0].id == red_planet
		and red.climates[0].height == atmosphere.height and red.climates[0].density == atmosphere.density
		and red.climates[0].entry_heat_factor == atmosphere.heat_factor and red.climates[0].label == atmosphere.label,
		"The declared generated climate comes from the actual entry model")
	var red_text := Dossier.portable_briefing(red)
	_expect(red_text.begins_with("Сводка системы · " + str(red.name)) and "Процедурная система" in red_text
		and "Разреженная сухая" in red_text and "Лицензия" not in red_text,
		"A generated briefing discloses simulated origin and delivers the actual model parameters")
	map.close()
	map.open(flight)
	await process_frame
	_tap(map._sun_button, "Open the astronomical atlas with touch")
	await process_frame
	_tap(map._dossier_button, "Open the public astronomical dossier with touch")
	await process_frame
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING], "Open the distinct briefing page with touch")
	await process_frame
	_expect(map._candidate == Catalog.SOLAR_SYSTEM and map._dossier_briefing_source.is_visible_in_tree()
		and map._dossier_scroll.size.y > 0.0 and "NASA и JPL" in map._dossier_briefing_source.text,
		"The atlas presents the public Solar reference and source qualifiers")

	var compact := _viewport.size.x < 900
	if compact:
		_tap(map._dossier_button, "Return from the compact dossier to the directory")
		await process_frame
	map._star_search.text = "HIP 24608"
	map._star_search.text_changed.emit(map._star_search.text)
	await process_frame
	var selected := Catalog.find_measured_systems("HIP 24608")
	if _expect(selected.size() == 1, "The measured Capella record is present"):
		var capella: int = selected[0]
		_tap(map._system_buttons.get(capella), "Select the measured Capella record through the directory")
		await process_frame
		if compact:
			_tap(map._dossier_button, "Open the selected star's compact dossier")
			await process_frame
			_tap(map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING], "Read the selected star's compact briefing")
			await process_frame
		var public_data := Dossier.read(flight, capella)
		var public_brief: Dictionary = public_data.briefing
		_expect(not public_data.known and public_brief.source == "hyg" and not public_brief.known_in_flight
			and public_brief.catalog.hip_id == 24608 and public_brief.support.is_empty() and public_brief.climates.is_empty()
			and map._plan_button.disabled and map._candidate == capella and not flight.plan_jump(capella)
			and "HYG Database 4.1" in map._dossier_briefing_source.text
			and "Запись в HYG · Capella" in map._dossier_briefing_source.text
			and "Сведения о планетах в HYG отсутствуют" in map._dossier_briefing_bodies.text
			and "радиоскан" in map._dossier_briefing_support.text,
			"A public stellar record exposes its source without exposing gameplay information or unlocking routes")
		_tap(map._dossier_tabs[GalaxyMap.DossierPage.ARCHIVE], "Open public long description before discovery")
		await process_frame
		_expect(map._dossier_archive_text.is_visible_in_tree() and "Капелла" in map._dossier_archive_title.text
			and str(public_brief.catalog.source_url) in map._dossier_archive_text.text
			and "Сведения о планетах в HYG отсутствуют" in map._dossier_archive_text.text
			and not map._dossier_observations.visible and not flight.system_known(capella),
			"The public archive discloses genuine catalog facts without granting survey results or routes")
		_tap(map._dossier_tabs[GalaxyMap.DossierPage.OVERVIEW], "Open public short description before discovery")
		await process_frame
		_expect(map._dossier_short.is_visible_in_tree() and "радиосканирование" in map._dossier_short.text
			and str(public_brief.catalog.catalog_id) in map._dossier_short.text and "Личные наблюдения" not in map._dossier_short.text
			and not map._dossier_operational_overview.is_visible_in_tree(),
			"The public short card identifies the record and states how the system becomes flyable")
		_tap(map._dossier_tabs[GalaxyMap.DossierPage.TRADE], "Check the public star's unavailable trade page by touch")
		await process_frame
		_expect(not map._dossier_trade_actions.visible and not map._dossier_customs.visible
			and map._dossier_stock.text == Dossier.UNKNOWN_DESCRIPTION and Dossier.civic_description(public_data).is_empty()
			and Dossier.trade_card(flight, public_data, capella).is_empty(),
			"A public catalog record exposes neither civic fields nor market or customs intelligence")
		_tap(map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING], "Return to the public flight briefing")
		await process_frame
		var before_copy := flight.snapshot()
		var star_report := _copy_from_map(map, "Copy the public stellar briefing")
		_expect(star_report.begins_with("Сводка системы · Капелла") and str(public_brief.catalog.catalog_id) in star_report
			and "Запись в HYG · Capella" in star_report
			and str(public_brief.catalog.epoch) in star_report and str(public_brief.catalog.source_url) in star_report
			and str(public_brief.catalog.license) in star_report and str(public_brief.catalog.license_url) in star_report
			and "радиоскан" in star_report and "Атмосфера и подлёт\n" not in star_report
			and "Поддержка полёта\n" not in star_report and flight.snapshot() == before_copy,
			"The public export carries the exact dataset and license with no flight data or discovery side effects")

	flight.start_solar_voyage()
	map.close()
	map.open(flight)
	await process_frame
	_tap(map._dossier_button, "Open the flight-ready Solar dossier")
	await process_frame
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.BRIEFING], "Read the Solar flight briefing")
	await process_frame
	var solar: Dictionary = Dossier.read(flight, Catalog.SOLAR_SYSTEM).briefing
	_expect(solar.known_in_flight and solar.source == "solar" and solar.bodies.gas == 4 and solar.bodies.moon == 27
		and solar.bodies.planet == 4 and solar.bodies.dwarf == 5 and "Карликовые планеты 5" in map._dossier_briefing_bodies.text
		and solar.climates.size() == Atmosphere.source_sites(Catalog.SOLAR_SYSTEM).size()
		and solar.support.size() == 18 and solar.hydrogen.has("Солнце") and solar.hydrogen.has("Юпитер")
		and "Венера" in map._dossier_briefing_environment.text and "нагрев ×1,35" in map._dossier_briefing_environment.text
		and "Лондон" in map._dossier_briefing_support.text and "Галилей" in map._dossier_briefing_support.text,
		"The operational Solar briefing lists its modeled atmospheres and hydrogen sources and active ports")
	var solar_report := _copy_from_map(map, "Copy the operational Solar briefing")
	_expect(solar_report.begins_with("Сводка системы · Sol / Солнечная система\n")
		and "Параметры модели полёта" in solar_report and "Венера\nСлой" in solar_report
		and "нагрев ×1,35" in solar_report and "Дедал" in solar_report and "Город Титан" in solar_report
		and "Сбор H₂" in solar_report and solar.catalog.sources.all(func(link: String) -> bool: return link in solar_report),
		"The complete Solar text identifies simulated entry and available support, with every reference link")
	if compact:
		var screen := _viewport.get_visible_rect()
		var scroll := map._dossier_scroll.get_global_rect()
		_expect(screen.encloses(scroll) and scroll.size.y >= 140.0 and not map._system_grid.visible,
			"The compact dossier keeps a substantial scrolling area entirely on screen")
		_drag_briefing(scroll.get_center(), Vector2(0, -190))
		await process_frame
		_expect(map._dossier_scroll.scroll_vertical > 0 and map._candidate == Catalog.SOLAR_SYSTEM,
			"A real touch drag scrolls the compact briefing without selecting another target")
		_expect(screen.encloses(map._dossier_briefing_copy.get_global_rect())
			and _copy_from_map(map, "Copy again after scrolling the compact briefing") == solar_report,
			"Copy remains on screen and exports the whole briefing after scrolling")


func _test_description_cards(map: GalaxyMap) -> void:
	var flight := Flight.new()
	map.close()
	map.open(flight)
	await process_frame
	_tap(map._dossier_button, "Open the short description through the normal map")
	await process_frame
	var known := Dossier.read(flight, HOME)
	var before := Dossier.description_cards(flight, known)
	_expect(map._dossier_short.is_visible_in_tree() and map._dossier_short.text == before.short
		and "Личные наблюдения · 0" in before.short and "Планет %d" % (int(known.briefing.bodies.planet)
			+ int(known.briefing.bodies.gas)) in before.short,
		"The short card gives the actual system composition and survey progress")
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.ARCHIVE], "Open the long description through the normal map")
	await process_frame
	var giant := Catalog.GAS_GIANT_ID
	_expect(map._dossier_archive_title.text == "Как появились три порта" and map._dossier_archive_text.text == before.archive
		and map._dossier_observations.is_visible_in_tree() and "Радиус модели" not in before.surveys,
		"An archive title remains distinct from the short card and hides unrecorded measurements")
	if not _expect(Fixture.depart(flight), "Leave the normal dock before attempting the nearby body's survey"):
		return
	flight.position = flight.target_position(giant) + Vector3.BACK * (float(Catalog.site(giant).radius) + 60.0)
	flight.velocity = flight.target_velocity(giant)
	if not _expect(flight.survey_action(giant), "The ordinary local scanner records the co-moving gas giant"):
		return
	map.refresh()
	var scanned := Dossier.description_cards(flight, Dossier.read(flight, HOME))
	_expect("Личные наблюдения · 1" in scanned.short and "Радиус модели" in scanned.surveys
		and str(Catalog.site(giant).name) in scanned.surveys and "Перицентр и апоцентр модели" in scanned.surveys
		and "Оценка температуры модели" in scanned.surveys and "Атмосферный слой модели" in scanned.surveys
		and scanned.archive == before.archive and map._dossier_observations.text == scanned.surveys,
		"The live archive publishes the exact newly recorded simulated body's data without replacing authored history")
	var cold := Flight.new()
	_expect(cold.restore(flight.snapshot()) and Dossier.description_cards(cold, Dossier.read(cold, HOME)) == scanned,
		"The established save format restores the short and long descriptions unchanged")
	flight.start_solar_voyage()
	var earth := Catalog.SOLAR_EARTH
	flight.position = flight.target_position(earth) + Vector3.BACK * (float(Catalog.site(earth).radius) + 60.0)
	flight.velocity = flight.target_velocity(earth)
	var public_solar := Dossier.description_cards(flight, Dossier.read(flight, Catalog.SOLAR_SYSTEM))
	_expect("jpl.nasa.gov" in public_solar.archive and "Планет 8 · карликовых планет 5 · спутников 27" in public_solar.short
		and "Радиус по каталогу" not in public_solar.surveys, "Published Solar metadata is separate from the personal observation log")
	_expect(flight.survey_action(earth), "The Solar comparison uses a recorded personal observation of Earth")
	var solar := Dossier.description_cards(flight, Dossier.read(flight, Catalog.SOLAR_SYSTEM))
	_expect("Радиус по каталогу · 6371,00 км" in solar.surveys and "Период по каталогу · 365,26 сут." in solar.surveys
		and "Большая полуось по каталогу" in solar.surveys and "Температура" not in solar.surveys
		and "Атмосферный слой модели · 24,00 м" in solar.surveys,
		"The measured card uses physical catalog units and keeps the model's entry-layer scale explicit")


func _test_port_market(flight: Flight, map: GalaxyMap, velar: Dictionary) -> void:
	var initial := flight.snapshot()
	_expect(map._dossier_trade_actions.is_visible_in_tree() and map._dossier_trade_previous.disabled
		and map._dossier_trade_scope.text == "Все рынки системы" and not map._dossier_trade_profile.visible,
		"The normal trade page defaults to the whole system")
	var first: int = velar.ports[0]
	_tap(map._dossier_trade_next, "Select the first operational market by touch")
	await process_frame
	var card := Dossier.trade_card(flight, velar, VELAR, first)
	var local: Dictionary = flight.market_profile(first)
	var exact_stock := "%s %d" % [Economy.good_name("medical"), flight.market.stock(first, "medical")]
	var imports: PackedStringArray = card.flows.imports + card.flows.secondary_imports
	var exports: PackedStringArray = card.flows.exports + card.flows.secondary_exports
	_expect(map._selected_trade_port() == first and map._dossier_trade_scope.text == Catalog.site(first).name
		and card.specialty == local.label and local.label in map._dossier_trade_profile.text
		and "5 игровых мин" in map._dossier_trade_profile.text and exact_stock in map._dossier_stock.text
		and Economy.GOODS.all(func(good: String) -> bool:
			var flow := Economy.supply_flow(good, local)
			var expected := "%s (%+d)" % [Economy.good_name(good), flow]
			return card.goods[good] == flight.market.stock(first, good) and (
				imports.has(expected) if flow < 0 else exports.has(expected) if flow > 0 else true)),
		"The chosen market uses its own live profile and exact stock and modeled stock shifts")
	_expect("ввоз запрещён" in map._dossier_customs_rule.text and "изымут 1 ед." in map._dossier_customs_rule.text
		and Dossier.trade_card(flight, velar, VELAR, 0).is_empty(),
		"The trade scope keeps actual jurisdiction and refuses a port from another system")
	_tap(map._dossier_trade_next, "Switch to a different port by touch")
	await process_frame
	_expect(map._selected_trade_port() == int(velar.ports[1]) and map._dossier_trade_scope.text != Catalog.site(first).name
		and flight.snapshot() == initial, "Changing remote market scope does not mutate cargo, time or the voyage")
	_tap(map._dossier_trade_previous, "Return to the first port")
	_tap(map._dossier_trade_previous, "Return to the aggregate market view")
	await process_frame
	_expect(map._selected_trade_port() < 0 and not map._dossier_trade_profile.visible,
		"The previous controls return to the whole system with no stale port profile")


func _test_compact_market(map: GalaxyMap) -> void:
	var flight := Flight.new()
	map.close()
	map.open(flight)
	await process_frame
	_tap(map._dossier_button, "Open the compact economic dossier")
	await process_frame
	_tap(map._dossier_tabs[GalaxyMap.DossierPage.TRADE], "Open compact trade by touch")
	await process_frame
	var scroll := map._dossier_scroll.get_global_rect()
	_expect(_viewport.get_visible_rect().encloses(scroll) and scroll.size.y >= 140.0,
		"The market switcher leaves a usable content area on the 854×480 display")
	_tap(map._dossier_trade_next, "Select a compact market by touch")
	await process_frame
	_drag_briefing(scroll.get_center(), Vector2(0, -180))
	await process_frame
	_expect(map._dossier_scroll.scroll_vertical > 0 and map._selected_trade_port() >= 0
		and _viewport.get_visible_rect().encloses(map._dossier_trade_previous.get_global_rect()),
		"Market choice remains reachable while scrolling the compact trade page")
	_tap(map._dossier_trade_previous, "Return to aggregate markets after scrolling")
	await process_frame
	_expect(map._dossier_scroll.scroll_vertical == 0 and map._selected_trade_port() < 0,
		"A market selection starts at the top even after a real drag")


func _drag_briefing(from: Vector2, delta: Vector2) -> void:
	var press := InputEventScreenTouch.new()
	press.index = 10
	press.position = from
	press.pressed = true
	_viewport.push_input(press, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 10
	drag.position = from + delta
	drag.relative = delta
	_viewport.push_input(drag, true)
	press.pressed = false
	press.position = drag.position
	_viewport.push_input(press, true)


func _copy_from_map(map: GalaxyMap, description: String) -> String:
	var count := _exports.size()
	_tap(map._dossier_briefing_copy, description)
	if not _expect(_exports.size() == count + 1, "The explicit touch delivers one text export"):
		return ""
	var result: Dictionary = _exports.back()
	var text := str(result.text)
	var clipboard := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	_expect(not text.is_empty() and result.copied == clipboard
		and map._dossier_briefing_feedback.text == ("Скопировано" if clipboard else "Буфер недоступен")
		and (not clipboard or DisplayServer.clipboard_get() == text),
		"The visible feedback matches actual clipboard availability and contents")
	return text


func _tap(button: Button, description: String) -> void:
	if not _expect(button != null and button.is_visible_in_tree() and not button.disabled, description):
		return
	var point := button.get_global_rect().get_center()
	if not _expect(_viewport.get_visible_rect().has_point(point), "%s stays in the viewport" % description):
		return
	_touch_at(point, true)
	_touch_at(point, false)


func _touch_at(point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 10
	touch.position = point
	touch.pressed = pressed
	_viewport.push_input(touch, true)


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		printerr(description)
		_failures += 1
	return condition
