extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Power := preload("res://scripts/industrial_power_supply.gd")
const Procurement := preload("res://scripts/interstate_procurement.gd")
const SessionIO := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const FIRST_ORE_ARRIVAL := Procurement.FIRST_DEPARTURE + Procurement.TRANSIT_SECONDS + 0.125

var _checks := 0
var _failures: Array[String] = []
var _workspace := "user://trade-diagnostics-%d" % OS.get_process_id()


func _initialize() -> void:
	if _expect(not FileAccess.file_exists(SessionIO.SAVE_PATH) and not FileAccess.file_exists(SessionIO.BACKUP_PATH),
			"Use isolated user data for the exact report fallback checks"):
		_test_live_and_fallback()
		_cleanup()
	for message: String in _failures:
		printerr(message)
	print("Trade diagnostics: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_live_and_fallback() -> void:
	var io := SessionIO.new()
	var idle := _report(io, Flight.new().snapshot(), "idle.zip")
	_expect(idle.get("flight_state_source") == "live" and not idle.has("industrial_trade"),
		"An idle voyage omits empty trade metadata")
	var power_flight := _shortage(0)
	var cargo := power_flight.industrial_power_status()
	var receipts := power_flight.industrial_ledger_status()
	if not _expect(cargo.loaded == Power.LOT and receipts.count == 1,
			"Actual ore delivery and power procurement produce a receipt and a frozen outbound load"):
		return
	var live := _report(io, power_flight.snapshot(), "loaded-power.zip")
	var live_trade: Dictionary = live.get("industrial_trade", {})
	var live_receipts: Dictionary = live_trade.get("receipts", {})
	var last_receipt: Dictionary = live_receipts.get("latest", {})
	_expect(live.get("flight_state_source") == "live" and live_receipts.get("retained_count") == 1
		and live_receipts.get("gross") == receipts.gross and live_receipts.get("duty") == receipts.duty
		and live_receipts.get("net") == receipts.net and last_receipt.get("kind") == "ore_npc"
		and last_receipt.get("lot") == Procurement.LOT and last_receipt.get("sequence") == 1,
		"Report metadata shows the actual validated receipt and its exact financial totals")
	var pending: Array = live_trade.get("npc_cargo", [])
	_expect(pending.size() == 1 and pending[0].good == Power.GOOD and pending[0].loaded == Power.LOT
		and pending[0].reserved == cargo.reserved and pending[0].reserved_duty == cargo.reserved_duty
		and not live_trade.has("player_power_tender"),
		"The diagnostic breakdown keeps the booked NPC duty and credits separate from a settled invoice")
	var resumed := Flight.new()
	_expect(Import.load_report(_workspace.path_join("loaded-power.zip"), resumed.restore) == OK
		and resumed.industrial_power_status() == cargo and resumed.industrial_ledger_status() == receipts,
		"The existing ZIP reader restores the unchanged flight payload alongside optional metadata")

	var tender_flight := _shortage(Power.DEMAND_STOCK_LIMIT + 2)
	if not _expect(tender_flight.pilot_power_tender_action("accept") and tender_flight.station_services_available(),
			"Accept the power tender at the normal departure terminal"):
		return
	var tender := tender_flight.pilot_power_tender_status()
	if not _expect(SessionIO.save_state(tender_flight.snapshot()) == OK and SessionIO.save_state(power_flight.snapshot()) == OK,
			"Write different valid autosave and backup states for the capture selection test"):
		return
	var invalid := power_flight.snapshot()
	invalid["schema"] = -1
	var autosave := _report(io, invalid, "autosave.zip")
	_expect(autosave.get("flight_state_source") == "autosave" and autosave.get("industrial_trade") == live_trade,
		"Fallback diagnostics summarize the actual autosave selected for the archive")
	var broken := FileAccess.open(SessionIO.SAVE_PATH, FileAccess.WRITE)
	if not _expect(broken != null, "Replace only the autosave with an invalid file"):
		return
	broken.store_string("bad autosave")
	broken.close()
	var backup := _report(io, invalid, "backup.zip")
	var backup_trade: Dictionary = backup.get("industrial_trade", {})
	var booked: Dictionary = backup_trade.get("player_power_tender", {})
	_expect(backup.get("flight_state_source") == "backup" and not backup_trade.has("npc_cargo")
		and booked.get("id") == tender.id and booked.get("deadline") == tender.deadline
		and booked.get("reserved") == tender.reserved and booked.get("duty") == tender.duty,
		"Backup metadata shows the exact tender deadline and reserve from that voyage")
	var recovered := Flight.new()
	_expect(Import.load_report(_workspace.path_join("backup.zip"), recovered.restore) == OK
		and recovered.pilot_power_tender_status() == tender,
		"Imported fallback ZIP keeps the original payable tender and deadline")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SessionIO.BACKUP_PATH))
	var journal := _report(io, invalid, "journal-only.zip")
	_expect(journal.get("flight_state_source") == "none" and not journal.has("industrial_trade"),
		"Journal-only diagnostics cannot include trade details from rejected input")


func _shortage(power_count: int) -> Flight:
	var pilot := Flight.new()
	var previous: int = pilot.market.stock(Power.DESTINATION, Power.GOOD)
	pilot.market.change_stock(Power.DESTINATION, Power.GOOD, power_count - previous)
	pilot._advance_world_calendar(FIRST_ORE_ARRIVAL)
	return pilot


func _report(io: SessionIO, state: Dictionary, name: String) -> Dictionary:
	var exported := io.export_report(state, _workspace.path_join(name))
	if not _expect(exported.ok, "Export %s through the normal report writer" % name):
		return {}
	var reader := ZIPReader.new()
	if not _expect(reader.open(exported.path) == OK, "Open %s as a regular diagnostic ZIP" % name):
		return {}
	var bytes := reader.read_file("report.json")
	reader.close()
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	_expect(parsed is Dictionary and bytes.size() <= Import.ENTRY_LIMITS["report.json"],
		"Metadata stays readable and within the existing report size limit")
	return parsed if parsed is Dictionary else {}


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SessionIO.SAVE_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SessionIO.BACKUP_PATH))
	var workspace := ProjectSettings.globalize_path(_workspace)
	for name in DirAccess.get_files_at(workspace):
		DirAccess.remove_absolute(workspace.path_join(name))
	DirAccess.remove_absolute(workspace)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
