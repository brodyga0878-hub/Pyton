extends RefCounted
## The sponsor opens the surveyed system to construction and funds the finished station.

const Catalog := preload("res://scripts/sector_catalog.gd")
const MiningRig := preload("res://scripts/mining_rig.gd")
const Factions := preload("res://scripts/faction_fronts.gd")

const SPONSOR_PORT := 1
const SPONSOR := 0
const SYSTEM := Catalog.LUNAR_OUTPOST_SYSTEM
const STATION := Catalog.LUNAR_OUTPOST_PORT
const REWARD := 950
const RANGE := 90.0
const SPEED := 34.0
const BUILD_OFFSET := 90.0
const BATCHES := [{"ore": 4, "circuits": 2}, {"ice": 6, "crystal": 2}]

var _lots := -1
var _commissioned_at := -1.0


func commissioned() -> bool:
	return _lots == BATCHES.size()


func commissioned_at() -> float:
	return _commissioned_at


func status(sim: RefCounted) -> Dictionary:
	var accepted := _lots >= 0
	var active := commissioned()
	var unlocked: bool = accepted or sim.lunar_survey_complete()
	var local: bool = sim.system_id == SYSTEM
	var in_flight: bool = sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0
	var sponsor: bool = sim.docked == SPONSOR_PORT and sim.station_services_available()
	var building := accepted and not active
	var point: Vector3 = sim.target_gate(STATION) + Vector3.BACK * BUILD_OFFSET if building and local else Vector3.ZERO
	var distance: float = sim.position.distance_to(point) if building and local else -1.0
	var ready: bool = building and local and in_flight and distance <= RANGE and sim.speed_relative_to(STATION) <= SPEED
	var needs: Dictionary = BATCHES[_lots].duplicate() if building else {}
	var missing := {}
	for good: String in needs:
		var short := int(needs[good]) - int(sim.mining.cargo_amount(good))
		if short > 0:
			missing[good] = short
	var can_open: bool = _lots != BATCHES.size() - 1 or (sim.credits <= 1000000000 - REWARD
		and sim.factions.can_commission(SYSTEM, SPONSOR, sim.orbit_time)
		and sim.freight.can_activate_frontier(SYSTEM, sim.orbit_time))
	var can_deliver: bool = ready and missing.is_empty() and sim.mining.phase == MiningRig.STOWED and can_open
	var reason := ""
	var phase := "build"
	if active:
		phase = "active"
		reason = "Станция принимает корабли. На борту доступны рынок и портовые службы."
	elif not accepted:
		phase = "offer" if unlocked else "locked"
		reason = "Возьмите заказ на строительство в «Тихом порту»." if unlocked else "Сдайте лунную разведку в «Тихом порту»."
	elif not local:
		reason = "Доставьте материалы в систему «%s»." % Catalog.system(SYSTEM).name
	elif not in_flight:
		reason = "Выйдите в открытый космос к движущейся точке разгрузки."
	elif not ready:
		reason = "Подойдите на 90 м к точке разгрузки и снизьте относительную скорость до 34 м/с."
	elif not missing.is_empty():
		reason = "Пополните недостающие материалы. Лёд можно добыть на местной луне."
	elif sim.mining.phase != MiningRig.STOWED:
		reason = "Верните буровой модуль на борт."
	elif not can_open:
		reason = "Для ввода станции освободите место на счёте для выплаты."
	else:
		reason = "Материалы готовы к передаче."
	var owner: int = sim.factions.owner(SYSTEM) if active else SPONSOR
	return {
		"phase": phase, "system": SYSTEM, "site": STATION, "station": str(Catalog.site(STATION).name),
		"system_name": str(Catalog.system(SYSTEM).name), "owner_name": Factions.faction_name(owner),
		"lot": maxi(0, _lots), "total": BATCHES.size(), "reward": REWARD,
		"needs": needs, "missing": missing, "batches": BATCHES.duplicate(true), "reason": reason,
		"point": point, "has_point": building and local, "distance": distance, "ready": ready,
		"can_accept": not accepted and unlocked and sponsor and sim.system_known(SYSTEM),
		"can_follow": building and (not local or in_flight),
		"can_deliver": can_deliver, "can_sponsor": building and not sponsor,
		"can_dock": active and sim.docked != STATION,
	}


func accept(sim: RefCounted) -> bool:
	if not status(sim).can_accept:
		return false
	_lots = 0
	return true


func deliver(sim: RefCounted) -> bool:
	var state := status(sim)
	if not state.can_deliver:
		return false
	var final_lot := _lots == BATCHES.size() - 1
	# Available cargo was validated for the entire lot before any changes.
	for good: String in state.needs:
		sim.mining.remove_cargo(good, int(state.needs[good]))
	_lots += 1
	if final_lot:
		sim.factions.commission(SYSTEM, SPONSOR, sim.orbit_time)
		sim.freight.activate_frontier(SYSTEM, sim.orbit_time)
		_commissioned_at = sim.orbit_time
		sim.credits += REWARD
	return true


func snapshot() -> Dictionary:
	if _lots < 0:
		return {}
	return {"lots": _lots, "commissioned_at": _commissioned_at}


func calendar_matches(front: Dictionary) -> bool:
	if not commissioned() or float(front.next_at) <= _commissioned_at:
		return false
	if int(front.campaign) == 0:
		return int(front.owner) == SPONSOR and is_equal_approx(float(front.next_at), _commissioned_at + Factions.FOUNDING_GRACE)
	return true


func restore(raw: Variant, epoch: float) -> bool:
	if not raw is Dictionary or raw.size() != 2 or not raw.has_all(["lots", "commissioned_at"]):
		return false
	var lots: Variant = raw.lots
	var activation: Variant = raw.commissioned_at
	if not (lots is int or lots is float) or not is_finite(lots) or floorf(lots) != lots or lots < 0 or lots > BATCHES.size():
		return false
	if not (activation is int or activation is float) or not is_finite(activation):
		return false
	if (lots == BATCHES.size() and (activation < 0.0 or activation > epoch)) or (lots < BATCHES.size() and activation != -1.0):
		return false
	_lots = int(lots)
	_commissioned_at = float(activation)
	return true
