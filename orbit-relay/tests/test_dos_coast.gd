extends SceneTree
## Exercise the cockpit control and persisted native state, including partial
## time steps which do not appear in the word-level DOS controls.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Coast := Dynamics.DosCoast
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Main := preload("res://main.tscn")
const EARTH := Catalog.SOLAR_EARTH
const MOON := EARTH + 1
const SOL := Catalog.SOLAR_SYSTEM
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_surfaces()
	_clocks()
	_handoff()
	_recovery()
	await _map()
	print("DOS coast · %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		if failures < 12:
			printerr("Failure ", label)
	return value


func _surfaces() -> void:
	var total := 0
	var systems := 0
	var epoch := 350.05
	for system: int in Catalog.DosFlight.Index.SYSTEMS:
		var sources := Dynamics._sources_for(system)
		var centers := PackedVector3Array()
		var seen := {}
		for source: Dynamics.Attractor in sources:
			centers.append(Orbit.sample(source.site, epoch).position)
		for a: Dynamics.Attractor in sources:
			if a.native_force == null:
				continue
			var state := Orbit.sample(a.site, epoch)
			var point: Vector3 = state.position + Vector3.UP * (a.radius + 0.01)
			var speed: Vector3 = state.velocity + Vector3.RIGHT * 3.0
			var coast := Coast.new()
			var field := Dynamics._field_at(sources, point, centers, epoch, coast)
			_check(not seen.has(a.dos_index) and a.dos_index in range(1, 0x73)
				and field.body == a.site and field.force != null
				and coast.advance(field.body, field.force, point, speed, epoch, 1.0 / 60.0)
				and coast.position.distance_to(point + speed / 60.0) < 0.05
				and coast.velocity.distance_to(speed) < 1.0, "Surface frame %d" % a.site)
			seen[a.dos_index] = a.site
			total += 1
		if not seen.is_empty():
			systems += 1
	_check(total == 1442 and systems == 119, "Every historical source with nonzero mass, including Sol")
	var far := Vector3(300000, 0, 0)
	var field := Dynamics.local_field(1024, far, epoch, PackedVector3Array(), PackedInt32Array(), Coast.new())
	_check(field.force == null and field.acceleration.is_zero_approx(), "No orbital recoil beyond a binary")
	var phobos := EARTH + 3
	var above: Vector3 = Orbit.sample(phobos, epoch).position + Vector3.UP * 14.0
	var local := Dynamics.local_field(SOL, above, epoch)
	var native := Dynamics.local_field(SOL, above, epoch, PackedVector3Array(), PackedInt32Array(), Coast.new())
	_check(native.body == phobos and native.force == null and local.acceleration == native.acceleration,
		"A zero mantissa preserves the physical fallback")


func _solar(offset := 60.0, height := 38.0) -> Flight:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.set_flight_assist(false)
	var origin := pilot.target_position(MOON)
	var toward := origin.direction_to(pilot.target_position(EARTH))
	pilot.position = origin + toward * offset + Vector3.UP * height
	pilot.velocity = pilot.target_velocity(MOON) - toward * 4.0
	return pilot


func _clocks() -> void:
	var p := _solar()
	p.set_local_gravity(true, true)
	var field := p._flight_field(p.position, p.orbit_time)
	var baseline := PackedByteArray()
	for hz: int in [16, 30, 60, 120, 144]:
		var coast := Coast.new()
		var pos := p.position
		var speed := p.velocity
		var valid := true
		for i in range(2 * hz):
			if not coast.advance(field.body, field.force, pos, speed, float(i) / hz, 1.0 / hz):
				valid = false
				break
			pos = coast.position
			speed = coast.velocity
		if baseline.is_empty():
			baseline = coast._checkpoint
		_check(valid and coast.site == MOON and coast._checkpoint == baseline
			and coast._phase < 0.0000001, "Raw state invariant under %d Hz" % hz)
	var invalid := Coast.new()
	_check(not invalid.advance(field.body, field.force, p.position, p.velocity, 0.0, NAN)
		and not invalid.advance(field.body, field.force, p.position, p.velocity, 0.0, 0.0)
		and not invalid.advance(field.body, field.force, p.position, p.velocity, 0.0, 1.0),
		"Invalid and oversized source steps rejected")


func _handoff() -> void:
	var p := _solar(170.0, 95.0)
	p.set_local_gravity(true, true)
	var forecast := p.orbit_forecast(EARTH, 24.0)
	var previous := EARTH
	var transitions := 0
	var first := -1.0
	var jump := 0.0
	var impulse := 0.0
	for i in range(240):
		var pos := p.position
		var vel := p.velocity
		p.update(0.1, Vector2.ZERO, 0.0, false, false)
		if p.dos_coast.site != previous:
			transitions += 1
			if first < 0:
				first = p.orbit_time
			jump = maxf(jump, p.position.distance_to(pos + vel * 0.1))
			impulse = maxf(impulse, p.velocity.distance_to(vel))
			previous = p.dos_coast.site
	var error := p.position.distance_to(forecast.points[-1])
	print("Earth to Moon · %d transitions, first %.3f s / forecast %.3f s, drift %.5f m, impulse %.6f m/s, endpoint %.6f m" % [
		transitions, first, forecast.next_gravity_seconds, jump, impulse, error])
	_check(forecast.gravity_body == EARTH and forecast.next_gravity_body == MOON and forecast.impact == -1
		and previous == MOON and transitions == 1 and absf(first - forecast.next_gravity_seconds) < 0.12
		and jump < 0.025 and impulse < 0.01 and error < 0.05, "Moving frame transfer without a fictitious impulse")
	var collision := _solar(60.0, 0.0)
	collision.set_local_gravity(true, true)
	collision.velocity = collision.target_velocity(MOON) + collision.position.direction_to(collision.target_position(MOON)) * 8.0
	var impact := collision.orbit_forecast(MOON, 10.0)
	_check(impact.impact == MOON and impact.seconds > 0.0 and impact.seconds < 10.0,
		"Native drift still checks the moving surface")


func _recovery() -> void:
	var p := _solar()
	var legacy := p.snapshot()
	_check(p.set_local_gravity(true, true) and p.snapshot().dos_coast.is_empty(), "Selected before the first tick")
	# A binary-exact interval also allows equality of unrelated world clocks.
	p.update(3.0 / 32.0, Vector2.ZERO, 0.0, false, false)
	var saved := p.snapshot()
	if not _check(saved.dos_coast.get("site") == MOON and saved.dos_coast.phase > 0.0
			and saved.dos_coast.words.length() == 84, "Checkpoint between DOS ticks"):
		return
	var file := "user://world160.json"
	var zip := "user://world160.zip"
	var disk := Flight.new()
	var by_zip := Flight.new()
	_check(Session.save_state(saved, file) == OK and disk.restore(Session.load_single_state(file))
		and disk.snapshot() == saved, "Lossless disk reload")
	var report := Session.new().export_report(saved, zip)
	_check(report.ok and report.includes_flight_state and Import.load_report(zip, by_zip.restore) == OK
		and by_zip.snapshot() == saved, "Lossless ZIP reload")
	var forecast := p.orbit_forecast(MOON, 2.0)
	_check(p.snapshot() == saved, "Forecast does not consume any residual word or fraction")
	for test: Array in [["site", EARTH], ["site", 2.5], ["words", "0".repeat(84)], ["words", "a".repeat(83)],
			["phase", Coast.STEP], ["carry", 0.7], ["carry", 43200], ["carry", INF], ["extra", false]]:
		var bad := saved.duplicate(true)
		bad.dos_coast[test[0]] = test[1]
		_check(not p.restore(bad) and p.snapshot() == saved, "Reject damaged native state atomically · %s" % test[0])
	var invalid := saved.duplicate(true)
	invalid.erase("local_gravity")
	_check(not p.restore(invalid) and p.snapshot() == saved, "Summed gravity cannot contain a DOS checkpoint")
	for pilot: Flight in [p, disk, by_zip]:
		for i in range(32):
			pilot.update(0.0625, Vector2.ZERO, 0.0, false, false)
	_check(p.snapshot() == disk.snapshot() and disk.snapshot() == by_zip.snapshot()
		and p.position.distance_to(forecast.points[-1]) < 0.001, "Same live trajectory after both recoveries")
	_check(p.restore(legacy) and p.dos_coast == null and p.snapshot() == legacy, "Legacy mode discards old checkpoints")


func _map() -> void:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var game := Main.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var pilot := _solar()
	game.flight = pilot
	game._handle_action("map")
	game._map._forecast_horizon = 10.0
	game._map._set_panel("trajectory")
	await process_frame
	var button: Button = game._map._gravity_model_button
	_check(button.is_visible_in_tree() and viewport.get_visible_rect().encloses(button.get_global_rect()),
		"The control fits the small display")
	for choice: String in ["DOS", "главное тело", "суммарное"]:
		for down: bool in [true, false]:
			var event := InputEventScreenTouch.new()
			event.index = 3
			event.pressed = down
			event.position = button.get_global_rect().get_center()
			viewport.push_input(event, true)
		await process_frame
		var forecast: Dictionary = game._map._forecast_cache[game._map._orbit_focus].forecast
		_check(choice in button.text and (pilot.dos_coast != null) == (choice == "DOS")
			and pilot.local_gravity == (choice != "суммарное"), "Actual map tap · %s" % choice)
		if choice == "DOS":
			_check(forecast.integration_policy == Coast.POLICY and forecast.gravity_body == MOON
				and "DOS" in game._map._forecast_summary.text, "Recompute DOS prognosis in the map")
	viewport.queue_free()
	await process_frame
