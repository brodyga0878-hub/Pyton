extends RefCounted
## Regional councils representing DOS allegiances. All decisions share the
## regional ledger. The director owns no separate pool of spendable credits.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Production := preload("res://scripts/production_plan.gd")
const Network := preload("res://scripts/supply_network.gd")
const CONFERENCE := 6
const PRICE := 240
const RESERVE := 1000
const ESCORT := 150
const DIVIDEND := 2
const LINK := 75
const MAX_CREDITS := 1000000000
const MAX_TIER := 2
const MAX_BATCH := 5
const PRIORITIES := [
	["hydrogen", "rations", "ice"], ["machinery", "power_cells", "alloys"],
	["medical", "rations", "power_cells"], ["hydrogen", "medical", "circuits"],
]

var _councils := {}
var _plants := {}
var _watch := -1


static func _affiliation(system: int) -> int:
	return int(Catalog.dos_policy(system).get("allegiance_id", 0))


static func _priority(shortage: Dictionary, allegiance: int) -> String:
	var best := ""
	var score := 0
	var focus: Array = PRIORITIES[allegiance] if allegiance in range(PRIORITIES.size()) else []
	for good: String in Economy.LOCAL_GOODS:
		var value := int(shortage.get(good, 0)) * (3 if good in focus else 2)
		if value > score:
			score = value
			best = good
	return best


func tier(port: int) -> int:
	return int(_plants.get(str(port), {}).get("upgrades", []).size())


func can_rerun(port: int, turns: int) -> bool:
	var level := tier(port)
	return level == 2 or (level == 1 and turns % 2 == 0)


func record_output(port: int, amount: int) -> void:
	if amount <= 0:
		return
	var plant: Dictionary = _plants[str(port)]
	plant.extra += amount
	if plant.share > 0:
		plant.earned += amount * DIVIDEND


func _eligible(sim: RefCounted, port: int, personal: bool) -> String:
	var level := tier(port)
	if level >= MAX_TIER:
		return "Обе линии уже работают."
	if personal and int(_plants.get(str(port), {}).get("share", 0)) > 0:
		return "Ваша доля уже оформлена."
	if int(sim.market.stock(port, "machinery")) < level + 1 or int(sim.market.stock(port, "alloys")) < 2 * (level + 1):
		return "На складе не хватает машин или сплавов."
	if personal and int(sim.credits) < PRICE:
		return "Для вложения нужно %d кр." % PRICE
	return ""


func _build(sim: RefCounted, port: int, region: Dictionary, personal: bool) -> bool:
	if not _eligible(sim, port, personal).is_empty():
		return false
	var firm: Dictionary = region.ports[str(port)]
	var level := tier(port) + 1
	if not personal and firm.cash < RESERVE + PRICE:
		return false
	if not sim.market.change_stock(port, "machinery", -level):
		return false
	if not sim.market.change_stock(port, "alloys", -2 * level):
		sim.market.change_stock(port, "machinery", level)
		return false
	var plant: Dictionary = _plants.get(str(port), {"upgrades": [], "share": 0, "earned": 0, "paid": 0, "extra": 0})
	plant.upgrades.append(int(region.rounds))
	if personal:
		sim.credits -= PRICE
		region.external += PRICE
		plant.share = level
	else:
		firm.cash -= PRICE
	region.households += PRICE
	_plants[str(port)] = plant
	return true


# The board responds to real shortages after pending shipments are deducted.
# An independent system decides locally. Imperial, Federation and Alliance
# boards also favour emergency supplies within their own jurisdiction.
func review(sim: RefCounted, system: int, region: Dictionary, offers: Array[Dictionary], shortage: Dictionary) -> void:
	if region.rounds < CONFERENCE:
		return
	var key := str(system)
	var allegiance := _affiliation(system)
	var focus := _priority(shortage, allegiance)
	var board: Dictionary = _councils.get(key, {"focus": "", "need": 0, "guards": 0, "port": -1, "exports": 0})
	board.focus = focus
	board.need = int(shortage.get(focus, 0))
	_councils[key] = board
	for offer: Dictionary in offers:
		offer["priority"] = focus
		offer["allegiance"] = allegiance
	if region.rounds % CONFERENCE != 0:
		return
	# Buy protection only for exposed routes, never renew an active escort.
	if sim.piracy.risk(system) >= 48 and not sim.piracy.guards.has(key):
		for offer: Dictionary in offers:
			if not sim.piracy.busy(offer.port) or offer.cash < RESERVE + ESCORT:
				continue
			region.ports[str(offer.port)].cash -= ESCORT
			offer.cash -= ESCORT
			region.households += ESCORT
			sim.piracy.guards[key] = 3
			board.guards += 1
			for member: Dictionary in offers:
				member.pirate_risk = sim.piracy.risk(system)
			break
	var best := {}
	var best_score := 0
	var deposits: Array = []
	var surveyed := false
	for offer: Dictionary in offers:
		var firm: Dictionary = region.ports[str(offer.port)]
		if firm.made + firm.mined == 0 or firm.cash < RESERVE + PRICE or not _eligible(sim, offer.port, false).is_empty():
			continue
		if not surveyed and offer.local.specialty == "mining":
			deposits = Network._deposits(sim, system)
			surveyed = true
		var level := tier(offer.port) + 1
		for recipe: Dictionary in Production.RECIPES.get(offer.local.specialty, []):
			var score := int(shortage[recipe.good]) * (3 if recipe.good == focus else 2) / level
			if score > best_score and _supplied(offer, recipe, level, deposits):
				best = offer
				best_score = score
	if not best.is_empty() and _build(sim, best.port, region, false):
		board.port = best.port
		best.cash = region.ports[str(best.port)].cash
		Network._reprice(best, "machinery", shortage)
		Network._reprice(best, "alloys", shortage)


static func _supplied(entry: Dictionary, recipe: Dictionary, level: int, deposits: Array) -> bool:
	# Two batches must fit after the building materials and pending cargo
	# are accounted for. A mine cannot plan around an occupied deposit.
	var construction := {"machinery": level, "alloys": 2 * level}
	for good: String in recipe.inputs:
		if int(entry.stock[good]) - int(construction.get(good, 0)) < 2 * int(recipe.inputs[good]):
			return false
	var units := 2 * int(recipe.quantity)
	var reserved := int(entry.stock[recipe.good]) + int(entry.incoming[recipe.good]) - int(construction.get(recipe.good, 0))
	if reserved + units > Economy.MAX_STOCK:
		return false
	if recipe.get("extract", false):
		for site: Dictionary in deposits:
			if site.good == recipe.good and site.remaining >= Production.DEPOSIT_RESERVE + units:
				return true
		return false
	return true


func departed(order: Dictionary) -> void:
	var system := str(Catalog.system_of_site(order.source))
	if _councils.has(system):
		_councils[system].exports += int(order.quantity)


func _ports(sim: RefCounted) -> Array[int]:
	var ports: Array[int] = []
	for region: Dictionary in sim.supply_network._systems.values():
		for port: String in region.ports:
			ports.append(int(port))
	if Catalog.is_dos_site(sim.docked) and sim.docked not in ports:
		ports.append(sim.docked)
	ports.sort()
	return ports


func _current(sim: RefCounted, ports: Array[int]) -> int:
	if _watch in ports:
		return _watch
	if sim.docked in ports:
		return sim.docked
	for port: int in ports:
		if Catalog.system_of_site(port) == sim.system_id:
			return port
	return ports.front() if not ports.is_empty() else -1


static func _in_port(sim: RefCounted, port: int) -> bool:
	return sim.docked == port and sim.station_services_available()


# Only reachable public systems with a DOS trade terminal can be invited.
# This is a market subscription. The freight service still has to find a
# profitable order and pay for both legs before a ship will actually leave.
func partner(sim: RefCounted) -> int:
	if not Catalog.is_dos_site(sim.docked) or not sim.station_services_available():
		return -1
	var candidates := []
	for id: int in Catalog.DosFlight.Index.all_systems:
		if id == sim.system_id or sim.supply_network._systems.has(str(id)) or not Catalog.is_generated_system(id):
			continue
		var distance := Catalog.jump_distance(sim.system_id, id, sim.legacy_galaxy())
		if distance <= Catalog.GENERATED_SCAN_RANGE:
			candidates.append([distance, id])
	candidates.sort()
	for candidate: Array in candidates:
		var id: int = candidate[1]
		if Catalog.dos_policy(id).get("population_raw", 0) > 0 and Catalog.ports_for(id).any(Catalog.is_dos_site):
			return id
	return -1


func _open(sim: RefCounted) -> bool:
	if sim.credits < LINK:
		return false
	var next := partner(sim)
	if next < 0:
		return false
	if not sim.system_known(next) and not sim.cartography.mark_discovered(next, sim.orbit_time):
		return false
	sim.supply_network.activate(sim.system_id)
	sim.supply_network.activate(next)
	var region: Dictionary = sim.supply_network._region(sim.docked)
	region.households += LINK
	region.external += LINK
	sim.credits -= LINK
	sim._announce("operation_progress", "Подключён рынок %s. Перевозчики ищут выгодные рейсы." % Catalog.system(next).name)
	return true


func _due(sim: RefCounted, port: int) -> int:
	var plant: Dictionary = _plants.get(str(port), {})
	if plant.is_empty() or not _in_port(sim, port):
		return 0
	var funds := int(sim.supply_network.available_cash(port)) - RESERVE
	return maxi(0, mini(int(plant.earned) - int(plant.paid), mini(funds, MAX_CREDITS - int(sim.credits))))


func status(sim: RefCounted) -> Dictionary:
	var ports := _ports(sim)
	var port := _current(sim, ports)
	var view := {"title":"Предприятия и торговля", "text":"Посетите один из портов DOS. Первая смена открывает региональные счета.",
		"hint":"Средства вкладываются в порту. Смена длится 5 минут игрового времени.", "actions":[], "lines":[]}
	if port < 0:
		return view
	var system := Catalog.system_of_site(port)
	var board: Dictionary = _councils.get(str(system), {})
	var plant: Dictionary = _plants.get(str(port), {})
	var level := tier(port)
	var docked := _in_port(sim, port)
	var reason := _eligible(sim, port, true) if docked else "Для сделки войдите в этот порт."
	var due := _due(sim, port)
	var unpaid := int(plant.get("earned", 0)) - int(plant.get("paid", 0))
	var owner := Catalog.DosPolicy.label(0x84b7 + _affiliation(system))
	var result := "Совет ждёт данных за 6 смен."
	if not board.is_empty():
		result = "Запасы достаточны." if board.focus.is_empty() else "Приоритет · %s. Нужно ещё %d т." % [Economy.good_name(board.focus), board.need]
	view.title = "%s · %s" % [Catalog.site(port).name, Catalog.system(system).name]
	view.text = "%s · %s\nМодернизация %d/2 · дополнительно %d т · к выплате %d кр." % [owner, result, level, plant.get("extra", 0), unpaid]
	view.lines.append("Касса %d кр. · экспорт по плану %d т · найм охраны ×%d" % [sim.supply_network.available_cash(port), board.get("exports", 0), board.get("guards", 0)])
	if board.get("port", -1) >= 0:
		view.lines.append("Последнее решение о расширении · " + str(Catalog.site(board.port).name))
	var region: Dictionary = sim.supply_network._region(port)
	if not region.is_empty() and region.rounds > 0:
		view.lines.append("Последняя смена · " + str(region.ports[str(port)].production))
	if plant.get("share", 0) > 0:
		reason = "Начислено %d кр. · получено %d кр." % [plant.earned, plant.paid]
		if not docked:
			reason = "За выплатой вернитесь в этот порт. " + reason
		if unpaid > 0 and due == 0 and docked:
			reason = "В кассе останется резерв 1 000 кр. Проверьте и свой лимит счёта."
	view.hint = reason if not reason.is_empty() else "На линию уйдёт машин ×%d и сплавов ×%d со склада. Доход 2 кр. за дополнительную тонну без гарантии окупаемости." % [level+1, 2*(level+1)]
	if plant.get("share", 0) > 0:
		view.actions.append({"id":"collect_trade", "name":"Получить %d" % due, "enabled":due > 0})
	elif level < MAX_TIER:
		view.actions.append({"id":"invest", "name":"Вложить %d" % PRICE, "enabled":reason.is_empty()})
	if docked:
		var next := partner(sim)
		if next >= 0:
			view.lines.append("Открыть рынок %s · координаты и торги, без гарантии рейса" % Catalog.system(next).name)
			view.actions.append({"id":"trade_open", "name":"Рынок · %d кр." % LINK, "enabled":sim.credits >= LINK})
	if ports.size() > 1:
		view.actions.append({"id":"trade_cycle", "name":"Далее", "enabled":true})
		if _watch >= 0:
			view.actions.append({"id":"trade_home", "name":"К себе", "enabled":true})
	return view


func act(sim: RefCounted, action: String) -> bool:
	var ports := _ports(sim)
	var port := _current(sim, ports)
	if port < 0:
		return false
	if action == "trade_cycle" and ports.size() > 1:
		_watch = ports[(ports.find(port) + 1) % ports.size()]
		return true
	if action == "trade_home" and _watch >= 0:
		_watch = -1
		return true
	if not _in_port(sim, port):
		return false
	if action == "trade_open":
		return _open(sim)
	if action == "invest" and _eligible(sim, port, true).is_empty():
		sim.supply_network.activate(sim.system_id)
		var region: Dictionary = sim.supply_network._region(port)
		if region.is_empty() or not _build(sim, port, region, true):
			return false
		sim._announce("operation_progress", "Линия построена. Вложение %d кр." % PRICE)
		return true
	if action == "collect_trade":
		var amount := _due(sim, port)
		if amount <= 0:
			return false
		var region: Dictionary = sim.supply_network._region(port)
		region.ports[str(port)].cash -= amount
		region.external -= amount
		_plants[str(port)].paid += amount
		sim.credits += amount
		sim._announce("operation_paid", "Доход предприятия · %d кр." % amount)
		return true
	return false


func snapshot() -> Dictionary:
	if _plants.is_empty() and _councils.is_empty():
		return {}
	return {"plants": _plants.duplicate(true), "councils": _councils.duplicate(true)}


func restore(raw: Variant, epoch: float, network: RefCounted) -> bool:
	if not raw is Dictionary or not is_finite(epoch) or epoch < 0.0:
		return false
	if not raw.is_empty() and (raw.size() != 2 or not raw.get("plants") is Dictionary or not raw.get("councils") is Dictionary):
		return false
	var plants := {}
	var councils := {}
	var records: Dictionary = raw.get("plants", {})
	var policy: Dictionary = raw.get("councils", {})
	for key: String in network._systems:
		var region: Dictionary = network._systems[key]
		var rounds: int = region.rounds
		if policy.has(key):
			var saved: Variant = policy[key]
			if rounds < CONFERENCE or not saved is Dictionary or saved.size() != 5 or not saved.get("focus") is String:
				return false
			var board := {"focus":saved.focus}
			if not Network._numbers(saved, board, ["need", "guards", "exports"]):
				return false
			if not _valid_index(saved.get("port"), -1, Catalog.SITE_ID_LIMIT - 1):
				return false
			board["port"] = int(saved.port)
			if board.port != -1 and not region.ports.has(str(board.port)):
				return false
			if (board.focus != "" and board.focus not in Economy.LOCAL_GOODS) or (board.focus == "") != (board.need == 0):
				return false
			if board.need > region.ports.size() * Economy.MAX_STOCK or board.guards > rounds / CONFERENCE or board.exports > rounds * 8 * region.ports.size():
				return false
			councils[key] = board
		var decisions := {}
		var newest := -1
		var last_round := 0
		for port: String in region.ports:
			var firm: Dictionary = region.ports[port]
			var total: int = firm.made + firm.mined
			if not records.has(port):
				if total > rounds * MAX_BATCH:
					return false
				continue
			var item: Variant = records[port]
			if not item is Dictionary or item.size() != 5 or not item.get("upgrades") is Array or item.upgrades.size() not in [1,2]:
				return false
			var plant := {"upgrades":[]}
			if not Network._numbers(item, plant, ["extra", "share", "earned", "paid"]):
				return false
			if plant.share > item.upgrades.size() or plant.earned % DIVIDEND != 0 or plant.earned > plant.extra * DIVIDEND or plant.paid > plant.earned:
				return false
			if (plant.share == 0 and plant.earned > 0) or (plant.share == 1 and plant.earned != plant.extra * DIVIDEND):
				return false
			var prev := 0
			for at in item.upgrades:
				if not _valid_index(at, prev, rounds):
					return false
				if plant.upgrades.size() + 1 != plant.share:
					if at < CONFERENCE or int(at) % CONFERENCE != 0 or int(at) == prev or decisions.has(int(at)):
						return false
					decisions[int(at)] = true
					if int(at) > last_round:
						last_round = int(at)
						newest = int(port)
				plant.upgrades.append(int(at))
				prev = int(at)
			# A personal investment starts after the current shift. A council
			# builds before production and can use the line immediately.
			var first := int(plant.upgrades[0]) + int(plant.share == 1)
			var second := rounds + 1
			if plant.upgrades.size() == 2:
				second = int(plant.upgrades[1]) + int(plant.share == 2)
			var partial := floori((second - 1) / 2.0) - floori((first - 1) / 2.0)
			var full := rounds + 1 - second
			if plant.extra > total or total - plant.extra > rounds * MAX_BATCH or plant.extra > (partial + full) * MAX_BATCH:
				return false
			if plant.share == 2 and (plant.earned > full * MAX_BATCH * DIVIDEND or plant.extra - plant.earned / DIVIDEND > partial * MAX_BATCH):
				return false
			plants[port] = plant
		if newest != councils.get(key, {}).get("port", -1):
			return false
	if plants.size() != records.size() or councils.size() != policy.size():
		return false
	_plants = plants
	_councils = councils
	_watch = -1
	return true


static func _valid_index(value: Variant, low: int, high: int) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and float(value) == floorf(value) and value >= low and value <= high
