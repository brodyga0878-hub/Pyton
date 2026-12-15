extends SceneTree
## The local radar must see the actual last leg, blockade and first leg.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/sector_traffic.gd")
const View := preload("res://scripts/traffic_view.gd")
const Economy := preload("res://scripts/port_economy.gd")
const HUB := Catalog.FIRST_THARGOID_SITE
const BORDER := HUB + 1
const SHIFT := Economy.SUPPLY_INTERVAL
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pilot := Flight.new()
	var view := View.new()
	root.add_child(view)
	pilot._advance_world_calendar(10 * SHIFT)
	_enter(pilot, HUB)
	_check(_guests(pilot).is_empty(), "An inbound shipment is outside the local frame two shifts before delivery")
	pilot._advance_world_calendar(SHIFT)
	_enter(pilot, HUB)
	var traders := _guests(pilot)
	if _check(traders.size() == 1 and traders[0].motion == "arrival" and traders[0].role == "trader",
			"Only the last approach to Miackce is local"):
		_check_lane(pilot, HUB, traders[0], view)
		_check_hold(pilot, traders[0].id)
	_enter(pilot, BORDER)
	var patrols := _guests(pilot)
	if _check(patrols.size() == 1 and patrols[0].faction == 1 and patrols[0].motion == "patrol"
			and pilot.diplomacy.contested(BORDER), "The League patrol appears at Phiandze during the dispute"):
		_check_lane(pilot, BORDER, patrols[0], view)
	pilot._advance_world_calendar(SHIFT)
	_enter(pilot, HUB)
	var departures := _guests(pilot)
	if _check(departures.size() == 1 and departures[0].motion == "departure"
			and traders.size() == 1 and departures[0].id != traders[0].id,
			"The new return cargo replaces the inbound shipment"):
		_check_lane(pilot, HUB, departures[0], view)
	pilot._advance_world_calendar(SHIFT)
	_check(_guests(pilot).is_empty(), "The outbound craft leaves sensor space after its first shift")
	pilot._advance_world_calendar(2 * SHIFT)
	_enter(pilot, BORDER)
	_check(_guests(pilot).size() == 1 and patrols.size() == 1 and _guests(pilot)[0].id == patrols[0].id,
		"The same picket remains throughout the blockade")
	pilot._advance_world_calendar(6 * SHIFT)
	_enter(pilot, BORDER)
	view.sync(pilot.traffic_contacts(), [])
	_check(_guests(pilot).is_empty() and not pilot.diplomacy.contested(BORDER)
		and view._ships.size() == pilot.thargoid_level(BORDER), "Fast-forward past the blockade retires all visiting hulls")
	_treaty()
	view.queue_free()
	await process_frame
	print("Diplomacy traffic: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _treaty() -> void:
	var pilot := Flight.new()
	pilot._advance_world_calendar(2 * SHIFT)
	_enter(pilot, HUB)
	pilot._dock()
	if not _check(pilot.mining.insert_cargo("crystal", 2) and pilot.thargoid_action("deliver", HUB)
			and pilot.diplomacy_action("talk", 1), "Establish early contact with the League"):
		return
	pilot._advance_world_calendar(9 * SHIFT)
	_enter(pilot, BORDER)
	_check(_guests(pilot).is_empty(), "A negotiated settlement prevents the League patrol at Phiandze")
	_enter(pilot, HUB)
	pilot._advance_world_calendar(SHIFT - 0.01)
	var arrivals := _guests(pilot)
	if not _check(arrivals.size() == 2 and arrivals[0].id != arrivals[1].id
			and arrivals[0].position.distance_to(arrivals[1].position) > 400,
			"Both trading partners use separate approach lanes at Miackce"):
		return
	pilot._advance_world_calendar(0.01)
	var outgoing := _guests(pilot)
	if not _check(outgoing.size() == 2, "Both return journeys start after unloading"):
		return
	for i in 2:
		_check(outgoing[i].id != arrivals[i].id and outgoing[i].faction == arrivals[i].faction
			and outgoing[i].position.distance_to(arrivals[i].position) < 0.1
			and outgoing[i].velocity.distance_to(arrivals[i].velocity) < 0.01
			and outgoing[i].forward.dot(arrivals[i].forward) > 0.999,
			"Same physical lane and heading at the handover to the next load")


func _enter(pilot: Flight, port: int) -> void:
	pilot._port_account.leave()
	pilot.docked = -1
	pilot.system_id = Catalog.system_of_site(port)
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.target = port
	pilot.position = pilot.target_gate(port) + Vector3.UP * 118


func _guests(pilot: Flight) -> Array[Dictionary]:
	return Traffic.contacts(pilot).filter(func(c): return c.has("motion"))


func _check_lane(pilot: Flight, port: int, craft: Dictionary, view: Node3D) -> void:
	var start := pilot.orbit_time
	var contacts := pilot.traffic_contacts()
	var scanner := pilot.scanner_status(contacts)
	_check(scanner.contacts.any(func(c): return c.id == craft.id and not c.attackable and c.role == craft.role and c.name == craft.name), "Friendly scanner entry for %s" % craft.id)
	view.sync(contacts, [])
	var model: Node3D = view._ships[craft.id]
	_check(model.get_meta("hull_key") == craft.role and model.visible and model.position == craft.position
		and (-model.basis.z).dot(craft.forward) > 0.999, "Visible human hull with the measured heading")
	var restored := Flight.new()
	_check(restored.restore(JSON.parse_string(JSON.stringify(pilot.snapshot())))
		and _guests(restored) == _guests(pilot), "JSON reload preserves the lane and its identity")
	for elapsed in [0.1, 64.0, 149.0, 235.0, 299.9]:
		pilot.orbit_time = start + elapsed - 0.05
		var before := _guests(pilot)[0]
		pilot.orbit_time += 0.05
		var now := _guests(pilot)[0]
		pilot.orbit_time += 0.05
		var after := _guests(pilot)[0]
		var measured: Vector3 = (after.position - before.position) / 0.10
		_check(measured.distance_to(now.velocity) < 0.2 and now.forward.is_normalized(),
			"Measured orbital velocity of %s at %.1f" % [craft.id, elapsed])
	for elapsed in range(0, 300, 5):
		pilot.orbit_time = start + elapsed
		var at: Vector3 = _guests(pilot)[0].position
		var safe := true
		for other: Dictionary in Traffic.contacts(pilot):
			if other.id != craft.id and at.distance_to(other.position) < 36.0:
				safe = false
		for body: int in Catalog.targets_for(pilot.system_id):
			if at.distance_to(pilot.target_position(body)) < Catalog.site(body).radius * 1.5 + 30.0:
				safe = false
		_check(safe and at.distance_to(pilot.target_gate(port)) > 120.0, "Lane keeps clear of bodies, traffic and approach gate")
	pilot.orbit_time = start


func _check_hold(pilot: Flight, id: String) -> void:
	var full := Flight.new()
	if not _check(full.restore(pilot.snapshot()), "Independent warehouse fixture"):
		return
	var good: String = full.diplomacy.EXPORT[0]
	full._advance_world_calendar(SHIFT - 0.01)
	var arrival := _guests(full)[0]
	full.market.change_stock(HUB, good, Economy.MAX_STOCK - full.market.stock(HUB, good))
	full._advance_world_calendar(0.01)
	var held := _guests(full)
	_check(held.size() == 1 and held[0].id == id and held[0].motion == "hold"
		and held[0].position.distance_to(arrival.position) < 0.1
		and held[0].velocity.distance_to(arrival.velocity) < 0.01, "Full warehouse leads into a continuous holding orbit")
	full.market.change_stock(HUB, good, -16)
	full._advance_world_calendar(SHIFT)
	_check(_guests(full).all(func(c): return c.id != id), "Freed capacity retires the held shipment once")


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr(label)
	return ok
