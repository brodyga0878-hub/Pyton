extends SceneTree
## Use the new package to find coordinates that were safe in 0.150.0.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Outpost := preload("res://scripts/surface_outpost.gd")
const Flight := preload("res://scripts/flight_sim.gd")


func _initialize() -> void:
	var plans := []
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	for site: int in Catalog.targets_for(Catalog.SOLAR_SYSTEM):
		if not Catalog.is_dos_site(site):
			continue
		var point: Vector3 = Orbit.sample(site, pilot.orbit_time).position
		if Ground.is_port(site):
			point -= Ground.basis(site, pilot.orbit_time).z * 1.8
			var body := Ground.body(site)
			var patch := (Ground.anchor_offset(site, 0.0) - Ground.basis(site, 0.0).z * Ground.BERTH_CLEARANCE).normalized()
			var base_patch := _warehouse_patch(body, patch)
			plans.append({"kind": "surface", "obstacle": site, "body": body, "name": Catalog.site(site).dos_name,
				"base": [base_patch.x, base_patch.y, base_patch.z], "landing": [patch.x, patch.y, patch.z]})
		plans.append({"kind": "cruise", "obstacle": site, "name": Catalog.site(site).dos_name,
			"point": [point.x, point.y, point.z]})
	var systems := {}
	for site in range(Catalog.FIRST_DOS_SITE, Catalog.SITE_ID_LIMIT):
		if not Catalog.is_port(site):
			continue
		var system := Catalog.system_of_site(site)
		if systems.has(system):
			continue
		var old_ports := Catalog.ports_for(system).filter(func(id: int) -> bool: return id < Catalog.FIRST_DOS_SITE)
		if old_ports.size() == 2:
			systems[system] = true
			for i in [0, 1]:
				plans.append({"kind": "freight", "system": system, "origin": old_ports[i], "destination": old_ports[1-i]})
	var file := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("plans.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(plans, "", true, true))
	file.close()
	print(plans.size(), " prepared, including ", systems.size(), " cargo systems")
	quit(int(plans.size() != 68 or systems.size() != 19))


func _warehouse_patch(body: int, patch: Vector3) -> Vector3:
	var origin := Terrain.point(body, patch)
	var axes := Terrain.basis(body, patch)
	for step in range(24):
		var angle := TAU * step / 24.0
		var point := (origin + 13.5 * (axes.x * cos(angle) + axes.y * sin(angle))).normalized()
		if Terrain.point(body, point).distance_to(origin) >= 11.0 \
				and Outpost._placement_status(body, point, Catalog.FIRST_DOS_SITE).allowed \
				and not Outpost.placement_status(body, point).allowed:
			return point
	return Vector3.ZERO
