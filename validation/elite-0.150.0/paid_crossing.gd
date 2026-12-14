extends SceneTree
## Use the same user data under the two compiled APKs. Seed a pilot who
## already knows the two endpoints, then let 0.149.0 price and debit the trip.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const PATH := "user://pre-bridge.zip"


func _initialize() -> void:
	var pilot := Flight.new()
	var home := Catalog.SYSTEM_COUNT + Catalog.StreamedGalaxy.sector_ordinals(Vector2i(32, 717))[0]
	var target := Catalog.SYSTEM_COUNT + Catalog.StreamedGalaxy.sector_ordinals(Vector2i(33, 716))[0]
	var version := str(ProjectSettings.get_setting("application/config/version"))
	if version == "0.149.0":
		pilot.system_id = home
		pilot.cartography.mark_discovered(home, pilot.orbit_time)
		pilot.cartography.mark_discovered(target, pilot.orbit_time)
		pilot.docked = -1
		pilot._port_account.leave()
		pilot.target = Catalog.star_for(home)
		pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
		pilot.velocity = pilot.target_velocity(pilot.target)
		if pilot.plan_jump(target) and pilot.start_jump():
			for frame in range(360):
				pilot.update(1.0/60.0, Vector2.ZERO, 0.0, false, false)
				if pilot.jump_progress_status().is_transit:
					if Session.new().export_report(pilot.snapshot(), PATH).ok:
						print(JSON.stringify({"version": version, "charged": pilot.jump_progress_status().fare,
							"remaining": pilot.ship.jump_fuel, "origin": home, "target": target}))
						quit(0)
						return
					break
	elif version == "0.150.0" and Import.load_report(PATH, pilot.restore) == OK:
		var archived := Session._galaxy_summary(pilot)
		var status := pilot.jump_progress_status()
		var price := Catalog.jump_cost(home, target)
		var reserve := pilot.ship.jump_fuel
		if status.is_transit and archived.destination.bridge_available and not archived.destination.bridge \
				and archived.destination.jump_fare == status.fare and status.fare != price and reserve == 100 - status.fare:
			for frame in range(360):
				pilot.update(1.0/60.0, Vector2.ZERO, 0.0, false, false)
				if pilot.system_id == target and pilot.ship.jump_fuel == reserve:
					print(JSON.stringify({"version": version, "destination": target, "remaining": reserve,
						"receipt": status.fare, "new_fare": price, "reported_bridge": archived.destination.bridge,
						"bridge_available": archived.destination.bridge_available}))
					quit(0)
					return
	printerr("Paid crossing failed ", version)
	quit(1)
