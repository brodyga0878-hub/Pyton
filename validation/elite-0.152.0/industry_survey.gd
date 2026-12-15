extends SceneTree
## Simultaneous discovery of every DOS port system on the starter pilot.
## No travel, manual orders, full campaign events or Android runtime are simulated.
## Pass one absolute path after -- for the JSON report.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Session := preload("res://scripts/session_io.gd")
var _rounds := 24

var systems := {}
var cash := {}
var consumption := {}
var balances_checked := 0
var timeline := []
var prior := {"mined": 0, "made": 0, "shipments": 0, "profit": 0}
var report := {}
var errors: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[1].is_valid_int():
		_rounds = int(args[1])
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
	if Flight.SAVE_SCHEMA != 90 or pilot.docked < 0 or Economy.SUPPLY_INTERVAL != 300.0:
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
	var bytes := Session._state_bytes(pilot.snapshot())
	report.save_bytes = bytes.size()
	report.network_bytes = JSON.stringify(network, "", true, true).to_utf8_buffer().size()
	var restored := Flight.new()
	if bytes.is_empty() or not restored.restore(Session._parse_save(bytes)):
		errors.append("Failed to load the full game state through the JSON save codec")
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
	for good: String in Economy.LOCAL_GOODS:
		record.warehouse[good] = 0
	for system: int in systems:
		var region: Dictionary = network.get(str(system), {})
		if region.get("rounds", -1) != step:
			errors.append("Clock divergence for system %d at step %d" % [system, step])
			continue
		var amount := int(region.households) + int(region.carrier)
		if step == 0:
			consumption[system] = {"consumed": 0, "unmet": 0}
		cumulative.shipments += region.shipments
		cumulative.profit += region.profit
		for key: String in region.ports:
			var port := int(key)
			var firm: Dictionary = region.ports[key]
			for good: String in Economy.LOCAL_GOODS:
				record.warehouse[good] += pilot.market.stock(port, good)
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
			amount += route.sale
			record.in_transit[route.good] = int(record.in_transit.get(route.good, 0)) + int(route.quantity)
		if step == 0:
			cash[system] = amount
		elif region.external != 0 or amount != cash[system]:
			errors.append("Money balance changed for system %d at step %d" % [system, step])
		else:
			balances_checked += 1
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
	report.totals = totals
	report.examples = examples
	for field in ["mined", "made", "consumed", "shipments"]:
		if totals[field] <= 0:
			errors.append("No activity in %s" % field)


func _compare(pilot: Flight, restored: Flight, stage: String) -> bool:
	var original := pilot.snapshot()
	var replay := restored.snapshot()
	if original == replay and original.get("supply_network") == pilot.supply_network.snapshot():
		return true
	var different := []
	for field: String in original:
		if not replay.has(field) or original[field] != replay[field]:
			different.append(field)
	errors.append("Divergence at %s: %s" % [stage, different])
	return false
