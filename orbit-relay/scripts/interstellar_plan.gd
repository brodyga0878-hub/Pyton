extends RefCounted
## Pure matching for the visited DOS ports supplied by the caller.
## The interstellar fleet pays from one account, independent of local haulers.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Merchant := preload("res://scripts/merchant_plan.gd")
const Listing := Merchant.Listing
const MAX_LOT := 8
const MAX_RANGE := Catalog.GENERATED_SCAN_RANGE
const LIGHT_YEARS_PER_SHIFT := 2.5
const ESSENTIALS := ["rations", "medical", "hydrogen", "ice", "power_cells", "grain"]


class Book:
	var position: Vector3
	var sales := {}
	var demand: Array[Listing] = []
	var ports: Array[Dictionary] = []

	func _init(system: int, legacy: bool) -> void:
		position = Catalog.system_position3(system, legacy)

	func add(offer: Dictionary) -> void:
		ports.append(offer)
		var targets: Dictionary = offer.targets
		var stock: Dictionary = offer.stock
		for good: String in Economy.LOCAL_GOODS:
			var target := clampi(int(targets.get(good, 0)), 0, Economy.MAX_STOCK)
			var need := target - maxi(0, int(stock.get(good, 0)))
			if need <= 0:
				continue
			need -= maxi(0, int(offer.incoming.get(good, 0)))
			var bid := int(offer.bids.get(good, 0))
			if need > 0 and bid > 0 and int(offer.cash) >= bid:
				demand.append(Listing.new(offer, good, need, bid, false))

	# Build the export side only for goods requested by a reachable system.
	func exports(good: String) -> Array:
		if not sales.has(good):
			var lots: Array[Listing] = []
			for offer: Dictionary in ports:
				if not offer.targets.has(good):
					continue
				var target := clampi(int(offer.targets[good]), 0, Economy.MAX_STOCK)
				var stock := clampi(int(offer.stock.get(good, 0)), 0, Economy.MAX_STOCK)
				var ask := int(offer.asks.get(good, 0))
				if stock > target and ask > 0:
					lots.append(Listing.new(offer, good, stock - target, ask, true))
			sales[good] = lots
		return sales[good]


class Lane:
	var seller: Listing
	var buyer: Listing
	var cost: int
	var turns: int
	var weight: float
	var ceiling: float
	var order := {}
	var score := 0.0

	func _init(supply: Listing, demand: Listing, fare: int, shifts: int, margin: int) -> void:
		seller = supply
		buyer = demand
		cost = fare
		turns = shifts
		weight = buyer.urgency * (1.25 if buyer.good in ESSENTIALS else 1.0) / shifts
		ceiling = margin * weight

	func quote(capital: int) -> void:
		# Capital only decreases between matches. Reuse an affordable optimum,
		# or try a smaller lot if another ship has spent some of the budget.
		if not order.is_empty() and int(order.purchase) + cost <= capital:
			return
		var units := mini(MAX_LOT, mini(seller.available, buyer.available))
		units = mini(units, (capital - cost) / seller.unit)
		var profit := 0
		order = {}
		score = 0.0
		for quantity in range(units, 0, -1):
			# The first unit is the cheapest to buy and the dearest to sell.
			if quantity * (buyer.unit - seller.unit) - cost <= profit:
				break
			var sale := buyer.total(quantity)
			if sale <= 0 or sale > buyer.cash:
				continue
			var purchase := seller.total(quantity)
			if purchase <= 0 or purchase + cost > capital:
				continue
			var net := sale - purchase - cost
			if net > profit:
				profit = net
				score = profit * weight
				order = {"source": seller.port, "destination": buyer.port, "good": seller.good,
					"quantity": quantity, "purchase": purchase, "sale": sale, "cost": cost,
					"profit": profit, "turns": turns}


static func _fare(distance: float) -> int:
	# Reserve the empty return jump too. No speculative backhaul income.
	return 2 * ceili(Catalog.GENERATED_JUMP_ENTRY + distance * Catalog.GENERATED_JUMP_PER_LIGHT_YEAR)


static func _insurance(risk_from: int, risk_to: int, pirate_from: int, pirate_to: int) -> int:
	# Pirate activity is an index, not a probability of losing the cargo.
	var exposure := clampi(pirate_from, 0, 100) + clampi(pirate_to, 0, 100)
	return maxi(0, risk_from) + maxi(0, risk_to) + ceili(exposure / 8.0)


static func _turns(distance: float) -> int:
	return clampi(1 + ceili(distance / LIGHT_YEARS_PER_SHIFT), 2, 6)


static func route(source: int, destination: int, legacy: bool, risk_from: int, risk_to: int,
		pirate_from: int, pirate_to: int) -> Dictionary:
	if not Catalog.is_dos_site(source) or not Catalog.is_dos_site(destination) \
			or not Catalog.is_port(source) or not Catalog.is_port(destination):
		return {}
	var origin := Catalog.system_of_site(source)
	var target := Catalog.system_of_site(destination)
	if origin == target:
		return {}
	var distance := Catalog.jump_distance(origin, target, legacy)
	if distance > MAX_RANGE:
		return {}
	return {"cost": _fare(distance) + _insurance(risk_from, risk_to, pirate_from, pirate_to),
		"turns": _turns(distance)}


static func _connect(lanes: Dictionary, rows: Dictionary, origin: Book, target: Book, distance: float) -> void:
	var fare := _fare(distance)
	var turns := _turns(distance)
	for buyer: Listing in target.demand:
		# A valid supplier must charge at least one credit per unit.
		if mini(MAX_LOT, buyer.available) * (buyer.unit - 1) <= fare:
			continue
		var dest: Dictionary = rows[buyer.port]
		for seller: Listing in origin.exports(buyer.good):
			var units := mini(MAX_LOT, mini(seller.available, buyer.available))
			var margin := units * (buyer.unit - seller.unit) - fare
			if margin <= 0:
				continue
			var src: Dictionary = rows[seller.port]
			var premium := _insurance(src.risk, dest.risk, src.get("pirate_risk", 0), dest.get("pirate_risk", 0))
			if margin > premium:
				var lane := Lane.new(seller, buyer, fare + premium, turns, margin - premium)
				if dest.get("priority", "") == buyer.good:
					# Preference changes dispatch order, not the physical price,
					# credit limit, insurance, or required positive margin.
					var allied: bool = int(dest.get("allegiance", 0)) > 0 and src.get("allegiance", -1) == dest.allegiance
					var factor := 2.0 if allied else 1.5
					lane.weight *= factor
					lane.ceiling *= factor
				if not lanes.has(lane.ceiling):
					lanes[lane.ceiling] = []
				lanes[lane.ceiling].append(lane)


static func _lanes(rows: Dictionary, legacy: bool) -> Array[Lane]:
	var books := {}
	var ids := rows.keys()
	ids.sort()
	for port: int in ids:
		var system := Catalog.system_of_site(port)
		if not books.has(system):
			books[system] = Book.new(system, legacy)
		books[system].add(rows[port])
	var systems := books.keys()
	var lanes := {}
	for i in range(systems.size()):
		var a: Book = books[systems[i]]
		for j in range(i):
			var b: Book = books[systems[j]]
			# Reject distant systems before asking the atlas for precise fares.
			if a.position.distance_squared_to(b.position) > MAX_RANGE * MAX_RANGE:
				continue
			var distance := Catalog.jump_distance(systems[i], systems[j], legacy)
			if distance <= MAX_RANGE:
				_connect(lanes, rows, a, b, distance)
				_connect(lanes, rows, b, a, distance)
	# Sort distinct scores, preserving the deterministic port order for ties.
	var ceilings := lanes.keys()
	ceilings.sort()
	ceilings.reverse()
	var result: Array[Lane] = []
	for ceiling: float in ceilings:
		result.append_array(lanes[ceiling])
	return result


static func choose(offers: Array, legacy: bool, limit: int, capital: int) -> Array[Dictionary]:
	var selected: Array[Dictionary] = []
	if limit <= 0 or capital <= _fare(0.0) or offers.size() < 2:
		return selected
	var rows := {}
	for offer: Dictionary in offers:
		var port := int(offer.port)
		if Catalog.is_dos_site(port) and Catalog.is_port(port):
			rows[port] = offer
	var lanes := _lanes(rows, legacy)
	var busy := {}
	while selected.size() < limit and capital > _fare(0.0):
		var best: Lane
		for lane: Lane in lanes:
			# Sorted by the optimistic margin. Stop once even that cannot
			# improve the best exact batch quote obtained in this pass.
			if best != null and lane.ceiling <= best.score:
				break
			if lane.cost + lane.seller.unit > capital or busy.has(lane.seller.port) or busy.has(lane.buyer.port):
				continue
			lane.quote(capital)
			if lane.score > 0.0 and (best == null or lane.score > best.score):
				best = lane
		if best == null:
			break
		selected.append(best.order)
		busy[best.seller.port] = true
		busy[best.buyer.port] = true
		capital -= int(best.order.purchase) + best.cost
	return selected
