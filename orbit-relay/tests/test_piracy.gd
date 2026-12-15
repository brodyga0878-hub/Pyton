extends SceneTree
## Exercise real bookings, settlement, cargo loss and saves in both directions.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const P := preload("res://scripts/piracy.gd")
const Net := preload("res://scripts/supply_network.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Economy := preload("res://scripts/port_economy.gd")
const RIEDQUAT := 949736
const PORT := 1764891308
const SHIFT := Economy.SUPPLY_INTERVAL
var checks := 0
var failures := 0


func _initialize() -> void:
	_book_and_restore()
	_guard()
	for event: String in ["safe", "robbed", "lost", "full"]:
		_outcome(event)
	_timing()
	print("Piracy network: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok


func _advance(pilot: Flight, seconds: float) -> void:
	var prev := pilot.orbit_time
	pilot.orbit_time += seconds
	pilot._advance_market_clock(prev)
	pilot._hold_docked_pose()


func _pair() -> Flight:
	var pilot := Lave.create()
	pilot.cartography.mark_discovered(RIEDQUAT, 0)
	pilot.supply_network.activate(RIEDQUAT)
	pilot.market.change_stock(pilot.docked, "medical", Economy.MAX_STOCK)
	pilot.market.change_stock(PORT, "medical", -pilot.market.stock(PORT, "medical"))
	_advance(pilot, SHIFT)
	return pilot


func _book_and_restore() -> void:
	var pilot := _pair()
	var fleet := pilot.piracy
	if not _check(fleet.routes.size() == 1, "The visited markets book a real cargo"):
		return
	var lot: Dictionary = fleet.routes.front()
	_check(lot.destination == PORT and lot.source == pilot.docked and lot.good == "medical" and lot.quantity == 8,
		"The bid in Riedquat attracts medicine from Lave")
	_check(fleet.capital + lot.purchase + lot.cost == P.CAPITAL and fleet.busy(PORT) and fleet.busy(pilot.docked),
		"Both berths and the working capital are committed")
	var network := pilot.supply_network
	var entry := Net._offer(pilot.market, network._region(PORT), PORT, pilot.market_profile(PORT))
	fleet.account_for(entry)
	_check(entry.incoming.medical == lot.quantity and entry.pirate_risk == 64, "An inbound order reduces uncovered demand")
	var archive := Session.new().export_report(pilot.snapshot(), "user://piracy.zip")
	if not _check(archive.ok, "Diagnostic ZIP with a real interstellar booking"):
		return
	var reader := ZIPReader.new()
	if not _check(reader.open(archive.path) == OK, "Open diagnostic ZIP"):
		return
	var report: Dictionary = JSON.parse_string(reader.read_file("report.json").get_string_from_utf8())
	reader.close()
	var copy := Flight.new()
	var active := Session._state_bytes(pilot.snapshot()).get_string_from_utf8()
	_check(report.get("piracy", {}).get("in_transit") == 1 and Import.load_report(archive.path, copy.restore) == OK
		and copy.piracy.snapshot() == fleet.snapshot(), "Archive round-trip restores the booking and balance")
	_advance(pilot, SHIFT * 4)
	_advance(copy, SHIFT * 4)
	_check(pilot.piracy.snapshot() == copy.piracy.snapshot() and pilot.supply_network.snapshot() == copy.supply_network.snapshot()
		and pilot.market.snapshot() == copy.market.snapshot(), "Loading cannot reroll a raid or duplicate a delivery")
	var state := copy.snapshot()
	for field: String in ["capital", "routes", "escrow", "profit", "quantity", "destination", "ship", "guards", "replacements", "loot", "truce"]:
		var bad: Dictionary = JSON.parse_string(active)
		match field:
			"capital": bad.piracy.capital += 1
			"routes": bad.piracy.routes.append(bad.piracy.routes[0].duplicate())
			"escrow":
				bad.piracy.routes[0].sale += 1
				bad.piracy.routes[0].profit += 1
			"profit": bad.piracy.routes[0].profit += 1
			"quantity": bad.piracy.routes[0].quantity = 0.5
			"destination": bad.piracy.routes[0].destination = 1
			"ship": bad.piracy.routes[0].ship = P.CAPACITY + 1
			"guards": bad.piracy.guards[str(RIEDQUAT)] = 12
			"replacements": bad.piracy.replacements["1"] = 1
			"loot": bad.piracy.loot[str(PORT)] = {"medical": -2}
			"truce": bad.piracy.truce[str(RIEDQUAT)] = 9999
		_check(not copy.restore(bad) and copy.snapshot() == state, "Atomic rejection of malformed " + field)


func _guard() -> void:
	var pilot := Lave.create()
	_check(not pilot.piracy_action("hire"), "No credit extended for escorts")
	pilot.credits = 300
	_check(pilot.piracy_action("hire") and not pilot.piracy_action("hire") and pilot.credits == 150
			and pilot.piracy_status().guard_left == 12, "One contract and a single debit")
	pilot.system_id = C.HOME_SYSTEM
	pilot.target = 0
	pilot._dock()
	_advance(pilot, SHIFT * 11)
	_check(pilot.piracy.guards.get(str(C.LAVE_SYSTEM)) == 1, "Expiry continues away from all DOS ports")
	_advance(pilot, SHIFT)
	_check(pilot.piracy.guards.is_empty(), "Protection expires after twelve shifts")
	pilot.piracy.victory(RIEDQUAT)
	_check(pilot.piracy.risk(RIEDQUAT) == 4, "A victory protects commercial traffic")
	_advance(pilot, SHIFT * 3)
	_check(pilot.piracy.risk(RIEDQUAT) == 64, "The pirate base regains control after three shifts")


func _outcome(event: String) -> void:
	var pilot := _pair()
	var fleet := pilot.piracy
	if not _check(fleet.routes.size() == 1, "Route for " + event):
		return
	var lot: Dictionary = fleet.routes.front()
	var wanted := "safe" if event == "full" else event
	# Pick a reproducible final approach time, not an injected outcome.
	var shift := 3
	while shift < 1000 and fleet._raid(lot, shift * SHIFT) != wanted:
		shift += 1
	if not _check(shift < 1000, "Encounter for " + event):
		return
	var systems := pilot.supply_network._systems
	var buyer: Dictionary = systems[str(RIEDQUAT)].ports[str(PORT)]
	var remaining := int(buyer.cash)
	if event == "full":
		pilot.market.change_stock(PORT, "medical", Economy.MAX_STOCK)
	var stock := pilot.market.stock(PORT, "medical")
	fleet.before_shift(pilot, (shift - 1) * SHIFT, systems)
	_check(lot.turns == 1 and fleet.capital < P.CAPITAL, "Cargo still airborne")
	fleet.before_shift(pilot, shift * SHIFT, systems)
	if event == "full":
		_check(lot.turns == 0 and fleet.routes.size() == 1 and fleet.capital < P.CAPITAL
			and pilot.market.stock(PORT, "medical") == stock, "A full terminal holds the lot and escrow")
		pilot.market.change_stock(PORT, "medical", -lot.quantity)
		while fleet._raid(lot, (shift + 1) * SHIFT) == "safe":
			shift += 1
		fleet.before_shift(pilot, (shift + 1) * SHIFT, systems)
		_check(fleet.total == 1 and fleet.loot.is_empty() and pilot.market.stock(PORT, "medical") == stock,
			"A waiting ship unloads once with no second raid")
	elif event == "safe":
		_check(fleet.total == 1 and fleet.lost == 0 and fleet.robbed == 0 and buyer.cash == remaining
			and pilot.market.stock(PORT, "medical") == stock + lot.quantity, "Successful delivery")
	else:
		_check(pilot.market.stock(PORT, "medical") == stock and buyer.cash == remaining + lot.profit and fleet.total == 0,
			"On a loss the buyer pays only the non-refundable costs and receives no cargo")
		if event == "lost":
			_check(fleet.loot.is_empty() and fleet.lost == 1 and fleet.replacements.get(str(lot.ship)) == P.REFIT
				and pilot.piracy_status().fleet == P.CAPACITY - 1, "Wreck and goods never reach the fence")
			for i in range(P.REFIT):
				_check(fleet.replacements.get(str(lot.ship)) == P.REFIT - i, "No premature reuse of a destroyed ship")
				fleet.before_shift(pilot, (shift + i + 1) * SHIFT, systems)
			_check(fleet.replacements.is_empty() and fleet.lost == 1 and fleet.loot.is_empty(), "A replacement arrives empty")
		else:
			_check(fleet.robbed == 1 and fleet.loot[str(PORT)].medical == lot.quantity and fleet.replacements.is_empty(),
				"The whole stolen consignment reaches the local fence")
			_fence(pilot, lot.quantity)
	_check(fleet.capital == P.CAPITAL and fleet.escrow == 0 and fleet.routes.is_empty() and not fleet.busy(PORT), "Escrow and berths released")
	_check(Net.new().restore(systems, shift * SHIFT, func(_id: int) -> bool: return true), "Regional ledgers still balance")


func _fence(pilot: Flight, quantity: int) -> void:
	pilot.credits = 2000
	_check(not pilot.piracy_action("buy", "medical"), "No remote purchase from another system")
	pilot.system_id = RIEDQUAT
	pilot.target = PORT
	pilot._dock()
	var regular := pilot.market.stock(PORT, "medical")
	_check(pilot.piracy_status().haven and not pilot.piracy_action("hire"), "No guard recruitment at the fence")
	for i in range(quantity):
		_check(pilot.piracy_action("buy", "medical"), "Buy one stolen unit")
	_check(not pilot.piracy_action("buy", "medical") and pilot.mining.cargo_amount("medical") == quantity
		and pilot.piracy.loot.is_empty(), "No sales from an empty warehouse")
	_check(pilot.piracy_action("sell", "medical") and pilot.piracy.loot[str(PORT)].medical == 1
		and pilot.credits < 2000 and pilot.credits + pilot.piracy.cash[str(PORT)] == 2000 + P.FLOAT_CASH
		and pilot.market.stock(PORT, "medical") == regular, "Finite cash and stock, separate from the legal market")
	pilot.piracy.cash[str(PORT)] = 0
	_check(not pilot.piracy_action("sell", "medical") and pilot.mining.cargo_amount("medical") == quantity - 1,
		"The fence cannot pay from an empty account")


func _timing() -> void:
	var a := _pair()
	var b := _pair()
	_advance(a, SHIFT * 20)
	for i in range(20):
		_advance(b, SHIFT - 1.0)
		_advance(b, 1.0)
	_check(a.piracy.snapshot() == b.piracy.snapshot() and a.market.snapshot() == b.market.snapshot()
		and a.supply_network.snapshot() == b.supply_network.snapshot(), "Time compression keeps identical economic outcomes")
