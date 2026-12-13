extends SceneTree

const Ledger := preload("res://scripts/trade_ledger.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_receipts_and_filters()
	_test_restore()
	_test_compaction()
	for message: String in _failures:
		printerr(message)
	print("Trade ledger: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_receipts_and_filters() -> void:
	var ledger := Ledger.new()
	_expect(ledger.status().count == 0 and ledger.fits_history({}), "Empty register stands on its own")
	if not _expect(ledger.record("ore_npc", 2, Catalog.FRINGE_SECOND_PORT, 480, 24, 200.0)
			and ledger.record("ore_player", 1, 0, 480, 24, 200.0)
			and ledger.record("circuits_npc", 1, 10, 300, 0, 210.0)
			and ledger.record("circuits_npc", 2, 10, 300, 15, 215.0)
			and ledger.record("power_npc", 1, 0, 244, 12, 216.0)
			and ledger.record("power_player", 3, 0, 340, 17, 230.0),
			"All five routes accept their genuine completed terms, with skipped old and cancelled sequences"):
		return
	var all := ledger.status()
	_expect(all.count == 6 and all.recorded_count == 6 and all.gross == 2144 and all.duty == 92
		and all.net == 2052 and all.lot == 36, "Retained totals cover delivered goods, duties and net once")
	var pilot := ledger.status("pilot")
	_expect(pilot == ledger.status("player") and pilot.count == 2 and pilot.gross == 820 and pilot.duty == 41
		and pilot.net == 779 and pilot.lot == 12, "Both player aliases separate their own receipts")
	var npc := ledger.status("npc")
	_expect(npc.count == 4 and npc.duty == 51 and ledger.status("circuits_npc").count == 2
		and ledger.status("invalid").count == 0, "NPC and per-route filtering do not change totals in the full register")
	var latest: Dictionary = all.rows[0]
	_expect(latest.kind == "power_player" and latest.sequence == 3 and latest.good == "power_cells"
		and latest.actor == "player" and latest.authority == 1 and latest.source_name == "Маяк-7" and latest.destination_name == "Створ"
		and not str(latest.stamp).is_empty() and latest.net == 323 and all.rows.back().source_name == "Свод",
		"Recent-first display resolves real source, destination, carrier, time and receiving authority")
	_expect(ledger.status("", true).rows[0].stamp != latest.stamp, "The register can render events in the selected watch calendar")
	var csv := ledger.csv("player").split("\n", false)
	_expect(csv.size() == 3 and csv[0] == "id,epoch,kind,actor,source,destination,good,quantity,gross,duty,net,authority"
		and csv[1].begins_with('power_player-3,230.000000,power_player,player,"Маяк-7","Створ",')
		and ",4,340,17,323," in csv[1] and csv[2].begins_with("ore_player-1,"), "CSV carries bounded settlement facts for the selected actor")
	var before := ledger.snapshot()
	_expect(not ledger.record("ore_npc", 2, 1, 480, 24, 231.0)
		and not ledger.record("ore_npc", 3, 0, 480, 24, 231.0)
		and not ledger.record("ore_player", 2, 0, 481, 24, 231.0)
		and not ledger.record("circuits_npc", 3, 10, 300, 14, 231.0)
		and not ledger.record("power_npc", 2, 0, 244, 0, 231.0)
		and not ledger.record("power_player", 4, 0, 340, 17, 228.0)
		and not ledger.record("ore_npc", 3, 1, 480, 24, NAN)
		and ledger.snapshot() == before, "Duplicate, invalid market and backdated receipts are rejected without mutation")
	latest.gross = 1
	_expect(ledger.snapshot() == before, "Public receipt dictionaries cannot modify the stored register")


func _test_restore() -> void:
	var ledger := Ledger.new()
	ledger.record("circuits_npc", 6, 10, 280, 14, 220.0)
	ledger.record("power_npc", 1, 0, 244, 12, 250.0)
	var encoded: Dictionary = JSON.parse_string(JSON.stringify(ledger.snapshot(), "", true, true))
	var restored := Ledger.new()
	if not _expect(restored.restore(encoded, 250.0) and restored.snapshot() == ledger.snapshot(), "Strict JSON snapshot round trip preserves actual invoices"):
		return
	var limits := {"circuits_npc": {"sequence": 6, "duties": 20, "completed": 6, "gross": 1500},
		"power_npc": {"sequence": 1, "duties": 12, "completed": 1, "gross": 244}}
	_expect(restored.fits_history(limits), "Settlement facts fit authoritative totals that include an older, unrecorded history")
	for field: String in ["sequence", "duties", "completed", "gross"]:
		var invalid := limits.duplicate(true)
		invalid.power_npc[field] = 0
		_expect(not restored.fits_history(invalid), "History rejects a receipt exceeding the authoritative %s" % field)
	var before := restored.snapshot()
	for corruption: String in ["future", "duplicate", "extra_field", "bad_port", "bad_value", "wrong_version"]:
		var invalid := encoded.duplicate(true)
		match corruption:
			"future": invalid.receipts[1].epoch = 251.0
			"duplicate": invalid.receipts[1] = invalid.receipts[0].duplicate()
			"extra_field": invalid.receipts[1].actor = "npc"
			"bad_port": invalid.receipts[1].source = 10
			"bad_value": invalid.receipts[1].gross = "244"
			"wrong_version": invalid.version = 2
		_expect(not restored.restore(invalid, 250.0) and restored.snapshot() == before,
			"Reject %s snapshot without replacing the live register" % corruption)


func _test_compaction() -> void:
	var ledger := Ledger.new()
	var added := ledger.record("ore_player", 1, 0, 480, 24, 10.0)
	for sequence in range(1, Ledger.MAX_ROWS + 2):
		added = ledger.record("ore_npc", sequence, 1, 480, 24, 10.0 + sequence) and added
	if not _expect(added and ledger.status().count == Ledger.MAX_ROWS and ledger.status().recorded_count == Ledger.MAX_ROWS + 2,
			"A long history retains the latest thirty-two receipts with its archive count"):
		return
	var pilot := ledger.status("pilot")
	_expect(pilot.rows.is_empty() and pilot.recorded_count == 1 and pilot.gross == 0,
		"Evicted rows remain counted and do not appear in the visible totals")
	var restored := Ledger.new()
	var raw: Dictionary = JSON.parse_string(JSON.stringify(ledger.snapshot()))
	if not _expect(restored.restore(raw, 50.0) and restored.snapshot() == ledger.snapshot(), "Compacted receipts stay restorable as plain game JSON"):
		return
	_expect(not restored.record("ore_player", 1, 0, 480, 24, 60.0)
		and not restored.record("ore_npc", 1, 1, 480, 24, 60.0)
		and restored.record("ore_player", 2, 0, 480, 24, 60.0), "Both evicted and retained settlements keep their duplicate protection")
	var expected := {"ore_player": {"sequence": 2, "duties": 48, "completed": 2},
		"ore_npc": {"sequence": 33, "duties": 33 * 24, "completed": 33}}
	_expect(restored.fits_history(expected), "Archives contribute to limits even after their details are evicted")
	expected.ore_player.completed = 1
	_expect(not restored.fits_history(expected), "A claimed evicted order still requires actual underlying settlement totals")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
