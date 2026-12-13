extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Game := preload("res://main.tscn")
const ROCK := 2
const SECOND := 4

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_stored_laser()
	_test_manual_processor_approach()
	_test_three_drills()
	await _test_parallel_drills()
	print("Parallel mining: %d checks, %d failures" % [checks, failures.size()])
	for failure in failures:
		printerr(failure)
	quit(int(not failures.is_empty()))


func _test_stored_laser() -> void:
	var pilot := Flight.new()
	pilot.credits = 12000
	var initial := pilot.mining.reserve_at(ROCK)
	if not _expect(pilot.service_action("mining_laser") and Fixture.depart(pilot) and pilot.select_target(ROCK),
			"Install the module, leave the yard and choose the asteroid"):
		return
	pilot.position = pilot.target_gate(ROCK)
	pilot.velocity = pilot.target_velocity(ROCK)
	var aim := (pilot.target_position(ROCK) - pilot.position).normalized()
	pilot.yaw = atan2(-aim.x, -aim.z)
	pilot.pitch = asin(clampf(aim.y, -1.0, 1.0))
	if not _expect(pilot.fire_mining_pulse() and pilot.local_fragments().size() == 1,
			"Leave one detached fragment by the moving asteroid"):
		return
	pilot.select_target(0)
	pilot.set_autopilot(true)
	if not _expect(_until(pilot, func() -> bool: return pilot.docked == 0)
			and Flight.new().restore(pilot.snapshot()), "Dock and save before removing the mining tool"):
		return
	var before := pilot.snapshot()
	for manual in [true, false]:
		var swap := Flight.new()
		if not _expect(swap.restore(before), "Load the docked pilot"):
			return
		var changed := swap.service_action("remove_mining_laser") if manual else swap.shipyard_action("catalog_purchase", "outline")
		if not _expect(changed and not swap.ship.mining_laser and swap.service_offer("mining_laser").stored,
				"Manual removal or a hull change places the paid module in reserve"):
			return
		var cold := Flight.new()
		var state := swap.snapshot()
		if not _expect(cold.restore(JSON.parse_string(JSON.stringify(state)))
				and cold.local_fragments().size() == 1 and cold.mining.reserve_at(ROCK) == initial - 1
				and not cold.ship.mining_laser and cold.service_offer("mining_laser").stored,
				"Restore the loose fragment when the mining tool is in reserve, manual=%s" % manual):
			continue
		var invalid := state.duplicate(true)
		invalid.ship.erase("fittings_reserve")
		_expect(not cold.restore(invalid) and cold.local_fragments().size() == 1,
			"A fragment with no owned mining tool still fails validation atomically")
		var funds := cold.credits
		if not manual:
			_expect(cold.shipyard_action("switch", cold.shipyard_storage()[0].id), "Reclaim the compatible hull")
		_expect(cold.service_action("mining_laser") and cold.credits == funds and cold.ship.mining_laser
			and cold.local_fragments().size() == 1, "Restore the reserved module once without spending or duplicating ore")


func _test_manual_processor_approach() -> void:
	var pilot := Flight.new()
	pilot.credits = 1800
	if not _expect(pilot.autopilot_equipment_action() and pilot.service_action("surface_processor")
			and pilot.market_trade("ice", "buy", 2) and pilot.market_trade("grain", "buy", 1)
			and Fixture.launch(pilot) and _land(pilot, ROCK) and pilot.processor_action("processor_deploy")
			and pilot.dock_action(), "Leave a laboratory on the surface without an autopilot"):
		return
	_expect(pilot.processor_action("processor_route") and pilot.target == ROCK and not pilot.autopilot
		and not pilot.processor_status().navigating and pilot.processor_status().can_route,
		"Manual approach selects the body without claiming a non-existent automatic descent")


func _test_three_drills() -> void:
	var pilot := Flight.new()
	pilot.credits = 900
	if not _expect(pilot.service_action("buy_rig") and pilot.service_action("buy_rig")
			and Fixture.launch(pilot) and _land(pilot, ROCK) and pilot.select_rig_slot(1)
			and pilot.leave_remote_rig() and pilot.dock_action() and _land(pilot, SECOND)
			and pilot.select_rig_slot(2) and pilot.leave_remote_rig() and pilot.dock_action()
			and _land(pilot, 8) and pilot.select_rig_slot(0) and pilot.mine_action(),
			"Use two remote drills and a local drill on a comet"):
		return
	var resumed := Flight.new()
	if not _expect(resumed.restore(pilot.snapshot()), "All three installations restore with the first drill selected"):
		return
	resumed.update(85.0, Vector2.ZERO, 0.0, false, false)
	var full := resumed.snapshot()
	_expect(full.mining.phase == Rig.READY and full.mining.pending_ore == Rig.BATCH
		and full.rig_fleet.extra[0].stored == 48 and full.rig_fleet.extra[1].stored == 48
		and resumed.mining.ore_hold == 0 and Flight.new().restore(full),
		"Full autonomous buffers wait independently while the local drill awaits recovery")


func _test_parallel_drills() -> void:
	var pilot := Flight.new()
	pilot.credits = 900
	if not _expect(pilot.service_action("buy_rig") and Fixture.launch(pilot) and _land(pilot, ROCK)
			and pilot.leave_remote_rig() and pilot.select_rig_slot(1), "Install the first drill and select a spare"):
		return
	_expect(not pilot.mine_action() and not pilot.leave_remote_rig(),
		"Local and unattended operations cannot share a deposit")
	if not _expect(pilot.dock_action() and _land(pilot, SECOND) and Session.save_state(pilot.snapshot()) == OK,
			"Land on another deposit and save with the first drill still working"):
		return
	var game := Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._update_display(0.0)
	await process_frame
	var flight: Flight = game.flight
	var initial := flight.mining.reserve_at(SECOND)
	var remote_initial := flight.mining.reserve_at(ROCK)
	var mine: Button = game._hud._actions["mine"]
	_expect(mine.is_visible_in_tree() and not mine.disabled, "A spare in the selected slot enables touch mining")
	_touch(mine)
	if not _expect(flight.mining.phase == Rig.DEPLOYING and not flight.dock_action()
			and not flight.select_rig_slot(0), "Local deployment locks selection and takeoff until retrieval"):
		game.queue_free()
		await process_frame
		return
	flight.update(4.0, Vector2.ZERO, 0.0, false, false)
	game._journal.open(flight)
	_expect(game._journal._rig_slots[0].disabled and game._journal._rig_slots[1].disabled
		and "на грунте" in game._journal._rig_slots[1].text and "Верните модуль" in game._journal._rig_hint.text,
		"The journal explains why the active local drill cannot be switched")
	game._journal.close()
	var drilling := flight.snapshot()
	_expect(flight.mining.phase == Rig.DRILLING and Flight.new().restore(drilling),
		"Two deposits can be active in the same saved flight")
	var broken := drilling.duplicate(true)
	broken.rig_fleet.selected = 0
	_expect(not Flight.new().restore(broken), "Reject a drill attributed to two operations simultaneously")
	broken = drilling.duplicate(true)
	broken.remote_rig.site_id = SECOND
	broken.remote_rig.direction = [0.0, 0.0, 1.0]
	_expect(not Flight.new().restore(broken), "Reject overlapping local and remote deposits")
	var cold := Flight.new()
	if _expect(cold.restore(JSON.parse_string(JSON.stringify(drilling))), "Cold restore while both drills are active"):
		cold.update(11.0, Vector2.ZERO, 0.0, false, false)
		var ready := cold.snapshot()
		_expect(cold.mining.phase == Rig.READY and cold.mining.pending_ore == Rig.BATCH
			and cold.mining.reserve_at(SECOND) == initial and cold.mining.ore_hold == 0
			and int(ready.remote_rig.stored) > 0
			and cold.mining.reserve_at(ROCK) + int(ready.remote_rig.stored) == remote_initial,
			"Remote output advances without consuming the pending local batch")
		_expect(Flight.new().restore(ready) and cold.mine_action() and Flight.new().restore(cold.snapshot()),
			"Ready and retrieval phases both remain loadable")
		cold.update(4.0, Vector2.ZERO, 0.0, false, false)
		_expect(cold.mining.ore_hold == Rig.BATCH and cold.mining.reserve_at(SECOND) == initial - Rig.BATCH
			and cold.select_rig_slot(0) and cold.remote_rig_status().active and cold.dock_action()
			and Flight.new().restore(cold.snapshot()), "Collect the batch, switch drills and take off with both reserves valid")
	flight.update(12.0, Vector2.ZERO, 0.0, false, false)
	game._update_display(0.0)
	await process_frame
	_expect(mine.is_visible_in_tree() and not mine.disabled and game._hud._actions["dock"].disabled,
		"Surface HUD exposes the recovery command and keeps takeoff blocked")
	_touch(mine)
	flight.update(3.0, Vector2.ZERO, 0.0, false, false)
	game._update_display(0.0)
	await process_frame
	_touch(game._hud._actions["dock"])
	_expect(not flight.landed and flight.mining.ore_hold == Rig.BATCH, "Touch recovery releases takeoff")
	game.queue_free()
	await process_frame


func _land(pilot: Flight, site: int) -> bool:
	if not pilot.select_target(site):
		return false
	var spin := Terrain.spin_basis(site, pilot.orbit_time)
	var ground := pilot.target_position(site) + spin * Terrain.point(site, Vector3.BACK)
	pilot.position = ground + spin * Vector3.BACK * 7.0
	pilot.velocity = pilot.surface_velocity(site, ground)
	var aim := -(spin * Terrain.normal(site, Vector3.BACK))
	pilot.yaw = atan2(-aim.x, -aim.z)
	pilot.pitch = asin(clampf(aim.y, -1.0, 1.0))
	pilot.gear_deployed = true
	pilot.gear_extension = 1.0
	return pilot.dock_action()


func _until(pilot: Flight, reached: Callable) -> bool:
	for _index in range(120 * 60):
		if reached.call():
			return true
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return reached.call()


func _touch(button: Button) -> void:
	for press in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = press
		root.push_input(event, true)


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition
