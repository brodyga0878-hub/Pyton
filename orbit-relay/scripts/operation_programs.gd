extends RefCounted
## Each legal command evaluates named flight facts, then advances to a declared stage.

const Departure := preload("res://scripts/courier_departure.gd")
const COURIER_ID := "operation-red-kite-408"
const RELAY_ID := "operation-quiet-array"
const Catalog := preload("res://scripts/sector_catalog.gd")
const ObjectiveProgram := preload("res://scripts/objective_program.gd")
const SIGNAL_MANIFEST := "res://data/operations/signal.json"
const RELAY_MANIFEST := "res://data/operations/relay.json"
const COURIER_MANIFEST := "res://data/operations/courier.json"
const MERIDIAN_MANIFEST := "res://data/operations/meridian.json"
const ACCORD_MANIFEST := "res://data/operations/accord.json"
const AUTHORED_MANIFESTS := {
	"signal": SIGNAL_MANIFEST, "relay": RELAY_MANIFEST, "courier": COURIER_MANIFEST,
	"meridian": MERIDIAN_MANIFEST, "accord": ACCORD_MANIFEST,
}
const Reconnaissance := preload("res://scripts/reconnaissance.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const MERIDIAN := "meridian"
const ACCORD := "accord"
const ACCORD_SURFACE := Catalog.GROUND_BODY
const ACCORD_EVIDENCE := ["chosen_at", "orbit_at", "surface_at", "loaded_at", "delivered_at"]
const OUTPOST := Catalog.LUNAR_OUTPOST_PORT
const MERIDIAN_MOON := Reconnaissance.LUNAR_TARGET
const HOME := 0
const VELAR := 1
const VELAR_PORT := 10
const SLATE := 7
const RELAY_ANCHOR := 13
const COURIER_HULL := 72.0

static var _scripted_programs: Dictionary = {}
static var PROGRAMS: Dictionary = _build_programs()
static var MERIDIAN_PAY := {"public": _award_at(MERIDIAN, "public").credits, "licensed": _award_at(MERIDIAN, "licensed").credits}
static var MERIDIAN_TRUST := {"public": _award_at(MERIDIAN, "public").trust, "licensed": _award_at(MERIDIAN, "licensed").trust}
static var ACCORD_PAY := {"cooperate": _award_at(ACCORD, "public_report").credits, "supply": _award_at(ACCORD, "countersign").credits}

var _records: Dictionary = {}
var _disruptor := false


static func _build_programs() -> Dictionary:
	var programs := {}
	for id: String in AUTHORED_MANIFESTS:
		var engine := ObjectiveProgram.new()
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(str(AUTHORED_MANIFESTS[id])))
		if not raw is Dictionary or str(raw.get("id", "")) != id or not engine.install(raw):
			push_error("Authored operation rejected (%s): %s" % [id, engine.error_message()])
			programs[id] = {"title": id, "issuer": HOME, "limit": 1500.0, "reward": 0,
				"nodes": {"offer": {"text": "Описание операции недоступно.", "actions": []}}}
		else:
			programs[id] = engine.presentation()
		_scripted_programs[id] = engine
	return programs


static func declarative_status(id := "signal") -> Dictionary:
	var engine: RefCounted = _scripted_programs.get(id)
	if engine == null:
		return {"ready": false, "id": id, "error": "Unknown authored operation"}
	var definition: Dictionary = engine.definition()
	var action_count := 0
	var event_count := 0
	for node: Dictionary in definition.get("nodes", {}).values():
		action_count += node.get("actions", []).size()
		event_count += int(node.has("event"))
	return {"ready": not definition.is_empty(), "id": definition.get("id", ""),
		"schema": definition.get("schema", -1), "nodes": definition.get("nodes", {}).size(), "actions": action_count, "events": event_count,
		"max_nodes": ObjectiveProgram.MAX_NODES, "max_actions": ObjectiveProgram.MAX_ACTIONS,
		"max_reward": ObjectiveProgram.MAX_REWARD, "error": engine.error_message()}


static func _award_at(id: String, stage: String) -> Dictionary:
	return _scripted_programs[id].award_at(stage)


func _declarative_plan(sim: RefCounted, id: String, stage: String, site: int, command: String) -> Dictionary:
	var engine: RefCounted = _scripted_programs[id]
	var requirements: Dictionary = engine.requirements(stage, command)
	var facts := {}
	for fact: String in requirements.facts:
		facts[fact] = _fact(sim, id, site, fact, requirements.cargo)
	return engine.plan(stage, command, facts, int(sim.credits))


static func _stage_window(id: String, stage: String) -> float:
	var program: Dictionary = PROGRAMS[id]
	return float(program.nodes.get(stage, {}).get("window", program.limit))


func needs_giant_calibration(site: int) -> bool:
	return site == Catalog.GAS_GIANT_ID and _records.has(ACCORD) and _records[ACCORD].stage == "orbit"


func deadline() -> float:
	var next := INF
	for id: String in _records:
		var record: Dictionary = _records[id]
		if _terminal(record.stage):
			continue
		next = minf(next, float(record.started) + _stage_window(id, record.stage))
	return next


func expire(epoch: float) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	for id: String in _records:
		var record: Dictionary = _records[id]
		if _terminal(record.stage):
			continue
		var window := _stage_window(id, record.stage)
		if epoch >= float(record.started) + window:
			record.stage = "expired"
			record.changed = epoch
			notices.append(_result("operation_expired", "Срок задания «%s» истёк." % PROGRAMS[id].title))
	return notices


func status(sim: RefCounted, id: String) -> Dictionary:
	var program: Dictionary = PROGRAMS.get(id, {})
	if program.is_empty():
		return {}
	var record: Dictionary = _records.get(id, {})
	var stage := str(record.get("stage", "offer"))
	var node: Dictionary = program.nodes.get(stage, {})
	var state := {"title": program.title, "stage": stage, "reward": program.reward,
		"text": str(node.get("text", "Срок операции истёк.")), "time": 0.0,
		"site": int(node.get("site", program.issuer if stage == "offer" else -1)),
		"actions": [], "contact": {}, "hint": ""}
	if id == MERIDIAN and stage == "offer" and not sim.station_operational(int(program.issuer)):
		state.site = -1
	if stage == "expired":
		state.site = program.issuer
		state.actions = [{"id": "renew", "name": "Взять новое поручение",
			"enabled": _fact(sim, id, int(state.site), "issue")}]
	if stage != "offer" and not _terminal(stage):
		var window := _stage_window(id, stage)
		state.time = maxf(0.0, float(record.started) + window - float(sim.orbit_time))
	for step: Array in node.get("actions", []):
		var allowed := not _declarative_plan(sim, id, stage, int(state.site), str(step[0])).is_empty()
		var option := {"id": step[0], "name": step[1], "enabled": allowed}
		if step[0] != "buy" or not _disruptor:
			state.actions.append(option)
	if id == "courier" and stage in ["offer", "intercept"]:
		var window: Vector2 = _scripted_programs[id].event_window("intercept")
		var terms := Departure.terms(sim, float(record.get("started", sim.orbit_time)), VELAR_PORT, window.x)
		state["sortie"] = terms
		state.hint = terms.text
		if stage == "offer" and not terms.qualified:
			state.text = "Для этого заказа недостаточно боевого опыта. Условия меняются раз в сутки."
		if stage == "intercept":
			state.contact = courier(sim)
	if id == "relay" and stage == "neutralize":
		state.contact = relay(sim)
		state.hint = disruption_hint(sim)
	if id == MERIDIAN:
		state.reward = _meridian_reward(stage)
		if stage == "orbit":
			state.hint = "Можно записать контрольное показание." if state.actions[0].enabled else sim.body_dossier(state.site).reason
		elif stage != "offer" and not _terminal(stage):
			var count := int(float(record.survey_at) >= 0.0) + int(float(record.proof_at) >= 0.0)
			state.hint = "Контрольные замеры %d / 2" % count
	if id == ACCORD:
		var branch := str(record.get("branch", ""))
		state.reward = int(ACCORD_PAY.get(branch, ACCORD_PAY.cooperate))
		if stage == "choice":
			var trust := _accord_standing(sim)
			state.hint = "Доверие: Маяки %d, Лига %d. Общий протокол: минимум 1 / 0. Депо Лиги: минимум −2 / 1." % [trust[0], trust[1]]
		elif stage == "offer" and not _accord_unlocked(sim):
			state.hint = "Сначала завершите финал «Слепой поправки» или сдайте один из вариантов «Внешнего створа»."
		elif stage in ["procure", "delivery"]:
			var command := "load" if stage == "procure" else "deliver"
			var cargo: Dictionary = _scripted_programs[id].requirements(stage, command).cargo
			state.hint = "Электроника в трюме: %d / %d." % [int(sim.mining.cargo_amount(cargo.id)), int(cargo.units)]
	return state


func perform(sim: RefCounted, id: String, command: String) -> Dictionary:
	var program: Dictionary = PROGRAMS.get(id, {})
	if program.is_empty():
		return {}
	var state := status(sim, id)
	if state.stage == "expired" and command == "renew" and _fact(sim, id, int(state.site), "issue"):
		_records.erase(id)
		return _result("operation_progress", "Поручение снова доступно.")
	if state.is_empty() or (state.stage != "offer" and state.time <= 0.0):
		return {}
	var plan := _declarative_plan(sim, id, str(state.stage), int(state.site), command)
	if plan.is_empty():
		return {}
	if "install_disruptor" in plan.effects:
		_disruptor = true
		return _result("operation_equipment", "Глушитель установлен.", int(plan.credits))
	if "record_observation" in plan.effects:
		var dossier: Dictionary = sim.body_dossier(state.site)
		if not dossier.known and not sim.survey_action(state.site):
			return {}
	if "consume_cargo" in plan.effects and not sim.mining.remove_cargo(plan.cargo.id, int(plan.cargo.units)):
		return {}
	var record: Dictionary = _records.get(id, {})
	if record.is_empty():
		record = {"started": sim.orbit_time, "hull": COURIER_HULL if id == "courier" else 0.0}
		for field: String in ObjectiveProgram.CAMPAIGN_CHECKPOINTS.get(id, {}).values():
			record[field] = -1.0
		if id == ACCORD:
			record["branch"] = ""
	if not plan.checkpoint.is_empty():
		record[plan.checkpoint] = sim.orbit_time
		if plan.checkpoint == "chosen_at":
			record.branch = command
	record["stage"] = plan.next
	record["changed"] = sim.orbit_time
	_records[id] = record
	var payment := int(plan.credits)
	var message := str(program.nodes[record.stage].text)
	var receipt := _result("operation_paid" if payment > 0 else "operation_progress", message, payment)
	if not plan.trust.is_empty():
		receipt["trust"] = plan.trust
	return receipt


func courier(sim: RefCounted) -> Dictionary:
	var record: Dictionary = _records.get("courier", {})
	if record.get("stage") != "intercept":
		return {}
	var target := int(PROGRAMS["courier"].nodes.intercept.site)
	if sim.system_id != Catalog.system_of_site(target):
		return {}
	var age := float(sim.orbit_time) - float(record.started)
	var window: Vector2 = _scripted_programs["courier"].event_window(record.stage)
	if age < window.x or age >= window.y:
		return {}
	var pose := Departure.sample(sim, VELAR_PORT, target, age - window.x)
	return {"id": COURIER_ID, "name": "Красный коршун · РК-408", "role": "raider", "channel": "operation",
		"position": pose.position, "velocity": pose.velocity, "phase": pose.phase,
		"origin": VELAR_PORT, "registration": "РК-408", "hull": float(record.hull)}



func relay(sim: RefCounted) -> Dictionary:
	var record: Dictionary = _records.get("relay", {})
	if record.get("stage") not in ["neutralize", "report", "done"] or sim.system_id != VELAR:
		return {}
	return {"id": RELAY_ID, "name": "Ретранслятор «Тихая решётка»", "role": "relay",
		"position": sim.target_position(RELAY_ANCHOR) + Vector3(63.0, 155.0, 45.0),
		"velocity": sim.target_velocity(RELAY_ANCHOR), "hull": 100.0 if record.stage == "neutralize" else 0.0}


func disruption_hint(sim: RefCounted) -> String:
	var contact := relay(sim)
	if not _disruptor or contact.is_empty() or sim.docked >= 0 or sim.landed or sim.jump_seconds_left > 0.0:
		return "Выйдите в открытый космос и подойдите к передатчику, чтобы включить глушитель."
	var offset: Vector3 = contact.position - sim.position
	if offset.length() > 180.0 or offset.length() < 1.0:
		return "До передатчика %.0f м. Держитесь на расстоянии 1–180 м." % offset.length()
	if sim.forward().dot(offset.normalized()) < 0.94:
		return "Наведите нос корабля на отметку установки."
	if not sim.combat_line_clear(sim.position, contact.position):
		return "Между кораблём и установкой есть препятствие."
	return ""


func hit_courier(sim: RefCounted, id: String, damage: float) -> Dictionary:
	var contact := courier(sim)
	if id != COURIER_ID or not is_finite(damage) or damage <= 0.0 or contact.is_empty():
		return {}
	var record: Dictionary = _records["courier"]
	var hull := maxf(0.0, float(record.hull) - damage)
	var target := ""
	if hull == 0.0:
		var age := float(sim.orbit_time) - float(record.started)
		target = _scripted_programs["courier"].event_target(record.stage, ObjectiveProgram.CONTACT_DESTROYED, age)
		if target.is_empty():
			return {}
	record.hull = hull
	record.changed = sim.orbit_time
	if not target.is_empty():
		record.stage = target
		return _result("operation_intercepted", "РК-408 перехвачен. Вернитесь с докладом на Маяк-7.")
	return _result("operation_hit", "Попадание по РК-408. Целостность корпуса %.0f%%." % (hull / COURIER_HULL * 100.0))


func counterfire(sim: RefCounted, dt: float) -> Dictionary:
	var contact := courier(sim)
	if contact.is_empty() or sim.docked >= 0 or sim.landed:
		return {}
	var next_shot := floori(float(sim.orbit_time) / 5.0)
	var previous_shot := floori((float(sim.orbit_time) - dt) / 5.0)
	if next_shot == previous_shot or sim.position.distance_squared_to(contact.position) > 175.0 * 175.0:
		return {}
	if not sim.combat_line_clear(contact.position, sim.position):
		return {}
	return {"damage": 4.5, "source": contact.position, "message": "РК-408 открыл ответный огонь."}


func snapshot() -> Dictionary:
	return {"disruptor": _disruptor, "records": _records.duplicate(true)}


func restore(raw: Variant, epoch: float, allow_meridian := true, allow_accord := true) -> bool:
	if not raw is Dictionary or raw.size() != 2 or not raw.get("disruptor") is bool or not raw.get("records") is Dictionary:
		return false
	var records := {}
	for id: Variant in raw.records:
		if not PROGRAMS.has(id) or (id == MERIDIAN and not allow_meridian) or (id == ACCORD and not allow_accord):
			return false
		var data: Variant = raw.records[id]
		if not data is Dictionary or data.size() != (10 if id == ACCORD else 6 if id == MERIDIAN else 4) or not data.get("stage") is String:
			return false
		var stage: String = data.stage
		if stage == "offer" or (stage != "expired" and not PROGRAMS[id].nodes.has(stage)):
			return false
		if not _number(data.get("started"), 0.0, epoch) or not _number(data.get("changed"), float(data.started), epoch):
			return false
		if not _number(data.get("hull"), 0.0, COURIER_HULL if id == "courier" else 0.0):
			return false
		if id == "relay" and not raw.disruptor:
			return false
		if id == "courier" and not _restore_courier_evidence(data):
			return false
		var window := _stage_window(id, stage)
		if not _terminal(stage) and epoch >= float(data.started) + window:
			return false
		if stage == "expired":
			var expired_window := _stage_window(id, "intercept" if id == "courier" and float(data.hull) > 0.0 else stage)
			if float(data.changed) < float(data.started) + expired_window:
				return false
		if stage.begins_with("done") and float(data.changed) >= float(data.started) + window:
			return false
		records[id] = {"stage": stage, "started": float(data.started), "changed": float(data.changed), "hull": float(data.hull)}
		if id == MERIDIAN:
			if not _restore_meridian_evidence(data, records[id]):
				return false
		if id == ACCORD:
			if not _restore_accord_evidence(data, records[id]):
				return false
	_disruptor = raw.disruptor
	_records = records
	return true


static func _restore_courier_evidence(data: Dictionary) -> bool:
	var hull := float(data.hull)
	var elapsed := float(data.changed) - float(data.started)
	var window: Vector2 = _scripted_programs["courier"].event_window("intercept")
	match str(data.stage):
		"intercept":
			if hull == COURIER_HULL:
				return elapsed == 0.0
			return hull > 0.0 and elapsed >= window.x and elapsed < window.y
		"report":
			return hull == 0.0 and elapsed >= window.x and elapsed < window.y
		"done":
			return hull == 0.0 and elapsed >= window.x
	return true


func accord_evidence_valid(story_finished_at: float, observation_time: Callable) -> bool:
	var record: Dictionary = _records.get(ACCORD, {})
	if record.is_empty():
		return true
	var meridian: Dictionary = _records.get(MERIDIAN, {})
	var preceding := float(meridian.get("changed", -1.0)) if str(meridian.get("stage", "")) in ["done_public", "done_licensed"] else -1.0
	if not ((story_finished_at >= 0.0 and story_finished_at <= float(record.started))
			or (preceding >= 0.0 and preceding <= float(record.started))):
		return false
	return _has_observation(Catalog.GAS_GIANT_ID, float(record.orbit_at), observation_time) \
		and _has_observation(ACCORD_SURFACE, float(record.surface_at), observation_time)


func port_terms(site: int) -> Dictionary:
	var result := {"repair_discount": 0, "fuel_discount": 0, "description": ""}
	var stage := str(_records.get(ACCORD, {}).get("stage", ""))
	var terms: Dictionary = PROGRAMS[ACCORD].nodes.get(stage, {}).get("terms", {})
	if site in terms.get("sites", []):
		result[str(terms.service) + "_discount"] = int(terms.discount)
		result.description = terms.text
	return result


static func _restore_accord_evidence(data: Dictionary, record: Dictionary) -> bool:
	if not data.get("branch") is String or data.branch not in ["", "cooperate", "supply"] \
			or float(data.started) + float(PROGRAMS[ACCORD].limit) > Calendar.MAX_EPOCH:
		return false
	record.branch = data.branch
	for key: String in ACCORD_EVIDENCE:
		if not _number(data.get(key), -1.0, float(data.changed)):
			return false
		var at := float(data[key])
		if at != -1.0 and (at < float(data.started) or at >= float(data.started) + float(PROGRAMS[ACCORD].limit)):
			return false
		record[key] = at
	var chosen := float(record.chosen_at) >= 0.0
	if chosen != (not str(record.branch).is_empty()):
		return false
	var orbit := float(record.orbit_at) >= 0.0
	var surface := float(record.surface_at) >= 0.0
	var loaded := float(record.loaded_at) >= 0.0
	var delivered := float(record.delivered_at) >= 0.0
	if (orbit and (record.branch != "cooperate" or record.orbit_at < record.chosen_at)) \
			or (surface and (not orbit or record.surface_at < record.orbit_at)) \
			or (loaded and (record.branch != "supply" or record.loaded_at < record.chosen_at)) \
			or (delivered and (not loaded or record.delivered_at < record.loaded_at)):
		return false
	if data.stage == "expired":
		return true
	match str(data.stage):
		"choice": return not chosen and not orbit and not surface and not loaded and not delivered
		"orbit": return record.branch == "cooperate" and chosen and not orbit and not surface and not loaded and not delivered
		"surface": return record.branch == "cooperate" and orbit and not surface and not loaded and not delivered
		"public_report", "done_cooperate": return record.branch == "cooperate" and orbit and surface and not loaded and not delivered
		"procure": return record.branch == "supply" and chosen and not orbit and not surface and not loaded and not delivered
		"delivery": return record.branch == "supply" and loaded and not delivered and not orbit and not surface
		"countersign", "done_supply": return record.branch == "supply" and loaded and delivered and not orbit and not surface
	return false


func lunar_evidence_valid(commissioned_at: float, observation_time: Callable) -> bool:
	var record: Dictionary = _records.get(MERIDIAN, {})
	if record.is_empty():
		return true
	if commissioned_at < 0.0 or float(record.started) < commissioned_at:
		return false
	var giant := Catalog.gas_giant_for(Catalog.LUNAR_OUTPOST_SYSTEM)
	return _has_observation(giant, float(record.survey_at), observation_time) \
		and _has_observation(MERIDIAN_MOON, float(record.proof_at), observation_time)


static func _has_observation(site: int, evidence_at: float, observation_time: Callable) -> bool:
	if evidence_at < 0.0:
		return true
	var scanned_at := float(observation_time.call(site))
	return scanned_at >= 0.0 and scanned_at <= evidence_at


static func _restore_meridian_evidence(data: Dictionary, record: Dictionary) -> bool:
	if float(data.started) + float(PROGRAMS[MERIDIAN].limit) > Calendar.MAX_EPOCH:
		return false
	for key: String in ["survey_at", "proof_at"]:
		if not _number(data.get(key), -1.0, float(data.changed)):
			return false
		var at := float(data[key])
		if at != -1.0 and (at < float(data.started) or at >= float(data.started) + float(PROGRAMS[MERIDIAN].limit)):
			return false
		record[key] = at
	var surveyed := float(record.survey_at) >= 0.0
	var proofed := float(record.proof_at) >= 0.0
	if proofed and (not surveyed or float(record.proof_at) < float(record.survey_at)):
		return false
	if data.stage == "expired":
		return true
	return surveyed == (data.stage != "orbit") and proofed == (data.stage not in ["orbit", "surface"])


static func _meridian_reward(stage: String) -> int:
	return int(MERIDIAN_PAY.get(stage.trim_prefix("done_"), MERIDIAN_PAY.public))


func _fact(sim: RefCounted, id: String, site: int, key: String, cargo := {}) -> bool:
	var port := int(PROGRAMS[id].issuer)
	var issuing: bool = sim.docked == port and sim.station_services_available()
	match key:
		"issue": return issuing and (id != "courier" or int(sim.career.status().combat_rank) >= Departure.minimum_rank(sim.orbit_time))
		"issue_late": return issuing and _accord_unlocked(sim) and sim.orbit_time + float(PROGRAMS[ACCORD].limit) <= Calendar.MAX_EPOCH
		"accord_cooperate":
			var trust := _accord_standing(sim)
			return issuing and trust[0] >= 1 and trust[1] >= 0
		"accord_supply":
			var trust := _accord_standing(sim)
			return issuing and trust[0] >= -2 and trust[1] >= 1
		"accord_orbit":
			var dossier: Dictionary = sim.body_dossier(site)
			var altitude := float(dossier.range) - float(Catalog.site(site).radius)
			return dossier.in_system and sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0 \
				and altitude >= 26.0 and altitude <= 84.0 and dossier.relative_speed <= 5.0 \
				and (dossier.known or dossier.can_scan)
		"accord_surface":
			var dossier: Dictionary = sim.body_dossier(site)
			return sim.landed_site == site and dossier.in_system and (dossier.known or dossier.can_scan)
		"cargo": return int(sim.mining.cargo_amount(cargo.id)) >= int(cargo.units)
		"issue_commissioned": return issuing and sim.station_operational(port) \
			and sim.orbit_time + float(PROGRAMS[MERIDIAN].limit) <= Calendar.MAX_EPOCH
		"issue_unlocked": return issuing and sim.deliveries > 0
		"at_site": return sim.docked == site and sim.station_services_available()
		"buy_tool": return issuing and not _disruptor
		"issue_tool": return issuing and _disruptor and sim.factions.owner(sim.system_id) == 1
		"free": return sim.jump_seconds_left <= 0.0
		"survey":
			var dossier: Dictionary = sim.body_dossier(site)
			if dossier.can_scan:
				return true
			return dossier.known and dossier.in_system and sim.jump_seconds_left <= 0.0 and sim.docked < 0 \
				and (sim.landed_site == site or (dossier.range <= dossier.scan_limit and dossier.relative_speed <= 34.0))
		"can_disrupt": return disruption_hint(sim).is_empty()
		"orbit_survey":
			var dossier: Dictionary = sim.body_dossier(site)
			return dossier.in_system and sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0 \
				and (dossier.can_scan or (dossier.known and dossier.range <= dossier.scan_limit and dossier.relative_speed <= 34.0))
		"surface_proof":
			var dossier: Dictionary = sim.body_dossier(site)
			return dossier.in_system and sim.landed and sim.landed_site == site and (dossier.can_scan or dossier.known)
	return false


func _accord_unlocked(sim: RefCounted) -> bool:
	return str(_records.get(MERIDIAN, {}).get("stage", "")) in ["done_public", "done_licensed"] \
		or float(sim.story.finale_snapshot().finished_at) >= 0.0


static func _accord_standing(sim: RefCounted) -> Array[int]:
	var factions: Array = sim.career.status().factions
	return [int(factions[0].trust), int(factions[1].trust)]


static func _terminal(stage: String) -> bool:
	return stage == "expired" or stage.begins_with("done")


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high


static func _result(event: String, message: String, credits := 0) -> Dictionary:
	return {"ok": true, "event": event, "message": message, "credits": credits}
