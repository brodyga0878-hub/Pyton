extends RefCounted
## A fresh flight one radio scan from Miackce. No cargo, chart discoveries
## outside the starting system, or advance through the colony's first shifts.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

const QUWAACK := 419885690
const MIACKCE := 419885686


static func create() -> Flight:
	# Fail before the menu rotates any saves if this edition lacks the route.
	if not Catalog.system(MIACKCE).has("thargoid_port") or MIACKCE not in Catalog.generated_systems_near(
			QUWAACK, Catalog.GENERATED_SCAN_RANGE, true):
		return null
	var pilot := Flight.new()
	pilot.system_id = QUWAACK
	pilot.cartography.mark_discovered(QUWAACK, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = Catalog.star_for(QUWAACK)
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	pilot.velocity = pilot.target_velocity(pilot.target)
	return pilot
