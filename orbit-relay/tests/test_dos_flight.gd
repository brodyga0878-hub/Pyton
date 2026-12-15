extends SceneTree
## Verify the archive-to-flight mapping and a fully paid local delivery.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Profile := preload("res://scripts/dos_system_profile.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Passengers := preload("res://scripts/passengers.gd")
const Session := preload("res://scripts/session_io.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_catalogue()
	_delivery()
	print("DOS destinations and courier: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _catalogue() -> void:
	var total := 0
	var seen := {}
	var active_ports := 0
	var orbital := 0
	var surface := 0
	var offers := 0
	var barycentres := 0
	for system: int in Catalog.DosFlight.Index.SYSTEMS:
		var ref := Catalog.sector_reference(system)
		var data := Profile.read(ref.id)
		var entry := Catalog.system(system)
		var atmosphere := Atmosphere.source_sites(system)
		total += entry.targets.size()
		active_ports += entry.ports.size()
		_check(entry.dos_system == data.id and entry.dos_name == data.name, "Correct historical system")
		_check(Catalog.dos_target(system, -1) == -1 and Catalog.dos_target(system, data.rows.size() + 1) == -1,
			"No aliases beyond the historical record range")
		for row: Dictionary in data.rows:
			var id := Catalog.dos_target(system, row.index)
			if row.kind == "barycenter":
				barycentres += 1
				_check(id == -1, "A centre of mass is not a landing site")
				continue
			var site := Catalog.site(id)
			if not _check(id in entry.targets and not seen.has(id) and Catalog.system_of_site(id) == system
					and site.dos_name == row.name_en and site.name == row.name and site.dos_type == row.type_code,
					"Unique selectable %s / %d" % [data.name, row.index]):
				continue
			seen[id] = true
			var parent := Catalog.dos_target(system, row.parent)
			if parent >= 0:
				var host := Orbit.orbit_parent(id)
				_check(host == parent or (host == -1 and parent == entry.star), "Retain physical parent %d" % id)
			var sample := Orbit.sample(id, 29834.5)
			_check(sample.position.is_finite() and sample.velocity.is_finite(), "Finite position and speed")
			if not Catalog.is_dos_site(id):
				continue
			_check(Orbit.period(id) > 0.0, "New body or rotating port moves %d" % id)
			if row.kind in ["orbital_port", "surface_port"]:
				_check(Catalog.is_procedural_port(id) and id in entry.ports and Economy.repair_price(id) > 0
					and Catalog.refuel_price(id) > 0 and Ground.is_port(id) == (row.kind == "surface_port"), "Dock %d" % id)
				if Ground.is_port(id):
					surface += 1
				else:
					orbital += 1
				var offer := Economy.courier_at(id)
				var peers: Array = entry.ports.filter(Catalog.is_dos_site)
				if peers.size() < 2:
					_check(offer.is_empty(), "Isolated terminals do not issue invalid local contracts")
				else:
					offers += 1
					_check(not offer.is_empty() and offer.origin == id and offer.stops.size() == 1
						and offer.stops[0] != id and offer.stops[0] in peers and Economy.courier(offer.id) == offer,
						"Stable local delivery %d" % id)
			elif site.kind == "star":
				_check(id in Catalog.stars_for(system) and site.dos_temperature_k > 0, "Companion star includes heat")
			elif site.kind == "gas":
				_check(id in atmosphere and id in Catalog.gas_giants_for(system) and not Catalog.is_mine_site(id),
					"Gas giant is part of the skimming and atmospheric model")
			else:
				_check(Catalog.is_mine_site(id) and site.reserve > 0 and not Catalog.is_port(id), "Available solid surface")
		if Catalog.flyby_for(system, 0.0) >= 0:
			# The old flyby gate remains inside this new outer band throughout
			# the entire visible interval even at maximum speed and gravity.
			var focus := Vector3(Catalog.site(entry.star).center)
			for id: int in entry.targets:
				if Catalog.is_dos_site(id) and not Ground.is_port(id):
					_check(Orbit.sample(id, 0.0).position.distance_to(focus) > 7500.0, "Old flyby envelope clear")
	_check(total == 2157 and active_ports == 372 and seen.size() == 1829 and barycentres == 31,
		"119 stable systems, original addresses and all 1829 physical records")
	_check(orbital == 117 and surface == 213 and offers == 307, "All 330 terminals and eligible couriers")
	print("Local courier departures from DOS ports: ", offers)


func _delivery() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	var tokyo := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 8)
	var olympus := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 20)
	_check(Passengers.offer(london, tokyo).fare < Passengers.offer(london, olympus).fare,
		"Ground-port tickets include the planet's absolute position")
	if not _check(_approach(pilot, london), "From the Earth starting position to London"):
		return
	var origin: Dictionary = Session._galaxy_summary(pilot).current
	_check(origin.dos_targets == 53 and origin.dos_ports == 18 and origin.dos_docked.index == 6
		and origin.dos_docked.name == "London", "ZIP report identifies the actual surface port")
	var offer := pilot.courier_offer()
	if not _check(not offer.is_empty() and offer.allowed and pilot.accept_courier(offer.id), "Take an orbital shipment"):
		return
	var dest := int(offer.stops[0])
	var cold := Flight.new()
	if not _check(Orbit.orbit_parent(dest) == Catalog.SOLAR_EARTH and cold.restore(pilot.snapshot())
			and cold.contract_destination == dest and cold.contract_itinerary().id == offer.id, "Carry order across a restart"):
		return
	if not _check(Fixture.depart(cold) and _approach(cold, dest), "Leave Earth and dock on orbit"):
		print("Flight state ", cold.status_message, " ", cold.autopilot_phase, " hull ", cold.ship.hull)
		return
	var credits := cold.credits
	_check(cold.contract_action() and cold.credits == credits + int(offer.reward)
		and cold.deliveries == 1 and cold.ship.hull == 100.0 and Flight.new().restore(cold.snapshot()),
		"Pay and restore one successful delivery with intact hull")


func _approach(pilot: Flight, id: int) -> bool:
	if not pilot.select_target(id):
		return false
	pilot.set_autopilot(true)
	for tick in range(60 * 150):
		if not pilot.autopilot:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return pilot.docked == id


func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		if failures <= 12:
			printerr("Failure ", label)
	return value
