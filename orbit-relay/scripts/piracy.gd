extends RefCounted
## Interstellar freight, raids and port fences. Local firms keep separate books.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Network := preload("res://scripts/supply_network.gd")
const Plan := preload("res://scripts/interstellar_plan.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Identity := preload("res://scripts/dos_identity.gd")
const VETERAN := 3
const EMPTY_CREW := {"generation":0, "deliveries":0, "robbed":0, "tonnes":0}
const Cartels := preload("res://scripts/pirate_cartels.gd")
const CAPACITY := 24
const CAPITAL := 12000
const GUARD_PRICE := 150
const GUARD_TERM := 12
const REFIT := 5
const HISTORY := 12
const FLOAT_CASH := 6000

var cartels := Cartels.new()
var routes := []
var replacements := {}
var capital := CAPITAL
var escrow := 0
var total := 0
var lost := 0
var robbed := 0
var loot := {}
var cash := {}
var guards := {}
var truce := {}
var boarded := {}
var history := []
var warning := {}
var _busy := {}
var _captains := {}
var _names := {}
# Unattributed results from older saves, plus the service of fallen crews.
# Ship numbers are reusable. Experience belongs only to a living skipper.
var _archive := {"deliveries":0, "robbed":0, "lost":0}


func captain(ship: int) -> Dictionary:
	if ship < 1 or ship > CAPACITY:
		return {}
	var rec: Dictionary = _captains.get(str(ship), EMPTY_CREW)
	if not _names.has(ship):
		var seed_value := hash(["hauler", ship, int(rec.generation)])
		var name := Identity.pilot(seed_value)
		# Some raw DOS strings still have internal formatting markers.
		for retry in range(8):
			if not name.is_empty() and not name.contains("<") and not name.contains(">"):
				break
			name = Identity.pilot(hash([seed_value, retry]))
		_names[ship] = {"name":name, "registration":Identity.registration(seed_value)}
	var person: Dictionary = _names[ship]
	return {"name":person.name, "registration":person.registration, "deliveries":rec.deliveries,
		"robbed":rec.robbed, "tonnes":rec.tonnes, "veteran":rec.deliveries >= VETERAN}


func _settle_crew(lot: Dictionary, result: String) -> String:
	var key := str(lot.ship)
	var outgoing := str(captain(lot.ship).name)
	var rec: Dictionary = _captains.get(key, EMPTY_CREW.duplicate())
	match result:
		"safe":
			rec.deliveries += 1
			rec.tonnes += lot.quantity
		"robbed":
			rec.robbed += 1
		"lost":
			_archive.deliveries += rec.deliveries
			_archive.robbed += rec.robbed
			rec = {"generation":rec.generation + 1, "deliveries":0, "robbed":0, "tonnes":0}
			_names.erase(lot.ship)
	_captains[key] = rec
	return outgoing


func _note(line: String) -> void:
	history.push_front(line)
	if history.size() > HISTORY:
		history.pop_back()


func _store(port: int, good: String, units: int) -> void:
	var key := str(port)
	if not loot.has(key):
		loot[key] = {}
	var stock: Dictionary = loot[key]
	stock[good] = int(stock.get(good, 0)) + units
	if stock[good] == 0:
		stock.erase(good)
		if stock.is_empty():
			loot.erase(key)


func store_treaty_loot(system: int, good: String, amount: int) -> void:
	var port := Havens.port_for(system)
	if port >= 0 and good in Economy.ALL_GOODS and amount > 0:
		_store(port, good, amount)
		_note("Караван улья · %s · %s ×%d" % [Catalog.site(port).name, Economy.good_name(good), amount])


func _prize(sim: RefCounted) -> String:
	var port := Havens.port_for(sim.system_id)
	var highest := 0
	var selected := ""
	for good: String in Economy.ALL_GOODS:
		if sim.mining.cargo_amount(good) > 0:
			var price := Economy.price(port, good, "sell")
			if price > highest:
				highest = price
				selected = good
	return selected


func hail(sim: RefCounted) -> void:
	var cycle: int = sim.ambient._engaged_cycle
	if Havens.port_for(sim.system_id) < 0:
		return
	var good := _prize(sim)
	warning = {}
	if not good.is_empty():
		warning = {"system": sim.system_id, "cycle": cycle, "good": good,
			"quantity": mini(3, sim.mining.cargo_amount(good)), "until": sim.ambient._next_attack}


func demand(sim: RefCounted) -> Dictionary:
	if warning.is_empty() or warning.system != sim.system_id or sim.orbit_time >= warning.until \
			or sim.ambient._engaged_system != warning.system or sim.ambient._engaged_cycle != warning.cycle \
			or sim.mining.cargo_amount(warning.good) < warning.quantity:
		return {}
	var contact: Dictionary = sim.ambient.status(sim)
	if not contact.danger or not contact.get("pirate", false) or contact.cycle != warning.cycle:
		return {}
	return {"id": contact.id, "good": warning.good, "quantity": warning.quantity, "seconds": warning.until - sim.orbit_time}


func surrender(sim: RefCounted, id: String) -> Dictionary:
	var offer := demand(sim)
	if offer.is_empty() or id != offer.id or not sim.mining.remove_cargo(offer.good, offer.quantity):
		return {}
	var port := Havens.port_for(sim.system_id)
	_store(port, offer.good, offer.quantity)
	truce[str(sim.system_id)] = warning.cycle
	warning = {}
	sim.ambient.interrupt()
	var line := "Пират забрал %s ×%d. Путь свободен до смены патруля." % [Economy.good_name(offer.good), offer.quantity]
	_note("%s · %s" % [Catalog.site(port).name, line])
	return {"ok": true, "event": "pirate_paid", "message": line, "credits": 0}


func breach(sim: RefCounted) -> String:
	# A surviving freighter can be robbed once per encounter. A fatal hit
	# destroys everything still aboard before this code can run.
	var port := Havens.port_for(sim.system_id)
	var cycle: int = sim.ambient._engaged_cycle
	var key := str(sim.system_id)
	if port < 0 or cycle < 0 or sim.ambient._engaged_system != sim.system_id or boarded.get(key, -1) == cycle:
		return ""
	var good := _prize(sim)
	if good.is_empty() or not sim.mining.remove_cargo(good, 1):
		return ""
	_store(port, good, 1)
	boarded[key] = cycle
	warning = {}
	var line := "Пират похитил %s ×1." % Economy.good_name(good)
	_note("%s · %s" % [Catalog.site(port).name, line])
	return " " + line


func risk(system: int) -> int:
	if guards.has(str(system)):
		return 4
	return cartels.risk(system)


func victory(system: int) -> void:
	if Havens.port_for(system) >= 0:
		guards[str(system)] = 3
		_note("%s · Пират разбит. Риск снижен на 3 смены." % Catalog.system(system).name)


func account_for(entry: Dictionary) -> void:
	var lot: Dictionary = _busy.get(entry.port, {})
	if not lot.is_empty() and lot.destination == entry.port:
		entry.incoming[lot.good] += lot.quantity
	entry["pirate_risk"] = risk(Catalog.system_of_site(entry.port))


func busy(port: int) -> bool:
	return _busy.has(port)


func _book(order: Dictionary) -> void:
	routes.append(order)
	_busy[order.source] = order
	_busy[order.destination] = order


func dispatch(sim: RefCounted, systems: Dictionary, offers: Array[Dictionary]) -> void:
	var spare := CAPACITY - routes.size() - replacements.size()
	if spare <= 0 or offers.size() < 2:
		return
	var booked := {}
	for lot: Dictionary in routes:
		booked[lot.ship] = true
	var ship := 1
	for order: Dictionary in Plan.choose(offers, sim.legacy_galaxy(), spare, capital):
		var origin: Dictionary = systems[str(Catalog.system_of_site(order.source))]
		var dest: Dictionary = systems[str(Catalog.system_of_site(order.destination))]
		var seller: Dictionary = origin.ports[str(order.source)]
		var buyer: Dictionary = dest.ports[str(order.destination)]
		var debit := int(order.purchase) + int(order.cost)
		if buyer.cash < order.sale or capital < debit or busy(order.source) or busy(order.destination):
			continue
		if not sim.market.change_stock(order.source, order.good, -int(order.quantity)):
			continue
		while booked.has(ship) or replacements.has(str(ship)):
			ship += 1
		order["ship"] = ship
		ship += 1
		capital -= debit
		escrow += order.sale
		seller.cash += order.purchase
		origin.households += order.cost
		origin.external += debit
		buyer.cash -= order.sale
		dest.external -= order.sale
		_book(order)


func _raid(lot: Dictionary, epoch: float) -> String:
	var src := Catalog.system_of_site(lot.source)
	var dst := Catalog.system_of_site(lot.destination)
	var exposure := maxi(risk(src), risk(dst))
	if guards.has(str(src)) or guards.has(str(dst)):
		exposure = maxi(1, exposure / 4)
	# Stable on reload and independent of frame duration, iteration order
	# and the visual simulation's RNG. Exactly one roll on final approach.
	var ticket := "%d/%d/%s/%d" % [lot.source, lot.destination, lot.good, floori(epoch / Economy.SUPPLY_INTERVAL)]
	var roll := (ticket.sha256_text().left(6).hex_to_int() % 10000)
	var veteran: bool = _captains.get(str(lot.get("ship", 0)), EMPTY_CREW).deliveries >= VETERAN
	var effective := exposure * (0.75 if veteran else 1.0)
	if roll < effective * 6:
		return "lost"
	return "robbed" if roll < effective * 25 else "safe"


func _fence(lot: Dictionary, legacy: bool) -> int:
	var dst := Catalog.system_of_site(lot.destination)
	var src := Catalog.system_of_site(lot.source)
	for end: int in [dst, src]:
		if Havens.port_for(end) >= 0:
			return Havens.port_for(end)
	var nearest := -1
	var distance := INF
	for system: int in Havens.PORTS:
		var separation := Catalog.jump_distance(dst, system, legacy)
		if separation < distance:
			distance = separation
			nearest = Havens.port_for(system)
	return nearest


static func _label(lot: Dictionary) -> String:
	return "%s → %s · %s ×%d" % [Catalog.system(Catalog.system_of_site(lot.source)).name,
		Catalog.system(Catalog.system_of_site(lot.destination)).name, Economy.good_name(lot.good), lot.quantity]


static func _count_down(timers: Dictionary) -> void:
	for key: String in timers.keys():
		timers[key] -= 1
		if timers[key] == 0:
			timers.erase(key)


func before_shift(sim: RefCounted, epoch: float, systems: Dictionary) -> void:
	_count_down(replacements)
	var pending := routes
	routes = []
	_busy.clear()
	for lot: Dictionary in pending:
		var outcome := "safe"
		if lot.turns == 1:
			outcome = _raid(lot, epoch)
		lot.turns = maxi(0, int(lot.turns) - 1)
		if lot.turns > 0 or (outcome == "safe" and (sim.market.stock(lot.destination, lot.good) + lot.quantity > Economy.MAX_STOCK \
				or not sim.market.change_stock(lot.destination, lot.good, lot.quantity))):
			_book(lot)
			continue
		var dest: Dictionary = systems[str(Catalog.system_of_site(lot.destination))]
		# Freight is sold ex works. The consignee bears transit loss. Only
		# the margin is refundable, the seller and crew have already been paid.
		capital += int(lot.purchase) + int(lot.cost)
		escrow -= lot.sale
		dest.external += lot.profit
		var skipper := _settle_crew(lot, outcome)
		if outcome == "safe":
			dest.households += lot.profit
			total += 1
			_note("Доставлено · %s · %s" % [_label(lot), skipper])
		else:
			dest.ports[str(lot.destination)].cash += lot.profit
			if outcome == "lost":
				lost += 1
				replacements[str(lot.ship)] = REFIT
				_note("Погибли корабль и груз · %s · %s" % [_label(lot), skipper])
			else:
				robbed += 1
				var port := _fence(lot, sim.legacy_galaxy())
				_store(port, lot.good, lot.quantity)
				_note("Ограбление · %s · %s · Скупщик в %s" % [_label(lot), skipper, Catalog.site(port).name])
	_count_down(guards)


func status(sim: RefCounted) -> Dictionary:
	var port: int = sim.docked
	if not Catalog.is_dos_site(port) or not Catalog.is_port(port) or not sim.station_services_available():
		return {"available": false}
	var base := Havens.port_for(sim.system_id)
	var key := str(sim.system_id)
	var delay := 0
	for wait: int in replacements.values():
		if delay == 0 or wait < delay:
			delay = wait
	var trips := []
	for lot: Dictionary in routes:
		var eta := "Смен до прибытия · %d" % lot.turns if lot.turns > 0 else "склад полон"
		trips.append("%s · %s" % [_label(lot), eta])
	var rows := []
	if base == port and not sim.underworld.closed(port):
		var balance := int(cash.get(str(port), FLOAT_CASH))
		var stock: Dictionary = loot.get(str(port), {})
		for good: String in Economy.ALL_GOODS:
			var held: int = sim.mining.cargo_amount(good)
			var units := int(stock.get(good, 0))
			if units == 0 and held == 0:
				continue
			var reference := Economy.price(port, good, "sell")
			if reference <= 0:
				continue
			var buy := maxi(2, ceili(reference * 0.85))
			var sell := maxi(1, floori(reference * 0.55))
			rows.append({"good": good, "stock": units, "buy": buy, "sell": sell,
				"can_buy": units > 0 and sim.credits >= buy and sim.mining.free_capacity() > 0,
				"can_sell": held > 0 and balance >= sell and sim.credits + sell <= 1000000000})
	return {"available": true, "haven": port == base, "blockade": sim.underworld.closed(port), "base_name": Catalog.site(base).name if base >= 0 else "",
		"risk": risk(sim.system_id), "guards": guards.has(key), "guard_left": guards.get(key, 0),
		"price": GUARD_PRICE, "can_hire": base < 0 and not guards.has(key) and sim.credits >= GUARD_PRICE,
		"fleet": CAPACITY - replacements.size(), "capacity": CAPACITY, "delay": delay,
		"routes": trips, "loot": rows, "total": total, "lost": lost, "robbed": robbed, "history": history.duplicate()}


func action(sim: RefCounted, command: String, good: String) -> bool:
	var state := status(sim)
	if not state.available:
		return false
	if command == "hire" and state.can_hire and good.is_empty():
		sim.credits -= GUARD_PRICE
		guards[str(sim.system_id)] = GUARD_TERM
		sim._announce("pirate_guard", "Охрана грузовых рейсов на 12 смен · −%d кр." % GUARD_PRICE)
		return true
	for item: Dictionary in state.loot:
		if item.good != good:
			continue
		var change: int
		if command == "buy" and item.can_buy and sim.mining.insert_cargo(good, 1):
			change = -item.buy
			_store(sim.docked, good, -1)
		elif command == "sell" and item.can_sell and sim.mining.remove_cargo(good, 1):
			change = item.sell
			_store(sim.docked, good, 1)
		else:
			return false
		var key := str(sim.docked)
		cash[key] = int(cash.get(key, FLOAT_CASH)) - change
		sim.credits += change
		sim._announce("pirate_trade", "Скупщик · %s ×1 · %+d кр." % [Economy.good_name(good), change])
		return true
	return false


func snapshot() -> Dictionary:
	var state := {"routes": routes, "replacements": replacements, "capital": capital, "escrow": escrow, "total": total,
		"lost": lost, "robbed": robbed, "loot": loot, "cash": cash, "guards": guards,
		"truce": truce, "boarded": boarded, "warning": warning, "history": history}
	# Keep legacy saves byte-compatible until a named crew settles a flight.
	if not _captains.is_empty():
		state["captains"] = {"ships":_captains, "archive":_archive}
	return state.duplicate(true)


func _restore_captains(data: Dictionary, shifts: int) -> bool:
	if not data.has("captains"):
		_archive = {"deliveries":total, "robbed":robbed, "lost":lost}
		return true
	var saved: Variant = data.captains
	if not saved is Dictionary or saved.size() != 2 or not saved.get("ships") is Dictionary \
			or saved.ships.is_empty() or saved.ships.size() > CAPACITY or not saved.get("archive") is Dictionary \
			or saved.archive.size() != 3 or not Network._numbers(saved.archive, _archive, ["deliveries","robbed","lost"]):
		return false
	var completed := int(_archive.deliveries)
	var raids := int(_archive.robbed)
	var dead := int(_archive.lost)
	for key: Variant in saved.ships:
		if not key is String or not key.is_valid_int() or str(int(key)) != key or int(key) < 1 or int(key) > CAPACITY:
			return false
		var row := {}
		var raw: Variant = saved.ships[key]
		if not raw is Dictionary or raw.size() != EMPTY_CREW.size() or not Network._numbers(raw, row, EMPTY_CREW.keys()):
			return false
		var runs := int(row.deliveries) + int(row.robbed)
		var repair := int(replacements.get(key, 0))
		# A flight takes at least two shifts and the first departure is at
		# shift one. The final refit can still be in progress at save time.
		if row.tonnes < row.deliveries or row.tonnes > row.deliveries * Plan.MAX_LOT or runs + row.generation == 0 \
				or 1 + runs * 2 + row.generation * (REFIT + 2) - repair > shifts \
				or (repair > 0 and (runs != 0 or row.generation == 0)):
			return false
		_captains[key] = row
		completed += row.deliveries
		raids += row.robbed
		dead += row.generation
	var legacy_refits := 0
	for key: String in replacements:
		if not _captains.has(key):
			legacy_refits += 1
	return completed == total and raids == robbed and dead == lost and legacy_refits <= _archive.lost


# Only called on a fresh instance, before any part of the pilot is replaced.
func restore(raw: Variant, epoch: float, network: RefCounted, legacy: bool) -> bool:
	var mandatory := snapshot().keys()
	if not raw is Dictionary or not raw.has_all(mandatory) or raw.size() != mandatory.size() + int(raw.has("captains")):
		return false
	var nums := {}
	if not Network._numbers(raw, nums, ["capital", "escrow", "total", "lost", "robbed"]):
		return false
	capital = nums.capital
	escrow = nums.escrow
	total = nums.total
	lost = nums.lost
	robbed = nums.robbed
	var shifts := floori(epoch / Economy.SUPPLY_INTERVAL)
	if total + robbed + lost > shifts * CAPACITY or not raw.get("history") is Array or raw.history.size() > HISTORY:
		return false
	for line: Variant in raw.history:
		if not line is String or line.length() > 300:
			return false
		history.append(line)
	for field: String in ["cash", "guards", "replacements", "boarded", "truce"]:
		var values: Variant = raw.get(field)
		if not values is Dictionary or values.size() > Catalog.DosFlight.Index.all_systems.size():
			return false
		var target: Dictionary = get(field)
		for k: Variant in values:
			if not k is String or not k.is_valid_int() or str(int(k)) != k or not Network._numbers(values, target, [k]):
				return false
			var n := int(target[k])
			match field:
				"cash":
					if not Havens.is_haven(int(k)):
						return false
				"guards":
					if not Catalog.has_dos_system(int(k)) or n < 1 or n > (3 if Havens.port_for(int(k)) >= 0 else GUARD_TERM):
						return false
				"replacements":
					if int(k) < 1 or int(k) > CAPACITY or n < 1 or n > REFIT:
						return false
				_:
					if Havens.port_for(int(k)) < 0 or n > Traffic._cycle(int(k), epoch):
						return false
	if not raw.get("warning") is Dictionary:
		return false
	if not raw.warning.is_empty():
		var w: Dictionary = raw.warning
		if w.size() != 5 or not Network._numbers(w, warning, ["system", "cycle", "quantity"]) \
				or Havens.port_for(warning.system) < 0 or warning.cycle > Traffic._cycle(warning.system, epoch) \
				or not w.get("good") in Economy.ALL_GOODS or warning.quantity < 1 or warning.quantity > 3:
			return false
		var expiry: Variant = w.get("until")
		if not (expiry is int or expiry is float) or not is_finite(float(expiry)) or expiry <= 0 or expiry > epoch + Traffic.PIRATE_WARNING + 0.000001:
			return false
		warning.merge({"good": w.good, "until": float(expiry)})
	if not raw.get("loot") is Dictionary or raw.loot.size() > Havens.PORTS.size():
		return false
	for key: Variant in raw.loot:
		if not key is String or not key.is_valid_int() or str(int(key)) != key or not Havens.is_haven(int(key)):
			return false
		if not raw.loot[key] is Dictionary or raw.loot[key].is_empty() or raw.loot[key].size() > Economy.ALL_GOODS.size():
			return false
		loot[key] = {}
		for good: Variant in raw.loot[key]:
			if good not in Economy.ALL_GOODS or not Network._numbers(raw.loot[key], loot[key], [good]) or loot[key][good] < 1:
				return false
	if not raw.get("routes") is Array or raw.routes.size() + replacements.size() > CAPACITY or replacements.size() > lost:
		return false
	var reserved := capital
	var claims := 0
	var ships := {}
	for record: Variant in raw.routes:
		if not record is Dictionary or record.size() != 10 or record.get("good") not in Economy.LOCAL_GOODS:
			return false
		var lot := {"good": record.good}
		if not Network._numbers(record, lot, ["source", "destination", "ship", "quantity", "profit", "turns", "purchase", "cost", "sale"]):
			return false
		if lot.ship < 1 or lot.ship > CAPACITY or replacements.has(str(lot.ship)) or ships.has(lot.ship):
			return false
		ships[lot.ship] = true
		var lane := Plan.route(lot.source, lot.destination, legacy, 0, 0, 0, 0)
		if lane.is_empty() or lot.turns > lane.turns or lot.cost < lane.cost or lot.cost > lane.cost + 256 \
				or lot.quantity < 1 or lot.quantity > Plan.MAX_LOT or lot.purchase < 1 or lot.profit < 1 \
				or lot.sale != lot.purchase + lot.cost + lot.profit or lot.sale > 256 * lot.quantity:
			return false
		for port: int in [lot.source, lot.destination]:
			var region: Dictionary = network._region(port)
			if region.is_empty() or region.rounds == 0 or busy(port):
				return false
			for local: Dictionary in region.routes:
				if port == local.source or port == local.destination:
					return false
		claims += int(lot.sale)
		reserved += int(lot.purchase) + int(lot.cost)
		_book(lot)
	return reserved == CAPITAL and claims == escrow and _restore_captains(raw, shifts)
