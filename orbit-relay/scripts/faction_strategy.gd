extends RefCounted
## Offline expansion planner. All goods leave a real source market before departure.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Fronts := preload("res://scripts/faction_fronts.gd")
const VERSION := 3
const FIRST_WAVE_SIZE := 3
const MAX_CANDIDATES := 8
const MAX_PROJECT_UNITS := 32
const SHIPMENT_CAPACITY := 8
const INITIAL_CREDITS := 600
const CREDIT_CAP := 4000
const INCOME_SECONDS := 300.0
const INCOME_CREDITS := 40
const SCOUT_COST := 70
const SCOUT_SECONDS := 60.0
const SCOUT_TOTAL := 2
const TRANSIT_SECONDS := 120.0
const FREIGHT_FEE := 20
# Reserve contracts draw only surplus from other permanent orbital markets.
# A domestic detour takes one additional leg, a partner's depot takes two.
const DOMESTIC_DEPOTS := [[1, 3], [11]]
const RESERVE_FLOOR := 6
const LEG_FEE := 10
const LEG_SECONDS := 30.0
const TIME_TOLERANCE := 0.00001
const DECISION_SECONDS := 120.0
const RETRY_SECONDS := 90.0
const MAX_EVENTS_PER_ADVANCE := 128
const MAX_EPOCH := 3155760000.0
const MAX_FUTURE := 1000.0
const MAX_SPENT := 1000000
const MATERIALS := ["ore", "circuits", "crystal", "ice", "power_cells", "machinery", "alloys", "computers", "robotics"]
const STAGES := ["neutral", "scouting", "supply", "transit", "complete"]
const FACTION_FIELDS := ["id", "credits", "income", "income_ticks", "spent", "goal", "next_at"]
const PROJECT_FIELDS := ["faction", "stage", "claimed_at", "scout_progress", "scouted_at", "completed_at", "shipments"]
const SHIPMENT_FIELDS := ["id", "source_port", "goods", "paid_goods", "freight_fee", "departed_at", "due_at", "delivered_at"]

var _candidates: Array[Dictionary] = []
var _factions: Array[Dictionary] = []
var _projects: Array[Dictionary] = []
var _seed := 139
var _created_at := 0.0
var _clock := 0.0
var _signature := ""

func configure(candidates: Array, epoch: float, seed_value := 139) -> bool:
	var normalized := _normalize_candidates(candidates)
	if normalized.is_empty() or not _epoch(epoch) or not _integer(seed_value, 0, 2147483647):
		return false
	_candidates = normalized
	_signature = JSON.stringify(normalized)
	_seed = seed_value
	_created_at = epoch
	_clock = epoch
	_projects.clear()
	for _candidate in _candidates:
		_projects.append(_new_project())
	_factions.clear()
	for id in range(2):
		_factions.append({"id": id, "credits": INITIAL_CREDITS, "income": 0, "income_ticks": 0,
			"spent": 0, "goal": -1, "next_at": epoch + 540.0 + float(posmod(seed_value + id * 37, 121))})
	return true

func next_event_time() -> float:
	var due := INF
	for faction: Dictionary in _factions:
		if float(faction.next_at) >= 0.0:
			due = minf(due, float(faction.next_at))
	return due

func owner(system: int) -> int:
	var index := _candidate_index(system)
	return int(_projects[index].faction) if index >= 0 and _projects[index].stage == "complete" else -1

func commissioned_at(system: int) -> float:
	var index := _candidate_index(system)
	return float(_projects[index].completed_at) if index >= 0 and _projects[index].stage == "complete" else -1.0

func is_public(system: int) -> bool:
	var index := _candidate_index(system)
	return index >= 0 and int(_projects[index].scout_progress) == SCOUT_TOTAL

func advance(market: RefCounted, now: float, commission: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if _factions.size() != 2 or not _epoch(now) or now < _clock or not commission.is_valid():
		return events
	for _work in range(MAX_EVENTS_PER_ADVANCE):
		var slot := _next_slot()
		if slot < 0 or float(_factions[slot].next_at) > now:
			break
		var at := maxf(_clock, float(_factions[slot].next_at))
		_income(at)
		_clock = at
		var faction := _factions[slot]
		var index := int(faction.goal)
		if index < 0:
			index = _choose(slot, market)
			if index < 0:
				faction.next_at = -1.0
				continue
			if not _spend(faction, SCOUT_COST):
				faction.next_at = _next_income_at(faction)
				continue
			faction.goal = index
			_projects[index].faction = slot
			_projects[index].stage = "scouting"
			_projects[index].claimed_at = at
			faction.next_at = at + SCOUT_SECONDS
			events.append(_event("scout_started", index, slot, at, {"cost": SCOUT_COST}))
			continue
		var project := _projects[index]
		if project.stage == "scouting":
			project.scout_progress += 1
			if project.scout_progress == SCOUT_TOTAL:
				project.stage = "supply"
				project.scouted_at = at
				faction.next_at = at
				events.append(_event("scouted", index, slot, at, {"progress": SCOUT_TOTAL, "total": SCOUT_TOTAL, "public": true}))
			else:
				faction.next_at = at + SCOUT_SECONDS
				events.append(_event("scout_progress", index, slot, at, {"progress": int(project.scout_progress), "total": SCOUT_TOTAL}))
		elif project.stage == "transit":
			var shipment: Dictionary = project.shipments.back()
			shipment.delivered_at = at
			project.stage = "supply"
			faction.next_at = at
			var detail := _shipment_event(shipment)
			detail["delivered"] = _delivered(project)
			events.append(_event("shipment_delivered", index, slot, at, detail))
		elif project.stage == "supply":
			var missing := _missing(index)
			if missing.is_empty():
				if bool(commission.call(int(_candidates[index].system), int(_candidates[index].port), slot, at)):
					project.stage = "complete"
					project.completed_at = at
					faction.goal = -1
					faction.next_at = at + DECISION_SECONDS if _choose(slot, market) >= 0 else -1.0
					if index < FIRST_WAVE_SIZE and _second_wave_ready():
						_wake_sponsors(at)
					events.append(_event("commissioned", index, slot, at, {"owner": slot}))
				else:
					faction.next_at = maxf(at, now) + RETRY_SECONDS
					events.append(_event("waiting", index, slot, at, {"reason": "commission"}))
				continue
			var reason := _dispatch(market, index, faction, at)
			if reason.is_empty():
				events.append(_event("shipment_departed", index, slot, at, _shipment_event(project.shipments.back())))
			else:
				faction.next_at = _next_income_at(faction) if reason == "credits" else maxf(at, now) + RETRY_SECONDS
				events.append(_event("waiting", index, slot, at, {"reason": reason}))
	_income(now)
	_clock = now
	return events

func status(now: float) -> Dictionary:
	var rows: Array[Dictionary] = []
	var second_wave := _second_wave_ready()
	for faction: Dictionary in _factions:
		var id := int(faction.id)
		var index := int(faction.goal)
		var completed_systems: Array[int] = []
		var completed_ports: Array[int] = []
		var reserve_trips := 0
		var reserve_spent := 0
		for n in range(_projects.size()):
			if _projects[n].faction != id:
				continue
			for load: Dictionary in _projects[n].shipments:
				if load.source_port != _candidates[n].source_ports[id]:
					reserve_trips += 1
					reserve_spent += int(load.paid_goods) + int(load.freight_fee)
			if _projects[n].stage == "complete":
				completed_systems.append(int(_candidates[n].system))
				completed_ports.append(int(_candidates[n].port))
		var stage: String = _projects[index].stage if index >= 0 else "idle" if faction.next_at >= 0.0 else "complete"
		var stage_label := str({"idle": "Подготовка разведки", "scouting": "Разведка системы", "supply": "Снабжение стройки", "transit": "Груз в пути", "complete": "План освоения завершён"}.get(stage, stage))
		if _projects.size() > FIRST_WAVE_SIZE:
			if stage == "complete" and not second_wave:
				stage_label = "Ожидание второй очереди"
			elif second_wave and stage != "complete":
				stage_label = "Вторая очередь · " + stage_label
		var next := float(faction.next_at)
		var home := int(_candidates[index].source_ports[id]) if index >= 0 else -1
		var shipment := {}
		if index >= 0 and stage == "transit":
			shipment = _projects[index].shipments.back().duplicate(true)
			shipment["cost"] = int(shipment.paid_goods) + int(shipment.freight_fee)
			shipment["reserve"] = int(shipment.source_port) != home
		rows.append({"id": id, "name": Fronts.faction_name(id), "accent": Color("#9debd7") if id == 0 else Color("#a8c9ff"),
			"credits": int(faction.credits), "budget": int(faction.credits), "stage": stage,
			"stage_label": stage_label,
			"goal_system": int(_candidates[index].system) if index >= 0 else -1,
			"goal_port": int(_candidates[index].port) if index >= 0 else -1,
			"home_port": home, "source_port": int(shipment.get("source_port", home)),
			"reserve_trips": reserve_trips, "reserve_spent": reserve_spent,
			"scout_progress": int(_projects[index].scout_progress) if index >= 0 else 0, "scout_total": SCOUT_TOTAL,
			"requirements": _candidates[index].materials.duplicate() if index >= 0 else {},
			"delivered": _delivered(_projects[index]) if index >= 0 else {}, "shipment": shipment,
			"next_at": next, "eta": maxf(0.0, next - now) if next >= 0.0 and _epoch(now) else 0.0,
			"completed_systems": completed_systems, "completed_ports": completed_ports})
	return {"active": not _factions.is_empty(), "rows": rows, "clock": _clock, "seed": _seed}

func snapshot() -> Dictionary:
	return {"version": VERSION, "seed": _seed, "created_at": _created_at, "clock": _clock,
		"configuration": _signature, "factions": _factions.duplicate(true), "projects": _projects.duplicate(true)}

func restore(raw: Variant, candidates: Array, now: float) -> bool:
	var normalized := _normalize_candidates(candidates)
	if normalized.is_empty() or not _epoch(now) or not raw is Dictionary or raw.size() != 7 \
			or not raw.has_all(["version", "seed", "created_at", "clock", "configuration", "factions", "projects"]):
		return false
	if not _integer(raw.version, 1, VERSION) or not _integer(raw.seed, 0, 2147483647) or not _epoch(raw.created_at) \
			or not _epoch(raw.clock) or raw.created_at > raw.clock or raw.clock > now \
			or not raw.factions is Array or raw.factions.size() != 2 or not raw.projects is Array:
		return false
	# Versions 1 and 2 stored exactly the original campaign's first three sites.
	# Validate their whole signature, budgets and shipment history before appending
	# any new project. A truncated current ledger must never take this path.
	var legacy_wave: bool = raw.version < VERSION and normalized.size() > FIRST_WAVE_SIZE
	var saved_count := FIRST_WAVE_SIZE if legacy_wave else normalized.size()
	if raw.projects.size() != saved_count or raw.configuration != JSON.stringify(normalized.slice(0, saved_count)):
		return false
	var spent := [0, 0]
	var claimed: Array[int] = []
	var opening := 0.0
	for index in range(saved_count):
		var project: Variant = raw.projects[index]
		if not _valid_project(project, normalized[index], float(raw.created_at), float(raw.clock), raw.version >= 2):
			return false
		if index < FIRST_WAVE_SIZE:
			opening = maxf(opening, float(project.completed_at)) if project.stage == "complete" else INF
		elif project.faction >= 0 and float(project.claimed_at) < opening + DECISION_SECONDS - TIME_TOLERANCE:
			return false
		if project.faction >= 0:
			spent[int(project.faction)] += SCOUT_COST
			for shipment: Dictionary in project.shipments:
				spent[int(project.faction)] += int(shipment.paid_goods) + int(shipment.freight_fee)
	for id in range(2):
		var state: Variant = raw.factions[id]
		if not state is Dictionary or state.size() != FACTION_FIELDS.size() or not state.has_all(FACTION_FIELDS) \
				or state.id != id or not _integer(state.credits, 0, CREDIT_CAP) \
				or not _integer(state.income_ticks, 0, floori((float(raw.clock) - float(raw.created_at)) / INCOME_SECONDS)) \
				or int(state.income_ticks) != floori((float(raw.clock) - float(raw.created_at)) / INCOME_SECONDS) \
				or not _integer(state.income, 0, mini(MAX_SPENT + CREDIT_CAP, int(state.income_ticks) * INCOME_CREDITS)) \
				or not _integer(state.spent, 0, MAX_SPENT) or int(state.spent) != int(spent[id]) \
				or int(state.credits) != INITIAL_CREDITS + int(state.income) - int(state.spent) \
				or not _integer(state.goal, -1, saved_count - 1) or not _deadline(state.next_at):
			return false
		var goal := int(state.goal)
		if goal >= 0:
			if goal in claimed or raw.projects[goal].faction != id or raw.projects[goal].stage in ["neutral", "complete"] or state.next_at < 0.0:
				return false
			claimed.append(goal)
			var project: Dictionary = raw.projects[goal]
			if project.stage == "transit" and absf(float(state.next_at) - float(project.shipments.back().due_at)) > TIME_TOLERANCE:
				return false
		elif raw.projects.any(func(p: Dictionary) -> bool: return p.faction == id and p.stage not in ["neutral", "complete"]):
			return false
	_candidates = normalized
	_signature = JSON.stringify(normalized)
	_seed = int(raw.seed)
	_created_at = float(raw.created_at)
	_clock = float(raw.clock)
	_factions.clear()
	for state: Dictionary in raw.factions:
		_factions.append({"id": int(state.id), "credits": int(state.credits), "income": int(state.income),
			"income_ticks": int(state.income_ticks), "spent": int(state.spent), "goal": int(state.goal), "next_at": float(state.next_at)})
	_projects.clear()
	for project: Dictionary in raw.projects:
		var shipments: Array[Dictionary] = []
		for shipment: Dictionary in project.shipments:
			var goods := {}
			for good: String in shipment.goods:
				goods[good] = int(shipment.goods[good])
			shipments.append({"id": str(shipment.id), "source_port": int(shipment.source_port), "goods": goods,
				"paid_goods": int(shipment.paid_goods), "freight_fee": int(shipment.freight_fee),
				"departed_at": float(shipment.departed_at), "due_at": float(shipment.due_at), "delivered_at": float(shipment.delivered_at)})
		_projects.append({"faction": int(project.faction), "stage": str(project.stage), "claimed_at": float(project.claimed_at),
			"scout_progress": int(project.scout_progress), "scouted_at": float(project.scouted_at), "completed_at": float(project.completed_at), "shipments": shipments})
	if legacy_wave:
		for index in range(saved_count, normalized.size()):
			_projects.append(_new_project())
		if _second_wave_ready():
			_wake_sponsors(now)
	return true

func _second_wave_ready() -> bool:
	if _projects.size() <= FIRST_WAVE_SIZE:
		return false
	for index in range(FIRST_WAVE_SIZE):
		if _projects[index].stage != "complete":
			return false
	return true

func _wake_sponsors(at: float) -> void:
	# Both governments may already have retired after their last construction.
	# Start the next decision after the current epoch, never backdate purchases.
	for faction: Dictionary in _factions:
		if faction.goal < 0 and faction.next_at < 0.0:
			faction.next_at = at + DECISION_SECONDS

static func _supply_routes(definition: Dictionary, faction: int) -> Dictionary:
	var home := int(definition.source_ports[faction])
	var routes := {home: 0}
	for port: int in DOMESTIC_DEPOTS[faction]:
		if port != home:
			routes[port] = 1
	var partner := int(definition.source_ports[1 - faction])
	if not routes.has(partner):
		routes[partner] = 2
	return routes

static func _quote_load(market: RefCounted, source: int, legs: int, missing: Dictionary) -> Dictionary:
	var goods := {}
	var remaining := SHIPMENT_CAPACITY
	var price := 0
	var floor_stock := RESERVE_FLOOR if legs > 0 else 0
	# _normalize_candidates sorts keys once, including when restoring a trip.
	for good: String in missing:
		var available := int(market.stock(source, good)) - floor_stock
		var units := mini(remaining, mini(int(missing[good]), available))
		if units <= 0:
			continue
		var quote := int(market.trade_value(source, good, "buy", units))
		if quote <= 0:
			continue
		goods[good] = units
		price += quote
		remaining -= units
		if remaining == 0:
			break
	var fee := FREIGHT_FEE + legs * LEG_FEE
	return {"source": source, "goods": goods, "units": SHIPMENT_CAPACITY - remaining,
		"price": price, "fee": fee, "cost": price + fee, "duration": TRANSIT_SECONDS + legs * LEG_SECONDS}

func _dispatch(market: RefCounted, index: int, faction: Dictionary, at: float) -> String:
	var definition := _candidates[index]
	var missing := _missing(index)
	var wanted := 0
	for quantity: int in missing.values():
		wanted = mini(wanted + quantity, SHIPMENT_CAPACITY)
	var routes := _supply_routes(definition, int(faction.id))
	var best := {}
	var available := false
	for port: int in routes:
		var offer := _quote_load(market, port, int(routes[port]), missing)
		if offer.units == 0:
			continue
		available = true
		# Save for a full home load rather than paying a second haulier for
		# fragments while the normal depot still has the entire shipment.
		var home_full: bool = routes[port] == 0 and offer.units == wanted
		if offer.cost > faction.credits or int(faction.spent) > MAX_SPENT - int(offer.cost):
			if home_full:
				return "credits"
			continue
		# Prefer a larger affordable load. Keep the primary supplier on ties,
		# otherwise take the cheaper all-in reserve quote.
		if best.is_empty() or offer.units > best.units \
				or (offer.units == best.units and routes[best.source] > 0 and offer.cost < best.cost):
			best = offer
		if home_full:
			break
	if best.is_empty():
		return "credits" if available else "materials"
	var source := int(best.source)
	var goods: Dictionary = best.goods
	var removed: Array[String] = []
	for good: String in goods:
		if not market.change_stock(source, good, -int(goods[good])):
			for rollback: String in removed:
				market.change_stock(source, rollback, int(goods[rollback]))
			return "materials"
		removed.append(good)
	_spend(faction, int(best.cost))
	var project := _projects[index]
	var sequence: int = project.shipments.size()
	project.shipments.append({"id": "strategy-%d-%d-%d" % [definition.system, int(faction.id), sequence],
		"source_port": source, "goods": goods, "paid_goods": best.price, "freight_fee": best.fee,
		"departed_at": at, "due_at": at + float(best.duration), "delivered_at": -1.0})
	project.stage = "transit"
	faction.next_at = at + float(best.duration)
	return ""

func _choose(faction: int, market: RefCounted) -> int:
	var best := -1
	var best_score := 9223372036854775807
	var rank := 9223372036854775807
	var eligible := _candidates.size() if _second_wave_ready() else mini(FIRST_WAVE_SIZE, _candidates.size())
	for index in range(eligible):
		if _projects[index].stage != "neutral":
			continue
		var definition := _candidates[index]
		var units := 0
		var missing := 0
		var depot := int(definition.source_ports[faction])
		for good: String in definition.materials:
			var amount := int(definition.materials[good])
			units += amount
			missing += maxi(0, amount - int(market.stock(depot, good)))
		var source := Catalog.system_of_site(depot)
		# Prefer reachable nearby construction over an arbitrary seed ordering.
		# The League tolerates more material use; the Commonwealth conserves it.
		var score := roundi(Catalog.jump_distance(source, int(definition.system)) * 1000.0) + units * (40 if faction == 0 else 20)
		score += missing * (300 if faction == 0 else 150)
		var value := posmod(_seed * 1103515245 + int(_candidates[index].system) * 12345 + faction * 2654435761, 2147483647)
		if score < best_score or (score == best_score and value < rank):
			best_score = score
			rank = value
			best = index
	return best

func _income(now: float) -> void:
	var ticks := floori((now - _created_at) / INCOME_SECONDS)
	for faction: Dictionary in _factions:
		var count := maxi(0, ticks - int(faction.income_ticks))
		var accepted := mini(CREDIT_CAP - int(faction.credits), count * INCOME_CREDITS)
		faction.credits += accepted
		faction.income += accepted
		faction.income_ticks = ticks

func _next_income_at(faction: Dictionary) -> float:
	return _created_at + float(int(faction.income_ticks) + 1) * INCOME_SECONDS

static func _spend(faction: Dictionary, cost: int) -> bool:
	if cost <= 0 or cost > faction.credits or int(faction.spent) > MAX_SPENT - cost:
		return false
	faction.credits -= cost
	faction.spent += cost
	return true

func _next_slot() -> int:
	var index := -1
	var due := INF
	for id in range(_factions.size()):
		var value := float(_factions[id].next_at)
		if value >= 0.0 and value < due:
			due = value
			index = id
	return index

func _candidate_index(system: int) -> int:
	for index in range(_candidates.size()):
		if int(_candidates[index].system) == system:
			return index
	return -1

func _missing(index: int) -> Dictionary:
	var delivered := _delivered(_projects[index])
	var missing := {}
	for good: String in _candidates[index].materials:
		var count := int(_candidates[index].materials[good]) - int(delivered.get(good, 0))
		if count > 0:
			missing[good] = count
	return missing

static func _delivered(project: Dictionary) -> Dictionary:
	var goods := {}
	for shipment: Dictionary in project.shipments:
		if shipment.delivered_at < 0.0:
			continue
		for good: String in shipment.goods:
			goods[good] = int(goods.get(good, 0)) + int(shipment.goods[good])
	return goods

func _event(kind: String, index: int, faction: int, at: float, extra := {}) -> Dictionary:
	var result := {"kind": kind, "faction": faction, "system": int(_candidates[index].system), "port": int(_candidates[index].port), "at": at}
	result.merge(extra)
	return result

static func _shipment_event(shipment: Dictionary) -> Dictionary:
	return {"shipment_id": shipment.id, "source_port": shipment.source_port, "goods": shipment.goods.duplicate(),
		"cost": int(shipment.paid_goods) + int(shipment.freight_fee), "freight_fee": shipment.freight_fee, "arrival_at": shipment.due_at}

static func _new_project() -> Dictionary:
	return {"faction": -1, "stage": "neutral", "claimed_at": -1.0, "scout_progress": 0,
		"scouted_at": -1.0, "completed_at": -1.0, "shipments": []}

static func _normalize_candidates(raw: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if raw.is_empty() or raw.size() > MAX_CANDIDATES:
		return result
	var systems: Array[int] = []
	var ports: Array[int] = []
	for value: Variant in raw:
		if not value is Dictionary or not value.has_all(["system", "port", "source_ports", "materials"]) \
				or not _integer(value.system, Catalog.AUTHORED_SYSTEM_COUNT, Catalog.SYSTEM_ID_LIMIT - 1) \
				or value.system in [Catalog.HEATHER_SYSTEM, Catalog.LIMIT_SYSTEM, Catalog.LUNAR_OUTPOST_SYSTEM] \
				or not Catalog.is_generated_system(int(value.system)) or value.system in systems \
				or not _integer(value.port, 0, 2147483647) or value.port in ports or not Catalog.is_port(int(value.port)) \
				or Catalog.system_of_site(int(value.port)) != int(value.system) \
				or not value.source_ports is Array or value.source_ports.size() != 2 or not value.materials is Dictionary \
				or value.materials.is_empty() or value.materials.size() > 4:
			return []
		for port: Variant in value.source_ports:
			if not _integer(port, 0, Catalog.SITE_ID_LIMIT - 1) or not Catalog.is_port(int(port)) or port == value.port:
				return []
		for port: int in Catalog.ports_for(int(value.system)):
			if port != int(value.port):
				return []
		var materials := {}
		var keys: Array = value.materials.keys()
		keys.sort()
		var total := 0
		for key: Variant in keys:
			if not key is String or key not in MATERIALS or not _integer(value.materials[key], 1, 16):
				return []
			materials[key] = int(value.materials[key])
			total += int(value.materials[key])
		if total > MAX_PROJECT_UNITS:
			return []
		systems.append(int(value.system))
		ports.append(int(value.port))
		result.append({"system": int(value.system), "port": int(value.port), "source_ports": value.source_ports.duplicate(), "materials": materials})
	return result

static func _valid_project(raw: Variant, definition: Dictionary, created: float, clock: float, allow_reserve: bool) -> bool:
	if not raw is Dictionary or raw.size() != PROJECT_FIELDS.size() or not raw.has_all(PROJECT_FIELDS) \
			or not raw.stage is String or raw.stage not in STAGES or not _integer(raw.faction, -1, 1) \
			or not _integer(raw.scout_progress, 0, SCOUT_TOTAL) or not raw.shipments is Array or raw.shipments.size() > MAX_PROJECT_UNITS:
		return false
	if raw.stage == "neutral":
		return raw.faction == -1 and raw.claimed_at == -1.0 and raw.scout_progress == 0 \
			and raw.scouted_at == -1.0 and raw.completed_at == -1.0 and raw.shipments.is_empty()
	if raw.faction < 0 or not _number(raw.claimed_at, created, clock):
		return false
	if raw.stage == "scouting":
		return raw.scout_progress < SCOUT_TOTAL and raw.scouted_at == -1.0 and raw.completed_at == -1.0 and raw.shipments.is_empty()
	if raw.scout_progress != SCOUT_TOTAL or not _number(raw.scouted_at, float(raw.claimed_at) + SCOUT_TOTAL * SCOUT_SECONDS, clock):
		return false
	var totals := {}
	var active := 0
	var previous := float(raw.scouted_at)
	var routes := _supply_routes(definition, int(raw.faction))
	for sequence in range(raw.shipments.size()):
		var shipment: Variant = raw.shipments[sequence]
		if not shipment is Dictionary or shipment.size() != SHIPMENT_FIELDS.size() or not shipment.has_all(SHIPMENT_FIELDS) \
				or shipment.id != "strategy-%d-%d-%d" % [int(definition.system), int(raw.faction), sequence] \
				or not _integer(shipment.source_port, 0, Catalog.SITE_ID_LIMIT - 1) or not routes.has(int(shipment.source_port)) \
				or not shipment.goods is Dictionary or shipment.goods.is_empty() or not _integer(shipment.paid_goods, 1, MAX_SPENT) \
				or not _number(shipment.departed_at, previous, clock) \
				or not _number(shipment.due_at, 0.0, MAX_EPOCH + MAX_FUTURE):
			return false
		var legs := int(routes[int(shipment.source_port)])
		if (legs > 0 and not allow_reserve) or shipment.freight_fee != FREIGHT_FEE + legs * LEG_FEE \
				or absf(float(shipment.due_at) - float(shipment.departed_at) - TRANSIT_SECONDS - legs * LEG_SECONDS) > TIME_TOLERANCE:
			return false
		var count := 0
		for good: Variant in shipment.goods:
			if not good is String or not definition.materials.has(good) or not _integer(shipment.goods[good], 1, SHIPMENT_CAPACITY):
				return false
			count += int(shipment.goods[good])
			totals[good] = int(totals.get(good, 0)) + int(shipment.goods[good])
			if totals[good] > int(definition.materials[good]):
				return false
		if count > SHIPMENT_CAPACITY:
			return false
		if shipment.delivered_at == -1.0:
			active += 1
			if sequence != raw.shipments.size() - 1:
				return false
		else:
			if not _number(shipment.delivered_at, float(shipment.due_at), clock):
				return false
			previous = float(shipment.delivered_at)
	if raw.stage == "transit":
		return active == 1 and raw.completed_at == -1.0
	if active != 0:
		return false
	if raw.stage == "complete":
		return totals == definition.materials and _number(raw.completed_at, previous, clock)
	return raw.completed_at == -1.0

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == int(value) and value >= low and value <= high

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high

static func _epoch(value: Variant) -> bool:
	return _number(value, 0.0, MAX_EPOCH)

static func _deadline(value: Variant) -> bool:
	return value == -1.0 or _number(value, 0.0, MAX_EPOCH + MAX_FUTURE)
