extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/sector_traffic.gd")
const CARRIER := "industrial-freighter-test"
const DESTINATION := 10

class TrackingFlight extends Flight:
	var procurement := {}

	func interstate_procurement_flight() -> Dictionary:
		return procurement

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_local_legs(1)
	_test_local_legs(Catalog.FRINGE_SECOND_PORT)
	for message: String in _failures:
		printerr(message)
	print("Interstate carrier contact: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_local_legs(source: int) -> void:
	var pilot := TrackingFlight.new()
	var source_system := Catalog.system_of_site(source)
	pilot.procurement = {"id": CARRIER, "name": "Рудовоз", "source": source, "destination": DESTINATION,
		"loaded": 8, "departed_at": 100.0, "arrival_at": 150.0, "holding": false}
	_expect(_contact_at(pilot, source_system, 99.0).is_empty(), "No carrier marker before loading")
	var departure := _contact_at(pilot, source_system, 100.0)
	var accelerating := _contact_at(pilot, source_system, 106.0)
	_expect(not departure.is_empty() and not accelerating.is_empty() and departure.freight.visual_phase == "departure"
		and departure.freight.local_port == source and accelerating.position.distance_to(departure.position) > 100.0,
		"The loaded carrier moves along its own source port departure lane")
	_expect(_contact_at(pilot, Catalog.VELAR_SYSTEM, 106.0).is_empty()
		and _contact_at(pilot, source_system, 125.0).is_empty()
		and _contact_at(pilot, Catalog.VELAR_SYSTEM, 125.0).is_empty(), "No duplicate contact or visible carrier in interstellar transit")
	var inbound := _contact_at(pilot, Catalog.VELAR_SYSTEM, 144.0)
	var near_berth := _contact_at(pilot, Catalog.VELAR_SYSTEM, 149.999)
	_expect(not inbound.is_empty() and not near_berth.is_empty() and inbound.freight.visual_phase == "arrival"
		and inbound.freight.amount == 8 and inbound.freight.good == "ore" and inbound.freight.local_port == DESTINATION
		and inbound.position.distance_to(near_berth.position) > 100.0
		and _contact_at(pilot, source_system, 144.0).is_empty(), "The same carrier approaches only the buyer with the original cargo")
	_expect(_contact_at(pilot, Catalog.VELAR_SYSTEM, 150.0).is_empty(), "A settled carrier is removed immediately")
	pilot.procurement.holding = true
	var holding := _contact_at(pilot, Catalog.VELAR_SYSTEM, 150.0)
	_expect(not holding.is_empty() and holding.freight.holding and not holding.freight.in_transit
		and holding.position.distance_to(near_berth.position) < 1.0 and holding.forward.dot(near_berth.forward) > 0.99,
		"A blocked unload leaves the carrier waiting at the actual approach endpoint")
	var before := pilot.snapshot()
	_expect(_contact_at(pilot, Catalog.VELAR_SYSTEM, 150.0) == holding and pilot.snapshot() == before,
		"Polling telemetry twice leaves both contact and saved simulation unchanged")
	pilot.procurement.clear()
	_expect(_contact_at(pilot, Catalog.VELAR_SYSTEM, 150.0).is_empty(), "Once the carrier leaves the schedule no contact remains")


func _contact_at(pilot: TrackingFlight, system: int, epoch: float) -> Dictionary:
	pilot.system_id = system
	pilot.orbit_time = epoch
	for contact: Dictionary in Traffic.contacts(pilot):
		if contact.id == CARRIER:
			return contact
	return {}


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
