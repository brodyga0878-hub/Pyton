extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Main := preload("res://main.tscn")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const GIANT := Catalog.GAS_GIANT_ID
const DURATION := 90.0

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var pilot := _setup_flight()
	_test_integrator(pilot)
	await _test_map_touch(pilot)
	for failure: String in _failures:
		printerr(failure)
	print("Dominant body gravity: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _setup_flight() -> Flight:
	var flight := Flight.new()
	Fixture.launch(flight)
	flight.set_flight_assist(false)
	flight.select_target(GIANT)
	var center := flight.target_position(GIANT)
	var radius := float(Catalog.site(GIANT).radius)
	flight.position = center + Vector3.UP * radius * 2.55
	flight.velocity = flight.target_velocity(GIANT) + Vector3(1.75, -0.15, 0.0)
	return flight


func _test_integrator(pilot: Flight) -> void:
	var radius := float(Catalog.site(GIANT).radius)
	var giant := Orbit.sample(GIANT, pilot.orbit_time)
	var relative_radius := pilot.position.distance_to(giant.position) / radius
	var giant_pull := Dynamics.point_acceleration(pilot.position, giant.position,
		Dynamics.gravity_parameter(GIANT) * Dynamics.field_weight(relative_radius), radius)
	var quantum := Vector3.ONE * Dynamics.LOCAL_ACCELERATION_QUANTUM
	var summed_pull := pilot.gravity_at(pilot.position)
	var initially := pilot.position
	var initial_snapshot := pilot.snapshot()
	if not _expect(pilot.set_local_gravity(true), "The physical pilot can select dominant-body gravity"):
		return
	var primary := Catalog.star_for(pilot.system_id)
	var center_acceleration := Dynamics.point_acceleration(giant.position, pilot.target_position(primary),
		Dynamics.gravity_parameter(primary), Catalog.stellar_clearance(primary))
	_expect(pilot.gravity_at(pilot.position).is_equal_approx(giant_pull.snapped(quantum) + center_acceleration)
		and pilot.gravity_at(pilot.position).distance_to(summed_pull) > 0.00001
		and pilot.position == initially, "The moving giant's acceleration and quantized relative pull replace the summed field without a position jump")
	var far := pilot.target_position(primary) + Vector3.UP * 740.0
	var radial := Dynamics.point_acceleration(far, pilot.target_position(primary),
		Dynamics.gravity_parameter(primary), Catalog.stellar_clearance(primary))
	_expect(pilot.gravity_at(far).is_equal_approx(radial.snapped(quantum)),
		"The strongest source changes to the star in its own neighborhood")

	var before := pilot.snapshot()
	var rounded: Dictionary = JSON.parse_string(JSON.stringify(before, "", true, true))
	var reloaded := Flight.new()
	_expect(reloaded.restore(rounded) and reloaded.local_gravity and reloaded.snapshot() == before,
		"The selected physical integrator survives a JSON round trip")
	rounded.schema = 73
	_expect(not reloaded.restore(rounded) and reloaded.local_gravity,
		"A previous schema cannot claim the added gravity setting or mutate live flight")
	initial_snapshot.schema = 73
	_expect(reloaded.restore(initial_snapshot) and not reloaded.local_gravity,
		"A previous flight keeps summed gravity and its exact position")
	var summed_forecast := reloaded.orbit_forecast(GIANT, DURATION)
	var forecast := pilot.orbit_forecast(GIANT, DURATION)
	_expect(forecast.integration_policy == "hill_frame_quantized_verlet_v2" and forecast.impact == -1
		and forecast.gravity_body == GIANT and is_equal_approx(forecast.gravity_radius, radius * Dynamics.GAS_FIELD_RADII)
		and forecast.seconds == DURATION and forecast.points.size() > 1 and pilot.snapshot() == before,
		"The prediction integrates the selected model in the moving system and has no side effects")
	var divergence: float = forecast.points[-1].distance_to(summed_forecast.points[-1])
	print("Local giant vs summed 90 s divergence: %.5f m" % divergence)
	_expect(divergence > 0.05 and divergence < 1.0,
		"Following the moving center leaves a small difference due to the other bodies and the stellar tidal field")
	var fuel := pilot.ship.fuel
	for _step in range(roundi(DURATION / 0.1)):
		pilot.update(0.1, Vector2.ZERO, 0.0, false, false)
	var error := pilot.position.distance_to(forecast.points[-1])
	print("Dominant body 90 s forecast error: %.5f m" % error)
	# Use the same one-meter endpoint budget as the established long-coast test.
	_expect(error < 1.0 and pilot.ship.fuel == fuel and pilot.ship.hull == 100.0
		and pilot.target_position(GIANT).distance_to(giant.position) > 10.0,
		"A real coast in this model matches the moving-body forecast without adding thrust or damage")


func _test_map_touch(pilot: Flight) -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var game := Main.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = pilot
	game._handle_action("map")
	game._map._set_panel("trajectory")
	await process_frame
	var button: Button = game._map._gravity_model_button
	_expect(Catalog.site(GIANT).name in game._map._orbit_reference.text,
		"The selected gravitational source is identified separately from the map focus")
	if _expect(viewport.get_visible_rect().encloses(button.get_global_rect())
		and button.is_visible_in_tree() and "главное тело" in button.text,
		"The selected gravity mode is readable on the actual system map"):
		for pressed: bool in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 3
			event.pressed = pressed
			event.position = button.get_global_rect().get_center()
			viewport.push_input(event, true)
		await process_frame
		_expect(not pilot.local_gravity and "суммарное" in button.text
			and game._map._forecast_cache[game._map._orbit_focus].forecast.integration_policy == "moving_body_adaptive_verlet_v1",
			"A real touch changes the model and invalidates the previous trajectory cache")
	viewport.queue_free()
	await process_frame


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
