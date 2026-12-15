extends RefCounted
## A new commander already moored to the moving station in the Lave system.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

const STARTING_CREDITS := 100
const FUEL_FRACTION := 0.9
const STATION_ROW := 3


static func create() -> Flight:
	var station := Catalog.dos_target(Catalog.LAVE_SYSTEM, STATION_ROW)
	if not Catalog.is_port(station) or Catalog.system_of_site(station) != Catalog.LAVE_SYSTEM:
		return null
	var pilot := Flight.new()
	pilot.system_id = Catalog.LAVE_SYSTEM
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	if not pilot.station_operational(station):
		return null
	pilot.docked = station
	pilot.target = station
	pilot._port_account.anchor(station, pilot.orbit_time)
	pilot._hold_docked_pose()
	pilot.credits = STARTING_CREDITS
	pilot.ship.fuel = pilot.ship.capacity() * FUEL_FRACTION
	pilot.ship.jump_fuel = pilot.ship.jump_capacity() * FUEL_FRACTION
	return pilot
