extends RefCounted

const DosFlightProfile := preload("res://scripts/dos_system_profile.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Procedural := preload("res://scripts/procedural_systems.gd")
const Factions := preload("res://scripts/faction_fronts.gd")
const Named := preload("res://scripts/named_systems.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Settlement := preload("res://scripts/settlement_support.gd")
const DosDossier := preload("res://scripts/dos_dossier.gd")
const UNKNOWN_DESCRIPTION := "Сведения о системе ещё не получены."

# The chart colours of authored stars are independent of their spectral class.
const AUTHORED_SPECTRA := {
	Catalog.STAR_ID: "G V",
	Catalog.VELAR_STAR_ID: "A V",
	Catalog.FRINGE_STAR_ID: "K V",
	Catalog.HEATHER_STAR: "G V",
	Catalog.LIMIT_STAR: "F V",
	Catalog.BINARY_PRIMARY: "G V",
	Catalog.BINARY_SECONDARY: "K V",
}
const GENERATED_SPECTRA := ["K V", "G V", "A V"]
const STELLAR_TEMPERATURES := {"M V": 3300.0, "K V": 4650.0, "G V": 5772.0, "F V": 6850.0, "A V": 8300.0}
const CORE_PROFILES := {
	Catalog.HOME_SYSTEM: ["Постоянные орбитальные поселения", "Добыча и перевалка ресурсов"],
	Catalog.VELAR_SYSTEM: ["Орбитальные поселения и наземные службы на Лазури", "Торговые порты и ремонтные мастерские"],
	Catalog.FRINGE_SYSTEM: ["Поселения при перевалочных портах", "Грузовые перевозки и добыча кристаллов"],
}
const BRIEFING_HEADERS := {
	"source": "Источники и охват",
	"bodies": "Состав системы",
	"environment": "Атмосфера и подлёт",
	"support": "Поддержка полёта",
}


static func read(sim: RefCounted, system_id: int) -> Dictionary:
	var dossier: Dictionary = sim.system_dossier(system_id)
	var system := Catalog.system(system_id)
	var astronomy := physical_metadata(system.get("astronomy", {}))
	if not dossier.known:
		if Catalog.is_astronomical_system(system_id) and not astronomy.is_empty():
			dossier.briefing = _briefing(system_id, system, astronomy, [], false)
		return dossier
	dossier.stars = _stars(system_id)
	dossier.archive = system.get("archive", Named.ARCHIVE.get(system_id, []))
	dossier.briefing = _briefing(system_id, system, astronomy, dossier.ports, true)
	var historical := DosDossier.read(Catalog.sector_reference(system_id, sim.legacy_galaxy()))
	if not historical.is_empty():
		dossier.briefing["dos"] = historical
		dossier.briefing["dos_in_flight"] = Catalog.has_dos_system(system_id)
	var settlement := Settlement.read(sim, system_id, dossier.briefing)
	dossier.briefing["settlement"] = settlement
	for field: String in ["scale_notice", "ephemeris_notice"]:
		if system.has(field) or astronomy.has(field):
			dossier[field] = str(system.get(field, astronomy.get(field, "")))
	if not astronomy.is_empty():
		dossier["astronomy"] = astronomy
		if dossier.archive.is_empty():
			dossier.archive = _astronomical_archive(astronomy)
	elif dossier.archive.is_empty() and Catalog.is_generated_system(system_id):
		dossier.archive = Named.generated_archive(system_id, dossier.ports)
	dossier.population_range = Named.population(dossier.ports)
	var local_profile: Array = CORE_PROFILES.get(system_id, [])
	if not local_profile.is_empty():
		dossier.population = local_profile[0]
		dossier.economy = local_profile[1]
	elif not dossier.ports.is_empty() and system.has("settlement_profile"):
		dossier.population = str(system.settlement_profile.population)
		dossier.economy = str(system.settlement_profile.economy)
	else:
		dossier.population = settlement.population
		dossier.economy = settlement.economy if not settlement.economy.is_empty() else "Действующих портовых рынков нет"
	var control: Dictionary = sim.factions.system_state(system_id)
	dossier.authority = _authority(control, dossier.faction)
	var owner := int(control.owner)
	dossier.regime = "Советы портов" if owner == 0 else "Концессионная администрация Лиги" if owner == 1 else ""
	return dossier


static func description_cards(sim: RefCounted, dossier: Dictionary) -> Dictionary:
	if not dossier.known:
		var briefing: Dictionary = dossier.get("briefing", {})
		if briefing.is_empty():
			return {"short": UNKNOWN_DESCRIPTION, "title": "", "archive": UNKNOWN_DESCRIPTION, "surveys": ""}
		var sections := briefing_sections(briefing)
		var archive_title := "Публичная запись · %s" % briefing.name
		var parts := PackedStringArray([sections.source, sections.bodies])
		parts.append_array(_astronomical_archive(briefing.catalog, false).slice(1))
		var source := "%s · %s" % [briefing.catalog.catalog, briefing.catalog.catalog_id] if briefing.source == "hyg" \
			else "Справочные данные NASA и JPL"
		return {"short": "%s\nДля разведки системы выполните радиосканирование." % source,
			"title": archive_title, "archive": "\n\n".join(parts), "surveys": ""}
	var archive: Array = dossier.archive
	var title := str(archive[0]) if not archive.is_empty() else "Описание системы"
	var long_text := "\n\n".join(archive.slice(1)) if not archive.is_empty() else str(dossier.description)
	var progress := "Личные наблюдения · %d из %d объектов" % [dossier.scan_count, dossier.target_count]
	var sections := PackedStringArray([progress])
	for site: int in dossier.observations:
		var report: Dictionary = sim.body_dossier(site)
		if report.known:
			sections.append(_recorded_observation(report))
	if dossier.observations.is_empty():
		sections.append("Для замера подойдите к телу и откройте его карточку на карте системы.")
	var briefing: Dictionary = dossier.briefing
	var bodies: Dictionary = briefing.bodies
	var composition := "Планет %d · карликовых планет %d · спутников %d" % [
		int(bodies.planet) + int(bodies.gas), int(bodies.dwarf), int(bodies.moon),
	]
	if briefing.source == "hyg":
		composition = "Звёздная запись HYG · %s" % briefing.catalog.catalog_id
	var intro := str(briefing.get("dos", {}).get("information", {}).get("short", ""))
	if not intro.is_empty():
		composition += "\nПо данным DOS · " + intro
	return {"short": "%s\n%s\n%s" % [composition, progress, briefing.settlement.fuel], "title": title, "archive": long_text,
		"surveys": "\n\n".join(sections), "dos": DosDossier.archive(briefing)}


static func civic_description(dossier: Dictionary) -> String:
	if not dossier.known:
		return ""
	var regime := str(dossier.regime)
	var lines := PackedStringArray([
		"Принадлежность · %s" % dossier.faction,
		"Управление · %s" % (regime if not regime.is_empty() else "Не закреплено"),
		str(dossier.authority),
		"Экономика · %s" % dossier.economy,
		str(dossier.population),
	])
	var census := str(dossier.briefing.get("dos", {}).get("information", {}).get("demography", ""))
	if not census.is_empty():
		lines.insert(0, "Реестр DOS\n%s\n\nСейчас в рейсе" % census)
	var settlement: Dictionary = dossier.briefing.settlement
	if settlement.upgrades > 0:
		lines.append("Модернизировано станций · %d" % settlement.upgrades)
	if not settlement.base.is_empty():
		lines.append(settlement.base)
	var staff: Vector2i = dossier.population_range
	if staff.y > 0:
		lines.append("Постоянные вахты по реестру портов · %d–%d человек" % [staff.x, staff.y])
	elif not dossier.ports.is_empty():
		lines.append("Штат портов · Нет данных")
	return "\n".join(lines)


static func trade_card(sim: RefCounted, dossier: Dictionary, system_id: int, port := -1) -> Dictionary:
	if not dossier.known or (port >= 0 and not port in dossier.ports):
		return {}
	var profile: Dictionary = sim.market_profile(port) if port >= 0 else {}
	var ports: Array = [port] if port >= 0 else dossier.ports
	var goods: Dictionary = dossier.goods if port < 0 else {}
	if port >= 0:
		for good: String in Economy.GOODS:
			goods[good] = sim.market.stock(port, good)
	var imports: Array[Dictionary] = dossier.imports
	var exports: Array[Dictionary] = dossier.exports
	if port >= 0:
		imports = imports.filter(func(row: Dictionary) -> bool: return int(row.destination) == port)
		exports = exports.filter(func(row: Dictionary) -> bool: return int(row.origin) == port)
	var customs := _customs_description(sim, system_id) if not ports.is_empty() else ""
	var show_rates := not profile.is_empty() and not bool(profile.get("streamed", false))
	return {"goods": goods, "imports": imports, "exports": exports, "customs": customs,
		"specialty": str(profile.get("label", "")), "flows": _market_flows(sim, ports, show_rates),
		"rate_minutes": roundi(Economy.SUPPLY_INTERVAL / 60.0) if show_rates else 0}


static func _market_flows(sim: RefCounted, ports: Array, show_rates: bool) -> Dictionary:
	var supply := {}
	for port: int in ports:
		var local: Dictionary = sim.market_profile(port)
		for good: String in Economy.GOODS:
			supply[good] = int(supply.get(good, 0)) + Economy.supply_flow(good, local)
	var ranked := supply.keys()
	var imports := PackedStringArray()
	var exports := PackedStringArray()
	ranked.sort_custom(func(a: String, b: String) -> bool:
		return absi(int(supply[a])) > absi(int(supply[b])) if absi(int(supply[a])) != absi(int(supply[b])) else a < b)
	for good: String in ranked:
		var flow := int(supply[good])
		if flow == 0:
			continue
		var name := Economy.good_name(good)
		if show_rates:
			name += " (%+d)" % flow
		if flow < 0:
			imports.append(name)
		else:
			exports.append(name)
	return {"imports": imports.slice(0, 3), "exports": exports.slice(0, 3),
		"secondary_imports": imports.slice(3), "secondary_exports": exports.slice(3)}


static func _customs_description(sim: RefCounted, system_id: int) -> String:
	var customs: Dictionary = sim.customs_status(system_id)
	var authority := int(customs.get("authority", -1))
	if authority < 0:
		return "Таможенная юрисдикция не закреплена."
	var rules := PackedStringArray(["Таможня · %s" % customs.authority_name])
	for good: String in Economy.ALLOWANCES:
		var allowance := Economy.allowance(authority, good)
		if allowance < 0:
			continue
		var aboard := int(sim.mining.cargo_amount(good))
		var rule := "%s · ввоз запрещён." % Economy.good_name(good) if allowance == 0 else \
			"До %d ед. · %s." % [allowance, Economy.good_name(good)]
		if aboard > allowance:
			rule += " При стыковке изымут %d ед. и начислят штраф." % (aboard - allowance)
		rules.append(rule)
	return "\n".join(rules)


static func _recorded_observation(report: Dictionary) -> String:
	var data: Dictionary = report.data
	var catalog_fields: Array = data.get("physical_fields", [])
	var radius := "Радиус модели · %s м" % _decimal(float(data.radius))
	if "radius" in catalog_fields:
		radius = "Радиус по каталогу · %s км" % _decimal(float(data.radius) / 1000.0)
	var lines := PackedStringArray([report.name, radius])
	var period := float(data.period)
	if period > 0.0:
		var orbit_period := "Период модели · %s мин" % _decimal(period / 60.0)
		if "period" in catalog_fields:
			orbit_period = "Период по каталогу · %s сут." % _decimal(period / 86400.0)
		if not str(data.orbit_reference).is_empty():
			orbit_period += " · " + str(data.orbit_reference)
		lines.append(orbit_period)
	if "semimajor" in catalog_fields:
		lines.append("Большая полуось по каталогу · %s км" % _decimal(float(data.semimajor) / 1000.0))
	elif float(data.apoapsis) > 0.0:
		lines.append("Перицентр и апоцентр модели · %s–%s м" % [_decimal(float(data.periapsis)), _decimal(float(data.apoapsis))])
	var temperature := float(data.temperature_k)
	if temperature > 0.0:
		var temperature_label := "Температура по каталогу" if "temperature_k" in catalog_fields else "Оценка температуры модели"
		lines.append("%s · %s К" % [temperature_label, _decimal(temperature, 1)])
	if float(data.atmosphere_height) > 0.0:
		lines.append("Атмосферный слой модели · %s м" % _decimal(float(data.atmosphere_height)))
	if not str(data.resource_name).is_empty():
		lines.append("%s · остаток залежи %d ед." % [data.resource_name, data.reserve])
	return "\n".join(lines)


static func _briefing(system_id: int, system: Dictionary, astronomy: Dictionary, ports: Array,
		known_in_flight: bool) -> Dictionary:
	var source := "authored"
	if system_id == Catalog.SOLAR_SYSTEM:
		source = "solar"
	elif Catalog.is_astronomical_system(system_id):
		source = "hyg"
	elif Catalog.is_generated_system(system_id):
		source = "generated"
	var counts := {"planet": 0, "dwarf": 0, "moon": 0, "gas": 0, "asteroid": 0, "comet": 0}
	var solid_surfaces := 0
	var hydrogen: Array[String] = []
	for id: int in system.targets:
		var target := Catalog.site(id)
		var kind := str(target.get("kind", ""))
		if source == "solar" and target.get("astronomy", {}).get("type", "") == "Карликовая планета":
			kind = "dwarf"
		if counts.has(kind):
			counts[kind] += 1
		if known_in_flight and Catalog.is_mine_site(id):
			solid_surfaces += 1
		if known_in_flight and kind in ["star", "gas"]:
			hydrogen.append(str(target.name))
	var climates: Array[Dictionary] = []
	if known_in_flight:
		for id: int in Atmosphere.source_sites(system_id):
			var layer := Atmosphere.profile(id)
			if layer.is_empty():
				continue
			var thermal := Atmosphere.thermal_profile(id)
			climates.append({"id": id, "name": str(Catalog.site(id).name), "height": float(layer.height),
				"density": float(layer.density), "entry_heat_factor": float(thermal.heat_factor),
				"label": str(layer.get("label", ""))})
	return {
		"name": str(system.name), "source": source, "known_in_flight": known_in_flight, "catalog": astronomy,
		"star_count": system.get("stars", [system.star]).size(), "bodies": counts,
		"solid_surfaces": solid_surfaces, "climates": climates,
		"support": _port_support(ports), "hydrogen": hydrogen,
	}


static func _port_support(ports: Array) -> Array[Dictionary]:
	var services: Array[Dictionary] = []
	for id: int in ports:
		var site := Catalog.site(id)
		var kind := "orbit"
		var parent := int(site.get("orbit_parent", -1))
		if Ground.is_port(id):
			kind = "hangar" if Ground.is_hangar(id) else "pad"
			parent = Ground.body(id)
		services.append({"id": id, "name": str(site.name), "kind": kind, "parent": str(Catalog.site(parent).get("name", "")),
			"refuel": Catalog.refuel_price(id) > 0, "repair": Economy.repair_price(id) > 0})
	return services


static func briefing_sections(briefing: Dictionary) -> Dictionary:
	var sections := {
		"source": "Сводка появится после радиосканирования системы.",
		"bodies": "Ожидаются сведения о телах.",
		"environment": "Ожидаются данные для подхода.",
		"support": "Ожидаются сведения о службах.",
	}
	if briefing.is_empty():
		return sections
	var catalog: Dictionary = briefing.catalog
	match str(briefing.source):
		"hyg":
			sections.source = "%s · %s · %s" % [catalog.catalog, catalog.catalog_id, catalog.epoch]
			var original_label := str(catalog.get("source_label", ""))
			if not original_label.is_empty():
				var label := "Метка компоненты в HYG" if bool(catalog.get("unofficial_hyg_companion_name", false)) else "Запись в HYG"
				sections.source += "\n%s · %s" % [label, original_label]
			var distance := float(catalog.get("distance_ly", 0.0))
			if is_finite(distance) and distance > 0.0:
				sections.source += "\nОт Солнца · %s св. л." % _decimal(distance)
			var spectral := str(catalog.get("spectral_class", ""))
			if not spectral.is_empty():
				sections.source += "\nСпектральный класс · " + spectral
			sections.bodies = "Запись описывает отдельную звезду или компоненту. Сведения о планетах в HYG отсутствуют."
		"solar":
			sections.source = "Справочные данные NASA и JPL · %s\nНазвания и обозначения тел по астрономическим каталогам. Масштаб полёта и параметры входа заданы в симуляции." % str(catalog.get("epoch", ""))
		"generated":
			sections.source = "Процедурная система кампании. Названия, тела и параметры для полёта определяет генератор."
		_:
			sections.source = "Система кампании. Названия, тела и параметры для полёта заданы авторами."
	if briefing.source != "hyg":
		var bodies: Dictionary = briefing.bodies
		sections.bodies = "Звёзды %d · твёрдые планеты %d · гиганты %d\nСпутники %d · астероиды %d · кометы %d" % [
			int(briefing.star_count), int(bodies.planet), int(bodies.gas), int(bodies.moon), int(bodies.asteroid), int(bodies.comet),
		]
		if int(bodies.dwarf) > 0:
			sections.bodies += "\nКарликовые планеты %d" % int(bodies.dwarf)
	if briefing.known_in_flight and briefing.has("dos"):
		sections.bodies += "\n\n%s\n%s" % [briefing.dos.summary, briefing.dos.address]
		sections.bodies += "\nНазвания и орбиты объектов DOS приведены во вкладке «Архив»."
	if briefing.get("dos_in_flight", false):
		if briefing.source == "generated":
			sections.source = "Именная система Frontier: First Encounters с дополнительными целями кампании."
		sections.source += "\nДля выбора объекта введите его имя или номер DOS на карте системы. Орбиты и размеры адаптированы к масштабу полёта."
	if not bool(briefing.known_in_flight):
		sections.environment = "Данные для рейса откроются после радиосканирования."
		sections.support = "Координаты доступны для просмотра. Для планирования прыжка выполните радиоскан в зоне обнаружения."
		return sections
	var environment := PackedStringArray()
	if briefing.climates.is_empty():
		environment.append("Атмосферные слои в модели отсутствуют.")
	else:
		environment.append("Параметры модели полёта · высота слоя, условная плотность и множитель нагрева.")
		for layer: Dictionary in briefing.climates:
			environment.append("%s%s\nСлой %s м · плотность %s · нагрев ×%s" % [
				layer.name, " · " + str(layer.label) if not str(layer.label).is_empty() else "",
				_decimal(float(layer.height), 1), _decimal(float(layer.density)), _decimal(float(layer.entry_heat_factor)),
			])
	environment.append("Тела для посадки вне площадок · %d" % int(briefing.solid_surfaces))
	var settlement: Dictionary = briefing.settlement
	if settlement.atmospheric_surfaces > 0:
		environment.append("Твёрдые тела с атмосферным входом · %d" % settlement.atmospheric_surfaces)
	sections.environment = "\n\n".join(environment)
	var support := PackedStringArray()
	for port: Dictionary in briefing.support:
		var location: String = {"orbit": "орбитальный док", "pad": "площадка", "hangar": "наземный ангар"}[port.kind]
		if not str(port.parent).is_empty():
			location += " · " + str(port.parent)
		var services := PackedStringArray()
		if port.refuel:
			services.append("заправка")
		if port.repair:
			services.append("ремонт")
		var details := PackedStringArray(["%s · %s" % [port.name, location]])
		if not services.is_empty():
			details.append(" и ".join(services))
		if port.has("specialty"):
			details.append(port.specialty + (" · модернизировано" if port.upgraded else ""))
		support.append("\n".join(details))
	if support.is_empty():
		support.append("Действующих игровых портов нет.")
	support.append(Settlement.supply_text(settlement))
	if not briefing.hydrogen.is_empty():
		support.append("Сбор H₂ при установленном сборщике · %s" % ", ".join(briefing.hydrogen))
	sections.support = "\n\n".join(support)
	return sections


static func portable_briefing(briefing: Dictionary) -> String:
	if briefing.is_empty():
		return ""
	var sections := briefing_sections(briefing)
	var blocks := PackedStringArray(["Сводка системы · %s" % briefing.name])
	for field: String in BRIEFING_HEADERS:
		if field in ["environment", "support"] and not bool(briefing.known_in_flight):
			continue
		blocks.append("%s\n%s" % [BRIEFING_HEADERS[field], sections[field]])
	if not bool(briefing.known_in_flight):
		blocks.append(str(sections.support))
	var catalog: Dictionary = briefing.catalog
	var sources := _source_links(catalog)
	if not sources.is_empty():
		var provenance := "Источники справочных данных\n" + "\n".join(sources)
		var license := str(catalog.get("license", ""))
		if not license.is_empty():
			provenance += "\nЛицензия · " + license
			var license_url := str(catalog.get("license_url", ""))
			if not license_url.is_empty():
				provenance += "\n" + license_url
		blocks.append(provenance)
	return "\n\n".join(blocks)


static func _decimal(value: float, places := 2) -> String:
	var format := "%%.%df" % places
	return (format % value).replace(".", ",")


static func _astronomical_archive(astronomy: Dictionary, include_epoch := true) -> Array[String]:
	var result: Array[String] = ["Открытые астрономические данные"]
	if include_epoch and astronomy.has("epoch"):
		result.append("Эпоха каталога: " + str(astronomy.epoch))
	for field: String in ["scale_notice", "ephemeris_notice"]:
		if not str(astronomy.get(field, "")).is_empty():
			result.append(str(astronomy[field]))
	var sources := _source_links(astronomy)
	if not sources.is_empty():
		result.append("Источники:\n" + "\n".join(sources))
	if not str(astronomy.get("license", "")).is_empty():
		result.append("Лицензия источника: " + str(astronomy.license) + "\n" + str(astronomy.get("license_url", "")))
	return result


static func _source_links(astronomy: Dictionary) -> PackedStringArray:
	var sources := PackedStringArray()
	if astronomy.get("sources") is Array:
		for source: Variant in astronomy.sources:
			if source is String and not source.is_empty():
				sources.append(source)
	if not str(astronomy.get("source_url", "")).is_empty():
		sources.append(str(astronomy.source_url))
	return sources


static func _stars(system_id: int) -> Array[Dictionary]:
	var stars: Array[Dictionary] = []
	for id: int in Catalog.stars_for(system_id):
		var row := {"name": Catalog.site(id).name, "spectral_class": stellar_class(id)}
		var physical := body_astronomy(id)
		if not physical.is_empty():
			row["astronomy"] = physical
		stars.append(row)
	return stars


static func stellar_class(site_id: int) -> String:
	var physical := body_astronomy(site_id)
	if not str(physical.get("spectral_class", "")).is_empty():
		return str(physical.spectral_class)
	if Catalog.is_astronomical_system(Catalog.system_of_site(site_id)):
		# An absent public spectrum must not inherit a procedural colour class.
		return ""
	if AUTHORED_SPECTRA.has(site_id):
		return AUTHORED_SPECTRA[site_id]
	var star := Catalog.site(site_id)
	if star.get("kind", "") != "star":
		return ""
	if star.has("dos_type"):
		# Avoid classifying a giant or a compact remnant by the colour of
		# a randomly generated main-sequence star that occupied this slot.
		return str({18: "M", 19: "M", 20: "M", 21: "K", 22: "G", 23: "F", 24: "A",
			25: "D", 28: "B"}.get(star.dos_type, DosFlightProfile.TYPES[star.dos_type]))
	var spectrum := str(star.get("spectral_class", ""))
	if not spectrum.is_empty():
		return spectrum
	if star.has("mu"):
		return "K V" if site_id != Catalog.star_for(Catalog.system_of_site(site_id)) else "G V"
	var color_group := Procedural.STELLAR_COLORS.find(star.accent)
	return GENERATED_SPECTRA[color_group] if color_group >= 0 else ""


static func stellar_temperature(site_id: int) -> float:
	var physical := body_astronomy(site_id)
	if float(physical.get("temperature_k", 0.0)) > 0.0:
		return float(physical.temperature_k)
	if Catalog.is_astronomical_system(Catalog.system_of_site(site_id)):
		return 0.0
	var star := Catalog.site(site_id)
	if star.has("dos_temperature_k"):
		return float(star.dos_temperature_k)
	return STELLAR_TEMPERATURES.get(stellar_class(site_id), 0.0)


static func body_astronomy(site_id: int) -> Dictionary:
	return physical_metadata(Catalog.site(site_id).get("astronomy", {}))


static func physical_metadata(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var result: Dictionary = raw.duplicate(true)
	for field: String in ["radius_km", "mass_kg", "semimajor_km", "period_days", "temperature_k", "rotation_period_days"]:
		if not result.has(field):
			continue
		var value: Variant = result[field]
		if not (value is float or value is int) or not is_finite(float(value)) or (field != "rotation_period_days" and float(value) < 0.0):
			result.erase(field)
	for field: String in ["type", "spectral_class", "epoch", "scale_notice", "ephemeris_notice"]:
		if result.has(field) and not result[field] is String:
			result.erase(field)
	return result


static func _authority(control: Dictionary, faction: String) -> String:
	match str(control.stage):
		"core": return "Установленная юрисдикция · %s" % faction
		"peace": return "Администрация форпоста · %s" % faction
		"war":
			return "Контроль удерживает %s. Оспаривает %s." % [faction, Factions.faction_name(int(control.challenger))]
		_: return "Юрисдикция не закреплена"
