extends SceneTree
## Attribute unfilled demand to isolated or connected ports. Replay the same
## day as the survey using the actual per-port results, not simulated prices.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const COUNT := 288


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(2)
		return
	var f := Flight.new()
	var by_system := {}
	for system: int in C.DosFlight.Index.SYSTEMS:
		var ids := C.ports_for(system).filter(C.is_dos_site)
		if ids.is_empty():
			continue
		f.cartography.mark_discovered(system, 0.0)
		f.supply_network.activate(system)
		by_system[str(system)] = {"name": C.system(system).name, "ports": ids.size(),
			"met": 0, "missing": 0, "first_shortage_minute": -1, "shipments": 0, "empty": {}}
	var connected := {"met": 0, "missing": 0}
	var isolated := {"met": 0, "missing": 0}
	var systems := {}
	for i in range(COUNT):
		var before := f.orbit_time
		f.orbit_time += Economy.SUPPLY_INTERVAL
		f._advance_market_clock(before)
		systems = f.supply_network.snapshot()
		for key: String in systems:
			var row: Dictionary = by_system[key]
			var bucket := connected if row.ports > 1 else isolated
			for office: Dictionary in systems[key].ports.values():
				row.met += office.consumed
				row.missing += office.unmet
				bucket.met += office.consumed
				bucket.missing += office.unmet
				if office.unmet > 0 and row.first_shortage_minute < 0:
					row.first_shortage_minute = (i + 1) * 5
	var empty := {}
	for good: String in Economy.LOCAL_GOODS:
		empty[good] = 0
	for key: String in systems:
		var row: Dictionary = by_system[key]
		row.shipments = systems[key].shipments
		for id: String in systems[key].ports:
			for good: String in Economy.LOCAL_GOODS:
				if f.market.stock(int(id), good) == 0:
					row.empty[good] = 1 + int(row.empty.get(good, 0))
					empty[good] += 1
	var results := {"version": ProjectSettings.get_setting("application/config/version"), "rounds": COUNT,
		"scope": "One market day without a pilot. Counts of empty shelves are end-of-day observations, not causes.",
		"single_DOS_port": isolated, "multiple_DOS_ports": connected, "empty_shelves": empty, "by_system": by_system,
		"day_snapshot_sha256": JSON.stringify(systems, "", true, true).sha256_text()}
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		quit(2)
		return
	file.store_string(JSON.stringify(results, "  ", true, true) + "\n")
	file.close()
	print(isolated, " ", connected, " ", empty)
	quit()
