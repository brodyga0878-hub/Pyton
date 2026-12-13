extends SceneTree
## Run outside the game project with Godot --headless --path orbit-relay --script <absolute path>.
## Isolated simulation of the background calendar, without player input or flight dynamics.

const Flight := preload("res://scripts/flight_sim.gd")
const CHECKPOINTS := [0, 300, 600, 1200, 1800, 3600, 7200, 21600, 86400, 604800, 2592000]


func _initialize() -> void:
	var pilot := Flight.new()
	var direct := Flight.new()
	var failed := false
	for second: int in CHECKPOINTS:
		pilot._advance_world_calendar(second - pilot.orbit_time)
		var checkpoint := pilot.snapshot()
		var cold := Flight.new()
		var restored := cold.restore(JSON.parse_string(JSON.stringify(checkpoint, "", true, true)))
		var report := _report(pilot)
		report["restored"] = restored and _report(cold) == _report(pilot)
		if second == 86400:
			direct._advance_world_calendar(second)
			report["direct_day_matches"] = _report(direct) == _report(pilot)
		print(JSON.stringify(report))
		if not report.restored or not report.get("direct_day_matches", true):
			failed = true
		if restored:
			pilot = cold
	quit(1 if failed else 0)


func _report(pilot: Flight) -> Dictionary:
	var industry := pilot.interstate_industry_status()
	var energy := pilot.industrial_power_status()
	var exports := pilot.industrial_export_status()
	var accounts := pilot.state_finance_status()
	var colonies := 0
	for faction in pilot.faction_strategy_status():
		colonies += faction.completed_ports.size()
	return {
		"epoch": pilot.orbit_time, "colonies": colonies, "ore_shipments": industry.npc.completed,
		"ore_phase": industry.npc.phase, "ore": industry.ore, "energy": industry.power,
		"plant": industry.factory_phase, "produced": industry.produced, "energy_shipments": energy.completed,
		"energy_phase": energy.phase, "export_shipments": exports.completed, "export_phase": exports.phase,
		"helion": accounts.treasuries[0].balance, "velar": accounts.treasuries[1].balance,
		"player_order_possible": industry.can_accept, "receipts": pilot.industrial_ledger_status().recorded_count,
	}
