extends SceneTree
## Real deliveries, warehouse reservations, diplomatic decisions and recovery.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const D := preload("res://scripts/thargoid_diplomacy.gd")
const Council := preload("res://scripts/hive_council.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const SHIFT := 300.0
var checks := 0
var failures := 0


func _initialize() -> void:
	_choices()
	_automated()
	_migration()
	print("Hive council: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		printerr(label)
		failures += 1
	return value


func _run(sim: Flight, shifts: int) -> void:
	sim._advance_world_calendar(SHIFT * shifts)
	sim._hold_docked_pose()


func _league() -> Flight:
	var sim := Flight.new()
	sim.credits = 5000
	sim.system_id = C.VELAR_SYSTEM
	sim.target = D.HUMAN[1]
	sim.frame.reset_on_arrival()
	sim._dock()
	return sim


func _copy(sim: Flight) -> Flight:
	var report := Session.new().export_report(sim.snapshot(), "user://council.zip")
	var copy := Flight.new()
	if not _check(report.ok and report.flight_state_source == "live" and Import.load_report(report.path, copy.restore) == OK, "Report round-trip"):
		return sim
	_check(copy.hive_council.snapshot() == sim.hive_council.snapshot() and copy.diplomacy.snapshot() == sim.diplomacy.snapshot(), "All commitments restored")
	return copy


func _choices() -> void:
	var pilot := _league()
	_check(pilot.market_trade("medical", "buy", 1) and pilot.market_trade("alloys", "buy", 1), "Prepare both forms of aid")
	_check(not pilot.hive_council.act(pilot, "hive_shield") and pilot.hive_council.snapshot().is_empty(), "Shipyard needed")
	_run(pilot, 11)
	var state := pilot.snapshot()
	_check(pilot.hive_council.status(pilot).text.contains("Война") and pilot.hive_council.status(pilot).text.contains("-23"), "League war")
	_check(pilot.hive_council.act(pilot, "hive_next") and not pilot.hive_council.act(pilot, "hive_aid")
		and pilot.hive_council.act(pilot, "hive_next") and state == pilot.snapshot(), "No remote donation to another corridor")
	var passive := Flight.new()
	var patrol := Flight.new()
	_check(passive.restore(state) and patrol.restore(state), "Restore decision")
	_run(passive, 4)
	_check(passive.diplomacy_status().rows[1].phase == "Блокада", "League blockade without intervention")
	_check(patrol.hive_council.act(patrol, "hive_shield") and not patrol.hive_council.act(patrol, "hive_shield")
		and not patrol.hive_council.act(patrol, "hive_aid") and patrol.mining.cargo_amount("alloys") == 0
		and patrol.mining.cargo_amount("medical") == 1, "One paid drone deployment")
	_check(patrol.diplomacy_status().rows[1].phase == "Война", "Escort is not a truce")
	patrol = _copy(patrol)
	_run(patrol, 4)
	_check(patrol.diplomacy_status().rows[1].phase == "Перемирие" and patrol.diplomacy._rows[1].wins == 0, "Drones avert the blockade")
	_check(patrol.hive_council.protecting(1, 19) and not patrol.hive_council.protecting(1, 20)
		and not patrol.hive_council.protecting(0, 15), "Eight shifts on the right route")
	_check(pilot.hive_council.act(pilot, "hive_aid") and pilot.mining.cargo_amount("medical") == 0
		and pilot.diplomacy_status().rows[1].phase == "Перемирие" and pilot.diplomacy.first_partner == -1, "Immediate humanitarian truce without stealing first contact")
	_check(not pilot.hive_council.act(pilot, "hive_aid") and not pilot.hive_council.act(pilot, "hive_claim"), "No premature claim")
	pilot = _copy(pilot)
	_run(pilot, 13)
	_check(not pilot.hive_council.act(pilot, "hive_claim"), "The outbound freight is not a return payment")
	_run(pilot, 1)
	_check(pilot.market.stock(D.HUMAN[1], "sterile_kits") == 1 and Council._reserve(pilot.hive_council._rows[1]) == 2,
		"Three tonnes split between the depot and terminal")
	pilot = _copy(pilot)
	var space := pilot.mining.free_capacity()
	_check(pilot.mining.insert_cargo("ore", space) and not pilot.hive_council.act(pilot, "hive_claim")
		and pilot.mining.remove_cargo("ore", space), "Keep reservation until hold is free")
	_check(pilot.hive_council.act(pilot, "hive_claim") and pilot.mining.cargo_amount("sterile_kits") == 2
		and Council._reserve(pilot.hive_council._rows[1]) == 0, "A single, fully debited delivery")
	pilot = _copy(pilot)
	_check(not pilot.hive_council.act(pilot, "hive_claim"), "Reload cannot multiply the shipment")


func _automated() -> void:
	var wait := Flight.new()
	var split := Flight.new()
	_run(wait, 288)
	for tick in range(1, 289):
		_run(split, 1)
		for id in 2:
			var row: Dictionary = split.hive_council._rows[id]
			var stock := Council._reserve(row)
			_check(stock >= 0 and stock <= Council.STORAGE and row.level <= Council._eligible_level(split.thargoids, id),
				"Real materials and cities at %d / %d" % [tick, id])
		if tick in [36, 66, 100, 150, 210]:
			split = _copy(split)
	_check(wait.market.snapshot() == split.market.snapshot() and wait.diplomacy.snapshot() == split.diplomacy.snapshot()
		and wait.hive_council.snapshot() == split.hive_council.snapshot(), "One day in either clock mode")
	var row0: Dictionary = split.hive_council._rows[0]
	var row1: Dictionary = split.hive_council._rows[1]
	_check(row0.level == 3 and row1.level == 3 and row0.clinics > 0 and row0.watches > 0 and row1.watches > 0,
		"New cities, medical production and automatic response to piracy")
	var raw := split.snapshot()
	for key in ["level", "clinics", "request", "losses", "until", "ready", "claimed", "received", "last", "serial", "result"]:
		var corrupt := raw.duplicate(true)
		corrupt.hive_council.rows[0][key] = "bogus" if key == "result" else 9999
		_check(not split.restore(corrupt) and raw == split.snapshot(), "Reject malformed " + key)
	for key in ["losses", "claimed", "received", "clock"]:
		var corrupt := raw.duplicate(true)
		if key == "clock":
			corrupt.hive_council.clock -= 1
		else:
			corrupt.hive_council.rows[0][key] += 1 if key != "received" else -5
		_check(not split.restore(corrupt) and raw == split.snapshot(), "Reject inconsistent " + key)


func _migration() -> void:
	var pilot := _league()
	_run(pilot, 11)
	_check(pilot.market_trade("medical", "buy", 1), "Prepare migrated pilot")
	var old := pilot.snapshot()
	old.schema = 95
	for field in ["hive_council", "territory", "cartels", "company"]:
		old.erase(field)
	var copy := Flight.new()
	if not _check(copy.restore(old) and copy.hive_council.snapshot().is_empty(), "Load prior schema"):
		return
	_check(copy.hive_council.act(copy, "hive_aid") and not copy.hive_council.snapshot().is_empty(), "Immediate action before next tick")
	copy = _copy(copy)
	_check(copy.hive_council._rows[1].request > 0 and copy.hive_council._clock == 11, "Immediate commitment persists")
