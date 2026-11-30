extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const C := preload("res://scripts/sector_catalog.gd")
const D := preload("res://scripts/orbital_dynamics.gd")
const N := preload("res://scripts/orbital_navigation.gd")
const O := preload("res://scripts/orbit_ephemeris.gd")
const A := preload("res://scripts/atmosphere.gd")
const Map := preload("res://scripts/sector_map.gd")
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	test_field()
	test_guidance()
	var flight := test_coast()
	await test_horizon_touch(flight)
	print("Long coast and thermal corridor: %d checks, %d failures" % [checks, failures.size()])
	for failure in failures: printerr(failure)
	quit(int(not failures.is_empty()))

func expect(condition: bool, description: String) -> void:
	checks += 1
	if not condition: failures.append(description)

func test_field() -> void:
	for x: float in [0.0, 2.0, 2.4, 2.5, 2.7, 2.9, 3.0, 4.0]:
		expect(D.field_weight(x) == 1.0 - smoothstep(2.4, 3.0, x), "Legacy gravity taper remains exact")
		expect(D.field_weight(x, true) >= 0.0 and D.field_weight(x, true) <= 1.0, "C2 field stays bounded")
	for edge: float in [2.4, 3.0]:
		var h := 0.0001
		var before := D.field_weight(edge - h, true)
		var at := D.field_weight(edge, true)
		var after := D.field_weight(edge + h, true)
		expect(absf((after - before) / (2.0 * h)) < 0.00001, "The new field has continuous first derivative at its join")
		expect(absf((before - 2.0 * at + after) / (h * h)) < 0.01, "The new field also has continuous curvature at its join")
	var giant := C.FIRST_STREAMED_GAS_GIANT_SITE
	var system := C.system_of_site(giant)
	var radius := float(C.site(giant).radius)
	var source: D.Attractor
	for candidate: D.Attractor in D._sources_for(system):
		if candidate.site == giant: source = candidate
	expect(source != null and source.smooth_curvature, "Actual streamed giant opts into C2 while preserving the full inner well")
	var epoch := 123456.0
	var state := O.sample(giant, epoch)
	var point: Vector3 = state.position + Vector3.UP * radius * 2.7
	var velocity: Vector3 = state.velocity + Vector3.RIGHT * 50.0
	expect(D.coast_step_limit(system, point, velocity, epoch) <= 0.0625, "Moving field transitions refine the shared coast integration step")
	expect(D.coast_step_limit(system, state.position + Vector3.UP * radius * 10.0, velocity, epoch) == 0.25,
		"Distant coasting retains its efficient step")
	expect(D.coast_step_limit(system, Vector3(INF,0,0), velocity, epoch) == 0.0, "Invalid state has no usable integration step")
	var live := Flight.new()
	live.system_id = system
	live.orbit_time = epoch
	expect(D.acceleration(live, point).distance_to(D.acceleration_at_epoch(system, point, epoch)) < 0.0000001,
		"Live and forecast sample the same moving field at the same epoch")

func test_guidance() -> void:
	var venus := C.STREAMED_SITE_LIMIT + 2
	var speed := 65.0
	var band := A.entry_band(venus, speed)
	var fitted := A.entry_band(venus, speed, 0.52)
	var between := (float(band.minimum_altitude) + float(fitted.minimum_altitude)) * 0.5
	var unshielded := A.entry_guidance(venus, speed, between, 0.0, 0.0)
	var shielded := A.entry_guidance(venus, speed, between, 0.0, 0.0, 0.52)
	expect(unshielded.available and unshielded.action == "slow" and unshielded.shield_recommended
		and "теплозащиты" in unshielded.hint, "Equipment advice reflects the actual unshielded thermal corridor")
	expect(shielded.in_corridor and shielded.action == "hold" and not shielded.shield_recommended,
		"The same altitude is thermally acceptable with the installed shield")
	var hot := A.entry_guidance(venus, speed, between, 0.0, 89.0, 0.52)
	expect(not hot.in_corridor and hot.action == "cool", "Retained hull heat prevents a false safe-corridor claim")
	var descent := A.entry_guidance(venus, speed, float(fitted.minimum_altitude) + 1.0, -2.0, 0.0, 0.52)
	expect(descent.action == "climb" and not descent.in_corridor and descent.boundary_seconds < 1.0,
		"Descending out of a safe thermal band warns before crossing its lower bound")
	expect(A.entry_guidance(C.STREAMED_SITE_LIMIT + 4, 50.0, 10.0, -1.0, 0.0).action == "vacuum"
		and not A.entry_guidance(venus, NAN, 10.0, 0.0, 0.0).available, "Vacuum and malformed inputs cannot create a thermal corridor")
	var live := Flight.new()
	live.start_solar_voyage()
	live.select_target(venus)
	var radial := Vector3.BACK * (float(C.site(venus).radius) + between)
	live.position = live.target_position(venus) + radial
	live.velocity = A.air_drift(venus, radial, live.target_velocity(venus)) + Vector3.UP * speed
	var status := live.atmosphere_status()
	expect(status.has("thermal_guidance") and status.thermal_guidance.shield_recommended,
		"Live instruments publish nominal-radius equipment guidance before terrain altitude formatting")

func test_coast() -> Flight:
	var live := Flight.new()
	Fixture.launch(live)
	live.set_flight_assist(false)
	var giant := C.GAS_GIANT_ID
	var radius := float(C.site(giant).radius)
	live.position = live.target_position(giant) + Vector3.UP * radius * 2.65
	live.velocity = live.target_velocity(giant) + Vector3(1.2, -0.6, 0.0)
	live.select_target(giant)
	var before := live.snapshot()
	var forecast := N.forecast(live, 600.0, giant)
	expect(forecast.impact < 0 and forecast.seconds == 600.0 and forecast.points.size() <= 128
		and forecast.integration_steps > 2400 and live.snapshot() == before,
		"A deterministic ten-minute moving-field forecast adapts its steps, stays bounded and never mutates flight")
	var fuel := live.ship.fuel
	var initial_center := live.target_position(giant)
	live.update(600.0, Vector2.ZERO, 0.0, false, false)
	var error := live.position.distance_to(forecast.points[-1])
	print("W17 actual moving-body 600s coast endpoint error: %.4f m; integration steps: %d" % [error, forecast.integration_steps])
	expect(error < 1.0 and live.ship.fuel == fuel and live.ship.hull == 100.0,
		"A real ten-minute unpowered coast reaches the moving-source forecast without consuming fuel or hull")
	var motion := live.target_position(giant) - initial_center
	expect(motion.length() > 100.0
		and (forecast.points[-1] - forecast.relative_points[-1]).distance_to(motion) < 0.05,
		"The long forecast anchors to the body's actual curved displacement rather than a frozen source")
	return live

func test_horizon_touch(flight: Flight) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1544,720)
	root.add_child(viewport)
	var map := Map.new()
	viewport.add_child(map)
	map.open(flight)
	map._set_panel("trajectory")
	await process_frame
	var button: Button = map._forecast_horizon_button
	for expected: float in [600.0, 900.0, 180.0]:
		for pressed: bool in [true,false]:
			var touch := InputEventScreenTouch.new()
			touch.index = 16
			touch.position = button.get_global_rect().get_center()
			touch.pressed = pressed
			viewport.push_input(touch,true)
		await process_frame
		expect(map._forecast_horizon == expected and "мин" in button.text,
			"The actual map touch action selects 3/10/15-minute engine-off prediction")
	viewport.queue_free()
	await process_frame
