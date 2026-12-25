extends SceneTree
# Economic standstill in Diso. Take a cargo of power cells from the newly
# built station to its customer, then compare selling and keeping the cargo.
const C := preload("res://scripts/sector_catalog.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const GOODS := "power_cells"
const DISO := C.LAVE_SYSTEM + 1
var stats := {"checkpoints":[]}


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	if not _scenario(folder.path_join("Elite-0.163.0-Supply.zip")):
		printerr("Power cell supply failed ", stats)
		quit(1)
		return
	print(JSON.stringify(stats))
	var file := FileAccess.open(folder.path_join("supply.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(stats, "  ", true) + "\n")
	file.close()
	quit(0)


func _scenario(path: String) -> bool:
	var pilot := Lave.create()
	pilot.credits = 50000
	if not pilot.territory.act(pilot,"charter"):
		return false
	for day in [1,3,7]:
		pilot._advance_world_calendar(day * 86400.0 - pilot.orbit_time)
		pilot._hold_docked_pose()
		var loaded := Flight.new()
		if not loaded.restore(Session._parse_save(Session._state_bytes(pilot.snapshot()))):
			return false
		pilot = loaded
		stats.checkpoints.append({"day":day,"wars":_sum(pilot,"wars"),"captures":_sum(pilot,"captures"),"output_t":_sum(pilot,"made")})
		if day != 1:
			continue
		var copy := Flight.new()
		if not copy.restore(pilot.snapshot()) or not _voyage(copy, path):
			return false
	return stats.checkpoints.back().output_t > 0 and stats.checkpoints.back().wars == stats.checkpoints[0].wars


func _voyage(flight: Flight, path: String) -> bool:
	var port: int = C.ports_for(DISO)[0]
	if not flight.territory.act(flight, "territory_route") or not _jump(flight,C.TERRITORY_SYSTEMS[0]) or not _dock(flight,C.FIRST_TERRITORY_SITE):
		return false
	var cash := flight.credits
	if not flight.market_trade(GOODS,"buy",8):
		return false
	stats.purchase = cash - flight.credits
	flight.service_action("jump_refuel")
	flight.service_action("refuel")
	flight.plan_jump(DISO)
	if not _jump(flight,DISO) or not _dock(flight,port):
		return false
	var report := Session.new().export_report(flight.snapshot(), path)
	if not report.ok or report.flight_state_source != "live":
		return false
	var wars := _sum(flight,"wars")
	for sell: bool in [false,true]:
		var branch := Flight.new()
		if Import.load_report(path, branch.restore) != OK or branch.mining.cargo_amount(GOODS) != 8:
			return false
		cash = branch.credits
		if sell:
			if not branch.market_trade(GOODS,"sell",8):
				return false
			stats.sale = branch.credits - cash
		branch._advance_world_calendar(3600.0)
		branch._hold_docked_pose()
		stats["sell_wars" if sell else "keep_wars"] = _sum(branch,"wars")
		if (_sum(branch,"wars") > wars) != sell or branch.mining.cargo_amount(GOODS) != (0 if sell else 8) or not Flight.new().restore(branch.snapshot()):
			return false
	return stats.sale > stats.purchase


func _sum(flight: Flight, key: String) -> int:
	var total := 0
	for row: Dictionary in flight.territory.snapshot().rows:
		total += int(row[key])
	return total


func _jump(flight: Flight, destination: int) -> bool:
	if not Fixture.depart(flight):
		return false
	flight.change_throttle(0.18)
	for _frame in range(1800):
		if flight.jump_status(destination).ok:
			break
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not flight.start_jump():
		return false
	for _frame in range(360):
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if flight.jump_seconds_left <= 0.0:
			return flight.system_id == destination
	return false


func _dock(flight: Flight, port: int) -> bool:
	if not flight.select_target(port):
		return false
	flight.set_autopilot(true)
	for _frame in range(9600):
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if not flight.autopilot:
			return flight.docked == port
	return false
