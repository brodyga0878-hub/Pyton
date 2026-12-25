extends RefCounted
## Radio responses use actual local contacts and the authority with an open case.

const Law := preload("res://scripts/law_network.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Freight := preload("res://scripts/npc_freight.gd")
const Text := preload("res://scripts/flight_text.gd")
const SpecialFleet := preload("res://scripts/special_fleet.gd")
const CONVOY_ORDERS := {
	"intercept":["Перехват", "Intercepting"], "attack":["Атака", "Attacking"],
	"dodge":["Уклонение", "Evading"], "divert":["Бой с вами", "Engaging you"],
	"flee":["Уход из боя", "Escaping"], "retreat":["Отступление", "Retreating"],
	"regroup":["Возврат в строй", "Rejoining"], "loot":["Груз захвачен", "Cargo seized"],
	"lost":["Транспорт уничтожен", "Transport destroyed"],
}
const EMERGENCY_FUEL := 6.0
const TRANSFER_RANGE := 260.0


static func status(sim: RefCounted, network: RefCounted, id: String, receipt: String) -> Dictionary:
	var contacts := _contacts(sim)
	var selected := _contact(contacts, id)
	var channels: Array[String] = [""]
	var raider := {}
	for contact: Dictionary in contacts:
		channels.append(str(contact.id))
		if contact.get("pirate", false) and (id.is_empty() or id == contact.id):
			raider = contact
	var available: bool = sim.jump_seconds_left <= 0.0 and (id.is_empty() or not selected.is_empty())
	var signal_data := _signal_data(sim, selected)
	var law: Dictionary = sim.law_status()
	var station: bool = sim.station_services_available()
	var patrol: Dictionary = network.contact(sim)
	var in_radio_range: bool = not patrol.is_empty() and sim.position.distance_to(patrol.position) <= Law.RADIO_RANGE
	var authorized: bool = (station or in_radio_range) and int(law.authority) >= 0 and available
	var customs: Dictionary = sim.customs.status(int(law.authority))
	var debt := int(law.debt) + int(customs.debt)
	if (authorized and (int(law.wanted) > 0 or debt > 0 or law.detained)
			and (selected.is_empty() or id == Law.PATROL_ID or law.detained)):
		var authority := _law_status(sim, law, station, debt, receipt)
		var speaker := {} if station else patrol
		var scene := _scene(sim, station, speaker)
		authority.merge({"available": true, "channels": channels, "signal": _signal_data(sim, speaker), "scene": scene})
		return _with_pirate_demand(sim, raider, authority)
	var commands: Array[Dictionary] = []
	var title := str(selected.get("name", Text.text("LINK_DISPATCH")))
	var detail := Text.text("LINK_DISPATCH_DETAIL") if id.is_empty() and available else Text.text("LINK_TARGET_LOST")
	var scene := _scene(sim, station and id.is_empty(), selected) if available else {}
	if scene.get("kind", "") == "station":
		title = Text.text("LINK_STATION_TITLE") % sim.target_name(sim.docked)
		detail = Text.text("LINK_STATION_DETAIL")
	if available and id.is_empty():
		var shift := SpecialFleet.shift(sim)
		if not shift.is_empty():
			detail += "\n" + Text.text("LINK_FLEET_SHIFT") % [shift.current, shift.next, shift.remaining]
	if not signal_data.is_empty():
		detail = Text.text("LINK_SHIP_SIGNAL") % [signal_data.role, signal_data.range, signal_data.closing, signal_data.hull]
	var radio: bool = not selected.is_empty()
	var port := _route_port(sim, selected) if radio and not selected.get("hostile", false) else -1
	commands.append(_command("report", "LINK_REPORT", radio, "LINK_REPORT_RANGE"))
	commands.append(_command("route", "LINK_ROUTE", port >= 0, "LINK_ROUTE_REQUIRED"))
	var shipment: Dictionary = selected.get("freight", {})
	if _airborne(sim) and selected.get("role", "") == "trader" and int(law.authority) >= 0 \
			and int(law.wanted) == 0 and sim.mining.free_capacity() > 0 and shipment.get("in_transit", false) \
			and sim.position.distance_to(selected.position) <= TRANSFER_RANGE and sim.combat_line_clear(sim.position, selected.position) \
			and sim.freight.can_plunder(id, str(shipment.good)):
		commands.append({"id": "plunder", "label": "Пиратство · отнять 1 т", "enabled": true, "reason": ""})
		detail += "\nПиратство повлечёт розыск и штраф 350 кр."
	var airborne := _airborne(sim)
	var aid: bool = (available and network.distress_available(sim.orbit_time) and airborne and sim.ship.fuel < EMERGENCY_FUEL
		and not _responder(sim, contacts).is_empty())
	commands.append(_command("distress", "LINK_DISTRESS", aid,
		"LINK_DISTRESS_REQUIRED" if airborne else "LINK_DISTRESS_AIRBORNE"))
	return _with_pirate_demand(sim, raider, {"title": title, "summary": detail, "receipt": receipt,
		"actions": commands, "available": available, "channels": channels, "signal": signal_data, "scene": scene})


static func _with_pirate_demand(sim: RefCounted, raider: Dictionary, state: Dictionary) -> Dictionary:
	if raider.is_empty() or not raider.hostile or raider.phase != "attack" or not state.available or not _airborne(sim):
		return state
	var demand: Dictionary = sim.pirate_demand()
	if demand.is_empty() or demand.seconds <= 0.0 or demand.id != raider.id:
		return state
	# Bind the button to exactly the contact and cargo the pilot saw, even on
	# the shared channel. execute() rebuilds these actions before dispatch.
	var good := str(demand.good)
	var command := {
		"id": "pirate_surrender:%s:%s:%d" % [raider.id, good, demand.quantity],
		"pirate_id": raider.id, "enabled": true, "reason": "",
		"label": "Отдать пирату · %s × %d" % [Economy.good_name(good), demand.quantity],
		"label_en": "Hand over · %s × %d" % [good.capitalize(), demand.quantity],
	}
	state.actions.push_front(command)
	state["pirate_demand"] = true
	var warning := Text.field({
		"line": "Пират требует груз. До атаки %d с. Полёт на паузе.",
		"line_en": "Pirate demands cargo. Attack in %d s. Flight paused.",
	}, "line") % ceili(demand.seconds)
	if state.scene.kind == "patrol":
		# A simultaneous patrol challenge must remain accessible on the shared channel.
		state.summary = "%s · %s\n%s" % [raider.name, warning, state.summary]
	else:
		state.title = raider.name
		state.summary = warning if state.scene.kind == "dispatch" else warning + "\n" + str(state.summary)
		state.scene = _scene(sim, false, raider)
		state.signal = _signal_data(sim, raider)
	return state


static func _scene(sim: RefCounted, station: bool, contact: Dictionary) -> Dictionary:
	if station:
		return {"kind": "station", "id": "port:%d" % int(sim.docked)}
	if contact.is_empty():
		return {"kind": "dispatch", "id": "dispatch:%d" % int(sim.system_id)}
	return {"kind": "patrol" if contact.role == "patrol" else "ship", "id": str(contact.id)}


static func _law_status(sim: RefCounted, law: Dictionary, station: bool, debt: int, receipt: String) -> Dictionary:
	var commands: Array[Dictionary] = []
	var detail := Text.text("LINK_WANTED") % [int(law.wanted), debt]
	if not str(law.last_name).is_empty():
		detail += "\n" + (Text.text("LINK_LAST_CASE") % str(law.last_name))
	if law.phase == "challenge":
		detail += " " + (Text.text("LINK_ANSWER_TIME") % ceili(float(law.remaining)))
	if law.detained:
		detail += " " + (Text.text("LINK_RELEASE_TIME") % ceili(maxf(0.0, float(law.release_at) - sim.orbit_time)))
	var negotiation: bool = law.phase == "negotiation" or station
	if not station:
		commands.append(_command("answer", "LINK_ANSWER", bool(law.can_answer), "LINK_ALREADY_ANSWERED"))
	commands.append(_command("pay", "LINK_PAY", negotiation and debt > 0 and sim.credits > 0, "LINK_PAY_REQUIRED"))
	if int(law.wanted) > 0:
		commands.append(_command("contest", "LINK_CONTEST", negotiation and not law.appealed, "LINK_CONTEST_REQUIRED"))
		commands.append(_command("bribe", "LINK_BRIBE", negotiation and not law.bribed and sim.credits >= 120,
			"LINK_BRIBE_REQUIRED"))
	commands.append(_command("release", "LINK_RELEASE" if law.detained else "LINK_SETTLE",
		negotiation and ((bool(law.detained) and sim.orbit_time >= float(law.release_at)) or (int(law.wanted) > 0 and debt == 0)),
		"LINK_RELEASE_REQUIRED"))
	return {"title": Text.text("LINK_LAW") % str(law.name), "summary": detail, "receipt": receipt, "actions": commands}


static func execute(sim: RefCounted, network: RefCounted, action: String, id: String) -> Dictionary:
	var available := false
	for command: Dictionary in status(sim, network, id, "").actions:
		if command.id == action and command.enabled:
			if command.has("pirate_id"):
				var result: Dictionary = sim.surrender_pirates(command.pirate_id)
				return _response(result.event, result.message) if result.get("ok", false) else {}
			available = true
			break
	if not available:
		return {}
	var owner := int(sim.law_status().authority)
	var customs: Dictionary = sim.customs.status(owner)
	match action:
		"plunder":
			var target := _contact(_contacts(sim), id)
			var good := str(target.freight.good)
			if not sim.mining.insert_cargo(good, 1):
				return {}
			if not sim.freight.plunder(id, good):
				sim.mining.remove_cargo(good, 1)
				return {}
			network.record(owner, "piracy", sim.orbit_time)
			sim.career.note_customs_violation(owner)
			sim.reset_time_scale()
			return _response("law_piracy", "Отнята 1 т · %s. Транспорт вызвал дозор. Штраф 350 кр." % Economy.good_name(good))
		"answer": return network.answer(sim.orbit_time)
		"pay":
			var criminal: Dictionary = network.pay(owner, sim.credits)
			if not criminal.is_empty():
				return criminal
			var receipt: Dictionary = sim.customs.pay(owner, sim.credits)
			if receipt.get("ok", false):
				receipt.event = "law_paid"
			return receipt
		"contest": return network.contest(owner, int(customs.debt) == 0)
		"bribe": return network.bribe(owner, sim.credits, sim.orbit_time)
		"release": return network.release(owner, int(customs.debt), sim.orbit_time)
		"report":
			var contact := _contact(_contacts(sim), id)
			var motion: Vector3 = contact.velocity
			var reply := str(contact.get("fleet_report", Text.text("LINK_HOSTILE_REPLY"
				if contact.get("hostile", false) else "LINK_PORT_REPLY")))
			if contact.has("outfit"):
				var fit: Dictionary = contact.outfit
				reply = "Масса %.1f т · топливо %.1f т · экипаж %d · %s · ракет %d" % [fit.mass, fit.fuel, fit.crew, contact.weapon, fit.missiles]
				if CONVOY_ORDERS.has(contact.get("tactic", "")):
					var order: Array = CONVOY_ORDERS[contact.tactic]
					var status := Text.field({"line":order[0], "line_en":order[1]}, "line")
					reply = Text.field({
						"line":"%s · щит %.0f · груз %d т · масса %.1f т · топливо %.1f т · экипаж %d · %s · ракет %d",
						"line_en":"%s · shield %.0f · cargo %d t · mass %.1f t · fuel %.1f t · crew %d · %s · missiles %d",
					}, "line") % [status, contact.get("shield", 0.0), fit.cargo, fit.mass, fit.fuel, fit.crew, contact.weapon, fit.missiles]
			if contact.has("pilot"):
				reply = "%s · %s · %s" % [contact.pilot.name, contact.pilot.registration, reply]
				if contact.has("manifest_good"):
					reply += " · " + Economy.good_name(contact.manifest_good)
			var shipment: Dictionary = contact.get("freight", {})
			if shipment.get("planetary", false) or shipment.get("id", "") == Freight.LUNAR_ROUTE_ID:
				var cargo := Text.text("LINK_CARGO_AMOUNT") % [Economy.good_name(shipment.good), shipment.amount] \
					if shipment.amount > 0 else Text.text("LINK_CARGO_EMPTY")
				reply = Text.text("LINK_SHIPMENT") % [sim.target_name(int(shipment.destination)), cargo]
			return _response("comms_report", Text.text("LINK_SHIP_REPLY") % [
				contact.name, motion.length(), float(contact.get("hull", 100.0)), reply])
		"route":
			var port := _route_port(sim, _contact(_contacts(sim), id))
			return _response("comms_route", Text.text("LINK_ROUTE_REPLY") % sim.target_name(port)) if sim.select_target(port) else {}
		"distress":
			var helper := _responder(sim, _contacts(sim))
			if not helper.is_empty() and network.note_distress(sim.orbit_time):
				var amount: float = sim.ship.add_fuel(EMERGENCY_FUEL - sim.ship.fuel)
				return _response("comms_distress", Text.text("LINK_DISTRESS_REPLY") % [helper.name, amount])
	return {}


static func _contacts(sim: RefCounted) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if sim.jump_seconds_left <= 0.0:
		for candidate: Dictionary in sim.traffic_contacts():
			if sim.position.distance_squared_to(candidate.position) <= Law.RADIO_RANGE * Law.RADIO_RANGE:
				contacts.append(candidate)
	return contacts


static func _contact(contacts: Array[Dictionary], id: String) -> Dictionary:
	if not id.is_empty():
		for candidate: Dictionary in contacts:
			if candidate.id == id:
				return candidate
	return {}


static func _signal_data(sim: RefCounted, contact: Dictionary) -> Dictionary:
	if contact.is_empty():
		return {}
	var offset: Vector3 = contact.position - sim.position
	var local: Vector3 = sim.attitude().transposed() * offset
	var relative: Vector3 = contact.velocity - sim.velocity
	var role := String(contact.get("role", "ship")).to_upper()
	var role_key := "SCANNER_" + role
	return {
		"range": offset.length(), "closing": -relative.dot(offset.normalized()),
		"hull": float(contact.get("hull", 100.0)), "direction": local.normalized(),
		"role": str(contact.get("fleet_job", Text.text(role_key if Text.MESSAGES.has(role_key) else "SCANNER_SHIP"))),
	}


static func _route_port(sim: RefCounted, contact: Dictionary) -> int:
	if contact.has("fleet_port"):
		var assigned := int(contact.fleet_port)
		return assigned if assigned not in [sim.docked, sim.landed_site] and assigned in sim.local_ports() else -1
	var shipment: Dictionary = contact.get("freight", {})
	if shipment.get("planetary", false) or shipment.get("id", "") == Freight.LUNAR_ROUTE_ID:
		var destination := int(shipment.destination)
		if destination not in [sim.docked, sim.landed_site] and destination in sim.local_ports():
			return destination
	var best := -1
	var minimum := INF
	for candidate: int in sim.local_ports():
		if candidate in [sim.docked, sim.landed_site]:
			continue
		var distance: float = sim.position.distance_squared_to(sim.target_position(candidate))
		if distance < minimum:
			minimum = distance
			best = candidate
	return best


static func _airborne(sim: RefCounted) -> bool:
	return sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0 and sim.ship.hull > 1.0


static func _responder(sim: RefCounted, contacts: Array[Dictionary]) -> Dictionary:
	if not _airborne(sim):
		return {}
	var result := {}
	var range_limit := TRANSFER_RANGE
	for contact: Dictionary in contacts:
		if contact.id == Law.PATROL_ID or contact.get("hostile", false) or contact.role not in ["patrol", "trader"]:
			continue
		if contact.has("fleet_id") and not contact.get("fleet_aid", false):
			continue
		var distance: float = sim.position.distance_to(contact.position)
		if distance < range_limit:
			range_limit = distance
			result = contact
	return result


static func _command(id: String, label: String, enabled: bool, reason: String) -> Dictionary:
	return {"id": id, "label": Text.text(label), "enabled": enabled, "reason": "" if enabled else Text.text(reason)}


static func _response(event: String, message: String) -> Dictionary:
	return {"ok": true, "event": event, "credits": 0, "message": message}
