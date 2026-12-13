extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/sector_traffic.gd")
const CARRIER := "industrial-freighter-test"
const EXPORTER := "freighter-velar-circuits"
const SUPPLIER := "freighter-velar-power"
const DESTINATION := 10
const EXPORT_PORT := 3

class TrackingFlight extends Flight:
	var procurement := {}
	var export_manifest := {}
	var power_manifest := {}

	func interstate_procurement_flight() -> Dictionary:
		return procurement

	func industrial_export_flight() -> Dictionary:
		return export_manifest

	func industrial_power_flight() -> Dictionary:
		return power_manifest

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_local_legs(1)
	_test_local_legs(Catalog.FRINGE_SECOND_PORT)
	_test_export_contact()
	_test_power_contact()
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


func _test_export_contact() -> void:
	var pilot := TrackingFlight.new()
	pilot.procurement = {"id": CARRIER, "name": "Рудовоз", "source": 1, "destination": DESTINATION,
		"loaded": 8, "departed_at": 100.0, "arrival_at": 150.0, "holding": false}
	pilot.export_manifest = {"id": EXPORTER, "name": "Перевозчик микросхем", "source": DESTINATION,
		"destination": EXPORT_PORT, "loaded": 6, "departed_at": 140.0, "arrival_at": 190.0, "holding": false}
	_expect(_contact_at(pilot, Catalog.VELAR_SYSTEM, 139.999, EXPORTER).is_empty(),
		"No export contact appears before departure")
	var outbound := _contact_at(pilot, Catalog.VELAR_SYSTEM, 144.0, EXPORTER)
	var arriving_ore := _contact_at(pilot, Catalog.VELAR_SYSTEM, 144.0)
	_expect(not outbound.is_empty() and not arriving_ore.is_empty()
		and outbound.freight.slot != arriving_ore.freight.slot and outbound.position.distance_to(arriving_ore.position) > 140.0
		and outbound.freight.visual_phase == "departure" and outbound.freight.good == "circuits"
		and outbound.freight.amount == 6 and outbound.freight.local_port == DESTINATION,
		"Circuits depart in a separate lane while the ore shipment approaches the same port")
	_expect(_contact_at(pilot, Catalog.HOME_SYSTEM, 144.0, EXPORTER).is_empty()
		and _contact_at(pilot, Catalog.VELAR_SYSTEM, 152.0, EXPORTER).is_empty()
		and _contact_at(pilot, Catalog.HOME_SYSTEM, 174.0, EXPORTER).is_empty(),
		"The exporter vanishes from local tracking during the jump")
	var inbound := _contact_at(pilot, Catalog.HOME_SYSTEM, 184.0, EXPORTER)
	var near_berth := _contact_at(pilot, Catalog.HOME_SYSTEM, 189.999, EXPORTER)
	_expect(not inbound.is_empty() and not near_berth.is_empty() and inbound.freight.visual_phase == "arrival"
		and inbound.freight.amount == 6 and inbound.freight.local_port == EXPORT_PORT
		and inbound.position.distance_to(near_berth.position) > 100.0
		and _contact_at(pilot, Catalog.VELAR_SYSTEM, 184.0, EXPORTER).is_empty(),
		"Export contact arrives at the buyer through the current port's lane")
	_expect(_contact_at(pilot, Catalog.HOME_SYSTEM, 190.0, EXPORTER).is_empty(),
		"A completed export vanishes from the local contact list")
	pilot.export_manifest.holding = true
	var holding := _contact_at(pilot, Catalog.HOME_SYSTEM, 190.0, EXPORTER)
	_expect(not holding.is_empty() and holding.freight.holding and not holding.freight.in_transit
		and holding.position.distance_to(near_berth.position) < 1.0 and holding.forward.dot(near_berth.forward) > 0.99,
		"Waiting for unloading preserves the exporter at the end of the arrival lane with its cargo")
	var before := pilot.snapshot()
	_expect(_contact_at(pilot, Catalog.HOME_SYSTEM, 190.0, EXPORTER) == holding and pilot.snapshot() == before,
		"Reading the new tracking contact leaves the market and save state unchanged")


func _test_power_contact() -> void:
	var pilot := TrackingFlight.new()
	pilot.procurement = {"id": CARRIER, "name": "Рудовоз", "source": 1, "destination": DESTINATION,
		"loaded": 8, "departed_at": 100.0, "arrival_at": 150.0, "holding": false}
	pilot.power_manifest = {"id": SUPPLIER, "name": "Перевозчик энергоячеек", "source": 0, "destination": DESTINATION,
		"loaded": 4, "departed_at": 100.0, "arrival_at": 150.0, "holding": false}
	var departing := _contact_at(pilot, Catalog.HOME_SYSTEM, 104.0, SUPPLIER)
	_expect(not departing.is_empty() and departing.freight.local_port == 0 and departing.freight.amount == 4
		and departing.freight.good == "power_cells", "Power freight shows its actual manifest near the seller")
	_expect(_contact_at(pilot, Catalog.HOME_SYSTEM, 125.0, SUPPLIER).is_empty()
		and _contact_at(pilot, Catalog.VELAR_SYSTEM, 125.0, SUPPLIER).is_empty(),
		"The power freight disappears from both local contact lists during the jump")
	var arriving := _contact_at(pilot, Catalog.VELAR_SYSTEM, 144.0, SUPPLIER)
	var ore := _contact_at(pilot, Catalog.VELAR_SYSTEM, 144.0)
	_expect(not arriving.is_empty() and not ore.is_empty() and arriving.freight.local_port == DESTINATION
		and arriving.position.distance_to(ore.position) > 90.0,
		"Simultaneous ore and power arrivals have separate trajectories at the factory entrance")
	pilot.power_manifest.holding = true
	var waiting := _contact_at(pilot, Catalog.VELAR_SYSTEM, 150.0, SUPPLIER)
	_expect(not waiting.is_empty() and waiting.freight.holding and waiting.freight.amount == 4,
		"A power shipment with a full buyer warehouse stays as a local contact")


func _contact_at(pilot: TrackingFlight, system: int, epoch: float, id := CARRIER) -> Dictionary:
	pilot.system_id = system
	pilot.orbit_time = epoch
	for contact: Dictionary in Traffic.contacts(pilot):
		if contact.id == id:
			return contact
	return {}


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
