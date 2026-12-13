extends RefCounted
## A live flight-planning summary. Only commissioned ports supplied by the
## cartography service contribute markets, services or settlement types.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Ship := preload("res://scripts/ship_systems.gd")


static func read(sim: RefCounted, system_id: int, briefing: Dictionary) -> Dictionary:
	if not briefing.get("known_in_flight", false):
		return {}
	var sites := {"orbit": 0, "pad": 0, "hangar": 0}
	var refuel := 0
	var upgrades := 0
	var trades := PackedStringArray()
	var seller := ""
	var price := 0
	var stock := 0
	for port: Dictionary in briefing.support:
		sites[port.kind] += 1
		refuel += int(port.refuel)
		var market: Dictionary = sim.market_profile(port.id)
		if market.is_empty():
			continue
		port["specialty"] = str(market.label)
		port["upgraded"] = bool(market.get("upgraded", false))
		upgrades += int(port.upgraded)
		if port.specialty not in trades:
			trades.append(port.specialty)
		# A fuel-service tariff and a market canister quote are distinct offers.
		var count := int(sim.market.stock(port.id, Economy.HYDROGEN))
		if count < 1:
			continue
		var quote := int(sim.market.trade_value(port.id, Economy.HYDROGEN, "buy", 1, market))
		if quote > 0 and (price == 0 or quote < price):
			seller = str(port.name)
			stock = count
			price = quote
	var base: Dictionary = sim.surface_outpost_status()
	var base_text := ""
	if base.active and Catalog.system_of_site(base.site) == system_id:
		base_text = "Ваша база · %s · %s" % [base.site_name, base.label]
		if base.capacity > 0:
			base_text += " · занято %d из %d" % [base.stored, base.capacity]
	var atmospheres := 0
	for layer: Dictionary in briefing.climates:
		if Catalog.is_mine_site(layer.id):
			atmospheres += 1
	return {
		"sites": sites, "refuel": refuel, "upgrades": upgrades,
		"base": base_text, "atmospheric_surfaces": atmospheres,
		"economy": " · ".join(trades), "population": _population(sites),
		"seller": seller, "price": price, "stock": stock,
		"fuel": _fuel_advice(sim, refuel, not briefing.hydrogen.is_empty()),
	}


static func _population(sites: Dictionary) -> String:
	if sites.orbit > 0:
		if sites.hangar > 0:
			return "Орбитальный форпост и наземный порт с ангаром"
		if sites.pad > 0:
			return "Орбитальный форпост и открытая посадочная площадка"
		return "Постоянный орбитальный форпост"
	if sites.hangar + sites.pad > 0:
		return "Постоянное наземное поселение при порте"
	return "В портовом реестре постоянные поселения не зарегистрированы"


static func _fuel_advice(sim: RefCounted, refuel: int, sources: bool) -> String:
	var ports := "Заправочных портов · %d" % refuel if refuel else "Заправочных портов нет"
	if sim.ship.drive_kind == Ship.DRIVE_MILITARY:
		return "%s. Для активного привода «%s» нужно специальное топливо." % [ports, sim.ship.drive_name()]
	if not sources:
		return ports
	if not Ship.mounts_module_for(sim.ship.hull_id, "hydrogen_scoop"):
		return ports + ". Этот корпус не поддерживает сбор водорода."
	if not sim.ship.hydrogen_scoop:
		return ports + ". Сборщик водорода снят."
	if sim.mining.free_capacity() < 1:
		return ports + ". Для сбора водорода освободите место в трюме."
	return ports + ". Можно собрать водород в полёте."


static func supply_text(survey: Dictionary) -> String:
	var lines := PackedStringArray([survey.fuel])
	if survey.price > 0:
		lines.append("Минимальная цена за одну канистру H₂ · %d кр.\n%s · в наличии %d" % [
			survey.price, survey.seller, survey.stock])
	elif not survey.economy.is_empty():
		lines.append("На рынках нет канистр водорода.")
	return "\n".join(lines)
