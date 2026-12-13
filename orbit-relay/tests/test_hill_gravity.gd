extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const EARTH := Catalog.SOLAR_EARTH
const MOON := EARTH + 1
const SOL := Catalog.SOLAR_SYSTEM
const BINARY := Catalog.BINARY_SYSTEM

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_moon_boundary()
	_test_ancestors()
	_test_flyby()
	_test_moving_orbit()
	for message: String in _failures:
		printerr(message)
	print("Moving gravity parents: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_moon_boundary() -> void:
	for epoch: float in [0.0, Orbit.period(MOON) / 2.0, 17280000.0]:
		var earth: Vector3 = Orbit.sample(EARTH, epoch).position
		var moon: Vector3 = Orbit.sample(MOON, epoch).position
		var hill := moon.distance_to(earth) * pow(Dynamics.gravity_parameter(MOON) / (3.0 * Dynamics.gravity_parameter(EARTH)), 1.0 / 3.0)
		var inward := moon.direction_to(earth)
		var inside := moon + inward * hill * 0.96
		var outside := moon + inward * hill * 1.04
		var field := Dynamics.local_field(SOL, inside, epoch)
		var moon_pull := Dynamics.point_acceleration(inside, moon, Dynamics.gravity_parameter(MOON), 27.0)
		var earth_pull := Dynamics.point_acceleration(inside, earth, Dynamics.gravity_parameter(EARTH), 84.0)
		_expect(earth_pull.length() > moon_pull.length() and field.body == MOON and absf(field.radius - hill) < 0.001,
			"The Moon is active inside its instantaneous Hill sphere despite the stronger direct pull from Earth")
		_expect(Dynamics.local_field(SOL, outside, epoch).body == EARTH,
			"Leaving the Moon's sphere on its Earth-facing side returns to the moving planet")
		_expect(field.acceleration.distance_to(moon_pull.snapped(Vector3.ONE * Dynamics.LOCAL_ACCELERATION_QUANTUM)) < 0.00000001,
			"Sol frame motion uses the actual ephemeris, not a second application of the gameplay mass")
		var outward := earth + earth.direction_to(moon) * 475.0
		_expect(Dynamics.local_field(SOL, outward, epoch).body == Catalog.star_for(SOL),
			"The Sun takes over outside the nested Earth-Moon system")
	_expect(Dynamics.local_field(-1, Vector3.ZERO, 0.0).body == -1
		and Dynamics.local_field(SOL, Vector3.INF, 0.0).acceleration == Vector3.ZERO
		and Dynamics.local_field(SOL, Vector3.ZERO, NAN).body == -1, "Invalid requests yield no field")


func _test_ancestors() -> void:
	_expect(Dynamics.local_field(BINARY, Vector3(300000.0, 0.0, 0.0), 0.0).acceleration == Vector3.ZERO,
		"The motion of a distant binary cannot impart a constant acceleration outside both stars")
	for site: int in [Catalog.BINARY_MOON, Catalog.FIRST_RECURSIVE_MOON_SITE, Catalog.FIRST_STREAMED_GAS_MOON_SITE]:
		var system := Catalog.system_of_site(site)
		var epoch := 128.0
		var center: Vector3 = Orbit.sample(site, epoch).position
		var acceleration: Vector3 = (Orbit.sample(site, epoch + 0.25).velocity - Orbit.sample(site, epoch - 0.25).velocity) / 0.5
		var field := Dynamics.local_field(system, center, epoch)
		_expect(field.body == site and field.acceleration.distance_to(acceleration) < 0.000002,
			"All moving ancestors are included once at site %d" % site)
		var parent := Orbit.orbit_parent(site)
		var point := center + Vector3.UP * 0.8 * field.radius
		var ids := Catalog.targets_for(system).duplicate()
		ids.reverse()
		var centers := PackedVector3Array()
		for id: int in ids:
			centers.append(Orbit.sample(id, epoch).position)
		var cached := Dynamics.local_field(system, point, epoch, centers, Dynamics.local_center_slots(system, ids))
		_expect(parent >= 0 and cached.body == site and cached.acceleration == Dynamics.acceleration_at_epoch(system, point, epoch, true),
			"A reordered trajectory obstacle list samples the same field as flight")


func _test_flyby() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.set_flight_assist(false)
	pilot.set_local_gravity(true)
	var moon := pilot.target_position(MOON)
	var toward_earth := moon.direction_to(pilot.target_position(EARTH))
	var tangent := toward_earth.cross(Vector3.UP).normalized()
	pilot.position = moon + toward_earth * 60.0 + tangent * 38.0
	pilot.velocity = pilot.target_velocity(MOON) - toward_earth * 4.0
	_expect(pilot.gravity_at(pilot.position) == Dynamics.acceleration_at_epoch(SOL, pilot.position, pilot.orbit_time, true),
		"Live epoch cache and standalone trajectory sampling agree")
	var before := pilot.snapshot()
	var forecast := pilot.orbit_forecast(EARTH, 30.0)
	_expect(forecast.gravity_body == EARTH and forecast.next_gravity_body == MOON
		and forecast.next_gravity_seconds > 0.0 and forecast.next_gravity_seconds < 15.0
		and forecast.impact == -1 and before == pilot.snapshot(),
		"Earth to Moon transfer is forecast without mutating the ship or changing the selected target")
	var crossed := -1.0
	var returned := false
	for index in range(300):
		pilot.update(0.1, Vector2.ZERO, 0.0, false, false)
		var body := Dynamics.local_field(SOL, pilot.position, pilot.orbit_time).body
		if body == MOON and crossed < 0.0:
			crossed = pilot.orbit_time
			var from_moon := pilot.orbit_forecast(MOON, 20.0)
			_expect(from_moon.gravity_body == MOON and from_moon.next_gravity_body == EARTH, "Forecast includes the exit back to Earth")
			var cold := Flight.new()
			_expect(cold.restore(JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true)))
				and cold.gravity_at(cold.position).is_equal_approx(pilot.gravity_at(pilot.position)),
				"Reloading inside a new sphere derives the same parent from time and position")
		elif body == EARTH and crossed > 0.0:
			returned = true
	var error := pilot.position.distance_to(forecast.points[-1])
	print("Earth–Moon–Earth crossing at %.3f s, predicted %.3f s, endpoint error %.5f m" % [crossed, forecast.next_gravity_seconds, error])
	_expect(crossed > 0.0 and returned and absf(crossed - forecast.next_gravity_seconds) <= 0.11
		and error < 1.0 and pilot.target == EARTH, "The real unpowered coast crosses both boundaries without changing destination")
	pilot.position = moon + toward_earth * 60.0
	pilot.velocity = -toward_earth * 8.0
	var collision := pilot.orbit_forecast(MOON, 10.0)
	_expect(collision.next_gravity_body == MOON and collision.impact == MOON
		and collision.next_gravity_seconds < collision.seconds, "A transition before impact is included in the forecast")


func _test_moving_orbit() -> void:
	var pilot := Flight.new()
	Fixture.launch(pilot)
	pilot.system_id = BINARY
	pilot.target = Catalog.BINARY_MOON
	pilot.set_flight_assist(false)
	pilot.set_local_gravity(true)
	var radius := 68.0
	var initial := pilot.target_position(pilot.target)
	pilot.position = initial + Vector3.UP * radius
	pilot.velocity = pilot.target_velocity(pilot.target) + Vector3.RIGHT * sqrt(Dynamics.gravity_parameter(pilot.target) / radius)
	var forecast := pilot.orbit_forecast(pilot.target, 120.0)
	if _expect(forecast.gravity_body == pilot.target and forecast.next_gravity_body < 0 and forecast.impact < 0,
			"Automatic selection follows the moving moon of a circumbinary planet"):
		var drift := 0.0
		for point: Vector3 in forecast.relative_points:
			drift = maxf(drift, absf(point.distance_to(initial) - radius))
		print("Circumbinary moon maximum forecast radius error over 120 s: %.5f m" % drift)
		_expect(drift < 0.2 and forecast.points[-1].distance_to(forecast.relative_points[-1]) > 50.0,
			"A local circular orbit stays centered on the moving moon in inertial coordinates")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
