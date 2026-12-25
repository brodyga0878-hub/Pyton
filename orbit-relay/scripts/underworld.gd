extends RefCounted
## Six pirate outposts share the actual port fence inventory. Local encounters
## debit a raider's hold on departure. The buyer pays only when a lot lands.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ports := preload("res://scripts/pirate_ports.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Network := preload("res://scripts/supply_network.gd")
const SHIFT := Economy.SUPPLY_INTERVAL
const MAX_LOAD := 4
const EMBARGO := 2
const MAX_HEAT := 12
const FIELDS := ["arrivals", "sold", "seized", "revenue", "cut", "heat", "closed", "tip", "raids"]
const LOT := ["port", "target", "quantity", "start", "due"]
static var SYSTEMS := Ports.PORTS.keys()
var bases := {}
var inbound := {}
var routes := {}
var job := {}
var last_shift := -1
var _selected := -1
var _nearest := {}


func _base(port: int) -> Dictionary:
	var key := str(port)
	if not bases.has(key):
		bases[key] = {"arrivals":0, "sold":0, "seized":0, "revenue":0, "cut":0,
			"heat":0, "closed":0, "tip":0, "raids":0}
	return bases[key]


func _haven(system: int, legacy: bool) -> int:
	if not _nearest.has(system):
		var best := INF
		var goal := -1
		for candidate: int in SYSTEMS:
			var distance := Catalog.jump_distance(system, candidate, legacy)
			if distance < best:
				best = distance
				goal = Ports.port_for(candidate)
		_nearest[system] = goal
	return _nearest[system]


func record_loot(sim: RefCounted, system: int, good: String, amount: int, epoch: float) -> int:
	if amount <= 0 or good not in Economy.ALL_GOODS or not Catalog.has_dos_system(system):
		return 0
	var port := _haven(system, sim.legacy_galaxy())
	var distance := Catalog.jump_distance(system, Catalog.system_of_site(port), sim.legacy_galaxy())
	var due := floori(epoch / SHIFT) + clampi(ceili(distance / 8.0), 1, 6)
	var key := "%s/%s/%s" % [port, good, due]
	if not inbound.has(key):
		inbound[key] = {"port":port, "good":good, "due":due, "quantity":0}
	inbound[key].quantity += amount
	return amount


func closed(port: int) -> bool:
	return int(bases.get(str(port), {}).get("closed", 0)) > 0


func tonnes() -> int:
	return int(job.get("quantity", 0))


static func _count(stock: Dictionary) -> int:
	var total := 0
	for n: int in stock.values():
		total += n
	return total


static func _lot_price(lot: Dictionary) -> int:
	return maxi(2, Economy.price(lot.target, lot.good, "sell")) * int(lot.quantity)


func _offer(sim: RefCounted, port: int, tick: int) -> Dictionary:
	# Prefer a nearby, short-stocked customer. Never sell cargo to another
	# fence or create an invoice for an unvisited station.
	var stock: Dictionary = sim.piracy.loot.get(str(port), {})
	if stock.is_empty() or closed(port):
		return {}
	var origin := Catalog.system_of_site(port)
	var chosen := {}
	var best := -INF
	var keys: Array = sim.supply_network._systems.keys()
	keys.sort()
	for key: String in keys:
		var region: Dictionary = sim.supply_network._systems[key]
		if int(key) == origin or not sim.system_known(int(key)):
			continue
		var distance := Catalog.jump_distance(origin, int(key), sim.legacy_galaxy())
		if distance > 36.0:
			continue
		for id: String in region.ports:
			var target := int(id)
			if Ports.is_haven(target) or not sim.station_operational(target):
				continue
			var money := int(region.ports[id].cash)
			for good: String in Network.GOODS:
				var available := int(stock.get(good, 0))
				if available < 1:
					continue
				var held := int(sim.market.stock(target, good))
				var demand := int(Network.NORMAL[good]) - held
				if demand <= 0:
					continue
				var unit := maxi(2, Economy.price(target, good, "sell"))
				var quantity := mini(mini(available, MAX_LOAD), mini(demand, floori(float(money) / unit)))
				var score := quantity * unit + demand - distance
				if quantity < 1 or score <= best:
					continue
				best = score
				chosen = {"port":port, "target":target, "good":good, "quantity":quantity,
					"start":tick, "due":tick + clampi(ceili(distance / 5.0), 1, 8)}
	return chosen


func _sell(sim: RefCounted, lot: Dictionary, courier: bool) -> bool:
	var port := int(lot.port)
	var target := int(lot.target)
	var price := _lot_price(lot)
	var cut := floori(price * (0.65 if courier else 0.4))
	if (courier and sim.credits > 1000000000 - cut) or not sim.station_operational(target) \
			or sim.supply_network.available_cash(target) < price \
			or sim.market.stock(target, lot.good) + int(lot.quantity) > Economy.MAX_STOCK:
		return false
	if not sim.market.change_stock(target, lot.good, lot.quantity):
		return false
	sim.supply_network.pilot_payment(target, lot.good, -price, lot.quantity)
	var row := _base(port)
	row.sold += lot.quantity
	row.revenue += price
	row.cut += cut
	row.heat = mini(MAX_HEAT, row.heat + 2)
	var key := str(port)
	sim.piracy.cash[key] = int(sim.piracy.cash.get(key, sim.piracy.FLOAT_CASH)) + price - cut
	if courier:
		sim.credits += cut
		sim._announce("pirate_trade", "За доставку краденого начислено %d кр." % cut)
	sim.piracy._note("Сбыт · %s → %s · %s ×%d · %d кр." % [Catalog.site(port).name,
		Catalog.site(target).name, Economy.good_name(lot.good), lot.quantity, price])
	return true


func enforce(sim: RefCounted, system: int) -> int:
	var port := Ports.port_for(system)
	if port < 0 or closed(port):
		return 0
	var key := str(port)
	var row := _base(port)
	var units := 0
	if routes.has(key):
		units += int(routes[key].quantity)
		routes.erase(key)
	var stock: Dictionary = sim.piracy.loot.get(key, {})
	# An active flight may have delivered the last batch. Close the fence
	# even in that case, without seizing an unrelated pilot's manifest.
	var goods := stock.keys()
	goods.sort()
	for good: String in goods:
		var take := mini(int(stock[good]), 12 - units)
		if take <= 0:
			break
		sim.piracy._store(port, good, -take)
		units += take
	row.heat = 0
	row.tip = 0
	row.seized += units
	row.raids += 1
	row.closed = EMBARGO
	sim.piracy.guards[str(system)] = 3
	sim.piracy._note("Полицейский рейд · %s · изъято %d т. Скупщик закрыт на две смены." % [Catalog.site(port).name, units])
	return units


func advance(sim: RefCounted, tick: int) -> void:
	if tick <= last_shift or (inbound.is_empty() and bases.is_empty() and sim.piracy.loot.is_empty()):
		return
	last_shift = tick
	var first_delivery := {}
	for id: String in inbound.keys():
		var cargo: Dictionary = inbound[id]
		if tick < cargo.due:
			continue
		if not sim.piracy.loot.has(str(cargo.port)):
			first_delivery[str(cargo.port)] = true
		sim.piracy._store(cargo.port, cargo.good, cargo.quantity)
		var receiver := _base(cargo.port)
		receiver.arrivals += cargo.quantity
		receiver.heat = mini(MAX_HEAT, receiver.heat + 1)
		inbound.erase(id)
	for system: int in SYSTEMS:
		var port := Ports.port_for(system)
		var key := str(port)
		if not bases.has(key) and not sim.piracy.loot.has(key):
			continue
		var row := _base(port)
		if row.closed > 0:
			row.closed -= 1
			continue
		var guarded: bool = sim.piracy.guards.has(str(system))
		if row.tip > 0 or row.heat >= MAX_HEAT or (guarded and row.heat >= 4):
			enforce(sim, system)
			continue
		if routes.has(key):
			var lot: Dictionary = routes[key]
			if lot.due <= tick:
				if not _sell(sim, lot, false):
					sim.piracy._store(port, lot.good, lot.quantity)
				routes.erase(key)
			continue
		# Give a docked courier a shift to take a newly stocked shipment.
		if first_delivery.has(key):
			continue
		var next := _offer(sim, port, tick)
		if not next.is_empty():
			sim.piracy._store(port, next.good, -int(next.quantity))
			routes[key] = next
		elif row.heat > 0 and not sim.piracy.loot.has(key):
			row.heat -= 1


func lose_cargo(sim: RefCounted) -> void:
	job = {}
	sim.mining.contraband_tonnes = 0


func inspect(sim: RefCounted) -> void:
	if Ports.is_haven(sim.docked):
		_selected = sim.docked
	if job.is_empty() or sim.docked != job.target or sim.law_authority() < 0:
		return
	# The same manifest is inspected the same way after a reload.
	var row := _base(job.port)
	if row.closed == 0 and row.heat < 8 and posmod(int(job.start) + int(job.port) + int(job.target), 4) != 0:
		return
	row.seized += job.quantity
	sim._law.record(sim.law_authority(), "smuggling", sim.orbit_time)
	sim.career.note_customs_violation(sim.law_authority())
	lose_cargo(sim)
	sim._announce("pirate_trade", "Досмотр · краденый груз конфискован. Выписан штраф за контрабанду.")


func _current(sim: RefCounted) -> int:
	if _selected >= 0:
		return _selected
	if not job.is_empty():
		return int(job.port)
	if Ports.port_for(sim.system_id) >= 0:
		return Ports.port_for(sim.system_id)
	return _haven(sim.system_id, sim.legacy_galaxy())


static func _button(id: String, title: String, enabled := true) -> Dictionary:
	return {"id":id, "name":title, "enabled":enabled}


func status(sim: RefCounted) -> Dictionary:
	var port := _current(sim)
	var system := Catalog.system_of_site(port)
	var key := str(port)
	var row: Dictionary = bases.get(key, {})
	var stock: Dictionary = sim.piracy.loot.get(key, {})
	var goods := _count(stock)
	var cargo: Dictionary = routes.get(key, {})
	var eta := ""
	var tick := floori(sim.orbit_time / SHIFT)
	var incoming := 0
	for crate: Dictionary in inbound.values():
		if crate.port == port:
			incoming += int(crate.quantity)
	if not cargo.is_empty():
		eta = "В пути · %s ×%d → %s · смен %d" % [Economy.good_name(cargo.good), cargo.quantity, Catalog.site(cargo.target).name, cargo.due - tick]
	elif not stock.is_empty():
		var inventory := PackedStringArray()
		for good: String in Economy.ALL_GOODS:
			if stock.has(good):
				inventory.append("%s ×%d" % [Economy.good_name(good), stock[good]])
		eta = "На складе · " + "   /   ".join(inventory)
	else:
		eta = "Склад пуст. Новые партии поступают после удачных налётов."
	var at_base: bool = sim.docked == port and sim.station_services_available()
	var title := "%s · %s" % [Catalog.system(system).name, Catalog.site(port).name]
	var hint := "Скупщик принимает товары в порту. Откройте «Биржа → Рейсы → Риски». Здесь можно взять заказ на доставку."
	var actions := [_button("next_base", "База %d/6  ›" % (SYSTEMS.find(system) + 1)),
		_button("plot_base", "К базе", not at_base)]
	if closed(port):
		hint = "Полицейская блокада. Скупщик закрыт, осталось смен · %d." % row.closed
	if not job.is_empty():
		eta = "Ваш груз · %s ×%d → %s / %s" % [Economy.good_name(job.good), tonnes(), Catalog.site(job.target).name, Catalog.system(Catalog.system_of_site(job.target)).name]
		hint = "На досмотре возможны конфискация и штраф. Доля курьера · %d кр." % floori(0.65 * _lot_price(job))
		actions.append(_button("plot_job", "К покупателю", sim.docked != job.target))
		actions.append(_button("deliver_job", "Сдать груз", sim.docked == job.target and sim.station_services_available()))
		actions.append(_button("return_job", "Вернуть", sim.docked == job.port and sim.station_services_available()))
	elif at_base and not closed(port):
		var offer := _offer(sim, port, tick)
		if offer.is_empty():
			hint = "Для заказа нужны добыча и покупатель в другой подключённой системе в пределах 36 св. лет."
		else:
			hint = "%s ×%d → %s · доля %d кр. Возможны штраф и конфискация." % [Economy.good_name(offer.good), offer.quantity,
				Catalog.site(offer.target).name, floori(0.65 * _lot_price(offer))]
			if sim.mining.free_capacity() < offer.quantity:
				hint += " Освободите ещё %d т в трюме." % (offer.quantity - sim.mining.free_capacity())
			actions.append(_button("take_job", "Взять груз", sim.mining.phase == 0 and sim.mining.free_capacity() >= offer.quantity))
	return {"title":title, "text":eta, "hint":hint, "actions":actions,
		"lines":["Склад · %d т    Везут на базу · %d т    Продано · %d т" % [goods, incoming, row.get("sold", 0)],
			"Касса · %d кр.    Выручка · %d кр.    Изъято · %d т" % [sim.piracy.cash.get(key, sim.piracy.FLOAT_CASH), row.get("revenue",0), row.get("seized",0)]]}


func police_status(sim: RefCounted) -> Dictionary:
	var port := _current(sim)
	var key := str(port)
	var system := Catalog.system_of_site(port)
	var row: Dictionary = bases.get(key, {})
	var law: Dictionary = sim.law_status()
	var pending := int(row.get("tip", 0)) == 1
	var can_report: bool = sim.station_services_available() and not Ports.is_haven(sim.docked) and not law.detained \
		and law.wanted == 0 and sim.law_authority() >= 0 and not pending and not closed(port) and (sim.piracy.loot.has(key) or routes.has(key))
	var message := "Передайте наводку в законном порту. Полиция задержит партию и закроет скупщика на две смены."
	if closed(port):
		message = "До конца блокады осталось смен · %d. Стыковка и выход из порта разрешены." % row.closed
	elif pending:
		message = "Наводка принята. Дозор прибудет к следующей смене."
	elif not sim.piracy.loot.has(key) and not routes.has(key):
		message = "Нет сведений о грузе. Выберите другую базу или дождитесь налёта."
	return {"title": "Дозор · %s" % Catalog.system(system).name, "text":message,
		"hint":"Ваш розыск · %d   Задолженность · %d кр.   %s" % [law.wanted, law.debt, law.name],
		"lines":["%s · подозрение %d/%d" % [Catalog.site(port).name, row.get("heat", 0), MAX_HEAT],
		"Рейдов · %d    Изъято · %d т    Смен охраны · %d" % [row.get("raids",0), row.get("seized",0), sim.piracy.guards.get(str(system),0)]],
		"actions":[_button("next_base","Другая база"), _button("report_base","Наводка",can_report), _button("police","Связь",sim.jump_seconds_left <= 0)]}


func act(sim: RefCounted, action: String) -> bool:
	var port := _current(sim)
	if action == "next_base":
		var index := (SYSTEMS.find(Catalog.system_of_site(port)) + 1) % SYSTEMS.size()
		_selected = Ports.port_for(SYSTEMS[index])
		return true
	if sim.jump_seconds_left > 0.0 or sim._escape.active:
		return false
	if action in ["plot_base", "plot_job"]:
		if action == "plot_job" and job.is_empty():
			return false
		var goal := port if action == "plot_base" else int(job.target)
		var system := Catalog.system_of_site(goal)
		sim.cartography.mark_discovered(system, sim.orbit_time)
		return sim.select_target(goal) if system == sim.system_id else sim._turner._follow(sim, goal)
	if action == "police":
		return true
	if not sim.station_services_available():
		return false
	if action == "report_base" and police_status(sim).actions[1].enabled:
		_base(port).tip = 1
		sim._announce("operation_progress", "Наводка передана в дозор.")
		return true
	if sim.mining.phase != 0:
		return false
	if action == "take_job" and port == sim.docked and job.is_empty():
		var offer := _offer(sim, port, floori(sim.orbit_time / SHIFT))
		if offer.is_empty() or sim.mining.free_capacity() < offer.quantity:
			return false
		job = offer
		_base(port)
		sim.piracy._store(port, job.good, -tonnes())
		sim.mining.contraband_tonnes = tonnes()
		sim._announce("pirate_trade", "Партия опечатана. В пункте назначения возможен досмотр.")
		return true
	if not job.is_empty():
		if action == "deliver_job" and sim.docked == job.target and _sell(sim, job, true):
			lose_cargo(sim)
			return true
		if action == "return_job" and sim.docked == job.port:
			sim.piracy._store(job.port, job.good, tonnes())
			lose_cargo(sim)
			sim._announce("pirate_trade", "Партия возвращена без оплаты.")
			return true
	return false


func snapshot() -> Dictionary:
	if bases.is_empty() and inbound.is_empty() and routes.is_empty() and job.is_empty() and last_shift == -1:
		return {}
	return {"bases":bases, "inbound":inbound, "routes":routes, "job":job, "last_shift":last_shift}.duplicate(true)


func _decode(raw: Variant, tick: int, network: RefCounted, legacy: bool) -> Dictionary:
	var item := {}
	if not raw is Dictionary or raw.size() != LOT.size() + 1 or raw.get("good") not in Network.GOODS or not Network._numbers(raw, item, LOT):
		return {}
	if not Ports.is_haven(item.port) or item.quantity < 1 or item.quantity > MAX_LOAD or item.start > tick \
			or item.due <= item.start or item.due > item.start + 8 or not Catalog.is_dos_site(item.target) or not Catalog.is_port(item.target) \
			or Ports.is_haven(item.target) or Catalog.system_of_site(item.target) == Catalog.system_of_site(item.port) or network._region(item.target).is_empty():
		return {}
	var distance := Catalog.jump_distance(Catalog.system_of_site(item.port), Catalog.system_of_site(item.target), legacy)
	if distance > 36.0 or item.due != item.start + clampi(ceili(distance / 5.0), 1, 8):
		return {}
	item["good"] = raw.good
	return item


func restore(raw: Variant, epoch: float, network: RefCounted, legacy := false) -> bool:
	if not raw is Dictionary or raw.size() != 5 or not raw.get("job") is Dictionary:
		return false
	var tick := floori(epoch / SHIFT)
	var n: Variant = raw.get("last_shift")
	if typeof(n) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(n) or n < -1 or n > tick or floorf(n) != n:
		return false
	last_shift = int(n)
	for name in ["bases","routes","inbound"]:
		if not raw.get(name) is Dictionary or raw[name].size() > (SYSTEMS.size() * 6 * Economy.ALL_GOODS.size() if name == "inbound" else SYSTEMS.size()):
			return false
	for key: Variant in raw.bases:
		if not key is String or not key.is_valid_int() or not Ports.is_haven(int(key)) or str(int(key)) != key:
			return false
		var data: Variant = raw.bases[key]
		var row := {}
		if not data is Dictionary or data.size() != FIELDS.size() or not Network._numbers(data, row, FIELDS):
			return false
		if row.tip > 1 or row.closed > EMBARGO or row.heat > MAX_HEAT or row.cut > row.revenue or (row.closed > 0 and (row.tip > 0 or row.raids == 0)):
			return false
		bases[key] = row
	for key: Variant in raw.inbound:
		var item := {}
		var cargo: Variant = raw.inbound[key]
		if not cargo is Dictionary or cargo.size() != 4 or cargo.get("good") not in Economy.ALL_GOODS or not Network._numbers(cargo, item, ["port","due","quantity"]):
			return false
		if not Ports.is_haven(item.port) or item.due <= tick or item.due > tick + 6 or item.quantity < 1 or key != "%s/%s/%s" % [item.port, cargo.good, item.due]:
			return false
		item["good"] = cargo.good
		inbound[key] = item
	for key: Variant in raw.routes:
		var lot := _decode(raw.routes[key], tick, network, legacy)
		if lot.is_empty() or lot.start > last_shift or not bases.has(key) or str(lot.port) != key or closed(lot.port) or lot.due <= tick:
			return false
		routes[key] = lot
	if not raw.job.is_empty():
		job = _decode(raw.job, tick, network, legacy)
		if job.is_empty() or not bases.has(str(job.port)):
			return false
	return true
