extends SceneTree
## Simultaneous discovery of every DOS port system on the starter pilot.
## No travel, manual orders, full campaign events or Android runtime are simulated.
## Pass -- /absolute/path/report.json [1..288]. The default is two hours.
## Regional shipping totals and interstellar deliveries are separate.
## All ledger checks use the live market. No initial stocks or risks are edited.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Session := preload("res://scripts/session_io.gd")
const Supply := preload("res://scripts/supply_network.gd")
const Matcher := preload("res://scripts/interstellar_plan.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Piracy := preload("res://scripts/piracy.gd")
const CAPITAL := 12000
var _rounds := 24

var systems := {}
var cash := {}
var consumption := {}
var balances_checked := 0
var active := {}
var last := {"delivered": 0, "robbed": 0, "lost": 0}
var dispatched := 0
var goods_dispatched := {}
var ports_used := {}
var systems_used := {}
var lanes := {}
var ships := {}
var routes_checked := 0
var stock_checks := 0
var peaks := {"in_flight": 0, "replacements": 0, "loot": 0}
var capital_floor := CAPITAL
var transfers := {}
var repairs := {}
var returned := 0
var loaded_units := 0
var lost_units := 0
var delivered_units := 0
var prior_loot := 0
var previous_goods := {}
var timeline := []
var prior := {"mined": 0, "made": 0, "shipments": 0, "profit": 0}
var report := {}
var errors: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2:
		_rounds = int(args[1]) if args[1].is_valid_int() else 0
	if args.size() not in [1, 2] or _rounds < 1 or _rounds > 288:
		printerr("Expected -- /absolute/path/report.json [1..288]")
		quit(2)
		return
	_run()
	if not report.has("next_network_sha256") and errors.is_empty():
		errors.append("Survey did not finish")
	report["errors"] = errors
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		printerr("Cannot write ", args[0])
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ", true, true) + "\n")
	file.close()
	var summary := report.duplicate()
	summary.erase("timeline")
	print(JSON.stringify(summary))
	quit(int(not errors.is_empty()))


func _run() -> void:
	var pilot := Flight.new()
	report = {"version": ProjectSettings.get_setting("application/config/version"), "schema": Flight.SAVE_SCHEMA,
		"scope": "Desktop Godot, market clock only, simultaneous discovery and activation, default pilot",
		"initial_system": pilot.system_id, "rounds": _rounds, "step_seconds": Economy.SUPPLY_INTERVAL,
		"max_save_bytes": Session.MAX_STATE_BYTES}
	if report.version != "0.153.0" or Flight.SAVE_SCHEMA != 91 or pilot.docked < 0 or Economy.SUPPLY_INTERVAL != 300.0:
		errors.append("Unexpected starting conditions")
		return
	_catalog()
	if not errors.is_empty():
		return
	var start := Time.get_ticks_usec()
	for system: int in systems:
		pilot.cartography.mark_discovered(system, 0.0)
		pilot.supply_network.activate(system)
	report.activation_us = Time.get_ticks_usec() - start
	var durations: Array[int] = []
	_inspect_round(pilot, pilot.supply_network.snapshot(), 0)
	if not errors.is_empty():
		return
	for step in range(_rounds):
		durations.append(_shift(pilot))
		_inspect_round(pilot, pilot.supply_network.snapshot(), step + 1)
		if not errors.is_empty():
			return
	report.elapsed_seconds = pilot.orbit_time
	report.timeline = timeline
	var total_us := 0
	for duration: int in durations:
		total_us += duration
	report.market_clock_us = {"total": total_us, "mean": float(total_us) / _rounds,
		"minimum": durations.min(), "maximum": durations.max(), "per_round": durations}
	var network := pilot.supply_network.snapshot()
	_summarize(pilot, network)
	if not errors.is_empty():
		return
	var saved := pilot.snapshot()
	if not saved.get("piracy") is Dictionary:
		errors.append("No saved interstellar fleet")
		return
	var bytes := Session._state_bytes(saved)
	report.save_bytes = bytes.size()
	report.network_bytes = JSON.stringify(network, "", true, true).to_utf8_buffer().size()
	report.piracy_bytes = JSON.stringify(saved.piracy, "", true, true).to_utf8_buffer().size()
	var restored := Flight.new()
	if bytes.is_empty():
		errors.append("The JSON save codec rejected the state")
		for key: String in saved:
			if not Session._is_plain_json(saved[key], 1, [Session.MAX_STATE_BYTES]):
				errors.append("Invalid save data in " + key)
		return
	if not restored.restore(Session._parse_save(bytes)):
		errors.append("The game rejected the encoded save on reload")
		return
	report.restore_exact = _compare(pilot, restored, "restored")
	_shift(pilot)
	_shift(restored)
	report.next_step_exact = _compare(pilot, restored, "next step")
	var next := restored.supply_network.snapshot()
	for system: int in systems:
		if int(next.get(str(system), {}).get("rounds", -1)) != _rounds + 1:
			errors.append("System %d did not complete the first round after restore" % system)
	report.next_network_sha256 = JSON.stringify(next, "", true, true).sha256_text()
	report.next_piracy_sha256 = JSON.stringify(restored.snapshot().piracy, "", true, true).sha256_text()


func _catalog() -> void:
	var dos_ports := 0
	var candidates := 0
	var other_ports := 0
	for system: int in Catalog.DosFlight.Index.SYSTEMS:
		var ports := Catalog.ports_for(system)
		if ports.is_empty():
			continue
		candidates += 1
		var named: Array[int] = []
		for port: int in ports:
			if Catalog.is_dos_site(port):
				named.append(port)
		dos_ports += named.size()
		other_ports += ports.size() - named.size()
		if not named.is_empty():
			systems[system] = named
	report.catalog = {"systems_with_any_ports": candidates, "systems_with_dos_ports": systems.size(),
		"dos_ports": dos_ports, "other_ports": other_ports, "total_ports": dos_ports + other_ports}
	if candidates != 75 or systems.size() != 73 or dos_ports != 330 or other_ports != 42 \
			or not systems.has_all([Catalog.LAVE_SYSTEM, Catalog.SOLAR_SYSTEM]):
		errors.append("Catalog coverage changed")


func _shift(pilot: Flight) -> int:
	var previous := pilot.orbit_time
	pilot.orbit_time += Economy.SUPPLY_INTERVAL
	var start := Time.get_ticks_usec()
	pilot._advance_market_clock(previous)
	var duration := Time.get_ticks_usec() - start
	# Keep the pilot fixed to the rotating dock for an exact comparison on load.
	pilot._hold_docked_pose()
	return duration


# Include escrow on active deliveries. Consumption and unmet demand are per-shift
# figures, whereas production, extraction and deliveries are cumulative counters.
func _inspect_round(pilot: Flight, network: Dictionary, step: int) -> void:
	var record := {"round": step, "consumed": 0, "unmet": 0, "in_transit": {}, "warehouse": {}}
	var cumulative := {"mined": 0, "made": 0, "shipments": 0, "profit": 0}
	var mine_actions := {}
	var external := 0
	var busy := {}
	for good: String in Economy.LOCAL_GOODS:
		record.warehouse[good] = 0
	for system: int in systems:
		var region: Dictionary = network.get(str(system), {})
		if region.get("rounds", -1) != step:
			errors.append("Clock divergence for system %d at step %d" % [system, step])
			continue
		var carrier := int(region.carrier)
		var amount := int(region.households) + carrier
		external += int(region.external)
		if region.households < 0 or carrier < 0:
			errors.append("Negative household or carrier balance at %d, shift %d" % [system, step])
		if step == 0:
			transfers[system] = 0
			consumption[system] = {"consumed": 0, "unmet": 0}
		cumulative.shipments += region.shipments
		cumulative.profit += region.profit
		for key: String in region.ports:
			var port := int(key)
			var firm: Dictionary = region.ports[key]
			for good: String in Economy.LOCAL_GOODS:
				var stock := pilot.market.stock(port, good)
				if stock < 0 or stock > Economy.MAX_STOCK:
					errors.append("Invalid %s at port %d, shift %d" % [good, port, step])
				record.warehouse[good] += stock
				stock_checks += 1
			if firm.cash < 0:
				errors.append("Negative port balance at %d, shift %d" % [port, step])
			if step in [1, _rounds] and Catalog.site(port).specialty == "mining":
				mine_actions[firm.production] = int(mine_actions.get(firm.production, 0)) + 1
			cumulative.mined += firm.mined
			cumulative.made += firm.made
			record.consumed += firm.consumed
			record.unmet += firm.unmet
			amount += firm.cash
			consumption[system].consumed += firm.consumed
			consumption[system].unmet += firm.unmet
		for route: Dictionary in region.routes:
			for endpoint: int in [route.source, route.destination]:
				if busy.has(endpoint) or not region.ports.has(str(endpoint)):
					errors.append("Invalid local reservation at %d, shift %d" % [endpoint, step])
				busy[endpoint] = true
			amount += route.sale
			carrier += int(route.purchase) + int(route.cost)
			record.in_transit[route.good] = int(record.in_transit.get(route.good, 0)) + int(route.quantity)
		if step == 0:
			cash[system] = (Supply.FIRM_CASH + Supply.LABOUR_CASH) * systems[system].size() + Supply.CARRIER_CASH
		if carrier != Supply.CARRIER_CASH or amount != cash[system] + int(region.external):
			errors.append("Unbalanced regional capital or net transfers in system %d at shift %d" % [system, step])
		elif step > 0:
			balances_checked += 1
	_inspect_fleet(pilot, record, busy, external, step)
	# Rebuild the net transfers from dispatches and final settlements, even
	# if money moved between two ports and the global total stayed unchanged.
	for system: int in systems:
		if network.get(str(system), {}).get("external") != transfers.get(system):
			errors.append("Unexplained transfer in system %d, shift %d" % [system, step])
	for field: String in prior:
		record[field] = cumulative[field] - prior[field]
	prior = cumulative
	if not mine_actions.is_empty():
		record.mining_port_decisions = mine_actions
	timeline.append(record)


func _summarize(pilot: Flight, network: Dictionary) -> void:
	var totals := {"shipments": 0, "profit": 0, "mined": 0, "made": 0, "consumed": 0, "unmet": 0}
	var visited := {}
	var active_systems := 0
	var traded := 0
	var examples := {}
	var stocks := 0
	if network.size() != systems.size():
		errors.append("Activated %d systems out of %d" % [network.size(), systems.size()])
	for system: int in systems:
		var ledger: Dictionary = network.get(str(system), {})
		var expected: Array = systems[system]
		if ledger.get("rounds", -1) != _rounds or ledger.get("ports", {}).size() != expected.size():
			errors.append("Incomplete coverage in system %d" % system)
			continue
		active_systems += 1
		totals.shipments += ledger.shipments
		totals.profit += ledger.profit
		if ledger.shipments > 0:
			traded += 1
		var local := {"mined": 0, "made": 0}
		for port: int in expected:
			var station: Dictionary = ledger.ports.get(str(port), {})
			if station.is_empty() or visited.has(port) or station.cash < 0:
				errors.append("Invalid port ledger %d" % port)
				continue
			visited[port] = true
			for field: String in local:
				if station[field] < 0:
					errors.append("Negative %s at port %d" % [field, port])
				local[field] += station[field]
			for good: String in Economy.GOODS:
				var count := pilot.market.stock(port, good)
				if count < 0 or count > Economy.MAX_STOCK:
					errors.append("Invalid %s stock at port %d" % [good, port])
				stocks += 1
		local.merge(consumption[system])
		for field: String in local:
			totals[field] += local[field]
		if system in [Catalog.SOLAR_SYSTEM, Catalog.LAVE_SYSTEM]:
			local.merge({"ports": expected.size(), "shipments": ledger.shipments, "profit": ledger.profit,
				"households": ledger.households, "carrier": ledger.carrier, "external": ledger.external,
				"routes": ledger.routes.size(), "history": ledger.history})
			examples["Sol" if system == Catalog.SOLAR_SYSTEM else "Lave"] = local
	var extracted := 0
	var deposits: Dictionary = pilot.mining.snapshot().get("sector_reserves", {})
	for key: String in deposits:
		extracted += int(Catalog.site(int(key)).reserve) - int(deposits[key])
		if deposits[key] < 3:
			errors.append("Deposit exhausted at site %s" % key)
	if extracted != totals.mined:
		errors.append("Physical extraction differs from mining reports")
	report.coverage = {"systems": active_systems, "regional_balances_checked": balances_checked,
		"deposits_used": deposits.size(), "physical_extraction": extracted, "ports": visited.size(), "stock_counts_checked": stocks,
		"systems_with_shipments": traded}
	report.coverage.local_stock_checks_including_start = stock_checks
	report.coverage.interstellar_routes_checked = routes_checked
	report.coverage.interstellar_balances_checked = _rounds
	if balances_checked != systems.size() * _rounds or stock_checks != visited.size() * Economy.LOCAL_GOODS.size() * (_rounds + 1):
		errors.append("Missing regional inspections")
	_summarize_fleet(pilot)
	report.totals = totals
	report.examples = examples
	for field in ["mined", "made", "consumed", "shipments"]:
		if _rounds >= 24 and totals[field] <= 0:
			errors.append("No activity in %s" % field)


func _compare(pilot: Flight, restored: Flight, stage: String) -> bool:
	var original := pilot.snapshot()
	var replay := restored.snapshot()
	if original == replay and original.get("supply_network") == pilot.supply_network.snapshot() \
			and original.get("piracy") is Dictionary:
		return true
	var different := []
	for field: String in original:
		if not replay.has(field) or original[field] != replay[field]:
			different.append(field)
	errors.append("Divergence at %s: %s" % [stage, different])
	return false


# A ship can be reused as soon as the previous contract closes. Comparing
# successive contracts avoids counting the same lot once per shift.
func _new_booking(order: Dictionary) -> bool:
	var previous: Dictionary = active.get(order.ship, {})
	if previous.is_empty() or order.turns > previous.turns:
		return true
	for field: String in ["source", "destination", "good", "quantity", "purchase", "sale", "cost", "profit"]:
		if order[field] != previous[field]:
			return true
	return false


func _inspect_fleet(pilot: Flight, record: Dictionary, busy: Dictionary, external: int, step: int) -> void:
	var fleet: RefCounted = pilot.get("piracy")
	if fleet == null:
		errors.append("No interstellar simulation")
		return
	var current := {}
	var closed := active.duplicate()
	var invested := 0
	var units := 0
	var escrow := 0
	var lots := {}
	var loot_units := 0
	var departures := 0
	for order: Dictionary in fleet.routes:
		var ship := int(order.ship)
		var src := int(order.source)
		var dst := int(order.destination)
		var home := Catalog.system_of_site(src)
		var next := Catalog.system_of_site(dst)
		if ship < 1 or ship > Piracy.CAPACITY or current.has(ship) or fleet.replacements.has(str(ship)):
			errors.append("Ship %d is double-booked or awaiting replacement at shift %d" % [ship, step])
			return
		if busy.has(src) or busy.has(dst):
			errors.append("A port is on multiple contracts at shift %d" % step)
			return
		busy[src] = true
		busy[dst] = true
		if src not in systems.get(home, []) or dst not in systems.get(next, []) or home == next \
				or Catalog.jump_distance(home, next, pilot.legacy_galaxy()) > Matcher.MAX_RANGE:
			errors.append("Invalid interstellar connection %d to %d at shift %d" % [src, dst, step])
			return
		if order.good not in Economy.LOCAL_GOODS or order.quantity < 1 or order.quantity > Matcher.MAX_LOT \
				or order.turns < 0 or order.turns > 6 or order.purchase <= 0 or order.cost <= 0 \
				or order.profit <= 0 or order.sale != order.purchase + order.cost + order.profit:
			errors.append("Invalid contract on ship %d at shift %d" % [ship, step])
			return
		if _new_booking(order):
			departures += 1
			loaded_units += int(order.quantity)
			transfers[home] += order.purchase + order.cost
			transfers[next] -= order.sale
			dispatched += 1
			ships[ship] = true
			ports_used[src] = true
			ports_used[dst] = true
			systems_used[home] = true
			systems_used[next] = true
			lanes[Vector2i(home, next)] = true
			goods_dispatched[order.good] = int(goods_dispatched.get(order.good, 0)) + int(order.quantity)
		else:
			closed.erase(ship)
			if order.turns != maxi(int(active[ship].turns) - 1, 0):
				errors.append("Ship %d skipped a shift" % ship)
		current[ship] = order.duplicate()
		units += int(order.quantity)
		invested += int(order.purchase) + int(order.cost)
		escrow += int(order.sale)
		lots[order.good] = int(lots.get(order.good, 0)) + int(order.quantity)
		routes_checked += 1
	if int(fleet.capital) < 0 or int(fleet.capital) + invested != CAPITAL:
		errors.append("Interstellar capital diverged at shift %d" % step)
	if int(fleet.capital) + external + escrow != CAPITAL:
		errors.append("Global capital, regional transfers and escrow diverged at shift %d" % step)
	var expected := {}
	var refitted := 0
	for key: String in repairs:
		if repairs[key] == 1:
			refitted += 1
		else:
			expected[key] = repairs[key] - 1
	var arrivals := {}
	var recovered := 0
	var losses := 0
	for ship: int in closed:
		var lot: Dictionary = closed[ship]
		if lot.turns > 1:
			errors.append("Early closure for ship %d at shift %d" % [ship, step])
		transfers[Catalog.system_of_site(lot.destination)] += lot.profit
		if fleet.replacements.has(str(ship)):
			expected[str(ship)] = Piracy.REFIT
			losses += 1
			lost_units += int(lot.quantity)
		else:
			recovered += int(lot.quantity)
			arrivals[lot.good] = int(arrivals.get(lot.good, 0)) + int(lot.quantity)
	if expected != fleet.replacements or current.size() + expected.size() > Piracy.CAPACITY:
		errors.append("Unexplained fleet downtime at shift %d" % step)
	repairs = expected
	returned += refitted
	var goods := {}
	for key: String in fleet.loot:
		var port := int(key)
		if not Havens.is_haven(port) or port not in systems.get(Catalog.system_of_site(port), []):
			errors.append("Unknown recovered cargo depot %s" % key)
		for good: String in fleet.loot[key]:
			var amount := int(fleet.loot[key][good])
			if good not in Economy.LOCAL_GOODS or amount <= 0:
				errors.append("Invalid recovered %s stock at %d" % [good, port])
			goods[good] = int(goods.get(good, 0)) + amount
			loot_units += amount
	for good: String in Economy.LOCAL_GOODS:
		var seized := int(goods.get(good, 0)) - int(previous_goods.get(good, 0))
		if seized < 0 or seized > int(arrivals.get(good, 0)):
			errors.append("Unexplained %s in pirate depots at shift %d" % [good, step])
	previous_goods = goods
	var stolen := loot_units - prior_loot
	prior_loot = loot_units
	delivered_units += recovered - stolen
	var now := {"delivered": int(fleet.total), "lost": int(fleet.lost), "robbed": int(fleet.robbed)}
	var row := {"available_capital": fleet.capital, "invested": invested, "escrow": escrow,
		"net_regional_transfers": external, "departures": departures, "in_flight": current.size(),
		"cargo": lots, "replacements": repairs.size(), "returned": refitted, "loot": loot_units,
		"delivered_units": recovered - stolen, "stolen_units": stolen}
	for field: String in now:
		row[field] = now[field] - last[field]
		if row[field] < 0:
			errors.append("Interstellar %s counter decreased at shift %d" % [field, step])
	if losses != row.lost or closed.size() != row.delivered + row.robbed + row.lost \
			or dispatched != current.size() + now.delivered + now.lost + now.robbed:
		errors.append("Unexplained freight outcomes at shift %d" % step)
	if stolen < row.robbed or stolen > Matcher.MAX_LOT * row.robbed \
			or row.delivered_units < row.delivered or row.delivered_units > Matcher.MAX_LOT * row.delivered \
			or loaded_units != units + delivered_units + lost_units + loot_units:
		errors.append("Unexplained cargo volume at shift %d" % step)
	for field: String in peaks:
		peaks[field] = maxi(peaks[field], row[field])
	capital_floor = mini(capital_floor, fleet.capital)
	last = now
	active = current
	record["interstellar"] = row


func _summarize_fleet(pilot: Flight) -> void:
	var fleet: RefCounted = pilot.get("piracy")
	var final: Dictionary = timeline[-1].interstellar
	var stores := {}
	for key: String in fleet.loot:
		stores[key] = {"port": Catalog.site(int(key)).name, "goods": fleet.loot[key].duplicate()}
	report.interstellar = {"departures": dispatched, "delivered": last.delivered, "lost": last.lost,
		"robbed": last.robbed, "in_flight": active.size(), "cargo_in_transit": final.cargo,
		"units_dispatched_by_good": goods_dispatched, "units_dispatched": loaded_units,
		"units_lost": lost_units, "units_delivered": delivered_units, "ships_returned": returned,
		"capacity": Piracy.CAPACITY, "initial_capital": CAPITAL, "available_capital": fleet.capital,
		"minimum_available_capital": capital_floor, "invested": final.invested, "escrow": final.escrow,
		"net_regional_transfers": final.net_regional_transfers, "peaks": peaks, "ships_used": ships.size(),
		"systems_used": systems_used.size(), "ports_used": ports_used.size(), "directional_system_pairs": lanes.size(),
		"replacements": fleet.replacements.duplicate(), "loot_units": final.loot, "loot_by_port": stores}
	if _rounds >= 24 and (dispatched == 0 or last.delivered == 0 or systems_used.size() < 2):
		errors.append("The interstellar market did not operate")
