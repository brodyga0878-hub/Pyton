extends SceneTree
## Run once with 0.150.0 and once with 0.151.0. No method introduced in the
## latter version is referenced here, so both packages parse the same script.
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")


func _initialize() -> void:
	var directory := OS.get_cmdline_user_args()[0]
	var version := str(ProjectSettings.get_setting("application/config/version"))
	var plans: Array = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("plans.json")))
	var count := 0
	for plan: Dictionary in plans:
		var path := directory.path_join("slot%02d.zip" % count)
		var good := _write(plan, path) if version == "0.150.0" else _check(plan, path)
		if not good:
			printerr("Failure ", version, " ", plan)
			quit(1)
			return
		count += 1
	print(version, " successful ", count)
	quit(int(count != 68))


func _write(plan: Dictionary, path: String) -> bool:
	var pilot := Flight.new()
	if plan.kind == "freight":
		pilot.system_id = int(plan.system)
		pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
		pilot._port_account.leave()
		pilot.docked = -1
		pilot.target = int(plan.origin)
		pilot._dock()
		var offer := pilot.courier_offer()
		if offer.is_empty() or not pilot.accept_courier(offer.id) or not pilot.freight.activate_planetary(pilot.system_id, pilot.orbit_time):
			return false
		pilot._advance_world_calendar(45.0)
		pilot._hold_docked_pose()
		if pilot.contract_destination != int(plan.destination) or not pilot.freight.services(pilot.system_id, pilot.orbit_time)[0].in_transit:
			return false
	else:
		pilot.start_solar_voyage()
		if plan.kind == "cruise":
			pilot.position = Vector3(plan.point[0], plan.point[1], plan.point[2])
		elif not _place_installations(pilot, plan):
			return false
	if not Flight.new().restore(pilot.snapshot()):
		printerr("Snapshot invalid in old version")
		return false
	var result := Session.new().export_report(pilot.snapshot(), path)
	var cold := Flight.new()
	if not result.ok or result.flight_state_source != "live" or Import.load_report(path, cold.restore) != OK or cold.snapshot().schema != 88:
		return false
	if plan.kind == "freight":
		var file := FileAccess.open(path + ".txt", FileAccess.WRITE)
		file.store_string(_receipt(cold))
		file.close()
	return true


func _receipt(pilot: Flight) -> String:
	var snapshot := pilot.snapshot()
	return JSON.stringify([pilot.docked, pilot.target, pilot.contract_itinerary(), snapshot.freight,
		snapshot.market, pilot.credits, pilot.orbit_time], "", true, true).sha256_text()


func _place_installations(pilot: Flight, plan: Dictionary) -> bool:
	var site := int(plan.body)
	var patch := Vector3(plan.landing[0], plan.landing[1], plan.landing[2])
	var base := Vector3(plan.base[0], plan.base[1], plan.base[2])
	pilot.select_target(site)
	pilot.gear_extension = 1.0
	pilot.gear_deployed = true
	pilot._arrive(patch)
	pilot._processor.installed = true
	pilot.mining.insert_cargo("ice", 2)
	pilot.mining.insert_cargo("grain", 1)
	if not (pilot.remote_rig.deploy(pilot.mining, site, patch, pilot.orbit_time)
			and pilot._processor.deploy(pilot.mining, site, patch, pilot.orbit_time) and pilot.eva_action("exit")):
		return false
	return pilot.mining.insert_cargo("ore", 12) and pilot.mining.insert_cargo("circuits", 6) \
		and pilot._outpost.build_beacon(pilot.mining, site, base) and pilot._outpost.build_warehouse(pilot.mining) \
		and pilot.mining.insert_cargo("medical", 7) and pilot._outpost.store(pilot.mining, "medical", 7)


func _check(plan: Dictionary, path: String) -> bool:
	var pilot := Flight.new()
	if Import.load_report(path, pilot.restore) != OK or pilot.snapshot().schema != 89 or not Flight.new().restore(pilot.snapshot()):
		return false
	match plan.kind:
		"cruise":
			var point := Vector3(plan.point[0], plan.point[1], plan.point[2])
			return pilot._obstacle_at(point) == int(plan.obstacle) and pilot.position != point \
				and not pilot._blocked(pilot.position) and pilot.target == Catalog.SOLAR_EARTH
		"surface":
			return pilot._outpost.stock("medical") == 7 and pilot._processor.active() and pilot.remote_rig.active() \
				and pilot.landed_site == int(plan.body) and pilot.dock_action() and not pilot.landed
		"freight":
			return pilot.contract_destination == int(plan.destination) and pilot.contract_stage == 1 \
				and pilot.freight.planetary_active(pilot.system_id) and _receipt(pilot) == FileAccess.get_file_as_string(path + ".txt")
	return false
