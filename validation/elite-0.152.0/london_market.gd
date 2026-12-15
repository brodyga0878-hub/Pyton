extends SceneTree
## Controlled shock test, isolated warehouses. No simulated pilot trades.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const SOL := C.SOLAR_SYSTEM
var london := C.dos_target(SOL, 6)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(2)
		return
	var cases := {"unchanged": _study(-1), "shortage": _study(0), "surplus": _study(96)}
	var low: Array = cases.shortage
	var high: Array = cases.surplus
	var base: Array = cases.unchanged
	var restored := false
	var seen_incoming := false
	for entry: Dictionary in low:
		if seen_incoming and entry.ice > 0:
			restored = true
		if entry.incoming > 0:
			seen_incoming = true
	var valid: bool = low[0].bid > base[0].bid and base[0].bid > high[0].bid and restored \
		and low[0].ice == 0 and high[0].ice == 96 and low[0].bid > low[-1].bid \
		and high.all(func(r: Dictionary) -> bool: return r.incoming == 0)
	var report := {"version": ProjectSettings.get_setting("application/config/version"),
		"scope": "Simultaneous independent Sol scenarios at 300s intervals. Only initial London ice stocks are altered.",
		"valid": valid, "port": london, "cases": cases}
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ", true, true) + "\n")
	file.close()
	print("London demand and recovery ", valid)
	quit(int(not valid))


func _study(amount: int) -> Array:
	var f := Flight.new()
	f.start_solar_voyage()
	var events := []
	if amount >= 0:
		f.market.change_stock(london, "ice", amount - f.market.stock(london, "ice"))
	f.supply_network.activate(SOL)
	for turn in range(13):
		var system: Dictionary = f.supply_network.snapshot()[str(SOL)]
		var incoming := 0
		var dispatches := []
		for lot: Dictionary in system.routes:
			if lot.destination == london and lot.good == "ice":
				incoming += int(lot.quantity)
				dispatches.append({"from": C.site(lot.source).name, "remaining_shifts": lot.turns,
					"purchase": lot.purchase, "sale": lot.sale, "cost": lot.cost, "profit": lot.profit})
		events.append({"shift": turn, "ice": f.market.stock(london, "ice"), "incoming": incoming,
			"shipments": dispatches, "activity": system.ports[str(london)].production,
			"bid": f.market.trade_value(london, "ice", "sell", 1, f.market_profile(london))})
		if turn < 12:
			var before := f.orbit_time
			f.orbit_time += 300.0
			f._advance_market_clock(before)
	return events
