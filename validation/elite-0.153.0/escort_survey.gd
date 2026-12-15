extends SceneTree
## Controlled comparisons at identical times, using the route in the live test.
## The times are independent counterfactuals, not 10,000 sequential shipments.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Start := preload("res://scripts/lave_voyage.gd")
const P := preload("res://scripts/piracy.gd")
const E := preload("res://scripts/port_economy.gd")
const N := 10000
const TARGET := 949736


func _initialize() -> void:
	var pilot := Start.create()
	pilot.cartography.mark_discovered(TARGET, 0)
	pilot.supply_network.activate(TARGET)
	var port := P.Havens.port_for(TARGET)
	pilot.market.change_stock(pilot.docked, "medical", E.MAX_STOCK)
	pilot.market.change_stock(port, "medical", -pilot.market.stock(port, "medical"))
	pilot.orbit_time += E.SUPPLY_INTERVAL
	pilot._advance_market_clock(0)
	if pilot.piracy.routes.size() != 1:
		quit(1)
		return
	var route: Dictionary = pilot.piracy.routes.front()
	if route.source != pilot.docked or route.destination != port or route.good != "medical":
		quit(2)
		return
	var unguarded := P.new()
	# Only the hiring budget is seeded for this isolated protection comparison.
	pilot.credits = 150
	if not pilot.piracy_action("hire") or pilot.credits != 0:
		quit(3)
		return
	var defended := P.new()
	defended.victory(TARGET)
	var totals := {}
	var worse := 0
	var cases := {"unprotected": unguarded, "hire_at_origin": pilot.piracy, "victory_at_destination": defended}
	var rank := ["safe", "robbed", "lost"]
	for tag: String in cases:
		totals[tag] = {"safe": 0, "robbed": 0, "lost": 0}
	for i in range(3, 3 + N):
		var baseline := 0
		for tag: String in cases:
			var code: String = cases[tag]._raid(route, E.SUPPLY_INTERVAL * i)
			totals[tag][code] += 1
			if tag == "unprotected":
				baseline = rank.find(code)
			elif rank.find(code) > baseline:
				worse += 1
	var ports := []
	for id: int in P.Havens.PORTS:
		var base := P.Havens.port_for(id)
		ports.append({"system_id": id, "system": C.system(id).name, "port": base, "name": C.site(base).name})
	var result := {"version": ProjectSettings.get_setting("application/config/version"), "cases_per_scenario": N,
		"route": route, "worse_with_protection": worse, "outcomes": totals, "ports": ports,
		"scope": "Counterfactual arrival shifts 3..10002 with the same booked cargo. Fixed protection at arrival. No intervening economic ticks."}
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string(JSON.stringify(result, "\t") + "\n")
	out.close()
	print(totals)
	quit(1 if worse or totals.unprotected.safe >= totals.hire_at_origin.safe else 0)
