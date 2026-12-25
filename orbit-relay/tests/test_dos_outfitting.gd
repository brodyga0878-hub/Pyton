extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Dos := preload("res://scripts/dos_outfitting.gd")
const Crew := preload("res://scripts/crew.gd")
const Combat := preload("res://scripts/combat_systems.gd")
const Services := preload("res://scripts/port_services.gd")
const Main := preload("res://main.tscn")
const SessionIO := preload("res://scripts/session_io.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_records()
	_drive()
	_personnel()
	_arms()
	await _touch_yard()
	print("DOS equipment, hulls and crew: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func expect(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		printerr("FAIL ", label)
		failures += 1
	return value


func _records() -> void:
	var seen := {}
	var active := 0
	for model in range(15, 72):
		var flight := Flight.new()
		flight.credits = 5000000
		var spec := Dos.ship(model)
		var offer := flight.dos_yard_offer(model)
		expect(spec.model == model and offer.allowed == spec.regular, "yard eligibility %d %s" % [model, offer.reason])
		var before := flight.credits
		var changed := flight.shipyard_action("dos_exchange", str(model))
		expect(changed == spec.regular, "sale %d" % model)
		if not changed:
			expect(flight.credits == before, "no debit on refusal")
			continue
		active += 1
		seen[flight.ship.hull_id] = true
		expect(flight.credits == before - offer.cost and flight.ship.active_name() == spec.name, "payment and label %d" % model)
		expect(flight.ship.crew_required() + 1 == spec.crew and flight.combat.ordnance.slots.size() == spec.missiles,
			"crew and missile rack %d" % model)
		expect(flight.ship.dos_drive == spec.drive and flight.ship.dry_mass() == spec.mass
			and flight.ship.thrust_acceleration(Vector3.FORWARD, 0).z > 0.0, "power plant %d" % model)
		for item in range(66):
			var quote := flight.dos_item_offer(item)
			expect(Dos.equipment(item).id == item and quote.has_all(["allowed", "reason", "cost"]), "item %d/%d" % [model, item])
		for index in range(2, 14):
			var drive := flight.dos_drive_offer(index)
			expect(drive.allowed == (index != spec.drive and flight.dos_free_mass(model, index) >= 0),
				"drive fit %d/%d" % [model, index])
		for mod: String in ["combat_ecm", "combat_shield", "combat_launcher", "combat_focus", "combat_energy_pulse"]:
			if flight.service_offer(mod).allowed:
				expect(flight.service_action(mod), "install available %d %s" % [model, mod])
		var count := 0
		while not flight.combat.damage_module().is_empty() and count < 10:
			count += 1
		expect(count > 0 and count <= 5 and flight.combat.failures().size() == count, "independent faults %d" % model)
		var restored := Flight.new()
		if expect(restored.restore(JSON.parse_string(JSON.stringify(flight.snapshot()))), "restore %d" % model):
			expect(restored.ship.dos_model == model and restored.combat.failures() == flight.combat.failures(), "state %d" % model)
			for left in range(count - 1, -1, -1):
				expect(restored.service_action("combat_repair") and restored.combat.failures().size() == left, "repair one %d" % model)
			expect(not restored.service_action("combat_repair"), "no duplicate repair %d" % model)
	expect(active == 45 and seen.size() == 45, "45 unique licensed models")
	expect(Dos.ship(62).name == "Panther Clipper" and Dos.ship(56).name == "Imperial Courier", "actual DOS names")
	expect(Ship.turret_mounts_for(Dos.shell_id(62)) == 3 and Ship.turret_mounts_for(Dos.shell_id(56)) == 0,
		"Panther has both turrets, Imperial Courier has none")
	expect(Dos.ship(14).is_empty() and Dos.ship(72).is_empty() and Dos.equipment(66).is_empty(), "outside original tables")


func _drive() -> void:
	var flight := Flight.new()
	flight.credits = 5000000
	expect(flight.apply_dos_ship(38) and flight.ship.dos_drive == 3, "Cobra Mk III stock")
	expect(Dos.maximum(38, 3) == 1200 and Dos.jump(38, 3, 12.0).fuel == 4 and Dos.jump(38, 3, 12.01).fuel == 0,
		"F903 nominal maximum")
	expect(Dos.jump(38, 3, 3.0).fuel == 1 and Dos.jump(38, 3, 3.01).fuel == 2, "F903 first fuel boundary")
	expect(is_equal_approx(Dos.range_ly(38, 3, 1.0), 3.0) and Dos.range_ly(38, 3, 0.0) == 0.0, "route reserve")
	expect(flight.shipyard_action("dos_drive", "4") and flight.ship.drive_name() == "Class 3 Hyperdrive", "civilian drive")
	expect(not flight.shipyard_action("dos_drive", "9") and not flight.shipyard_action("dos_item", "58"), "overweight engine")
	expect(flight.shipyard_action("dos_item", "47") and flight.ship.dos_drive == 10 and flight.service_action("military_refuel"),
		"military drive and fuel")
	expect(flight.ship.pay_jump(2) and flight.ship.military_waste == 2 and not flight.select_jump_drive(Ship.DRIVE_STANDARD),
		"military waste and blocked legacy bypass")
	var forged := flight.snapshot()
	forged.ship.dos_fit.drive = 1
	expect(not Flight.new().restore(forged), "drive category mismatch")
	expect(flight.apply_dos_ship(15) and flight.ship.missile_rails() == 0 and flight.jump_tariff(0, 1) == 0
		and not flight.service_action("combat_launcher"), "in-system shuttle")
	expect(not flight.shipyard_action("dos_drive", "2") and not flight.service_action("combat_shield"), "fixed drive and capacity")
	expect(not flight.shipyard_action("dos_exchange", "015") and not flight.apply_dos_ship(69), "no special model import through trade")
	expect(flight.shipyard_swap(Ship.STARTER_HULL) and flight.ship.dos_model == -1 and Flight.new().restore(flight.snapshot()),
		"exchange back into campaign hull")


func _personnel() -> void:
	var flight := Flight.new()
	flight.credits = 5000000
	expect(flight.shipyard_action("dos_exchange", "62") and not flight.departure_status().can_request, "large ship needs crew")
	var offers := flight.crew_candidates()
	if not expect(offers.size() == 11, "eleven hires for a twelve-person ship"):
		return
	var sum := 0
	for offer in offers:
		var ask := Crew.interview(offer.id, 0)
		var balance := flight.credits
		expect(not flight.crew_hire(offer.id, ask.minimum - 1) and flight.credits == balance, "reject low bid")
		var accepted := Crew.interview(offer.id, ask.minimum)
		expect(flight.crew_hire(offer.id, ask.minimum) and flight.credits == balance - accepted.fee, "agree terms")
		sum += int(ask.minimum)
	expect(flight.departure_status().can_request and not flight.shipyard_action("dos_exchange", "38"), "full crew and safe exchange")
	var cold := Flight.new()
	if not expect(cold.restore(JSON.parse_string(JSON.stringify(flight.snapshot()))), "restore full weekly roster"):
		return
	expect(cold.crew.advance(Crew.WEEK - 1.0, 0).is_empty(), "no premature charges")
	cold.crew.advance(Crew.WEEK, 0)
	expect(cold.crew.status(Crew.WEEK).arrears == sum, "one week of arrears per member")
	var copy := Crew.new()
	expect(copy.restore(cold.crew.snapshot(), Crew.WEEK), "restore debt")
	for member: Dictionary in copy.status(Crew.WEEK).members:
		expect(copy.pay(member.id, sum).ok, "pay individual")
	expect(copy.status(Crew.WEEK).arrears == 0, "settled")


func _arms() -> void:
	var flight := Flight.new()
	flight.credits = 5000000
	expect(flight.apply_dos_ship(62), "Panther hardware")
	for id: int in Dos.WEAPONS:
		expect(flight.shipyard_action("dos_item", str(id)) and flight.combat.profile().name == Dos.equipment(id).name,
			"replace nose gun %d" % id)
	for item: int in [18, 36, 27]:
		expect(flight.shipyard_action("dos_item", str(item)), "install amplifier %d" % item)
	flight.combat.shield = 0.0
	flight.combat.record_fire(0.0)
	expect(flight.combat.heat == 44.0, "plasma heat")
	flight.combat.advance_energy(0.0, 1.0)
	expect(flight.combat.heat == 20.0 and flight.combat.shield == 9.0, "independent cooling and shield boost")
	for fault: String in ["pulse", "cooler", "booster"]:
		expect(flight.combat.damage_module() == fault, "disable " + fault)
	flight.combat.advance_energy(1.0, 2.0)
	expect(flight.combat.heat == 4.0 and flight.combat.shield == 15.0 and not flight.combat.fire_denial(2.0).is_empty(),
		"working underlying hardware after amplifier failures")
	expect(not flight.shipyard_action("dos_item", "55"), "broken equipment cannot be sold")
	var copy := Flight.new()
	flight.orbit_time = 2.0
	if expect(copy.restore(flight.snapshot()), "independent faults and fitted plasma survive restore"):
		for i in range(3):
			expect(copy.service_action("combat_repair"), "repair DOS module")
		for item: int in [18, 36, 55]:
			expect(copy.shipyard_action("dos_item", str(item)), "sell repaired module %d" % item)
		expect(copy.combat.dos_mass() == 0, "all equipment space reclaimed")


func _touch_yard() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := Main.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = Flight.new()
	game.flight.credits = 5000000
	game._update_display(0.0)
	await process_frame
	var services: Node = game._services
	_tap(viewport, game._hud._actions.get("services"))
	await process_frame
	_tap(viewport, services._yard_toggle)
	await process_frame
	_tap(viewport, services._yard_tabs[Services.YardPage.DOS])
	await process_frame
	_tap(viewport, services._dos_apply)
	await process_frame
	expect(game.flight.ship.dos_model == 38, "yard button buys Cobra")
	_tap(viewport, services._dos_controls[1])
	await process_frame
	_tap(viewport, services._dos_apply)
	await process_frame
	var restored := Flight.new()
	expect(game.flight.ship.dos_drive == 2 and restored.restore(SessionIO.load_state()) and restored.ship.dos_drive == 2,
		"drive button and autosave")
	_tap(viewport, services._dos_controls[2])
	await process_frame
	for i in 4:
		_tap(viewport, services._dos_controls[6])
		await process_frame
	_tap(viewport, services._dos_controls[5])
	await process_frame
	_tap(viewport, services._dos_slot_button)
	await process_frame
	_tap(viewport, services._dos_apply)
	await process_frame
	expect(game.flight.combat.dos_mounts.get("aft", {}).get("id", -1) == 21 and restored.restore(SessionIO.load_state())
		and restored.combat.dos_mounts.has("aft"), "tap DOS gun and aft slot, autosave")
	game.flight.apply_dos_ship(62)
	_tap(viewport, services._crew_toggle)
	await process_frame
	_tap(viewport, services._crew_candidate_rows[0].terms)
	await process_frame
	_tap(viewport, services._crew_candidate_rows[0].hire)
	await process_frame
	expect(game.flight.crew_status().count == 1 and game.flight.crew_status().members[0].weekly, "touch weekly agreement")
	_tap(viewport, services._crew_next)
	await process_frame
	expect(services._crew_page == 1, "touch crew pager")
	_tap(viewport, services._close_button)
	await process_frame
	_tap(viewport, game._hud._actions.get("market"))
	await process_frame
	var market: Node = game._market
	_tap(viewport, market._passenger_tab)
	await process_frame
	_tap(viewport, market._passenger_offer_rows[0].accept)
	await process_frame
	_tap(viewport, market._passenger_more)
	await process_frame
	for i in range(3):
		if not market._passenger_offer_rows[0].accept.disabled:
			break
		_tap(viewport, market._passenger_more)
		await process_frame
	_tap(viewport, market._passenger_offer_rows[0].accept)
	await process_frame
	_tap(viewport, market._passenger_select)
	await process_frame
	expect(game.flight.passenger_status().groups.size() == 2 and game.flight.passenger_status().selected == 0,
		"touch two passenger groups and switch focus")
	_tap(viewport, market._passenger_discharge_button)
	await process_frame
	expect(game.flight.passenger_status().groups.size() == 1, "cancel only one group")
	viewport.queue_free()
	await process_frame


func _tap(viewport: SubViewport, button: Button) -> void:
	if not expect(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled
		and viewport.get_visible_rect().grow(0.5).encloses(button.get_global_rect()),
		"visible control '%s' at %s" % [button.text, button.get_global_rect()]):
		return
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 13
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		viewport.push_input(event, true)
