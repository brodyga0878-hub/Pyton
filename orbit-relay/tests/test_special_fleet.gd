extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Game := preload("res://main.tscn")
const Fleet := preload("res://scripts/special_fleet.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const RadioView := preload("res://scripts/flight_comms_view.gd")
const Text := preload("res://scripts/flight_text.gd")
const TrafficView := preload("res://scripts/traffic_view.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Text.set_language(0)
	_test_rotations()
	await _test_scanner_call()
	print("Special fleet service traffic: %d checks, %d failures" % [_checks, _failures.size()])
	for message: String in _failures:
		printerr(message)
	quit(int(not _failures.is_empty()))


func _test_rotations() -> void:
	var seen := {}
	var geometries := {}
	var visuals := TrafficView.new()
	root.add_child(visuals)
	var games := [Catalog.HOME_SYSTEM, Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM]
	for system: int in games:
		for index in range(Fleet.SHIFTS_PER_PORT):
			var flight := _at_port(int(Catalog.system(system).arrival_port))
			if index > 0:
				var epoch := index * Fleet.SHIFT_SECONDS + 1.0
				if not _expect(flight.wait_on_calendar(epoch), "Wait for the intended watch using the port calendar"):
					continue
				for step in range(40):
					if flight.orbit_time >= epoch:
						break
					flight.update(1.0, Vector2.ZERO, 0.0, false, false)
			if not _expect(Fixture.depart(flight), "Ordinary launch with the new service lane in system %d" % system):
				continue
			var shift := Fleet.shift(flight)
			var contacts := _special(flight)
			if not _expect(contacts.size() == 1 and shift.remaining > 200 and shift.index == index,
					"Exactly one bounded service slot is exposed during each shift"):
				continue
			var contact := contacts[0]
			var id: String = contact.id
			_expect(not seen.has(id) and contact.name == shift.current and shift.current != shift.next
				and str(contact.fleet_job).length() > 0 and shift.port in flight.local_ports(),
				"The roster has distinct names, real base ports and service purposes")
			seen[id] = true
			var position: Vector3 = contact.position
			var velocity: Vector3 = contact.velocity
			var nose: Vector3 = contact.forward
			flight.update(0.05, Vector2.ZERO, 0.0, false, false)
			var moved := _special(flight)[0]
			_expect(position.is_finite() and velocity.is_finite() and nose.is_normalized()
				and position.distance_to(flight.target_position(shift.port)) > 200.0
				and ((Vector3(moved.position) - position) / 0.05).distance_to(velocity) < 1.5,
				"The holding lane stays clear and has consistent finite motion")
			visuals.sync([moved], [])
			var actor: Node3D = visuals._ships.get(id)
			if _expect(actor != null and actor.get_meta("hull_key") == id and actor.position == moved.position,
					"A dedicated non-player hull is rendered at the real contact"):
				var mesh: ArrayMesh = actor.get_child(0).mesh
				var bounds := mesh.get_aabb()
				_expect(mesh.get_surface_count() == 1 and bounds.size.length() > 4.0 and not geometries.has(bounds.size),
					"Every specialty hull has distinct visible dimensions")
				geometries[bounds.size] = true
				visuals.set_visual_profile(0)
				_expect(not actor.get_child(2).visible, "The economy graphics setting omits decorative trim")
				visuals.set_visual_profile(1)
				visuals.sync([], [])
				visuals.sync([moved], [])
				_expect(visuals._ships[id] == actor, "Repeated watches reuse their model instances")
			flight.position = Vector3(moved.position) + Vector3.UP * 21.0
			var before := flight.snapshot()
			var radio := flight.comms_status(id)
			var row := _scanner_row(flight, id)
			_expect(row.name == moved.name and not row.attackable and not flight.select_combat_contact(id)
				and radio.available and radio.signal.role == moved.fleet_job and is_equal_approx(radio.signal.range, 21.0),
				"A genuine scanner contact opens a safe radio channel with a live range and role")
			_expect(flight.comms_action("report", id) and moved.fleet_report in flight.comms_status(id).receipt
				and flight.snapshot() == before, "The selected ship returns a substantive report without changing the saved voyage")
			_expect(flight.comms_action("route", id) and flight.target == shift.port,
				"Port directions point to the ship's actual home hub")
			var restored := Flight.new()
			var snapshot := flight.snapshot()
			_expect(restored.restore(snapshot) and _special(restored) == _special(flight),
				"A cold save restores the current service track using the same clock")
			flight.orbit_time = (index + 1) * Fleet.SHIFT_SECONDS
			_expect(not flight.comms_status(id).available and not flight.comms_action("report", id),
				"A change of shift retires the previous contact and rejects stale commands")
	_expect(seen.size() == 12 and geometries.size() == 12 and visuals._hulls.size() == 12,
		"All twelve profiles are reachable and allocate one reusable mesh each")
	visuals.queue_free()
	var solar := Flight.new()
	solar.start_solar_voyage()
	_expect(Fleet.shift(solar).is_empty() and _special(solar).is_empty(),
		"The scientific Solar system remains free of campaign support traffic")


func _test_scanner_call() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := Game.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._comms.set_process(false)
	game._update_display(0.0)
	await process_frame
	_tap(viewport, game._hud._actions["comms"].get_global_rect().get_center())
	await process_frame
	var panel: CanvasLayer = game._comms
	_expect(panel.is_open() and "Внешняя вахта" in panel._summary.text and "Шифр" in panel._summary.text,
		"The port dispatcher identifies the watch and upcoming ship on a phone viewport")
	panel.handle_back()
	if not _expect(Fixture.depart(game.flight), "Leave the start berth in the complete scene"):
		viewport.queue_free()
		return
	var rescue := _special(game.flight)[0]
	game.flight.position = Vector3(rescue.position) + Vector3.UP * 21.0
	game.flight.ship.fuel = 1.0
	game._update_display(0.0)
	await process_frame
	var hud: CanvasLayer = game._hud
	_tap(viewport, hud._actions["navigation_toggle"].get_global_rect().get_center())
	await process_frame
	_tap(viewport, hud._actions["scanner_toggle"].get_global_rect().get_center())
	game._update_display(0.0)
	await process_frame
	var index: int = hud._scanner_ids.find(rescue.id)
	if _expect(index >= 0 and hud.scanner_is_open(), "Open the actual scanner and find the rescue craft by name"):
		var list: ItemList = hud._scanner_list
		var point := list.get_global_rect().position + list.get_item_rect(index).get_center()
		_tap(viewport, point)
		_expect(hud.radio_contact_id() == rescue.id and not game._recon.is_open(),
			"A visible row takes priority over overlapping cockpit buttons")
		_tap(viewport, hud._actions["comms_contact"].get_global_rect().get_center())
		await process_frame
		_expect(panel.is_open() and panel.contact_id() == rescue.id and rescue.name in panel._title.text,
			"A touch on the scanner opens the selected specialty ship channel")
		panel._process(RadioView.CONNECT_TIME + 0.01)
		await process_frame
		_tap(viewport, panel._buttons["report"].get_global_rect().get_center())
		panel._process(RadioView.TRANSMIT_TIME + 0.01)
		_expect(panel._receipt.visible and "внешнего створа" in panel._receipt.text,
			"The specialty radio report appears in the video link")
		_tap(viewport, panel._buttons["distress"].get_global_rect().get_center())
		panel._process(RadioView.TRANSMIT_TIME + 0.01)
		_expect(is_equal_approx(game.flight.ship.fuel, 6.0) and rescue.name in panel._receipt.text
			and not game.flight.comms_action("distress", rescue.id),
			"The local rescue craft delivers the existing emergency reserve and observes its cooldown")
	Text.set_language(1)
	var english: Dictionary = game.flight.comms_status(rescue.id)
	_expect("Rescue watch" in english.summary and "Rescue cutter Loop" in english.title,
		"The specialty channel switches its substantive fields to English")
	Text.set_language(0)
	viewport.queue_free()
	await process_frame


func _at_port(port: int) -> Flight:
	var flight := Flight.new()
	var state := flight.snapshot()
	var berth := flight.docking_position(port)
	state.merge({"docked": port, "target": port, "system_id": Catalog.system_of_site(port),
		"position": [berth.x, berth.y, berth.z]}, true)
	_expect(flight.restore(state), "Restore an ordinary save at the service hub")
	return flight


func _special(flight: Flight) -> Array[Dictionary]:
	return flight.traffic_contacts().filter(func(contact: Dictionary) -> bool: return contact.has("fleet_id"))


func _scanner_row(flight: Flight, id: String) -> Dictionary:
	for row: Dictionary in flight.scanner_status(flight.traffic_contacts()).contacts:
		if row.id == id:
			return row
	return {}


func _tap(viewport: SubViewport, point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = point
		event.pressed = pressed
		viewport.push_input(event, true)


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition
