extends RefCounted
## A fresh remote start. Never relocate the current pilot or reuse its atlas.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const START_SECTOR := Vector2i(32, 717)


static func create() -> Flight:
	var slots := Catalog.StreamedGalaxy.sector_ordinals(START_SECTOR)
	if slots.is_empty():
		return null
	var origin := Catalog.SYSTEM_COUNT + slots[0]
	# Fail before the active save can rotate if bridge data is missing.
	if Catalog.deep_exits(origin).size() != 2:
		return null
	var pilot := Flight.new()
	pilot.system_id = origin
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = Catalog.star_for(pilot.system_id)
	# Face the local sun from outside the collection and jump exclusion zone.
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	pilot.velocity = pilot.target_velocity(pilot.target)
	return pilot
