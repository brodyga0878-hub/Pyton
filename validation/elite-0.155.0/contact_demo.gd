extends SceneTree
## -- /old/Elite-0.154.0-Thargoids.zip /out/Elite-0.155.0-Contact.zip /out/contact.json [/out/Elite-0.155.0-Phiandze.zip]
## The two flights start from the same public checkpoint. Only actions available
## to the pilot are used. No state edits, relocation or world-clock shortcuts.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const HIVE := Catalog.FIRST_THARGOID_SITE
const MIACKCE := Catalog.THARGOID_SYSTEMS[0]
const PRIOR := "2c3a7fd54c076e833383b21aa15755e5d2a632aa1f646714499fced4bde3e3bf"
const STEP := 1.0 / 60.0
const TEMP_ZIP := "user://contact-demo-checkpoint.zip"
var report := {}
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [3, 4] or args[0] == args[1] or args[0].get_extension() != "zip" \
			or (args.size() == 4 and (args[3] in args.slice(0, 3) or args[3].get_extension() != "zip")) \
			or args[1].get_extension() != "zip" or args[2].get_extension() != "json":
		printerr("Supply -- /path/old.zip /path/new.zip /path/contact.json [/path/war.zip]")
		quit(2)
		return
	report = {"version": ProjectSettings.get_setting("application/config/version"), "schema": Flight.SAVE_SCHEMA,
		"scope": "Desktop Godot, 60 flight steps per second. Old public ZIP, docking, delivery, refuelling, new public ZIP and two independent round trips and a separate calendar wait for the dispute over Phiandze.",
		"source_sha256": FileAccess.get_sha256(args[0]), "branches": []}
	if _check(report.source_sha256 == PRIOR and report.version == "0.155.0" and Flight.SAVE_SCHEMA == 93, "Input and game version") \
			and _prepare(args[0], args[1]):
		report["sample_sha256"] = FileAccess.get_sha256(args[1])
		for partner in [0, 1]:
			var result := _mission(args[1], partner)
			if not result.is_empty():
				report.branches.append(result)
		report["crisis"] = _crisis(args[1], args[3] if args.size() > 3 else TEMP_ZIP)
	if FileAccess.file_exists(TEMP_ZIP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEMP_ZIP))
	_check(report.branches.size() == 2, "Both branches must finish")
	_check(not report.get("crisis", {}).is_empty(), "Both diplomatic choices must resolve")
	report["checks"] = checks
	report["failures"] = failures
	var file := FileAccess.open(args[2], FileAccess.WRITE)
	if not file:
		printerr("Cannot open ", args[2])
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ", true, true) + "\n")
	file.close()
	for problem: String in failures:
		printerr(problem)
	print("First contact round trips: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition


func _state(pilot: Flight) -> Dictionary:
	return {"stage": pilot.diplomacy_status().contact.stage, "partner": pilot.diplomacy.first_partner,
		"epoch": pilot.orbit_time, "credits": pilot.credits, "crystals": pilot.mining.cargo_amount("crystal"),
		"thargoid_trust": pilot.thargoids.trust, "fuel": pilot.ship.fuel, "hull": pilot.ship.hull,
		"landed": pilot.landed_site, "docked": pilot.docked, "target": pilot.target}


func _prepare(source: String, sample: String) -> bool:
	var pilot := Flight.new()
	if not _check(Import.load_file(source, pilot.restore).error == OK and pilot.system_id == MIACKCE
			and pilot.docked < 0 and not pilot.autopilot and pilot.target == HIVE and pilot.credits == 0
			and pilot.mining.cargo_amount("crystal") == 12, "Unmodified 0.154.0 pilot on approach"):
		return false
	report["approach"] = _state(pilot)
	if not _contact(pilot, 0) or not _fly(pilot, HIVE):
		return false
	report["docked"] = _state(pilot)
	if not _contact(pilot, 1) or not _check(pilot.credits == 72 and pilot.thargoids.trust == 1
			and pilot.mining.cargo_amount("crystal") == 11, "First paid contact delivery"):
		return false
	for i in range(4):
		if not _check(pilot.thargoid_action("deliver", HIVE), "Colony supply %d" % (i + 2)):
			return false
	var quote := pilot.service_offer("refuel")
	if not _check(quote.allowed and quote.cost == 108 and pilot.credits == 360 and pilot.service_action("refuel")
			and pilot.credits == 252 and pilot.ship.fuel == pilot.ship.capacity(), "Pay for a full tank before departure"):
		return false
	var board := pilot.diplomacy_status()
	if not _check(board.contact.stage == 2 and pilot.thargoids.trust == 5 and pilot.mining.cargo_amount("crystal") == 7
			and board.rows.size() == 2 and board.rows[0].can_talk and board.rows[1].can_talk
			and pilot.diplomacy.first_partner == -1, "Both delegations available in one dock"):
		return false
	report["sample"] = _state(pilot)
	var archive := Session.new().export_report(pilot.snapshot(), sample)
	print("Sample ", JSON.stringify(report.sample))
	return _check(archive.ok and archive.flight_state_source == "live", "Export active pilot, reject autosave fallback")


func _contact(pilot: Flight, stage: int) -> bool:
	var card: Dictionary = pilot.diplomacy_status().contact
	return _check(card.stage == stage and card.can_act and pilot.diplomacy_action("contact", -1)
		and pilot.diplomacy_status().contact.stage == stage + 1, "Contact stage %d · %s" % [stage, card.title])


func _fly(pilot: Flight, site: int) -> bool:
	if pilot.docked >= 0 or pilot.landed:
		if not _check(pilot.select_target(site) and pilot.dock_action(), "Plan the next leg and request departure"):
			return false
		for _frame in range(15 * 60):
			if pilot.docked < 0:
				break
			pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _check(pilot.target == site and pilot.docked < 0 and not pilot.landed, "Airborne with correct target"):
		return false
	pilot.set_autopilot(true)
	for _frame in range(200 * 60):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	var arrived := pilot.docked == HIVE and pilot.station_services_available() if site == HIVE else pilot.landed_site == site
	return _check(arrived and not pilot.autopilot and pilot.ship.hull == 100.0 and pilot.ship.fuel > 0.0,
		"Autopilot to %s with fuel and intact hull · %s" % [Catalog.site(site).name, pilot.status_message])


func _checkpoint(pilot: Flight, label: String) -> Flight:
	var archive := Session.new().export_report(pilot.snapshot(), TEMP_ZIP)
	var loaded := Flight.new()
	if not _check(archive.ok and archive.flight_state_source == "live" and Import.load_file(TEMP_ZIP, loaded.restore).error == OK
			and _state(loaded) == _state(pilot) and loaded.first_contact.snapshot() == pilot.first_contact.snapshot()
			and loaded.diplomacy_status() == pilot.diplomacy_status(), "Cold ZIP continuation · " + label):
		return null
	return loaded


func _mission(sample: String, partner: int) -> Dictionary:
	var pilot := Flight.new()
	if not _check(Import.load_file(sample, pilot.restore).error == OK and _state(pilot) == report.sample,
			"Resume sample with delegation %d" % partner):
		return {}
	var row: Dictionary = pilot.diplomacy_status().rows[partner]
	var result := {"delegation": row.name, "before_score": row.score}
	if not _check(pilot.diplomacy_action("talk", partner) and pilot.diplomacy.first_partner == partner
			and pilot.diplomacy.talks(partner) == 1 and pilot.mining.cargo_amount("crystal") == 6
			and not pilot.diplomacy_action("talk", partner) and pilot.mining.cargo_amount("crystal") == 6,
			"One negotiation, one crystal") or not _contact(pilot, 2):
		return {}
	result["after_score"] = pilot.diplomacy_status().rows[partner].score
	var site := int(pilot.diplomacy_status().contact.target)
	var expected := "planet" if partner == 0 else "asteroid"
	if not _check(site in Catalog.mines_for(MIACKCE) and Catalog.site(site).kind == expected
			and pilot.cartography.observation_time(site) < 0.0, "Delegation requests a new local " + expected):
		return {}
	result["destination"] = Catalog.site(site).name
	result["site"] = site
	pilot = _checkpoint(pilot, "assigned")
	if pilot == null or not _fly(pilot, site) or not _contact(pilot, 3):
		return {}
	if not _check(pilot.cartography.observation_time(site) == pilot.orbit_time and not pilot.diplomacy_action("contact", -1),
			"New observation at landing time, no remote claim"):
		return {}
	result["measurement"] = _state(pilot)
	pilot = _checkpoint(pilot, "landed")
	if pilot == null or not _fly(pilot, HIVE):
		return {}
	var before := pilot.refuel_unit_price()
	result["map_before"] = _hives_known(pilot)
	if not _contact(pilot, 4):
		return {}
	pilot = _checkpoint(pilot, "reward")
	if pilot == null:
		return {}
	var after := pilot.refuel_unit_price()
	if not _check(pilot.first_contact.completed() and not pilot.diplomacy_action("contact", -1)
			and after == before - 1 and _hives_known(pilot) == 6 and pilot.station_operational(HIVE)
			and not pilot.station_operational(HIVE + 1) and pilot.body_dossier(site).known,
			"Restored atlas, fuel discount, no duplicate reward or premature station access"):
		return {}
	result["finish"] = _state(pilot)
	result["map_after"] = _hives_known(pilot)
	result["duration"] = pilot.orbit_time - report.sample.epoch
	result["fuel_price_before"] = before
	result["fuel_price_after"] = after
	var quote := pilot.service_offer("refuel")
	if not _check(quote.allowed and quote.cost == ceili(pilot.ship.capacity() - pilot.ship.fuel) * after
			and pilot.service_action("refuel") and pilot.credits == result.finish.credits - quote.cost
			and pilot.ship.fuel == pilot.ship.capacity(), "Pay the discounted price for a full tank"):
		return {}
	result["fuel_bill"] = quote.cost
	print("Completed ", result.destination, " · ", result.duration, " s · ", result.finish.fuel,
		" fuel · ", result.finish.hull, "% hull · discounted refuelling ", quote.cost, " cr.")
	return result


func _hives_known(pilot: Flight) -> int:
	var marked := 0
	for system: int in Catalog.THARGOID_SYSTEMS:
		if pilot.system_known(system):
			marked += 1
	return marked


func _wait_at_dock(pilot: Flight, threshold: int) -> bool:
	# Use the first selectable whole calendar minute following the event.
	var epoch := Calendar.next_minute(float(threshold), pilot.watch_calendar)
	if not _check(pilot.wait_on_calendar(epoch), "Set the pilot's calendar in dock"):
		return false
	for _frame in range(60 * 10):
		if pilot.time_scale == 1:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return _check(pilot.time_scale == 1 and pilot.orbit_time == epoch and pilot.docked == HIVE,
		"Calendar stop at " + pilot.calendar_stamp(epoch))


func _situation(pilot: Flight) -> Dictionary:
	var row: Dictionary = pilot.diplomacy_status().rows[1]
	return {"epoch": pilot.orbit_time, "date": pilot.calendar_stamp(pilot.orbit_time), "phase": row.phase,
		"score": row.score, "sent": row.sent, "delivered": row.delivered, "wins": row.wins, "wars": row.wars,
		"crystals": pilot.mining.cargo_amount("crystal"), "credits": pilot.credits,
		"blocked": pilot.market_profile(HIVE + 1).get("blockaded", false)}


func _crisis(sample: String, archive: String) -> Dictionary:
	var pilot := Flight.new()
	if not _check(Import.load_file(sample, pilot.restore).error == OK, "Begin the calendar trial from the same public ZIP") \
			or not _wait_at_dock(pilot, 3300):
		return {}
	var start := _situation(pilot)
	if not _check(start.wars == 1 and start.blocked and start.score <= -20 and pilot.diplomacy_status().rows[1].can_talk,
			"Autonomous dispute at Phiandze and access to mediation"):
		return {}
	var capture := Session.new().export_report(pilot.snapshot(), archive)
	if not _check(capture.ok and capture.flight_state_source == "live", "Export ongoing dispute"):
		return {}
	var result := {"start": start}
	if archive != TEMP_ZIP:
		result["sample_sha256"] = FileAccess.get_sha256(archive)
	for mediate in [false, true]:
		var branch := Flight.new()
		if not _check(Import.load_file(archive, branch.restore).error == OK and _situation(branch) == start,
				"Both continuations start at the identical conflict"):
			return {}
		var timeline := []
		if mediate:
			if not _check(branch.diplomacy_action("talk", 1) and not branch.diplomacy.contested(HIVE + 1)
					and branch.mining.cargo_amount("crystal") == start.crystals - 1 and branch.credits == start.credits,
					"One crystal mediates a ceasefire without a cash charge"):
				return {}
			timeline.append(_situation(branch))
		for threshold in [4500, 5100, 6300]:
			if not _wait_at_dock(branch, threshold):
				return {}
			timeline.append(_situation(branch))
		if mediate:
			if not _check(timeline[0].score == start.score + 45 and timeline[1].wins == 0
					and not timeline[1].blocked and timeline[2].sent > 0 and timeline[3].delivered > 0,
					"Mediation prevents the blockade and permits actual deliveries"):
				return {}
			result["mediated"] = timeline
		else:
			if not _check(timeline[0].wins == 1 and timeline[0].blocked and timeline[1].blocked
					and not timeline[2].blocked and timeline[2].sent == 0 and timeline[2].crystals == start.crystals,
					"Without intervention the blockade takes effect, expires and leaves trade suspended"):
				return {}
			result["unassisted"] = timeline
	print("Phiandze · ", start.date, " · ", start.phase, " · unattended ", result.unassisted[0].phase,
		" · mediated ", result.mediated[0].phase, " → ", result.mediated[-1].phase)
	return result
