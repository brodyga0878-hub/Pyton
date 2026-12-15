extends RefCounted
## Positions and velocities of autonomous craft in the active system.

const Catalog = preload("res://scripts/sector_catalog.gd")
const Terrain = preload("res://scripts/surface_terrain.gd")
const Freight = preload("res://scripts/npc_freight.gd")
const ProceduralLane := preload("res://scripts/procedural_freight_lane.gd")
const SpecialFleet := preload("res://scripts/special_fleet.gd")
const Text := preload("res://scripts/flight_text.gd")
const Thargoids := preload("res://scripts/thargoid_civilization.gd")
const HIVE_SHIPS := ["Thargoid Transporter", "Thargoid Warship", "Thargon"]
const CONVOY_NAMES := ["Конвой Маяков", "Конвой Лиги"]
const TRADE_PERIOD := 106.0
const PATROL_PERIOD := 54.0
const PROCUREMENT_LANE := 5
const EXPORT_LANE := 6
const POWER_SUPPLY_LANE := 7
const POWER_LANE_OFFSET := Vector3(0.0, 105.0, -72.0)


static func contacts(sim: RefCounted) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var ports: Array = sim.local_ports()
	if ports.is_empty():
		return result
	var first: int = ports[0]
	if Catalog.is_thargoid_port(first):
		return _hive_contacts(sim, first)
	var departure: Vector3 = sim.target_gate(first) + Vector3(0.0, 106.0, 26.0)
	var departure_velocity: Vector3 = sim.target_velocity(first)
	var services: Array = sim.freight.services(int(sim.system_id), float(sim.orbit_time))
	var has_local_service := false
	for service: Dictionary in services:
		if bool(service.get("interstellar", false)):
			var contact := _interstellar_contact(sim, service)
			if not contact.is_empty():
				result.append(contact)
		else:
			has_local_service = true
			result.append(_planetary_contact(sim, service) if service.get("planetary", false) else _freighter_contact(sim, service))
	if sim.has_method("interstate_procurement_flight"):
		var carrier := _industrial_freight_contact(sim, sim.interstate_procurement_flight(), PROCUREMENT_LANE, "ore")
		if not carrier.is_empty():
			result.append(carrier)
	if sim.has_method("industrial_export_flight"):
		var carrier := _industrial_freight_contact(sim, sim.industrial_export_flight(), EXPORT_LANE, "circuits")
		if not carrier.is_empty():
			result.append(carrier)
	if sim.has_method("industrial_power_flight"):
		var carrier := _industrial_freight_contact(sim, sim.industrial_power_flight(), POWER_SUPPLY_LANE, "power_cells")
		if not carrier.is_empty():
			result.append(carrier)
	if not has_local_service and ports.size() == 1:
		# The original colony loiterer remains separate from visiting interstellar
		# freighters, including when they disappear from the local frame to jump.
		var rate := TAU / TRADE_PERIOD
		var angle := fposmod(float(sim.orbit_time), TRADE_PERIOD) * rate + 0.55
		var at := departure + Vector3(250.0 * cos(angle), sin(angle * 2.0) * 25.0, 176.0 * sin(angle))
		var velocity := departure_velocity + Vector3(-250.0 * sin(angle) * rate, cos(angle * 2.0) * rate * 50.0, 176.0 * cos(angle) * rate)
		var sample := clear_hulls(sim, at, velocity)
		result.append({
			"id": "trader-%d-0" % sim.system_id, "name": Freight.TRADER_NAMES[0], "role": "trader",
			"position": sample.position, "velocity": sample.velocity, "hull": 100.0,
		})
	var patrol_rate := TAU / PATROL_PERIOD
	var patrol_angle := fposmod(float(sim.orbit_time), PATROL_PERIOD) * patrol_rate + 0.7
	var patrol_offset := Vector3(164.0 * cos(patrol_angle), 74.0 + 18.0 * sin(patrol_angle * 2.0), 110.0 * sin(patrol_angle))
	var patrol_drift := Vector3(-164.0 * sin(patrol_angle), 36.0 * cos(patrol_angle * 2.0), 110.0 * cos(patrol_angle)) * patrol_rate
	var sample := clear_hulls(sim, sim.target_gate(first) + patrol_offset, departure_velocity + patrol_drift)
	result.append({
		"id": "patrol-%d" % sim.system_id, "name": "Патруль «Дозор»", "role": "patrol",
		"position": sample.position, "velocity": sample.velocity, "hull": 100.0,
	})
	for convoy: Dictionary in sim.factions.active_convoys(sim.system_id):
		result.append(_convoy_contact(sim, first, convoy))
	var shift := SpecialFleet.shift(sim)
	if not shift.is_empty():
		result.append(_special_contact(sim, shift))
	return result


# Resident ships come first. Visiting human craft do not count towards
# the colony fleet and exist only for their current diplomatic assignment.
static func _hive_contacts(sim: RefCounted, port: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var epoch := float(sim.orbit_time)
	var origin: Vector3 = sim.target_position(port)
	var drift: Vector3 = sim.target_velocity(port)
	for slot in range(sim.thargoid_level(port)):
		var at: Vector3
		var velocity: Vector3
		var mine := -1
		if slot == 0:
			# One round trip per shift. The side arc has the same tangent
			# as the next trip at home even when its destination changes.
			var mines := Catalog.mines_for(sim.system_id)
			mine = mines[floori(epoch / Thargoids.SHIFT) % mines.size()]
			var start := origin + Vector3(68, 51, 42)
			var height := float(Catalog.site(mine).radius) * Terrain.MAX_RADIUS_FACTOR + 44.0
			var finish: Vector3 = sim.target_position(mine) + Vector3.UP * height
			var rate := TAU / Thargoids.SHIFT
			var angle := fposmod(epoch, Thargoids.SHIFT) * rate
			var progress := 0.5 - 0.5 * cos(angle)
			var arc := Vector3(85, 154, 0)
			at = start.lerp(finish, progress) + arc * sin(angle)
			velocity = drift.lerp(sim.target_velocity(mine), progress) + rate * (
				(finish - start) * (0.5 * sin(angle)) + arc * cos(angle))
		else:
			var period := 68.0 if slot == 1 else 34.0
			var rate := TAU / period
			var angle := fposmod(epoch, period) * rate
			var across := Vector3(256, 96, 0) if slot == 1 else Vector3(-126, 0, 0)
			var along := Vector3(0, 0, 224) if slot == 1 else Vector3(0, 76, 84)
			at = origin + across * cos(angle) + along * sin(angle)
			velocity = drift + rate * (along * cos(angle) - across * sin(angle))
		var sample := clear_hulls(sim, at, velocity)
		var heading: Vector3 = sample.velocity - drift
		result.append({"id": "hive-%d-%d" % [port, slot], "name": HIVE_SHIPS[slot],
			"role": "trader" if slot == 0 else "patrol", "thargoid": true,
			"hive_slot": slot, "home_port": port, "mine": mine, "hull": 100.0,
			"position": sample.position, "velocity": sample.velocity, "forward": heading.normalized()})
	var visitors: Array[Dictionary] = sim.diplomacy.local_traffic(port)
	if not visitors.is_empty():
		_visiting_craft(sim, visitors, origin, drift, epoch)
		result.append_array(visitors)
	return result


static func _visiting_craft(sim: RefCounted, visitors: Array[Dictionary], origin: Vector3,
		drift: Vector3, epoch: float) -> void:
	# The outer side of the hive is clear of the inner mines, docking gate
	# and resident patrols. Differentiate its rotating local frame as well
	# as each lane so that sensor velocity matches motion around the star.
	var star := Catalog.star_for(sim.system_id)
	var arm: Vector3 = origin - sim.target_position(star)
	var outward := arm.normalized()
	var relative: Vector3 = drift - sim.target_velocity(star)
	var outward_rate := (relative - outward * relative.dot(outward)) / arm.length()
	var axis := Vector3.UP.cross(outward)
	var across := axis.normalized()
	var spin := Vector3.UP.cross(outward_rate)
	var across_rate := (spin - across * spin.dot(across)) / axis.length()
	var normal := outward.cross(across)
	var normal_rate := outward_rate.cross(across) + outward.cross(across_rate)
	var frame := Basis(outward, across, normal)
	var frame_rate := Basis(outward_rate, across_rate, normal_rate)
	var turn := fposmod(epoch, Thargoids.SHIFT) / Thargoids.SHIFT
	for craft: Dictionary in visitors:
		var offset: Vector3
		var speed: Vector3
		if craft.motion == "patrol":
			var angle := fposmod(epoch, PATROL_PERIOD) * TAU / PATROL_PERIOD
			offset = Vector3(354.0, 98.0 * cos(angle), 74.0 * sin(angle))
			speed = Vector3(0, -98.0 * sin(angle), 74.0 * cos(angle)) * TAU / PATROL_PERIOD
		else:
			# One circuit per shift. The radii and tangents coincide at
			# arrival, while waiting for stock space, and at departure.
			var side := 1.0 if craft.faction == 0 else -1.0
			var angle := turn * TAU
			var sign_out := 0.0 if craft.motion == "hold" else (1.0 if craft.motion == "departure" else -1.0)
			var progress := 1.0 - turn if sign_out < 0.0 else (turn if sign_out > 0.0 else 0.0)
			offset = Vector3(354.0 + 726.0 * smoothstep(0.0, 1.0, progress),
				220.0 * side + 44.0 * sin(angle), 128.0 * side + 44.0 * cos(angle))
			speed = Vector3(726.0 * sign_out * 6.0 * progress * (1.0 - progress),
				44.0 * TAU * cos(angle), -44.0 * TAU * sin(angle)) / Thargoids.SHIFT
		var lane := frame * speed + frame_rate * offset
		craft["position"] = origin + frame * offset
		craft["velocity"] = drift + lane
		craft["forward"] = lane.normalized()
		craft["hull"] = 100.0


static func _special_contact(sim: RefCounted, shift: Dictionary) -> Dictionary:
	var vessel := SpecialFleet.profile(shift.id)
	var lane := SpecialFleet.track(sim, shift)
	var margin := 24.0 + float(vessel.size.z) * 0.6
	var sample := clear_hulls(sim, lane.position, lane.drift + lane.lane_velocity, margin)
	var coasting := clear_hulls(sim, lane.position, lane.drift, margin)
	var nose: Vector3 = (sample.velocity - coasting.velocity).normalized()
	return {"id": "special-%s" % vessel.id, "name": shift.current,
		"role": "patrol" if vessel.get("patrol", false) else "trader",
		"position": sample.position, "velocity": sample.velocity, "forward": nose, "hull": 100.0,
		"fleet_id": vessel.id, "fleet_port": shift.port, "fleet_job": Text.field(vessel, "job"),
		"fleet_report": Text.field(vessel, "report"), "fleet_aid": vessel.get("aid", false)}


static func _planetary_contact(sim: RefCounted, service: Dictionary) -> Dictionary:
	var sample := ProceduralLane.sample(service, float(sim.orbit_time))
	return {
		"id": str(service.id), "name": str(service.name), "role": "trader",
		"position": sample.position, "velocity": sample.velocity, "forward": sample.forward, "hull": 100.0,
		"freight": service.duplicate(true),
	}


static func _freighter_contact(sim: RefCounted, service: Dictionary) -> Dictionary:
	# Berths depend on port and ship slot, never on the direction of a leg.
	# Arrival may relabel destination as origin while progress returns to zero;
	# the physical endpoint and its orbital drift therefore remain identical.
	var side := 1.0 if int(service.slot) == 0 else -1.0
	var berth_offset := Vector3(side * 34.0, 30.0, 24.0)
	var departure: Vector3 = sim.target_gate(int(service.origin)) + berth_offset
	var arrival: Vector3 = sim.target_gate(int(service.destination)) + berth_offset
	var departure_velocity: Vector3 = sim.target_velocity(int(service.origin))
	var arrival_velocity: Vector3 = sim.target_velocity(int(service.destination))
	var lane := arrival - departure
	var progress := float(service.progress)
	var advance := float(service.speed_fraction)
	# This bow and its derivative vanish at both ends. A fixed world-space
	# bow also avoids a lateral sign flip when the two route endpoints swap.
	var bow := Vector3(side * 46.0, 28.0, 0.0)
	var bend := 16.0 * progress * progress * (1.0 - progress) * (1.0 - progress)
	var bend_slope := 32.0 * progress * (1.0 - progress) * (1.0 - 2.0 * progress)
	var at := departure.lerp(arrival, progress) + bow * bend
	var drift := departure_velocity.lerp(arrival_velocity, progress)
	var course := lane + bow * bend_slope
	var velocity := drift + course * advance
	var sample := clear_hulls(sim, at, velocity)
	# Subtract the co-moving solution from its unit-progress derivative. The
	# clearance map is affine in velocity at a fixed position, so this retains
	# its climb without orbital drift or a zero-speed division at the berth.
	var coasting := clear_hulls(sim, at, drift)
	var advancing := clear_hulls(sim, at, drift + course)
	var forward: Vector3 = advancing.velocity - coasting.velocity
	if not bool(service.in_transit) and int(service.last_port) >= 0:
		# Turn the nose during the real layover, not instantly at the delivery
		# boundary. The next destination is also the previous origin on a shuttle.
		var turn := clampf(1.0 - float(service.departure_eta) / Freight.LAYOVER_SECONDS, 0.0, 1.0)
		var direction := forward.normalized()
		var axis := Vector3.UP - direction * direction.y
		if axis.length_squared() < 0.0001:
			axis = Vector3.RIGHT - direction * direction.x
		forward = (-direction).rotated(axis.normalized(), PI * smoothstep(0.0, 1.0, turn))
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	return {
		"id": str(service.id), "name": str(service.name), "role": "trader",
		"position": sample.position, "velocity": sample.velocity, "forward": forward.normalized(), "hull": 100.0,
		"freight": service.duplicate(true),
	}


static func _industrial_freight_contact(sim: RefCounted, voyage: Dictionary, lane: int, good: String) -> Dictionary:
	if voyage.is_empty() or int(voyage.loaded) <= 0:
		return {}
	var now := float(sim.orbit_time)
	var departed := float(voyage.departed_at)
	var arrival := float(voyage.arrival_at)
	var local_seconds := Freight.LOCAL_TRANSIT_SECONDS
	var holding := bool(voyage.holding)
	if now < departed or (not holding and now >= arrival):
		return {}
	var inbound := holding or now >= arrival - local_seconds
	if not inbound and now >= departed + local_seconds:
		return {}
	var elapsed := now - (arrival - local_seconds if inbound else departed)
	var fraction := clampf(elapsed / local_seconds, 0.0, 1.0)
	var progress := smoothstep(0.0, 1.0, fraction)
	var speed := 6.0 * fraction * (1.0 - fraction) / local_seconds
	return _interstellar_contact(sim, {
		"id": voyage.id, "name": voyage.name, "slot": lane,
		"origin": voyage.source, "destination": voyage.destination,
		"local_port": voyage.destination if inbound else voyage.source,
		"interstellar": true, "visual_phase": "arrival" if inbound else "departure",
		"local_progress": 1.0 - progress if inbound else progress,
		"local_speed_fraction": -speed if inbound else speed,
		"in_transit": not holding, "holding": holding, "good": good, "amount": voyage.loaded,
		"arrival_eta": maxf(0.0, arrival - now),
	})


static func _interstellar_contact(sim: RefCounted, service: Dictionary) -> Dictionary:
	var port := int(service.local_port)
	var phase := str(service.visual_phase)
	if Catalog.system_of_site(port) != int(sim.system_id) or not sim.station_operational(port) \
			or phase not in ["waiting", "departure", "arrival"]:
		return {}
	# Each endpoint owns its own local lane. Remote coordinates never enter it.
	# Both visiting services have berths clear of the dock and the local shuttles.
	var side := 1.0 if int(service.slot) % 2 == 0 else -1.0
	var berth := Vector3(side * 72.0, 57.0, 48.0)
	var jump := _shuttle_jump_offset(int(service.slot))
	var lane := jump - berth
	var progress := float(service.local_progress)
	var advance := float(service.local_speed_fraction)
	var bow := Vector3(side * 32.0, 42.0, 0.0)
	var bend := 16.0 * progress * progress * (1.0 - progress) * (1.0 - progress)
	var bend_slope := 32.0 * progress * (1.0 - progress) * (1.0 - 2.0 * progress)
	var lane_offset := POWER_LANE_OFFSET if int(service.slot) == POWER_SUPPLY_LANE else Vector3.ZERO
	var at: Vector3 = sim.target_gate(port) + berth.lerp(jump, progress) + bow * bend + lane_offset
	var drift: Vector3 = sim.target_velocity(port)
	var course := lane + bow * bend_slope
	var sample := clear_hulls(sim, at, drift + course * advance)
	var coasting := clear_hulls(sim, at, drift)
	var advancing := clear_hulls(sim, at, drift + course)
	var forward: Vector3 = advancing.velocity - coasting.velocity
	if phase == "arrival":
		forward = -forward
	elif phase == "waiting" and int(service.last_port) == port:
		var turn := clampf(1.0 - float(service.departure_eta) / Freight.LAYOVER_SECONDS, 0.0, 1.0)
		var direction := forward.normalized()
		var axis := Vector3.UP - direction * direction.y
		if axis.length_squared() < 0.0001:
			axis = Vector3.RIGHT - direction * direction.x
		forward = (-direction).rotated(axis.normalized(), PI * smoothstep(0.0, 1.0, turn))
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	return {
		"id": str(service.id), "name": str(service.name), "role": "trader",
		"position": sample.position, "velocity": sample.velocity, "forward": forward.normalized(), "hull": 100.0,
		"freight": service.duplicate(true),
	}


static func hyperspace_echo_position(sim: RefCounted, port: int, slot: int) -> Vector3:
	var at: Vector3 = sim.target_gate(port) + _shuttle_jump_offset(slot)
	return clear_hulls(sim, at, sim.target_velocity(port)).position


static func _shuttle_jump_offset(slot: int) -> Vector3:
	var side := 1.0 if slot % 2 == 0 else -1.0
	return Vector3(side * 840.0, 325.0, 690.0)


static func convoy_contact(sim: RefCounted, id: String) -> Dictionary:
	if id.is_empty():
		return {}
	var convoy: Dictionary = sim.factions.convoy(sim.system_id, id)
	if convoy.is_empty() or convoy.stage != "en_route":
		return {}
	var ports: Array = sim.local_ports()
	return {} if ports.is_empty() else _convoy_contact(sim, int(ports[0]), convoy)


static func _convoy_contact(sim: RefCounted, port: int, convoy: Dictionary) -> Dictionary:
	# The two factions use opposite lanes and approach rally points clear of the dock.
	var faction: int = convoy.faction
	var side := -1.0 if faction == 0 else 1.0
	var gate: Vector3 = sim.target_gate(port)
	var start := gate + Vector3(side * 542.0, 154.0, 378.0)
	var finish := gate + Vector3(side * 126.0, 73.0, -82.0)
	var route := finish - start
	var duration := float(convoy.due_at) - float(convoy.launched_at)
	var progress := clampf((float(sim.orbit_time) - float(convoy.launched_at)) / duration, 0.0, 1.0)
	var drift: Vector3 = sim.target_velocity(port)
	var sample := clear_hulls(sim, start + route * progress, drift + route / duration, 28.0)
	return {
		"id": convoy.id, "name": CONVOY_NAMES[faction], "role": "convoy",
		"position": sample.position, "velocity": sample.velocity, "hull": 100.0,
		"route_start": start, "route_end": finish,
	}


static func clear_hulls(sim: RefCounted, at: Vector3, velocity: Vector3, margin := 22.0, system := -1) -> Dictionary:
	# Raise the lane smoothly before it crosses a hull's horizontal projection.
	# The derivative keeps the nose of a model aligned during the climb.
	var sector: int = sim.system_id if system < 0 else system
	var star := Catalog.star_for(sector)
	var rise := 0.0
	var climb := 0.0
	for id: int in Catalog.targets_for(sector):
		if Catalog.is_port(id) and not sim.station_operational(id):
			continue
		var center: Vector3 = sim.target_position(id)
		var radius := float(Catalog.site(id).radius)
		if id == star:
			radius = Catalog.STAR_CLEARANCE
		elif Catalog.is_mine_site(id):
			radius = radius * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
		var needed := center.y + radius + margin - at.y
		if needed <= 0.0:
			continue
		var delta := Vector2(at.x - center.x, at.z - center.z)
		var distance := delta.length()
		var blend_span := 96.0
		var progress := clampf((distance - radius - margin) / blend_span, 0.0, 1.0)
		var weight := 1.0 - smoothstep(0.0, 1.0, progress)
		var added := needed * weight
		if added <= rise:
			continue
		var body_drift: Vector3 = sim.target_velocity(id)
		var relative_drift := Vector2(velocity.x - body_drift.x, velocity.z - body_drift.z)
		var distance_rate := delta.normalized().dot(relative_drift)
		var weight_rate := -6.0 * progress * (1.0 - progress) * distance_rate / blend_span
		rise = added
		climb = (body_drift.y - velocity.y) * weight + needed * weight_rate
	return {"position": at + Vector3.UP * rise, "velocity": velocity + Vector3.UP * climb}
