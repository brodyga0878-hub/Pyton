extends SceneTree
## The 119 DOS profiles contain 213 ground berths. Verify every foundation,
## its sweep with the host and the relocation of a pilot underneath it.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var ports: Array[int] = []
	var hosts := {}
	var solar: Array[int] = []
	for id in range(Catalog.FIRST_DOS_SITE, Catalog.FIRST_THARGOID_SITE):
		if not Ground.is_port(id):
			continue
		ports.append(id)
		hosts[Ground.body(id)] = true
		if Catalog.system_of_site(id) == Catalog.SOLAR_SYSTEM:
			solar.append(id)
	_expect(ports.size() == 213 and hosts.size() == 149, "All DOS ports and host bodies")
	_expect(solar.size() == 10, "Earth, the Moon and Mars have ten ground ports")
	var anchors := {}
	for port in ports:
		anchors[port] = Ground._anchor(port)
		_check_port(port, anchors[port])
	Ground._anchors.clear()
	ports.reverse()
	for port in ports:
		_expect(Ground._anchor(port) == anchors[port], "Cache and selection order do not shift berth %d" % port)
	for port in solar:
		_dock_and_depart(port)
	print("DOS surface berths: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _check_port(port: int, anchor: Transform3D) -> void:
	var host := Ground.body(port)
	var system := Catalog.system_of_site(port)
	var label := "%d %s" % [port, Catalog.site(port).dos_name]
	var foundation := anchor.origin - anchor.basis.z * Ground.BERTH_CLEARANCE
	var ray := foundation.normalized()
	_expect(Catalog.is_mine_site(host) and Catalog.system_of_site(host) == system
		and Orbit.orbit_parent(port) == host and Catalog.ports_for(system).has(port), label + " host")
	_expect(Terrain.landable(host, ray) and Terrain.point(host, ray).distance_to(foundation) < 0.001
		and anchor.basis.z.dot(ray) > 0.97 and Ground._deck_clears_terrain(host, anchor), label + " terrain")
	if system == Catalog.SOLAR_SYSTEM:
		_expect(ray.angle_to(Ground._preferred_direction(host, port)) < deg_to_rad(15.0), label + " local landmark")
	var old_patch := Ground.clear_legacy_location(host, ray)
	_expect(old_patch != ray and Terrain.landable(host, old_patch) and Ground._clear_of_ports(host, old_patch)
		and Ground.clear_legacy_location(host, old_patch) == old_patch, label + " relocation")
	_expect(Ground.clear_legacy_location(host, Vector3.BACK) == Vector3.BACK, label + " free landing")
	for other: int in Catalog.ports_for(system):
		if other < port and Ground.is_port(other) and Ground.body(other) == host:
			var prior := Ground._anchor(other)
			_expect(anchor.origin.distance_to(prior.origin) >= Ground.BERTH_SPACING
				and foundation.distance_to(prior.origin - prior.basis.z * Ground.BERTH_CLEARANCE) > 2.0 * Ground.DECK_RADIUS,
				label + " clearance from %d" % other)
	for epoch in [0.0, 29.0, 86400.0]:
		var station := Orbit.sample(port, epoch)
		var parent := Orbit.sample(host, epoch)
		var local := Terrain.spin_basis(host, epoch) * anchor.origin
		_expect(station.position.is_equal_approx(parent.position + local)
			and station.velocity.is_equal_approx(parent.velocity + Terrain.spin_velocity(host, local))
			and Ground.basis(port, epoch).is_equal_approx(Terrain.spin_basis(host, epoch) * anchor.basis),
			label + " rotating berth")


func _dock_and_depart(port: int) -> void:
	# Start ten metres before the gate, matching the motion of the body.
	# Final descent, gear, clearance, contact and departure use normal flight.
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var name := str(Catalog.site(port).dos_name)
	_expect(pilot.select_target(port), name + " available")
	pilot.position = pilot.target_gate(port) + pilot.station_axis(port) * 10.0
	pilot.velocity = pilot.surface_velocity(port, pilot.position)
	pilot.set_autopilot(true)
	for tick in range(1500):
		if not pilot.autopilot:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	_expect(pilot.docked == port and pilot.ship.hull == 100.0 and pilot.gear_status().locked
		and pilot.station_services_available(), name + " touchdown")
	var cold := Flight.new()
	_expect(cold.restore(pilot.snapshot()) and cold.docked == port and cold.station_services_available()
		and Fixture.depart(cold) and cold.docked < 0 and cold.ship.hull == 100.0, name + " resume and take off")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(label)
