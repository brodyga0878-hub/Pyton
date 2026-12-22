extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Passengers := preload("res://scripts/passengers.gd")
const Crew := preload("res://scripts/crew.gd")
const Combat := preload("res://scripts/combat_systems.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const SessionIO := preload("res://scripts/session_io.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_manifest()
	_archive()
	_jump()
	print("Independent bookings, damage and contracts: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func expect(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		printerr("FAIL ", label)
		failures += 1
	return value


func _manifest() -> void:
	var book := Passengers.new()
	var a := book.begin(0, 1, 0.0, false, 25)
	var b := book.begin(0, 3, 10.0, false, 0)
	if not expect(a.ok and b.ok and a.credits > 0 and b.credits == 0, "unequal advances"):
		return
	expect(book.status(10.0).seats == 2 and not book.begin(0, 1, 10.0, false, 0, 4).ok, "no duplicate group")
	expect(not book.begin(0, 10, 10.0).ok and book.select_next() and book.status(10.0).destination == 1, "selection and limit")
	var raw := book.snapshot()
	var bad := raw.duplicate(true)
	bad.groups.append(bad.groups[0].duplicate())
	expect(not book.restore(bad, 10.0) and book.snapshot() == raw, "reject duplicate atomically")
	expect(book.discharge(0, 10.0, 0).ok and book.status(10.0).debt == a.credits
		and book.status(10.0).groups.size() == 1, "debt coexists with unrelated trip")
	var copy := Passengers.new()
	expect(copy.restore(JSON.parse_string(JSON.stringify(book.snapshot())), 10.0), "restore active group and refund")
	expect(copy.repay(1).credits == -1 and copy.status(10.0).debt == a.credits - 1, "pay partially")
	expect(copy.discharge(3, 25.0, 0).credits == Passengers.offer(0, 3).fare
		and copy.repay(100000).credits == 1 - a.credits, "other booking settles independently")
	var late := Passengers.new()
	var first := late.begin(0, 1, 0.0)
	var second := late.begin(0, 10, 50.0, false, 25, 4)
	expect(first.ok and second.ok, "one local and one interstellar booking")
	var stop := late.next_deadline()
	expect(not late.advance(stop).is_empty() and late.advance(stop).is_empty() and late.next_deadline() > stop,
		"one expiry at a time")
	expect(late.status(stop).groups[0].overdue and not late.status(stop).groups[1].overdue, "only earlier party overdue")
	expect(late.select_next() and late.discharge(0, stop, 0).event == "passenger_late", "late group disembarks")
	var finish := late.next_deadline()
	late.advance(finish)
	expect(late.discharge(0, finish, 0).ok and late.status(finish).debt == first.credits + second.credits,
		"unpaid advances accumulate")
	expect(copy.restore(late.snapshot(), finish) and copy.repay(100000).credits == -first.credits - second.credits
		and not copy.repay(1).ok, "refund each receipt once")
	var premium := Passengers.new()
	expect(premium.begin(0, 10, 0.0, true, 0, 4).ok and premium.begin(0, 1, 0.0, false, 0, 4).ok
		and not premium.begin(0, 3, 0.0, false, 0, 4).ok and premium.status(0.0).any_premium,
		"three premium seats and one standard")


func _archive() -> void:
	var flight := Flight.new()
	flight.credits = 5000000
	expect(flight.shipyard_action("dos_exchange", "62"), "Panther")
	for candidate in flight.crew_candidates():
		var terms := Crew.interview(candidate.id, 0)
		expect(flight.crew_hire(candidate.id, terms.asking), "negotiate a weekly wage")
	expect(flight.passenger_accept(1) and flight.passenger_accept(3, false, 0), "two group manifest")
	for item: int in [23, 27, 40, 41]:
		expect(flight.shipyard_action("dos_item", str(item)), "service for table item %d" % item)
	for device: String in [Combat.ECM, Combat.PULSE_MODULE, Combat.SHIELD_MODULE]:
		expect(flight.combat.damage_module() == device, "failure " + device)
	expect(flight.combat.absorb_hit(3.0, flight.orbit_time) == 3.0, "shield actually disconnected")
	var raw := flight.snapshot()
	var broken := raw.duplicate(true)
	broken.combat.additional_faults[0] = broken.combat.damaged
	expect(not Flight.new().restore(broken), "no repeated damage record")
	broken = raw.duplicate(true)
	broken.crew.members[0].weekly_wage = 9999
	expect(not Flight.new().restore(broken), "no invented wage")
	var path := "user://manifest.json"
	expect(SessionIO.save_state(raw, path) == OK, "native SessionIO atomic save")
	var saved := Flight.new()
	expect(saved.restore(SessionIO.load_state(path)), "native SessionIO restore")
	var report := SessionIO.new().export_report(saved.snapshot(), "user://manifest.zip")
	if not expect(report.ok and report.flight_state_source == "live", "report includes live state, not backup"):
		return
	var reader := ZIPReader.new()
	if not expect(reader.open(report.path) == OK, "open generated ZIP"):
		return
	var copy := Flight.new()
	var ok := copy.restore(JSON.parse_string(reader.read_file("flight.json").get_string_from_utf8()))
	reader.close()
	if not expect(ok and copy.crew_status().count == 11 and copy.ship.dos_model == 62
		and copy.passenger_status().groups.size() == 2 and copy.combat.failures().size() == 3, "ZIP retains complete manifest"):
		return
	copy._advance_background_clock(9.0)
	expect(copy.combat.failures().size() == 2 and not copy.combat.disabled(Combat.ECM)
		and copy.combat.disabled(Combat.SHIELD_MODULE), "repairs separated by a maintenance interval")
	copy._advance_background_clock(9.0)
	copy._advance_background_clock(9.0)
	copy._advance_background_clock(1.0)
	expect(copy.combat.failures().is_empty() and copy.combat.shield > 0, "shield recharge resumes")


func _jump() -> void:
	var flight := Flight.new()
	flight.credits = 5000000
	if not expect(flight.apply_dos_ship(38, 13) and flight.service_action("military_refuel") and flight.plan_route(1),
		"plot route with a military drive"):
		return
	var cost := flight.jump_tariff(0, 1)
	if not expect(cost > 0 and Flight.new().restore(flight.snapshot()) and Fixture.depart(flight), "restore plan and depart"):
		return
	flight.change_throttle(0.16)
	for tick in range(600):
		if flight.jump_status(1).ok:
			break
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not expect(flight.start_jump(), "start DOS jump %s" % flight.jump_status(1).reason):
		return
	for tick in range(600):
		if flight.jump_progress_status().phase == "transit":
			break
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	var restored := Flight.new()
	if not expect(flight.ship.military_waste == cost and restored.restore(flight.snapshot()), "restore paid transit"):
		return
	for tick in range(300):
		if restored.system_id == 1:
			break
		restored.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	expect(restored.system_id == 1 and restored.ship.military_waste == cost and Flight.new().restore(restored.snapshot()),
		"arrival without a second debit")
