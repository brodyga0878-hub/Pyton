extends SceneTree
## Inspect the geometry only. No jump, docking or continuous flight is simulated.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const EPOCHS := [0.0, 1234567.89]


func _initialize() -> void:
	var pilot := Flight.new()
	var checked := 0
	var failures := 0
	var top_speed := 0.0
	for id in range(Catalog.FIRST_DOS_SITE, Catalog.SITE_ID_LIMIT):
		var system := Catalog.system_of_site(id)
		pilot.system_id = system
		pilot.cartography.mark_discovered(system, pilot.orbit_time)
		for epoch: float in EPOCHS:
			var point: Vector3 = Orbit.sample(id, epoch).position
			if Ground.is_port(id):
				point -= Ground.basis(id, epoch).z * 1.8
			var overlap := pilot._obstacle_at(point, system, epoch, pilot.expedition, pilot.cartography)
			var safe := {}
			if Catalog.is_dos_site(overlap):
				safe = pilot._dos_clearance(overlap, system, epoch, -1, pilot.expedition, pilot.cartography)
			if safe.is_empty() or safe.velocity.length() > Flight.MAX_SAVED_SPEED:
				printerr("Failure ", id, " ", Catalog.site(id).dos_name, " overlap ", overlap, " epoch ", epoch)
				failures += 1
			else:
				top_speed = maxf(top_speed, safe.velocity.length())
			checked += 1
	print(JSON.stringify({"sites": Catalog.SITE_ID_LIMIT - Catalog.FIRST_DOS_SITE, "epochs": EPOCHS,
		"positions": checked, "failures": failures, "maximum_replacement_speed": top_speed}))
	quit(int(failures > 0 or checked != 3352))
