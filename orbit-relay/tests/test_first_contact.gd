extends SceneTree
## The two delegations request different local observations. Fly both routes
## and reopen the pilot at every milestone, including the surface checkpoint.
const C := preload("res://scripts/sector_catalog.gd")
const F := preload("res://scripts/flight_sim.gd")
const Quest := preload("res://scripts/first_contact.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const HIVE := C.FIRST_THARGOID_SITE
const HOME := C.THARGOID_SYSTEMS[0]
const ARCHIVE := "user://first-contact-test.zip"

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_boundaries()
	_prior_supplier()
	_assignment(0)
	_assignment(1)
	if FileAccess.file_exists(ARCHIVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVE))
	for failure in failures:
		printerr(failure)
	print("First contact: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
	return value


func _step(pilot: F) -> bool:
	return pilot.diplomacy_action("contact", -1)


func _card(pilot: F) -> Dictionary:
	return pilot.diplomacy_status().contact


func _resume(pilot: F, stage: int) -> F:
	var result := Session.new().export_report(pilot.snapshot(), ARCHIVE)
	var next := F.new()
	if not _check(result.ok and result.flight_state_source == "live"
			and Import.load_report(ARCHIVE, next.restore) == OK and next.docked == pilot.docked
			and next.landed_site == pilot.landed_site and next.credits == pilot.credits
			and next.mining.cargo_amount("crystal") == pilot.mining.cargo_amount("crystal")
			and _card(next) == _card(pilot) and _card(next).stage == stage,
			"Resume first contact at milestone %d without duplicating any settlement" % stage):
		return null
	return next


func _boundaries() -> void:
	var pilot := F.new()
	var quest := Quest.new()
	for raw: Variant in [null, {}, {"stage": 0.5, "target": -1}, {"stage": 0, "target": -1, "x": 1},
			{"stage": -1, "target": -1}, {"stage": 6, "target": -1}, {"stage": true, "target": -1},
			{"stage": 0, "target": 0}, {"stage": NAN, "target": -1}, {"stage": 1, "target": -1}]:
		_check(not quest.restore(raw, pilot.thargoids, pilot.diplomacy, pilot.cartography)
			and quest.snapshot() == {"stage": 0, "target": -1}, "Reject a malformed or unearned first contact")
	_check(not _card(pilot).can_act and not _step(pilot), "Cannot record an unopened beacon")
	pilot._advance_world_calendar(600.0)
	_check(pilot.thargoid_action("route", HIVE) and pilot.system_known(HOME) and not _step(pilot),
		"Receiving distant coordinates does not count as recording the close-range signal")
	pilot.system_id = HOME
	pilot.target = HIVE
	pilot._dock()
	_check(_step(pilot) and _card(pilot).stage == 1 and not _step(pilot),
		"The pilot may answer in dock, but cannot supply a missing crystal")
	_check(not quest.restore({"stage": 2, "target": -1}, pilot.thargoids, pilot.diplomacy, pilot.cartography),
		"Reject a fabricated delivery even after the hive opens")
	_check(pilot.mining.insert_cargo("crystal", 1) and pilot.dock_action() and not _step(pilot)
		and pilot.mining.cargo_amount("crystal") == 1 and pilot.dock_action(),
		"Stale handover refused during departure without charging cargo")
	_check(_step(pilot) and not _step(pilot) and not pilot.diplomacy_action("talk", 0)
		and _card(pilot).stage == 2, "An envoy still needs a crystal after a one-unit delivery")
	_check(not quest.restore({"stage": 3, "target": C.mines_for(HOME)[0]}, pilot.thargoids, pilot.diplomacy, pilot.cartography),
		"Trust does not stand in for explicit negotiations")


func _prior_supplier() -> void:
	# A veteran may have used every procurement slot at a different hive.
	var pilot := F.new()
	pilot._advance_world_calendar(1500.0)
	pilot.system_id = C.THARGOID_SYSTEMS[1]
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.target = HIVE + 1
	pilot._dock()
	for i in 100:
		if not pilot.mining.insert_cargo("ice", 1) or not pilot.thargoid_action("deliver", HIVE + 1):
			_check(false, "Supply the entire ice quota at Phiandze")
			return
		if i == 0:
			_check(not Quest._supplied(pilot.thargoids), "One ice delivery elsewhere is not a Miackce crystal")
	pilot.system_id = HOME
	pilot.cartography.mark_discovered(HOME, pilot.orbit_time)
	pilot.target = HIVE
	pilot._dock()
	var credits := pilot.credits
	_check(_step(pilot) and not _card(pilot).confirm and _step(pilot)
		and pilot.credits == credits and pilot.thargoids.trust == 100
		and _resume(pilot, 2) != null, "A full procurement ledger qualifies without taking a 101st delivery")
	# Autonomous trade may already have brought both scores to the ceiling.
	# Hold them there to check that this does not block the first delegation.
	for row: Dictionary in pilot.diplomacy._rows:
		row.score = 100
	_check(pilot.mining.insert_cargo("crystal", 2) and pilot.diplomacy_status().rows[0].can_talk
		and pilot.diplomacy_status().rows[1].can_talk, "Both assignments remain selectable at maximum relations")
	_check(pilot.diplomacy_action("talk", 1) and not pilot.diplomacy_action("talk", 0)
		and pilot.mining.cargo_amount("crystal") == 1 and _step(pilot)
		and C.site(_card(pilot).target).kind == "asteroid", "Full relations permit one initial embassy choice")


func _assignment(partner: int) -> void:
	var pilot := F.new()
	pilot._advance_world_calendar(600.0)
	pilot.system_id = HOME
	pilot.cartography.mark_discovered(HOME, pilot.orbit_time)
	pilot.target = HIVE
	pilot._dock()
	pilot.credits = 500
	if not _check(pilot.mining.insert_cargo("crystal", 2) and _step(pilot), "Open the delegation exchange"):
		return
	pilot = _resume(pilot, 1)
	if pilot == null:
		return
	if partner == 1:
		_check(pilot.thargoid_action("deliver", HIVE), "The existing colony panel can supply the crystal")
	_check(_card(pilot).confirm == (partner == 0), "Request confirmation only when transferring cargo")
	if not _check(_step(pilot) and pilot.credits == 572 and pilot.thargoids.trust == 1
			and pilot.mining.cargo_amount("crystal") == 1, "Book exactly one colony delivery, even if already supplied"):
		return
	pilot = _resume(pilot, 2)
	if pilot == null or not _check(not _step(pilot) and pilot.diplomacy_action("talk", partner)
			and pilot.mining.cargo_amount("crystal") == 0 and _step(pilot), "Negotiate and accept the chosen delegation's survey"):
		return
	pilot = _resume(pilot, 3)
	if pilot == null:
		return
	var target: int = _card(pilot).target
	var kind := "planet" if partner == 0 else "asteroid"
	if not _check(C.site(target).kind == kind and C.system_of_site(target) == HOME and not _step(pilot),
			"The delegation requires the designated body, not a bulk scan from the dock"):
		return
	var wrong := int(C.mines_for(HOME)[1 - partner])
	_check(not Quest.new().restore({"stage": 3, "target": wrong}, pilot.thargoids, pilot.diplomacy, pilot.cartography),
		"An assignment cannot be swapped to a different body in a save")
	_check(not Quest.new().restore({"stage": 4, "target": target}, pilot.thargoids, pilot.diplomacy, pilot.cartography),
		"A report must correspond to an actual observation")
	if not _check(Fixture.depart(pilot) and _fly(pilot, target) and pilot.landed_site == target,
			"Launch and land on the assigned %s" % kind):
		return
	if partner == 1:
		_check(pilot.survey_action(target), "A scan made through the atlas is accepted")
	if not _check(_step(pilot) and pilot.cartography.observation_time(target) >= 0.0
			and not _step(pilot), "Record the observation and refuse remote payment"):
		return
	pilot = _resume(pilot, 4)
	if pilot == null or not _check(pilot.dock_action() and _fly(pilot, HIVE) and pilot.docked == HIVE,
			"Lift off and return to the rotating dock"):
		return
	_check(not Quest.new().restore({"stage": 5, "target": target}, pilot.thargoids, pilot.diplomacy, pilot.cartography),
		"A completed navigation exchange requires all six chart entries")
	var old_price := pilot.refuel_unit_price()
	if not _check(_step(pilot) and pilot.first_contact.completed() and not _step(pilot)
			and pilot.refuel_unit_price() == old_price - 1, "Permanent fuel concession, granted once"):
		return
	for system: int in C.THARGOID_SYSTEMS:
		_check(pilot.system_known(system) and pilot.station_operational(C.system(system).thargoid_port) == (system == HOME),
			"Charted coordinates do not create an unbuilt station")
	pilot = _resume(pilot, 5)
	if pilot == null:
		return
	var fuel_offer := pilot.service_offer("refuel")
	var before := pilot.credits
	_check(fuel_offer.allowed and pilot.refuel_unit_price() == old_price - 1 and pilot.service_action("refuel")
		and pilot.ship.fuel == pilot.ship.capacity() and before - pilot.credits == fuel_offer.cost
		and not _step(pilot), "The service counter charges the saved discounted quote, once")


func _fly(pilot: F, target: int) -> bool:
	if not pilot.select_target(target):
		return false
	pilot.set_autopilot(true)
	for tick in range(60 * 200):
		if not pilot.autopilot:
			return true
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return false
