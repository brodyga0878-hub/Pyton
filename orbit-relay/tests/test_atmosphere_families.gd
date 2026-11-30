extends SceneTree

const A := preload("res://scripts/atmosphere.gd")
const Families := preload("res://scripts/atmosphere_families.gd")
const C := preload("res://scripts/sector_catalog.gd")
const F := preload("res://scripts/flight_sim.gd")
const Fix := preload("res://tests/flight_fixture.gd")
const N := preload("res://scripts/orbital_navigation.gd")
const T := preload("res://scripts/surface_terrain.gd")
# Generated and successfully cold-restored by unmodified published 0.129.0,
# commit b6da7e3, while this world was vacuum. No payload values were edited.
const OLD_SAVE := "res://tests/fixtures/atmosphere-v72-red16-landed.json"
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	test_assignment()
	test_boundaries()
	test_live_entries()
	test_landings_and_old_save()
	print("Additional atmospheric families: %d checks, %d failures" % [checks, failures.size()])
	for failure: String in failures: printerr(failure)
	quit(int(not failures.is_empty()))

func expect(condition: bool, description: String) -> bool:
	checks += 1
	if not condition: failures.append(description)
	return condition

func planet(index: int) -> int:
	return C.FIRST_STREAMED_RED_FAMILY_SITE + index * 2 + 1

func flight_at(site: int, shield := false) -> F:
	var f := F.new()
	if shield:
		f.credits = 1000
		expect(f.service_action("heat_shield"), "The matched test ship purchases a real heat shield before departure")
	Fix.launch(f)
	f.system_id = C.system_of_site(site)
	f.cartography.mark_discovered(f.system_id, f.orbit_time)
	f.select_target(site)
	f.set_flight_assist(false)
	return f

func place_entry(f: F, site: int, speed := 80.0) -> void:
	var radius := float(C.site(site).radius)
	var altitude := maxf(float(A.profile(site).height) * 0.5, radius * (T.MAX_RADIUS_FACTOR - 1.0) + T.CONTACT_CLEARANCE + 2.0)
	var radial := Vector3.BACK * (radius + altitude)
	f.position = f.target_position(site) + radial
	f.velocity = A.air_drift(site, radial, f.target_velocity(site)) + Vector3.UP * speed

func test_assignment() -> void:
	var counts := {}
	for i in range(32):
		var site := planet(i)
		var p := A.profile(site)
		expect(A.profile(site - 1).is_empty(), "The red star never becomes an atmosphere source")
		if i < 16:
			expect(p.is_empty(), "The earlier vacuum moon/port/test families keep their original environment")
		else:
			counts[p.id] = int(counts.get(p.id, 0)) + 1
			expect(C.is_mine_site(site) and T.landable(site, Vector3.BACK)
				and site in A.source_sites(C.system_of_site(site)), "Every new climate is attached to an actual landable, moving world")
	expect(counts.size() == 3 and counts.values().reduce(func(total, value): return total + value, 0) == 16,
		"Exactly sixteen fictional worlds exercise all three data-driven families")
	for site: int in A.PROFILES:
		var p := A.profile(site)
		var altitude := float(p.height) * 0.37
		var depth := clampf((float(p.height) - altitude) / float(p.height), 0.0, 1.0)
		expect(A.density_at_altitude(site, altitude) == float(p.density) * depth * depth
			and A.safe_entry_speed(site) == 38.0, "Existing authored density arithmetic and entry balance remain exact")
	expect(A.profile(C.STREAMED_SITE_LIMIT + 4).is_empty() and A.profile(C.FIRST_STREAMED_GAS_MOON_SITE).is_empty(),
		"Known airless moons are not reclassified by a climate mapping")

func test_boundaries() -> void:
	var thresholds := []
	for i in range(16, 19):
		var site := planet(i)
		var p := A.profile(site)
		thresholds.append(A.safe_entry_speed(site))
		var outside := flight_at(site)
		var radius := float(C.site(site).radius)
		var radial := Vector3.BACK * (radius + float(p.height) + 10.0)
		var point: Vector3 = outside.target_position(site) + radial
		var inward := A.air_drift(site, radial, outside.target_velocity(site)) + Vector3.FORWARD * 80.0
		expect(A.forecast_step_limit(outside.system_id, point, inward, outside.orbit_time, 0.25) < 0.025,
			"A segment entering a moving shell from outside refines before its first atmospheric sample")
		radial += Vector3.BACK * 100.0
		point = outside.target_position(site) + radial
		expect(A.forecast_step_limit(outside.system_id, point, inward, outside.orbit_time, 0.25) == 0.25,
			"Distant coasting remains efficient outside the reachable shell envelope")
		expect(A.density_at_altitude(site, float(p.height)) == 0.0
			and A.density_at_altitude(site, float(p.height) + 0.01) == 0.0
			and A.density_at_altitude(site, -1.0) == float(p.density), "Density joins vacuum continuously and stays bounded below the nominal surface")
		for shield: float in [1.0, 0.52]:
			var limit := A.safe_entry_speed(site, shield)
			expect(A.heat_target(limit, float(p.density), site) * shield <= 65.00001,
				"The family-specific speed threshold matches the actual heat law and installed equipment")
			var band := A.entry_band(site, 140.0, shield)
			var high := float(band.minimum_altitude) + 0.01
			var low := float(band.minimum_altitude) - 0.01
			expect(A.heat_target(140.0, A.density_at_altitude(site, high), site) * shield < 65.0
				and A.heat_target(140.0, A.density_at_altitude(site, low), site) * shield > 65.0,
				"Both sides of the predicted thermal boundary agree with the family's nonuniform density gradient")
			var f := flight_at(site, shield < 1.0)
			radial = Vector3.BACK * (float(C.site(site).radius) + high)
			f.position = f.target_position(site) + radial
			f.velocity = A.air_drift(site, radial, f.target_velocity(site)) + Vector3.UP * 140.0
			var sampled := A.sample(f, f.position, f.velocity)
			expect(sampled.site == site and sampled.inside and absf(float(sampled.altitude) - high) < 0.002
				and absf(float(sampled.density) - A.density_at_altitude(site, high)) < 0.0002,
				"Actual live moving-body samples use the same density and boundary as predictive advice")
			var grazing: Dictionary = f.atmosphere_status().thermal_guidance
			f.velocity -= radial.normalized() * 4.0
			var direct: Dictionary = f.atmosphere_status().thermal_guidance
			expect(grazing.action == "hold" and grazing.in_corridor and direct.action == "climb"
				and not direct.in_corridor and direct.projected_heat > grazing.projected_heat,
				"Actual grazing entry stays in the band while a direct descent at the same point warns before crossing it")
		var fitted := A.entry_band(site, 140.0, 0.52)
		expect(fitted.minimum_altitude < A.entry_band(site, 140.0).minimum_altitude,
			"A real shield expands every new family's admissible thermal depth")
	expect(thresholds[0] > thresholds[1] and thresholds[1] > thresholds[2],
		"Thin, temperate and dense families have genuinely different full-density entry limits")

func test_live_entries() -> void:
	var heats := []
	var losses := []
	for i in range(16, 19):
		var site := planet(i)
		var ordinary := flight_at(site)
		var shielded := flight_at(site, true)
		place_entry(ordinary, site)
		place_entry(shielded, site)
		var start := ordinary.atmosphere_status()
		var before := ordinary.snapshot()
		var forecast := N.forecast(ordinary, 0.4, site)
		expect(ordinary.snapshot() == before and forecast.impact < 0, "Atmospheric forecasting remains advisory and uses an unobstructed real trajectory")
		var direct := A.drag(ordinary.velocity, start.drift, start.density, Fix.STEP)
		expect(direct.distance_to(A.drag_at_epoch(ordinary.system_id, ordinary.position, ordinary.velocity, ordinary.orbit_time, Fix.STEP)) < 0.00001,
			"Forecast drag at a fixed epoch exactly agrees with the live body's family density and air drift")
		var fuel := ordinary.ship.fuel
		for frame in range(24):
			ordinary.update(Fix.STEP, Vector2.ZERO, 0.0, false, false)
			shielded.update(Fix.STEP, Vector2.ZERO, 0.0, false, false)
		heats.append(ordinary.entry_heat)
		losses.append(float(start.relative_speed) - float(ordinary.atmosphere_status().relative_speed))
		expect(ordinary.entry_heat > 0.0 and shielded.entry_heat <= ordinary.entry_heat * 0.52 + 0.00001
			and ordinary.position.distance_to(shielded.position) < 0.004 and ordinary.velocity.distance_to(shielded.velocity) < 0.004,
			"Real shielded and unshielded crossings retain identical drag and at least the specified thermal protection (including the old cool-to-zero floor)")
		expect(ordinary.ship.fuel == fuel and ordinary.ship.hull == 100.0
			and ordinary.position.distance_to(forecast.points[-1]) < 0.5,
			"Actual atmospheric drift follows the family-aware forecast without fuel burn or collision")
		print("ENV family %s: heat=%.4f speed_loss=%.4f forecast_error=%.5f m" % [A.profile(site).id, ordinary.entry_heat, losses[-1], ordinary.position.distance_to(forecast.points[-1])])
	expect(heats[0] < heats[1] and heats[1] < heats[2] and losses[0] < losses[1] and losses[1] < losses[2],
		"All three families produce ordered, different heating AND aerodynamic braking in actual flight")

func test_landings_and_old_save() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OLD_SAVE))
	var cold := F.new()
	expect(int(old.schema) == 72 and cold.restore(old) and cold.landed_site == planet(16)
		and cold.ship.hull == 100.0 and cold.entry_heat == 0.0 and A.sample(cold, cold.position, cold.velocity).inside,
		"An actual published schema72 vacuum landing reloads unchanged on the newly atmospheric world")
	expect(cold.dock_action() and not cold.landed, "The old landed save can take off through the newly introduced atmosphere")
	cold.update(0.5, Vector2.ZERO, 0.0, false, false)
	expect(cold.atmosphere_status().vertical_speed > 0.0 and cold.ship.hull == 100.0 and cold.entry_heat < 2.0,
		"The restored ship climbs safely with working controls and no invented entry damage")
	for i in range(16, 19):
		var site := planet(i)
		var f := flight_at(site)
		f.position = f.target_position(site) + Vector3.BACK * (float(C.site(site).radius) + 100.0)
		f.velocity = f.target_velocity(site)
		f.set_autopilot(true)
		for frame in range(6000):
			if f.landed: break
			f.update(Fix.STEP, Vector2.ZERO, 0.0, false, false)
		expect(f.landed_site == site and f.ship.hull == 100.0 and f.entry_heat < 65.0,
			"The ordinary autopilot lands safely through every new atmosphere without needing a shield")
		var reopened := F.new()
		expect(reopened.restore(JSON.parse_string(JSON.stringify(f.snapshot(), "", true, true))) and reopened.dock_action()
			and not reopened.landed, "A current family landing survives cold reload and permits takeoff")
		var departure_heat := reopened.entry_heat
		var thermal_ceiling := maxf(departure_heat, A.heat_target(10.0, float(A.profile(site).density), site) * reopened.ship.entry_heat_factor())
		reopened.update(0.5, Vector2.ZERO, 0.0, false, false)
		expect(reopened.atmosphere_status().vertical_speed > 0.0 and reopened.ship.hull == 100.0
			and reopened.entry_heat <= thermal_ceiling + 0.1 and reopened.entry_heat < A.HEAT_SAFE_TARGET,
			"Cold-loaded %s takeoff: vertical=%.4f hull=%.4f heat=%.4f landed=%s" % [A.profile(site).id, reopened.atmosphere_status().vertical_speed, reopened.ship.hull, reopened.entry_heat, reopened.landed])
