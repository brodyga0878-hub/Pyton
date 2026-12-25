extends SceneTree
const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Force := preload("res://scripts/ffe_systems/dos_force.gd")
const Kernel := preload("res://scripts/ffe_systems/source_gravity.gd")
const FIXTURE := "res://tests/fixtures/dos_physics_controls.json"
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	_check(fixture.source == Force.Numbers.SOURCE_SHA256 and fixture.mass.size() == 194 and fixture.kick.size() == 1179
		and fixture.drift.size() == 304 and fixture.selection.size() == 192, "Native batch identity")
	_controls(fixture)
	_profiles()
	_transfer(false)
	_transfer(true)
	_coast(false)
	_coast(true)
	print("DOS force and frame comparison · %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		if failures < 12:
			printerr("Failure ", label)


func _body(pos: String, speed: String) -> PackedByteArray:
	var body := PackedByteArray()
	body.resize(Kernel.OBJECT_BYTES)
	var offset := pos.hex_decode()
	for i in range(offset.size()):
		body[0x3e + i] = offset[i]
	var words := speed.hex_decode()
	for i in range(12):
		body[0x8c + i] = words[i]
	for i in range(6):
		body[0xec + i] = words[i + 12]
	return body


func _controls(fixture: Dictionary) -> void:
	for row: Array in fixture.mass:
		var record := str(row[0]).hex_decode()
		record.resize(68)
		_check(Kernel.coefficient(record).a4_u32 == int(row[1]), "F880 mass")
	var parent := PackedByteArray()
	parent.resize(Kernel.OBJECT_BYTES)
	for row: Array in fixture.kick:
		parent.encode_u32(0xa4, int(row[2]))
		var kicked := Kernel.update(_body(row[0], row[1]), parent, int(row[3]))
		var result: PackedByteArray = kicked.body
		_check(result.slice(0x8c, 0x98).hex_encode() + result.slice(0xec, 0xf2).hex_encode() == row[4], "F603 speed and fraction")
	for row: Array in fixture.drift:
		var drift := Kernel.integrate(_body(row[0], row[1]), row[2])
		_check(drift.body.slice(0x3e, 0x56).hex_encode() == row[3], "F1512 position")
	for row: Array in fixture.selection:
		var options := {}
		for key: String in row[2]:
			options[int(key)] = row[2][key]
		_check(_select(int(row[0]), int(row[1]), options) == int(row[3]), "F606 next parent")
		_check(Dynamics.DosCoast.select(int(row[0]), int(row[1]), options) == int(row[3]), "Flight F606 next parent")
	_check(Kernel.update(PackedByteArray(), parent, 42).is_empty()
		and Kernel.integrate(parent, [0, -1]).is_empty(), "Invalid records")


# Independent reference for F606 using the captured candidate distance shifts.
# Keep separate from both the runtime F606 selector and the legacy Hill policy.
func _select(current: int, rotation: int, options: Dictionary) -> int:
	if rotation != 0:
		return current
	var best := current
	var ancestor := 0
	var score := 0x32
	if current != 0:
		var parent: Array = options[current]
		score = 32 + 4 * (int(parent[2]) - int(parent[1]))
		ancestor = int(parent[0])
		if ancestor != 0:
			var upper: Array = options[ancestor]
			if 40 + int(upper[2]) - int(upper[1]) <= score:
				return ancestor
	var keys := options.keys()
	keys.sort()
	keys.reverse()
	for id: int in keys:
		var other: Array = options[id]
		if not int(other[3]):
			continue
		var distance := int(other[2]) - int(other[1])
		if int(other[0]) == current:
			if 16 * distance < score:
				best = id
				score = 16 * distance
		elif int(other[0]) == ancestor and 32 + 4 * distance < score:
			return ancestor
	return best


func _profiles() -> void:
	var count := 0
	var systems := {}
	for system: int in Catalog.DosFlight.Index.SYSTEMS:
		if not Dynamics.uses_dos_force(system):
			continue
		for source: Dynamics.Attractor in Dynamics._sources_for(system):
			if source.dos_force == null:
				continue
			systems[system] = true
			count += 1
			var continuous := true
			for scale: float in [1.01, 2.4, 8.0, 80.0]:
				var offset := Vector3(1, -2, 3).normalized() * source.radius * scale
				var sample := source.dos_force.acceleration(offset)
				var standard := Dynamics.point_acceleration(offset, Vector3.ZERO, source.mu, source.radius)
				if not sample.is_finite() or sample.distance_to(standard) > standard.length() * 0.02:
					continuous = false
			_check(continuous, "Radial scale and exponent %d" % source.site)
	_check(count == 1413 and systems.size() == 118, "All sources with nonzero packed mass")


func _transfer(native: bool) -> void:
	# Two selectors see the same saved positions and moving Sun, Earth and Moon.
	# Convert relative positions with one uniform Earth scale for this replay.
	var f := Flight.new()
	f.start_solar_voyage()
	f.set_flight_assist(false)
	f.set_local_gravity(true, native)
	var earth := Catalog.SOLAR_EARTH
	var moon := earth + 1
	var star := Catalog.star_for(f.system_id)
	var origin := f.target_position(moon)
	var toward := origin.direction_to(f.target_position(earth))
	f.position = origin + toward * 60.0 + toward.cross(Vector3.UP).normalized() * 38.0
	f.velocity = f.target_velocity(moon) - toward * 4.0
	var ratio := Force.new(Catalog.site(earth).dos_gravity, Orbit.body_gravity_parameter(earth)).scale / Force.METRES_PER_RAW
	var sequence := [star, earth, moon]
	var before := f.snapshot()
	var forecast := f.orbit_forecast(earth, 30.0)
	_check(before == f.snapshot(), "A forecast cannot advance the ship")
	var current := 2
	var last := earth
	var historical := []
	var mobile := []
	for i in range(301):
		var options := {}
		for j in range(3):
			var id := int(sequence[j])
			var delta := f.target_position(id) - f.position
			var raw := PackedInt64Array([roundi(delta.x * ratio), roundi(delta.y * ratio), roundi(delta.z * ratio)])
			var shift := maxi(0, Kernel._vec64_msb(raw) - 13)
			options[j + 1] = [j, Force.Numbers.s16(int(Catalog.site(id).dos_gravity) >> 16), shift, 16]
		var selected := _select(current, 0, options)
		if selected != current:
			historical.append([selected, i])
			current = selected
		var local := f._flight_field(f.position, f.orbit_time)
		if native:
			_check(local.body == sequence[selected - 1] and local.force != null and (i == 0 or f.dos_coast.site == moon),
				"F606 live source and drift on sample %d" % i)
		if local.body != last:
			mobile.append([sequence.find(local.body) + 1, i])
			last = local.body
		if i < 300:
			f.update(0.1, Vector2.ZERO, 0.0, false, false)
	print("Earth / Moon replay in 0.1 s steps · F606 ", historical, " · ", "DOS " if native else "Hill ", mobile)
	_check(historical == [[3, 0]], "F606 selects the Moon at entry and holds it during this replay")
	if native:
		_check(mobile == historical and forecast.gravity_body == moon and forecast.next_gravity_body == -1
			and forecast.impact == -1 and f.target == earth and f.position.distance_to(forecast.points[-1]) < 0.001,
			"The forecast and 301 live samples follow the selected Moon without changing the map target")
	else:
		_check(mobile == [[3, 84], [2, 218]], "Unchanged Hill entry and exit")


func _coast(native: bool) -> void:
	var endpoint := Vector3.ZERO
	for rate: int in [1, 4, 16]:
		var f := Flight.new()
		f._launch()
		f.system_id = 1024
		f.cartography.mark_discovered(f.system_id, f.orbit_time)
		f.target = Catalog.star_for(f.system_id)
		f.set_flight_assist(false)
		f.set_local_gravity(true, native)
		var offset := Vector3(1100, 100, -150)
		var velocity := Vector3(0, 0, 2.5)
		f.position = f.target_position(f.target) + offset
		f.velocity = f.target_velocity(f.target) + velocity
		var force := Force.new(Catalog.site(f.target).dos_gravity, Orbit.body_gravity_parameter(f.target))
		var body := force.body_at(offset, velocity)
		var forecast := f.orbit_forecast(f.target, 16.0)
		var policy := Dynamics.DosCoast.POLICY if native else "hill_frame_f603_verlet_v3"
		_check(forecast.integration_policy == policy and forecast.gravity_body == f.target, "F603 forecast")
		# Use the actual 32-bit scene inputs for exact raw word checks. The
		# independent variable-step control above keeps the authored offsets.
		var fixed := force.body_at(f.position - f.target_position(f.target), f.velocity - f.target_velocity(f.target))
		if rate > 1:
			f.cycle_time_scale()
		if rate > 4:
			f.cycle_time_scale()
		_check(f.time_scale == rate, "Time acceleration %d" % rate)
		for index in range(256 / rate):
			f.update(0.0625, Vector2.ZERO, 0.0, false, false)
			var ticks := roundi(Force.TICKS_PER_SECOND * (index + 1) * rate / 16.0) - roundi(Force.TICKS_PER_SECOND * index * rate / 16.0)
			var kick := Kernel.update(body, force.parent, ticks)
			body = Kernel.integrate(kick.body, [ticks, 0]).body
			if native:
				# A change in the display rate must not alter F1512's discarded
				# bits. Compare each actual checkpoint, not just the end position.
				for step in range(index * rate, (index + 1) * rate):
					var length := roundi(Force.TICKS_PER_SECOND * (step + 1) / 16.0) - roundi(Force.TICKS_PER_SECOND * step / 16.0)
					var impulse := Kernel.update(fixed, force.parent, length)
					fixed = Kernel.integrate(impulse.body, [length, 0]).body
				_check(f.dos_coast.site == f.target and f.dos_coast._checkpoint == fixed, "All F603/F1512 words at %d ×%d" % [index, rate])
		var scene := f.position - f.target_position(f.target)
		var error := scene.distance_to(force.position_of(body))
		var predicted := f.position.distance_to(forecast.points[-1])
		var difference := (f.velocity - f.target_velocity(f.target)).distance_to(force.velocity_of(body))
		print("Quena A ", policy, " 16 s ×%d · variable-step F603/F1512 difference %.6f m, %.8f m/s · live/forecast %.6f m" % [rate, error, difference, predicted])
		if native:
			var fixed_error := scene.distance_to(force.position_of(fixed))
			var fixed_velocity := (f.velocity - f.target_velocity(f.target)).distance_to(force.velocity_of(fixed))
			print("  At identical 1/16 s source step · %.6f m, %.8f m/s" % [fixed_error, fixed_velocity])
			_check(fixed_error < 0.00025 and fixed_velocity < 0.000001 and predicted < 0.00025,
				"Only world-space float roundoff is expected ×%d" % rate)
		_check(absf(f.orbit_time - 16.0) < 0.001 and predicted < 0.1 and error < 2.0 and difference < 0.01,
			"Matched elapsed, drift and velocity bounds %d" % rate)
		if rate == 1:
			endpoint = scene
		else:
			_check(endpoint.distance_to(scene) < 0.1, "Flight-rate invariance")
