extends RefCounted
## Pure, local freight matching. The caller settles the selected orders.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const MAX_LOT := 6
const SHIFT_SECONDS := Economy.SUPPLY_INTERVAL
const CRUISE_SPEED := 24.0
const DISTANCE_PER_CREDIT := 2000.0
const GOODS := Economy.LOCAL_GOODS


# One port can either supply or need a given good. Quotes are local to this
# evaluation, as the market's marginal prices can change after dispatch.
class Listing:
	var port: int
	var good: String
	var available: int
	var unit: int
	var side: String
	var cash: int
	var urgency: float
	var market: RefCounted
	var local: Dictionary
	var totals := {}

	func _init(offer: Dictionary, item: String, units: int, price: int, buying: bool) -> void:
		port = offer.port
		good = item
		available = units
		unit = price
		side = "buy" if buying else "sell"
		cash = offer.cash
		urgency = 1.0 if buying else 1.0 + float(units) / float(offer.targets[item])
		market = offer.get("market")
		local = offer.get("local", {})

	func total(quantity: int) -> int:
		if market == null:
			return unit * quantity
		if not totals.has(quantity):
			totals[quantity] = market.trade_value(port, good, side, quantity, local)
		return totals[quantity]


class Lane:
	var seller: Listing
	var buyer: Listing
	var system: int
	var cost: int
	var turns: int
	var order := {}
	var score := 0.0
	var exhausted := false

	func _init(supply: Listing, demand: Listing, leg: Dictionary) -> void:
		system = Catalog.system_of_site(supply.port)
		seller = supply
		buyer = demand
		cost = leg.cost
		turns = leg.turns

	func quote(funds: int, minimum_score: float) -> void:
		# Funds only decrease between matches. A still affordable best order
		# remains optimal, otherwise try a smaller shipment on the same lane.
		if exhausted or (not order.is_empty() and int(order.purchase) + cost <= funds):
			return
		var units := mini(MAX_LOT, mini(seller.available, buyer.available))
		units = mini(units, (funds - cost) / seller.unit)
		var profit := 0
		order = {}
		score = 0.0
		# A cheaper candidate can become relevant again once the best lane
		# is busy. Only defer its market queries for this pass.
		var ceiling := units * (buyer.unit - seller.unit) - cost
		if ceiling * buyer.urgency / turns <= minimum_score:
			return
		var last_margin := -0x7fffffffffffffff
		for quantity in range(units, 0, -1):
			# Marginal purchase prices only rise, and sale prices only fall.
			if quantity * (buyer.unit - seller.unit) - cost <= profit:
				break
			var sale := buyer.total(quantity)
			if sale <= 0 or sale > buyer.cash:
				continue
			var purchase := seller.total(quantity)
			if purchase <= 0 or purchase + cost > funds:
				continue
			var net := sale - purchase - cost
			# When dropping a unit fails to improve the margin, further
			# reductions cannot help. In a tie, deliver the larger load.
			if net <= last_margin:
				break
			last_margin = net
			if net > profit:
				profit = net
				score = float(profit) * buyer.urgency / turns
				order = {"source": seller.port, "destination": buyer.port, "good": seller.good,
					"quantity": quantity, "purchase": purchase, "sale": sale, "cost": cost,
					"profit": profit, "turns": turns}
		exhausted = order.is_empty()


static func _leg(distance: float, risk_from: int, risk_to: int) -> Dictionary:
	return {"cost": 2 + ceili(distance / DISTANCE_PER_CREDIT) + maxi(0, risk_from) + maxi(0, risk_to),
		"turns": clampi(ceili(distance / (CRUISE_SPEED * SHIFT_SECONDS)), 1, 3)}


static func route(source: int, destination: int, epoch: float, risk_from: int, risk_to: int) -> Dictionary:
	if source == destination or not is_finite(epoch) or epoch < 0.0 or not Catalog.is_port(source) \
			or not Catalog.is_port(destination) or Catalog.system_of_site(source) != Catalog.system_of_site(destination):
		return {}
	var origin: Vector3 = Orbit.sample(source, epoch).position
	return _leg(origin.distance_to(Orbit.sample(destination, epoch).position), risk_from, risk_to)


static func _lanes(ports: Dictionary, epoch: float) -> Array[Lane]:
	var lanes: Array[Lane] = []
	var positions: Dictionary[int, Vector3] = {}
	var legs := {}
	var ids := ports.keys()
	ids.sort()
	for good: String in GOODS:
		var sales: Array[Listing] = []
		var needs: Array[Listing] = []
		for id: int in ids:
			var row: Dictionary = ports[id]
			if not row.targets.has(good):
				continue
			var target := clampi(int(row.targets[good]), 0, Economy.MAX_STOCK)
			var stock := clampi(int(row.stock.get(good, 0)), 0, Economy.MAX_STOCK)
			var ask := int(row.asks.get(good, 0))
			if stock > target and ask > 0:
				sales.append(Listing.new(row, good, stock - target, ask, true))
			var shortfall := target - stock - maxi(0, int(row.incoming.get(good, 0)))
			var bid := int(row.bids.get(good, 0))
			if shortfall > 0 and bid > 0 and int(row.cash) > 0:
				needs.append(Listing.new(row, good, shortfall, bid, false))
		for seller: Listing in sales:
			for buyer: Listing in needs:
				if buyer.unit <= seller.unit:
					continue
				var key := Vector2i(mini(seller.port, buyer.port), maxi(seller.port, buyer.port))
				if not legs.has(key):
					for id: int in [seller.port, buyer.port]:
						if not positions.has(id):
							positions[id] = Orbit.sample(id, epoch).position
					var distance := positions[seller.port].distance_to(positions[buyer.port])
					legs[key] = _leg(distance, ports[seller.port].risk, ports[buyer.port].risk)
				lanes.append(Lane.new(seller, buyer, legs[key]))
	return lanes


static func choose(offers: Array, epoch: float, limit: int) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	if limit <= 0 or offers.size() < 2 or not is_finite(epoch) or epoch < 0.0:
		return selected
	var groups := {}
	var funds := {}
	for row: Dictionary in offers:
		var port := int(row.port)
		if not Catalog.is_port(port):
			continue
		var system := Catalog.system_of_site(port)
		if not groups.has(system):
			groups[system] = {}
			funds[system] = 0x7fffffffffffffff
		groups[system][port] = row
		funds[system] = mini(funds[system], int(row.get("carrier_cash", funds[system])))
	# The same scene coordinates mean different things in different systems.
	# Stable system, good and port order resolves ties independently of input order.
	var systems := groups.keys()
	systems.sort()
	var candidates: Array[Lane] = []
	for system: int in systems:
		if groups[system].size() >= 2 and int(funds[system]) > 0:
			candidates.append_array(_lanes(groups[system], epoch))
	var busy := {}
	while selected.size() < limit:
		var best: Lane
		for lane: Lane in candidates:
			if busy.has(lane.seller.port) or busy.has(lane.buyer.port):
				continue
			lane.quote(funds[lane.system], best.score if best != null else 0.0)
			if lane.score > 0.0 and (best == null or lane.score > best.score):
				best = lane
		if best == null:
			break
		selected.append(best.order)
		busy[best.seller.port] = true
		busy[best.buyer.port] = true
		funds[best.system] -= int(best.order.purchase) + best.cost
	return selected
