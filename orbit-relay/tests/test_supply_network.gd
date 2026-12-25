extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Network := preload("res://scripts/supply_network.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const SOL := C.SOLAR_SYSTEM
var checks := 0
var failures := 0


func _initialize() -> void:
	_retail()
	_inventory()
	_balance()
	_cargo()
	_preexisting()
	_report()
	print("Supply network: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr(label)
	return ok


func _run(flight: Flight, seconds: float) -> void:
	var previous := flight.orbit_time
	flight.orbit_time += seconds
	flight._advance_market_clock(previous)


func _retail() -> void:
	var pilot := Lave.create()
	var port := pilot.docked
	_check(pilot.supply_status().available and pilot.supply_status().rounds == 0
		and pilot.supply_network.snapshot().is_empty(), "Reading a quote does not create money or start a shift")
	var before := pilot.market.stock(port, "rations")
	var cash := pilot.credits
	_check(pilot.market_trade("rations", "buy", 2) and pilot.credits == 34, "First shipment remains affordable")
	var actual: Dictionary = pilot.supply_network.snapshot()[str(pilot.system_id)]
	var local: Dictionary = actual.ports[str(port)]
	_check(local.cash + pilot.credits == Network.FIRM_CASH + cash and local.extra.rations == 2,
		"Retail payment and demand signal reach the same firm")
	_check(pilot.market_trade("rations", "sell", 2) and pilot.credits < cash and pilot.market.stock(port, "rations") == before,
		"Returning the goods pays a spread")
	actual = pilot.supply_network.snapshot()[str(pilot.system_id)]
	_check(actual.ports[str(port)].extra.is_empty() and actual.external + pilot.credits == cash,
		"Resale reverses the temporary inventory signal")
	_check(pilot.mining.insert_cargo("ore", 2) and pilot.mining.insert_cargo("ice", 1), "Prepare raw cargo")
	var previous := pilot.credits
	var funds := int(pilot.supply_status().cash)
	var value := pilot.raw_sale_quote()
	_check(value > 0 and pilot.sell_ore_action() and pilot.credits == previous + value
		and pilot.supply_status().cash == funds - value, "Quick sale settles against the real budget")
	var state := pilot.snapshot()
	var account: Dictionary = state.supply_network[str(pilot.system_id)]
	account.households += account.ports[str(port)].cash
	account.ports[str(port)].cash = 0
	var poor := Flight.new()
	if _check(poor.restore(state) and poor.mining.insert_cargo("ore", 1), "A port can run out of operating cash"):
		_check(not poor.market_trade("ore", "sell", 1) and not poor.sell_ore_action() and poor.mining.cargo_amount("ore") == 1,
			"Neither sale path can draw an overdraft")
	_run(pilot, 1800.0)
	_check(pilot.supply_status().rounds == 6 and pilot.supply_status().routes.is_empty(),
		"An isolated station never trades with itself")


func _inventory() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var london := C.dos_target(SOL, 6)
	var market := pilot.market
	var old := market.stock(london, "ore")
	var price := market.trade_value(london, "ore", "buy", 1)
	_check(market.change_stock(london, "ore", -old), "Deplete a known warehouse")
	market.change_stock(london, "optics", -1)
	market.advance(0.0, 900.0, pilot)
	_check(market.stock(london, "ore") == 0 and market.trade_value(london, "ore", "buy", 1) > price,
		"Managed stock has a shortage premium and cannot magically regenerate")
	_check(market.stock(london, "optics") == Economy._initial_count(london, "optics"), "Other goods retain the old model")
	var shift := pilot.market_profile(london)
	var prior := market.trade_value(london, "ore", "buy", 1, shift)
	shift.risk += 9
	_check(market.trade_value(london, "ore", "buy", 1, shift) > prior, "Wartime risk cannot use a stale quote")
	var removed := 0
	for id: int in C.mines_for(SOL):
		if C.is_mine_site(id):
			pilot.mining.extract_remote(id, maxi(0, pilot.mining.reserve_at(id) - 3))
			removed += 1
	_run(pilot, 900.0)
	var total := 0
	for firm: Dictionary in pilot.supply_network.snapshot()[str(SOL)].ports.values():
		total += int(firm.mined)
	_check(removed > 0 and total == 0, "NPCs respect the last three units left for the pilot")
	var id: int = C.mines_for(SOL)[0]
	var other := Flight.new()
	other.start_solar_voyage()
	other.remote_rig.site_id = id
	_check(not Network._deposits(other, SOL).any(func(d: Dictionary) -> bool: return d.site == id),
		"Player-operated remote drills have priority")
	other.remote_rig.site_id = -1
	other.mining.select_site(id)
	other.mining.action()
	_check(not Network._deposits(other, SOL).any(func(d: Dictionary) -> bool: return d.site == id),
		"A local mining operation also reserves its deposit")


func _balance() -> void:
	var fast := Flight.new()
	var slow := Flight.new()
	fast.start_solar_voyage()
	slow.start_solar_voyage()
	_run(fast, 3600.25)
	for step in range(12):
		_run(slow, 200.0)
		_run(slow, 100.0)
	_run(slow, 0.25)
	_check(slow.supply_network.snapshot() == fast.supply_network.snapshot() and slow.market.snapshot() == fast.market.snapshot()
		and slow.mining.snapshot() == fast.mining.snapshot(), "Frames and one accelerated interval have identical books")
	var group: Dictionary = fast.supply_network.snapshot()[str(SOL)]
	var mined := 0
	var total := int(group.carrier) + int(group.households)
	for firm: Dictionary in group.ports.values():
		total += int(firm.cash)
		mined += int(firm.mined)
	for lot: Dictionary in group.routes:
		total += int(lot.sale)
		_check(lot.sale == lot.purchase + lot.cost + lot.profit and lot.profit > 0, "Every lot covers its transport cost")
	var physical := 0
	for id: int in C.mines_for(SOL):
		if C.is_mine_site(id):
			physical += int(C.site(id).reserve) - fast.mining.reserve_at(id)
	_check(physical > 0 and physical == mined, "All output credited to the mines has left real deposits")
	_check(total == (Network.FIRM_CASH + Network.LABOUR_CASH) * group.ports.size() + Network.CARRIER_CASH,
		"Holdings include cargo payments held in escrow")
	_check(group.shipments > 0 and group.profit > 0 and group.history.size() == Network.HISTORY, "Paid deliveries have bounded history")
	var restored := Flight.new()
	if _check(restored.restore(JSON.parse_string(JSON.stringify(fast.snapshot(), "", true, true))), "Reload an active market"):
		_run(restored, 900.0)
		_run(fast, 900.0)
		_check(restored.supply_network.snapshot() == fast.supply_network.snapshot()
			and restored.market.snapshot() == fast.market.snapshot(), "Escrow, dispatch ordering and deliveries survive JSON")
	var baseline := fast.snapshot()
	for case in ["price", "cash", "destination", "item", "fraction", "rounds", "duplicate", "absent", "demand"]:
		var bad := baseline.duplicate(true)
		var data: Dictionary = bad.supply_network[str(SOL)]
		var route: Dictionary = data.routes[0]
		match case:
			"price": route.profit += 1
			"cash": data.households += 1
			"destination": route.destination = route.source
			"item": route.good = "credit"
			"fraction": route.quantity = 1.5
			"rounds": data.rounds = 1000000
			"duplicate": data.routes.append(route.duplicate())
			"absent": bad.erase("supply_network")
			"demand": data.ports[str(route.source)].extra["ore"] = 13
		_check(not fast.restore(bad) and fast.supply_network.snapshot() == baseline.supply_network,
			"Invalid save rejected atomically: " + case)


func _cargo() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	_run(pilot, 300.0)
	var region: Dictionary = pilot.supply_network.snapshot()[str(SOL)]
	if not _check(not region.routes.is_empty(), "Several eligible routes in Sol"):
		return
	var order: Dictionary = region.routes[0]
	region.routes = [order]
	var id := int(order.destination)
	var type := str(order.good)
	pilot.market.change_stock(id, type, Economy.MAX_STOCK - pilot.market.stock(id, type))
	var carrier := int(region.carrier)
	for tick in range(4):
		Network._arrivals(pilot.market, region)
	_check(region.routes.size() == 1 and region.carrier == carrier and region.shipments == 0,
		"A full store blocks the entire shipment and payment")
	pilot.market.change_stock(id, type, -int(order.quantity))
	Network._arrivals(pilot.market, region)
	Network._arrivals(pilot.market, region)
	_check(region.routes.is_empty() and region.shipments == 1 and region.profit == order.profit
		and pilot.market.stock(id, type) == Economy.MAX_STOCK and region.carrier == carrier + order.purchase + order.cost,
		"Once space is available a single unloading releases the escrow")


func _preexisting() -> void:
	var pilot := Lave.create()
	pilot._advance_world_calendar(14400.0)
	pilot._hold_docked_pose()
	var data := pilot.snapshot()
	data.schema = 89
	# Schema 89 predates both the network and the businesses using it.
	for field in ["supply_network", "underworld", "pilot_roster", "trade_director", "guild"]:
		data.erase(field)
	var next := Flight.new()
	if not _check(next.restore(data), "Old flights have no regional records"):
		return
	_check(next.supply_status().rounds == 0 and next.market.snapshot() == data.market, "Do not backdate the economy")
	_run(next, 300.0)
	_check(next.supply_status().rounds == 1, "The next clock boundary starts exactly one shift")
	var home := Flight.new()
	_run(home, 600.0)
	_check(home.supply_network.snapshot().is_empty() and not home.supply_status().available, "Earlier freight lanes stay independent")


func _report() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var id := C.dos_target(SOL, 6)
	pilot.select_target(id)
	pilot.set_autopilot(true)
	for tick in range(9000):
		if not pilot.autopilot:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	if not _check(pilot.docked == id, "Touchdown in London"):
		return
	pilot._advance_world_calendar(600.0)
	pilot._hold_docked_pose()
	var io := Session.new()
	var path := "user://economy-%d.zip" % OS.get_process_id()
	var exported := io.export_report(pilot.snapshot(), path)
	if not _check(exported.ok, "Export a live economy"):
		return
	var reader := ZIPReader.new()
	if not _check(reader.open(exported.path) == OK, "Open diagnostic archive"):
		return
	var report: Dictionary = JSON.parse_string(reader.read_file("report.json").get_string_from_utf8())
	reader.close()
	var cold := Flight.new()
	_check(report.has("local_supply") and report.local_supply.rounds == 2 and report.local_supply.port == id
		and report.local_supply.in_transit > 0, "Report identifies a real terminal and the current logistics")
	_check(Import.load_report(exported.path, cold.restore) == OK and cold.supply_network.snapshot() == pilot.supply_network.snapshot(),
		"ZIP restore retains active shipments")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(exported.path))
