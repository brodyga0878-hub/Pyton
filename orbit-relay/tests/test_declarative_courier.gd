extends "res://tests/test_late_campaign_accord.gd"

const ObjectiveEngine := preload("res://scripts/objective_program.gd")
const COURIER_SOURCE := "res://data/operations/courier.json"
const COURIER_CHECKPOINT := "user://courier-previous-release.json"


func _run() -> void:
	if "--resume-previous-checkpoint" in OS.get_cmdline_user_args():
		_resume_previous_checkpoint()
	else:
		_test_event_validation()
		_test_exact_expiry()
		_test_real_courier()
	print("Declarative timed contact: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(int(not _failures.is_empty()))


func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(COURIER_SOURCE))


func _test_event_validation() -> void:
	var engine := ObjectiveEngine.new()
	var raw := _manifest()
	var info := Ops.declarative_status("courier")
	if not _expect(engine.install(raw) and info.ready and info.nodes == 4 and info.actions == 2 and info.events == 1,
		"The normal flight starts with a validated timed-event definition"):
		return
	var installed := engine.definition()
	var event := ObjectiveEngine.CONTACT_DESTROYED
	_expect(engine.event_window("intercept") == Vector2(35.0, 360.0)
		and engine.presentation().nodes.intercept.window == 360
		and engine.event_target("intercept", event, 34.999).is_empty()
		and engine.event_target("intercept", event, 35.0) == "report"
		and engine.event_target("intercept", event, 359.999) == "report"
		and engine.event_target("intercept", event, 360.0).is_empty(),
		"The contact opens inclusively and closes exclusively inside the total handover budget")
	_expect(engine.event_target("intercept", event, NAN).is_empty()
		and engine.event_target("report", event, 45.0).is_empty()
		and engine.event_target("intercept", "manual", 45.0).is_empty()
		and engine.plan("intercept", "report", {"at_site": true}, 0).is_empty(),
		"The contact event cannot occur in another objective or substitute an unverified manual command")
	for changes: Dictionary in [
		{"opens": -1}, {"opens": 34.5}, {"opens": 360}, {"closes": 35},
		{"closes": 961}, {"closes": "360"}, {"closes": NAN}, {"id": "external_call"},
		{"next": "intercept"}, {"next": "offer"}, {"next": "missing"}, {"script": "res://untrusted.gd"},
	]:
		var invalid := _manifest()
		invalid.nodes.intercept.event.merge(changes, true)
		_expect(not engine.install(invalid) and engine.definition() == installed,
			"Out-of-range, cyclic and unknown timed event definitions cannot replace the installed program")
	var invalid := _manifest()
	invalid.nodes.intercept.erase("site")
	_expect(not engine.install(invalid) and engine.definition() == installed, "A contact event requires a real anchor site")
	invalid = _manifest()
	invalid.nodes.intercept["actions"] = invalid.nodes.report.actions.duplicate(true)
	_expect(not engine.install(invalid) and engine.definition() == installed,
		"A button cannot bypass the event node by taking a second path")
	var changed := _manifest()
	changed.nodes.intercept.event.opens = 120
	changed.nodes.intercept.event.closes = 300
	_expect(engine.install(changed) and engine.event_window("intercept") == Vector2(120, 300)
		and engine.presentation().nodes.intercept.window == 300,
		"The event timing and the scheduler view both come from authored data")


func _test_exact_expiry() -> void:
	var f := Flight.new()
	if not _expect(f.operation_action("courier", "accept") and f.operation_contact().is_empty()
		and f.operation_status("courier").time == 360.0 and f._operations.deadline() == f.orbit_time + 360.0,
		"Accepting at the service port starts the authored intercept clock"):
		return
	f._advance_background_clock(359.0)
	var cold := Flight.new()
	var previous := _encoded(f)
	if not _expect(cold.restore(previous) and cold.operation_status("courier").time == 1.0,
		"An active intercept cold-restores with one second remaining"):
		return
	var false_report := previous.duplicate(true)
	false_report.operations.records.courier.stage = "report"
	false_report.operations.records.courier.hull = 0.0
	_expect(not cold.restore(false_report) and cold.operation_status("courier").stage == "intercept",
		"A restored handover cannot claim destruction before the contact appeared")
	cold._advance_background_clock(1.0)
	cold._advance_mission_deadlines()
	var expired := _encoded(cold)
	_expect(cold.operation_status("courier").stage == "expired" and cold.operation_contact().is_empty()
		and not cold.operation_action("courier", "report"), "Exact expiry removes the contact and rejects a handover")
	var bad := expired.duplicate(true)
	bad.operations.records.courier.stage = "intercept"
	_expect(not f.restore(bad) and f.operation_status("courier").time == 1.0,
		"An expired clock cannot be reloaded as a live intercept or overwrite the prior session")
	_expect(f.restore(expired) and f.operation_action("courier", "renew") and f.operation_action("courier", "accept")
		and f.operation_status("courier").time == 360.0,
		"The confirmed expiry permits a fresh contract only through the issuing port")


func _test_real_courier() -> void:
	var f := Flight.new()
	if not _expect(f.contract_action() and _visit(f, 1) and f.contract_action() and _visit(f, 0),
		"Earn the fuel money by flying and docking for a normal freight delivery"):
		return
	if not _expect(f.operation_action("courier", "accept") and f.operation_action("courier", "follow")
		and f.jump_target == Catalog.VELAR_SYSTEM and _jump_on_course(f)
		and f.operation_action("courier", "follow") and _visit(f, Ops.RELAY_ANCHOR),
		"Fly the advertised route by a paid jump and autopilot to the moving intercept area's physical anchor"):
		return
	if not _expect(not f.fire_action() and not f.operation_action("courier", "report")
		and f.dock_action() and not f.landed,
		"Landed weapons are disabled and the normal liftoff is required before combat"):
		return
	for expected_hull: float in [48.0, 24.0, 0.0]:
		if not _expect(_hit_normal_laser(f), "A legal aimed laser shot reaches the moving contact during its configured window"):
			return
		var checkpoint := _encoded(f)
		var record: Dictionary = checkpoint.operations.records.courier
		var expected_stage := "report" if expected_hull == 0.0 else "intercept"
		var cold := Flight.new()
		if not _expect(record.size() == 4 and record.hull == expected_hull and record.stage == expected_stage
			and cold.restore(checkpoint) and cold.snapshot().operations.records.courier == record,
			"Cold reload preserves characterized hull, stage and the four existing save fields"):
			return
		f = cold
	if not _expect(f.operation_contact().is_empty() and not f.operation_action("courier", "report")
		and f._operations.deadline() == float(f.snapshot().operations.records.courier.started) + 960.0,
		"Verified destruction removes the contact and opens the full port handover window"):
		return
	if not _expect(_travel(f, Ops.HOME) and f.station_services_available(), "Physically return to the original port for handover"):
		return
	var funds := f.credits
	_expect(f.operation_action("courier", "report") and f.credits == funds + 740
		and f.operation_status("courier").stage == "done" and not f.operation_action("courier", "report"),
		"The manifest's in-port payment is awarded exactly once")
	var finished := Flight.new()
	_expect(finished.restore(_encoded(f)) and finished.credits == funds + 740
		and not finished.operation_action("courier", "report"), "Reloading a completed intercept cannot pay twice")


func _hit_normal_laser(f: Flight) -> bool:
	for frame in range(1200):
		var contact := f.operation_contact()
		if contact.is_empty():
			return false
		var direction: Vector3 = f.position.direction_to(contact.position)
		f._turn_nose_toward(direction, Fixture.STEP)
		if f.select_combat_contact(Ops.COURIER_ID) and f.fire_action():
			return true
		f.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _encoded(f: Flight) -> Dictionary:
	return JSON.parse_string(JSON.stringify(f.snapshot(), "", true, true))


func _resume_previous_checkpoint() -> void:
	var f := Flight.new()
	var saved := Session.load_state(COURIER_CHECKPOINT)
	if not _expect(f.restore(saved) and f.operation_status("courier").stage == "intercept"
		and f.operation_status("courier").time == 314.0
		and f.snapshot().operations.records.courier == saved.operations.records.courier,
		"The new published runtime resumes the old operation at the exact phase and remaining time"):
		return
	f._advance_background_clock(314.0)
	f._advance_mission_deadlines()
	_expect(f.operation_status("courier").stage == "expired" and f.operation_action("courier", "renew"),
		"The resumed old operation responds to the new validated schedule and renewal")
