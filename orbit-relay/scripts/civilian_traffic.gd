extends RefCounted
## A scheduled local transport, escort and raider. Orbits and NPC decisions use
## absolute game time, so the same encounter also unfolds in an unvisited system.

const Catalog = preload("res://scripts/sector_catalog.gd")
const Traffic = preload("res://scripts/sector_traffic.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Ground := preload("res://scripts/ground_port.gd")

const Convoy := preload("res://scripts/npc_convoy.gd")
const Npc := preload("res://scripts/npc_loadout.gd")
const PERIOD := 132.0
const SECTOR_OFFSET := 8.0
const APPROACH := 26.0
const RAID := 40.0
const INTERCEPT := 50.0
const RETREAT := 60.0
const DEPARTURE := 77.0
const BEAM_RANGE := 300.0
const THREAT_RANGE := 224.0
const AIM_COSINE := cos(deg_to_rad(24.0))
const FIRST_ATTACK_DELAY := 3.0
const PIRATE_WARNING := 8.0
const PORT_CLEARANCE := 100.0
const AMBUSH_DISTANCE := 170.0
const AMBUSH_RADIUS := 42.0
const ATTACK_DELAY := 2.8
const MISSILE_DEFENCE_RANGE := 145.0
const REACQUIRE_DELAY := 0.9
const BEAM_DURATION := 0.18
const RAIDER_HULL := 100.0
const SHOT_DAMAGE := 24.0
const SUPPORT_DELAY := 1.0
const SUPPORT_CADENCE := 4.0
const SUPPORT_DAMAGE := 12.0
const SUPPORT_REACQUIRE := 2.4
const CLASSIC := "classic"
const FLANKER := "flanker"
const SCREENED := "screened"
const VARIED_SYSTEMS := [Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM]
const LOADOUTS := {
	CLASSIC: {"id": CLASSIC, "name": "Рейдер «Галс»", "weapon": "Импульсный излучатель", "cadence": ATTACK_DELAY,
		"damage": 6.0, "threat_range": THREAT_RANGE, "reaction_range": MISSILE_DEFENCE_RANGE,
		"reacquire": REACQUIRE_DELAY, "shield": 0.0, "hardened": false, "transport_damage": 7.0},
	FLANKER: {"id": FLANKER, "name": "Фланговый рейдер «Искра»", "weapon": "Скоростной излучатель", "cadence": 1.8,
		"damage": 4.0, "threat_range": 250.0, "reaction_range": 190.0,
		"reacquire": 0.6, "support_reacquire": 0.6, "shield": 0.0, "hardened": false, "transport_damage": 5.0},
	SCREENED: {"id": SCREENED, "name": "Защищённый рейдер «Кольчуга»", "weapon": "Тяжёлый излучатель и щит", "cadence": 3.4,
		"damage": 8.0, "threat_range": 180.0, "reaction_range": 100.0,
		"reacquire": 1.2, "shield": 24.0, "hardened": true, "transport_damage": 9.0},
}

const TRANSPORT := [
	[0.0, Vector3(86, 96, -55)],
	[APPROACH, Vector3(-480, 130, -455)],
	[RAID, Vector3(-185, 136, -550)],
	[RETREAT, Vector3(-560, 180, -670)],
	[DEPARTURE, Vector3(60, 150, -490)],
	[108.0, Vector3(660, 188, -577)],
	[PERIOD, Vector3(86, 96, -55)],
]
const ESCORT := [
	[0.0, Vector3(145, 107, 77)],
	[APPROACH, Vector3(-585, 155, -480)],
	[RAID, Vector3(-280, 170, -534)],
	[INTERCEPT, Vector3(-383, 190, -708)],
	[RETREAT, Vector3(-488, 196, -743)],
	[DEPARTURE, Vector3(28, 171, -547)],
	[108.0, Vector3(702, 211, -597)],
	[PERIOD, Vector3(145, 107, 77)],
]
const RAIDER := [
	[APPROACH, Vector3(235, 291, -1230)],
	[RAID, Vector3(-76, 159, -687)],
	[RETREAT, Vector3(-502, 183, -823)],
	[DEPARTURE, Vector3(264, 260, -1190)],
]
const NPC_BEAMS := [
	[42.0, "raider", "trader", 7.0],
	[46.0, "raider", "trader", 7.0],
	[50.0, "patrol", "raider", 10.0],
	[54.0, "patrol", "raider", 10.0],
	[58.0, "patrol", "raider", 10.0],
]

var _raider_damage := {}
var _sorties := {}
var _plan: Convoy
const CRITICAL_HULL := Convoy.CRITICAL
var _engaged_system := -1
var _engaged_cycle := -1
var _next_attack := 0.0
var _enemy_beam := {}
var _player_beam := {}
var _beam_system := -1
var _epoch := 0.0
var _escort_support := {}
var _support_beam := {}
var _legacy_raids: Dictionary[int, int] = {}


func contacts(sim: RefCounted) -> Array[Dictionary]:
	if Havens.port_for(sim.system_id) >= 0:
		var contact := status(sim)
		var pirates: Array[Dictionary] = []
		if contact.hostile:
			pirates.append(contact)
		return pirates
	var port := _anchor(sim)
	if port < 0:
		return []
	var system: int = sim.system_id
	var epoch: float = sim.orbit_time
	var phase := _phase(system, epoch)
	var profile := _loadout(system, _cycle(system, epoch))
	var raider := _raider(sim, port, phase, epoch)
	var relief_at := _relief_phase(system, phase, epoch)
	var transport_hull := 100.0 - _scheduled_damage("trader", system, phase, epoch)
	var transport_stage := "retreat" if phase >= RAID and phase < RETREAT and not raider.is_empty() and raider.hull > 0.0 else "transit"
	var escort_stage := "intercept" if phase >= INTERCEPT and phase < RETREAT and not raider.is_empty() and raider.hull > 0.0 else "escort"
	if phase >= float(profile.get("leave", RETREAT)) and phase < DEPARTURE or not raider.is_empty() and raider.hull <= 0.0:
		transport_stage = "relief"
		escort_stage = "escort"
	elif phase >= APPROACH and phase < RAID:
		transport_stage = "approach"
	var result: Array[Dictionary] = [
		_contact(sim, port, phase, TRANSPORT, "trader", "Транспорт «Роса»", transport_stage, transport_hull, relief_at),
		_contact(sim, port, phase, ESCORT, "patrol", "Эскорт «Грань»", escort_stage, 100.0, relief_at, profile),
	]
	if not raider.is_empty() and raider.hull > 0.0:
		if raider.phase == "attack":
			var at: Vector3 = raider.position
			var threat := airborne(sim) and at.distance_to(sim.position) <= float(profile.threat_range)
			if threat or not raider.has("tactic"):
				var victim: Vector3 = sim.position if threat else result[0].position
				raider.forward = at.direction_to(victim)
				if threat and raider.has("tactic"):
					raider.tactic = "divert"
					raider.objective = "player"
		result.append(raider)
		if _support_local(system, _cycle(system, epoch)) and airborne(sim):
			result[1].phase = "cover"
			result[1].forward = Vector3(result[1].position).direction_to(raider.position)
			result[1]["target"] = raider.id
	for i in range(1, -1, -1):
		if result[i].hull <= 0.0:
			result.remove_at(i)
	return result


func status(sim: RefCounted) -> Dictionary:
	var empty := {"phase": "clear", "hostile": false, "danger": false, "id": "", "name": "",
		"position": Vector3.ZERO, "velocity": Vector3.ZERO, "hull": 0.0, "distance": -1.0, "missile_defence": false}
	var port := _anchor(sim)
	if port < 0:
		return empty
	var epoch: float = sim.orbit_time
	var phase := _phase(int(sim.system_id), epoch)
	var pirate := Havens.port_for(sim.system_id) >= 0
	var raider := _pirate(sim, port, epoch) if pirate else _raider(sim, port, phase, epoch)
	if raider.is_empty() or raider.hull <= 0.0:
		if not pirate and (phase >= RETREAT and phase < DEPARTURE or not raider.is_empty()):
			empty.phase = "relief"
		return empty
	var at: Vector3 = raider.position
	raider.distance = at.distance_to(sim.position)
	var profile := _loadout(sim.system_id, _cycle(sim.system_id, epoch))
	raider.danger = raider.phase == "attack" and raider.distance <= float(profile.threat_range) and airborne(sim)
	raider.missile_defence = raider.danger and float(profile.reaction_range) > 0.0 and not sim.combat.ordnance.threatening_missile(epoch, sim.system_id,
		raider.id, at, float(profile.reaction_range)).is_empty()
	if raider.danger:
		raider.forward = at.direction_to(sim.position)
		if raider.has("tactic"):
			raider.tactic = "divert"
			raider.objective = "player"
	return raider


func in_danger(sim: RefCounted) -> bool:
	return _attack_window(sim) and bool(status(sim).danger)


static func _attack_window(sim: RefCounted) -> bool:
	if not airborne(sim):
		return false
	var system: int = sim.system_id
	if Havens.port_for(system) >= 0:
		return true
	var phase := _phase(system, float(sim.orbit_time))
	return phase >= RAID and phase < RETREAT


func interrupt() -> void:
	_clear_engagement()


func fire_status(sim: RefCounted, range_bonus := 0.0, weapon_pose: Variant = null) -> Dictionary:
	var target := status(sim)
	var reason := "Можно стрелять"
	var origin: Vector3 = sim.position if weapon_pose == null else weapon_pose.origin
	var direction: Vector3 = sim.forward() if weapon_pose == null else -weapon_pose.basis.z
	var offset: Vector3 = target.position - origin
	var distance := float(target.distance) if weapon_pose == null else offset.length()
	var effective_range := BEAM_RANGE + (maxf(0.0, range_bonus) if is_finite(range_bonus) else 0.0)
	if not target.hostile or not airborne(sim):
		reason = "Нет цели для огня"
	elif distance > effective_range:
		reason = "Сблизьтесь до %d м" % int(effective_range)
	elif distance <= 0.01 or direction.dot(offset / distance) < AIM_COSINE:
		reason = "Наведите нос на рейдера" if weapon_pose == null else "Наведите турель на рейдера"
	elif not sim.combat_line_clear(origin, target.position):
		reason = "Цель закрыта препятствием"
	return {"ok": reason == "Можно стрелять", "reason": reason, "distance": distance,
		"id": target.id, "position": target.position}


func fire(sim: RefCounted, range_bonus := 0.0, weapon_pose: Variant = null) -> Dictionary:
	var ready := fire_status(sim, range_bonus, weapon_pose)
	if not ready.ok:
		return {"ok": false, "event": "", "message": ready.reason}
	var epoch: float = sim.orbit_time
	_sync_beams(sim.system_id, epoch)
	var muzzle: Vector3 = sim.position + sim.forward() * 2.5 if weapon_pose == null else weapon_pose.origin
	_player_beam = {"from": muzzle, "to": ready.position,
		"hostile": false, "expires": epoch + BEAM_DURATION}
	return _take_hit(sim, SHOT_DAMAGE)


func missile_hit(sim: RefCounted, id: String, amount: float) -> Dictionary:
	var contact := status(sim)
	if not airborne(sim) or not contact.hostile or id != contact.id:
		return {}
	return _take_hit(sim, amount)


func _take_hit(sim: RefCounted, amount: float, support := false) -> Dictionary:
	var epoch: float = sim.orbit_time
	var system: int = sim.system_id
	var cycle := _cycle(system, epoch)
	var phase := _phase(system, epoch)
	var damage := _damage_record(system, cycle)
	var profile := _loadout(system, cycle)
	var maximum := RAIDER_HULL + float(profile.shield)
	var previous := float(damage.get("damage", 0.0))
	var scheduled := _scheduled_damage("raider", system, phase, epoch)
	var absorbed := minf(amount, maxf(0.0, float(profile.shield) - previous - scheduled))
	var total := minf(maximum, previous + amount)
	var remaining := minf(RAIDER_HULL, maxf(0.0, maximum - total - scheduled))
	if _sorties.has(system) and _sorties[system].cycle != cycle:
		_sorties.erase(system)
	var autonomous := _autonomous(system, cycle)
	_raider_damage[system] = {"cycle": cycle, "damage": total, "defeated": epoch if remaining <= 0.0 else -1.0}
	if autonomous:
		# Cap the intervention phase at the first retreat. Pursuit fire
		# after that point cannot change which earlier volleys landed.
		_raider_damage[system]["impact"] = minf(phase, profile.leave)
	if remaining > 0.0:
		if _historical_lane(system) and remaining <= CRITICAL_HULL and phase < float(profile.leave):
			var order := _sortie(system, cycle)
			if order.withdraw < 0.0:
				order.withdraw = phase
				_sorties[system] = order
				_clear_engagement()
				return {"ok": true, "event": "ambient_fire", "message": "%s отступает. Корпус %.0f%%." % [profile.name, remaining]}
		if absorbed > 0.0:
			return {"ok": true, "event": "ambient_fire", "message": "Щит рейдера поглотил %.0f ед. Корпус %.0f%%." % [absorbed, remaining]}
		return {"ok": true, "event": "ambient_fire", "message": "Попадание. Корпус рейдера %.0f%%." % remaining}
	_clear_engagement()
	sim.roster.defeated(system, cycle, support)
	var message := "Пират обезврежен. Путь свободен." if Havens.port_for(system) >= 0 else "Рейдер обезврежен. Транспорт продолжает рейс."
	if autonomous and _encounter(system, cycle).reason == "lost" and phase >= _encounter(system, cycle).leave:
		message = "Рейдер обезврежен. Транспорт погиб."
	return {"ok": true, "event": "ambient_victory", "message": message,
		"system": system, "cycle": cycle}


func step(sim: RefCounted, delta: float) -> Dictionary:
	if delta <= 0.0 or not is_finite(delta):
		return {}
	var epoch: float = sim.orbit_time
	var system: int = sim.system_id
	_sync_beams(system, epoch)
	if not _attack_window(sim):
		_clear_engagement()
		return {}
	var target := status(sim)
	if not target.danger or not sim.combat_line_clear(target.position, sim.position):
		_clear_engagement()
		return {}
	var pirate := bool(target.get("pirate", false))
	var cycle := _cycle(system, epoch)
	var profile := _loadout(system, cycle)
	if _engaged_system != system or _engaged_cycle != cycle:
		_escort_support.clear()
		_engaged_system = system
		_engaged_cycle = cycle
		_next_attack = epoch + (PIRATE_WARNING if pirate else FIRST_ATTACK_DELAY)
		if sim.roster.wary(system, cycle):
			# A raider which recently escaped this commander waits for a
			# confirmed firing solution instead of risking the first volley.
			_next_attack += 0.6
		if pirate:
			return {"event": "ambient_engaged", "message": "Пират на связи. До обстрела %d с. Ответьте или уходите." % int(PIRATE_WARNING)}
		return {"event": "ambient_engaged", "message": "Рейдер взял ваш корабль на прицел."}
	var support := _step_support(sim, target, epoch, cycle)
	if not support.is_empty():
		return support
	if target.missile_defence:
		_next_attack = maxf(_next_attack, epoch + float(profile.reacquire))
		return {}
	if epoch < _next_attack:
		return {}
	_next_attack = epoch + float(profile.cadence)
	_enemy_beam = {"from": target.position, "to": sim.position,
		"hostile": true, "expires": epoch + BEAM_DURATION}
	# Home's familiar encounter stays unchanged. Other escorts respond only
	# after this raider has actually fired at the player, never on proximity alone.
	if not pirate and system != Catalog.HOME_SYSTEM and _escort_support.is_empty():
		var delay := SUPPORT_DELAY * (0.5 if sim.roster.friendly(system, cycle) else 1.0)
		_escort_support = {"system": system, "cycle": cycle, "ready_at": epoch + delay}
	var result := {"event": "ambient_enemy_hit", "message": "Рейдер обстрелял ваш корабль.",
		"damage": float(profile.damage), "source": target.position}
	if profile.id != CLASSIC:
		result["hardened"] = bool(profile.hardened)
		result["message"] = "Фланговый рейдер открыл скоростной огонь." if profile.id == FLANKER else "Защищённый рейдер атаковал тяжёлым излучателем."
	if target.has("outfit"):
		# One firing cycle can only be spent on one target. Remember even
		# shots fired without a missile, across reloads and disengagement.
		if _autonomous(system, cycle):
			var order := _sortie(system, cycle)
			if _raider_damage.has(system) and _raider_damage[system].cycle != cycle:
				_raider_damage.erase(system)
			if not order.has("divert"):
				order["divert"] = []
			order.divert.append(_phase(system, epoch))
			_sorties[system] = order
			_plan = null
		# A beam can still hit after all missile rails have been emptied.
		result["missile_type"] = int(target.outfit.missile_type) if int(target.outfit.missiles) > 0 else 0
		result["cycle"] = cycle
		result["hardened"] = result.missile_type >= 3
		result.message = "%s открыл огонь · %s." % [target.name, target.weapon]
	return result


func cover(sim: RefCounted, cycle: int) -> void:
	# Player spent a favour. Lock immediately, without waiting to be shot.
	if _engaged_system != sim.system_id or _engaged_cycle != cycle:
		_engaged_system = sim.system_id
		_engaged_cycle = cycle
		_next_attack = sim.orbit_time + FIRST_ATTACK_DELAY
	_escort_support = {"system":sim.system_id, "cycle":cycle, "ready_at":sim.orbit_time}


func _step_support(sim: RefCounted, target: Dictionary, epoch: float, cycle: int) -> Dictionary:
	if not _support_local(sim.system_id, cycle) or epoch < float(_escort_support.ready_at):
		return {}
	var escort := _by_role(contacts(sim), "patrol")
	if escort.is_empty() or escort.hull <= 0.0 or not target.hostile \
			or Vector3(escort.position).distance_to(target.position) > BEAM_RANGE \
			or not sim.combat_line_clear(escort.position, target.position):
		return {}
	var source: Vector3 = escort.position
	var destination: Vector3 = target.position
	var firepower := float(SUPPORT_DAMAGE)
	if escort.has("outfit"):
		firepower *= clampf(escort.outfit.mobility, 0.8, 1.15)
	var hit := _take_hit(sim, firepower, true)
	var defeated: bool = hit.get("event", "") == "ambient_victory"
	if not defeated and _support_local(sim.system_id, cycle):
		_escort_support["ready_at"] = epoch + SUPPORT_CADENCE
		var profile := _loadout(sim.system_id, cycle)
		_next_attack = maxf(_next_attack, epoch + float(profile.get("support_reacquire", SUPPORT_REACQUIRE)))
	_support_beam = {"from": source, "to": destination, "hostile": false, "expires": epoch + BEAM_DURATION}
	return {"event": "ambient_support_victory" if defeated else "ambient_support_hit",
		"message": "Эскорт отбил атаку. Транспорт продолжает рейс." if defeated else "Эскорт прикрыл ваш корабль и подавил огонь рейдера.",
		"target": target.id, "source": source, "support_damage": firepower}


func _support_local(system: int, cycle: int) -> bool:
	return not _escort_support.is_empty() and int(_escort_support.system) == system and int(_escort_support.cycle) == cycle


func beams(sim: RefCounted = null) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var epoch := _epoch if sim == null else float(sim.orbit_time)
	if sim == null or sim.system_id == _beam_system:
		for effect: Dictionary in [_enemy_beam, _player_beam, _support_beam]:
			if float(effect.get("expires", 0.0)) > epoch:
				result.append({"from": effect.from, "to": effect.to, "hostile": effect.hostile})
	if sim == null or Havens.port_for(sim.system_id) >= 0:
		return result
	var system: int = sim.system_id
	var phase := _phase(system, epoch)
	var cycle := _cycle(system, epoch)
	if _autonomous(system, cycle):
		if phase >= RAID and phase <= RETREAT + BEAM_DURATION:
			var end := _stop(system, cycle)
			for volley: Dictionary in _encounter(system, cycle).volleys:
				if volley.time > phase or volley.time > end:
					break
				if phase < volley.time + BEAM_DURATION:
					var nearby := contacts(sim)
					var source := _by_role(nearby, volley.from)
					var target := _by_role(nearby, volley.to)
					if not source.is_empty() and not target.is_empty() and sim.combat_line_clear(source.position, target.position):
						result.append({"from":source.position, "to":target.position, "hostile":volley.from == "raider"})
		return result
	for shot: Array in NPC_BEAMS:
		if phase >= shot[0] and phase < float(shot[0]) + BEAM_DURATION:
			if _volley_damage(shot, _loadout(system, _cycle(system, epoch))) <= 0.0:
				continue
			var nearby := contacts(sim)
			var source := _by_role(nearby, str(shot[1]))
			var target := _by_role(nearby, str(shot[2]))
			if not source.is_empty() and not target.is_empty() and sim.combat_line_clear(source.position, target.position):
				result.append({"from": source.position, "to": target.position, "hostile": shot[1] == "raider"})
			break
	return result


func _sortie(system: int, cycle: int) -> Dictionary:
	var order: Dictionary = _sorties.get(system, {})
	return order if order.get("cycle", -1) == cycle else {"cycle": cycle, "spent": 0, "withdraw": -1.0}


func launch(sim: RefCounted, result: Dictionary) -> bool:
	var system := int(sim.system_id)
	var epoch := float(sim.orbit_time)
	var cycle := _cycle(system, epoch)
	if result.missile_type == 0 or result.cycle != cycle or not _historical_lane(system):
		return false
	var order := _sortie(system, cycle)
	var fit := Npc.plan(system, cycle, "raider")
	if order.spent >= fit.missiles or order.withdraw >= 0.0 or result.missile_type != fit.missile_type:
		return false
	var aim := Npc.intercept(result.source, sim.position, sim.velocity, sim.combat.PROJECTILE_SPEED, sim.combat.PROJECTILE_LIFETIME)
	if not aim.is_finite() or not sim.combat_line_clear(result.source, aim):
		return false
	if not sim.combat.incoming_shot(result.source, aim, system, epoch, result.missile_type >= 3):
		return false
	order.spent += 1
	_sorties[system] = order
	return true


func snapshot() -> Dictionary:
	var damage := {}
	for system: int in _raider_damage:
		damage[str(system)] = _raider_damage[system].duplicate()
	var saved := {"raider_damage": damage, "engaged_system": _engaged_system,
		"engaged_cycle": _engaged_cycle, "next_attack": _next_attack}
	if not _escort_support.is_empty():
		saved["escort_support"] = _escort_support.duplicate()
	if not _sorties.is_empty():
		var orders := {}
		for system: int in _sorties:
			orders[str(system)] = _sorties[system].duplicate(true)
		saved["sorties"] = orders
	if not _legacy_raids.is_empty():
		var legacy := {}
		for system: int in _legacy_raids:
			legacy[str(system)] = _legacy_raids[system]
		saved["legacy_raids"] = legacy
	return saved


func restore(raw: Variant, epoch: float, allow_support := true, allow_loadouts := true) -> bool:
	var has_orders: bool = raw is Dictionary and raw.has("sorties")
	var has_support: bool = raw is Dictionary and raw.has("escort_support")
	var has_legacy: bool = raw is Dictionary and raw.has("legacy_raids")
	if not raw is Dictionary or raw.size() != 4 + int(has_support) + int(has_legacy) + int(has_orders) or not raw.get("raider_damage") is Dictionary:
		return false
	var engaged := _integer(raw.get("engaged_system"), -2)
	var cycle := _integer(raw.get("engaged_cycle"), -2)
	var next: Variant = raw.get("next_attack")
	var pirate := Havens.port_for(engaged) >= 0
	if not _number(next) or not is_finite(epoch) or epoch < 0.0 or engaged < -1 \
			or (engaged >= Catalog.AUTHORED_SYSTEM_COUNT and not pirate and not _historical_lane(engaged)):
		return false
	var legacy_raids: Dictionary[int, int] = {}
	if has_legacy:
		if not allow_loadouts or not raw.legacy_raids is Dictionary or raw.legacy_raids.size() > VARIED_SYSTEMS.size():
			return false
		for key: Variant in raw.legacy_raids:
			if not key is String or not key.is_valid_int() or key != str(int(key)) or int(key) not in VARIED_SYSTEMS:
				return false
			var legacy_cycle := _integer(raw.legacy_raids[key], -1)
			if legacy_cycle < 1 or legacy_cycle > _cycle(int(key), epoch):
				return false
			legacy_raids[int(key)] = legacy_cycle
	elif not allow_loadouts:
		# Keep old completed records as well as an underway raid, including
		# unvisited systems. Only a not-yet-started cycle gains new equipment.
		for system: int in VARIED_SYSTEMS:
			var current := _cycle(system, epoch)
			var phase := _phase(system, epoch)
			var last_classic := current if phase >= APPROACH else current - 1
			if last_classic >= 1:
				legacy_raids[system] = last_classic
	var maximum_delay := PIRATE_WARNING if pirate else FIRST_ATTACK_DELAY + 0.6
	if engaged >= 0:
		maximum_delay = maxf(maximum_delay, float(_profile_for(engaged, cycle, legacy_raids).cadence))
	if engaged < 0:
		if cycle != -1 or next != 0.0:
			return false
	elif cycle < 0 or cycle > _cycle(engaged, epoch) or next <= 0.0 or next > epoch + maximum_delay + 0.000001:
		return false
	var support := {}
	if has_support:
		var encoded: Variant = raw.escort_support
		if pirate or not allow_support or not encoded is Dictionary or encoded.size() != 3 \
				or _integer(encoded.get("system"), -1) != engaged or engaged <= Catalog.HOME_SYSTEM \
				or _integer(encoded.get("cycle"), -1) != cycle or not _number(encoded.get("ready_at")) \
				or encoded.ready_at <= 0.0 or encoded.ready_at > epoch + SUPPORT_CADENCE + 0.000001:
			return false
		support = {"system": engaged, "cycle": cycle, "ready_at": float(encoded.ready_at)}
	var damage := {}
	for key: Variant in raw.raider_damage:
		if not key is String or not key.is_valid_int():
			return false
		var system := int(key)
		var haven := Havens.port_for(system) >= 0
		if key != str(system) or system < 0 or (system >= Catalog.AUTHORED_SYSTEM_COUNT and not haven and not _historical_lane(system)):
			return false
		var record: Variant = raw.raider_damage[key]
		if not record is Dictionary or record.size() != 3 + int(record.has("impact")):
			return false
		if record.has("impact") and (not allow_loadouts or not _historical_lane(system) or not _number(record.impact)):
			return false
		var raid := _integer(record.get("cycle"), -1)
		var amount: Variant = record.get("damage")
		var defeated: Variant = record.get("defeated")
		if raid < 0 or raid > _cycle(system, epoch) or not _number(amount) or not _number(defeated):
			return false
		if _historical_lane(system) and (raid * PERIOD + APPROACH > epoch or Catalog.ports_for(system).is_empty()):
			return false
		var profile := _profile_for(system, raid, legacy_raids)
		var health := RAIDER_HULL + float(profile.shield)
		if amount <= 0.0 or amount > health or defeated < -1.0 or defeated > epoch + 0.000001:
			return false
		if haven:
			# No scripted convoy volleys or escorts in a port ambush.
			if (amount == health) != (defeated >= 0.0) or (defeated < 0.0 and defeated != -1.0):
				return false
			if defeated >= 0.0 and (_cycle(system, defeated) != raid or (engaged == system and cycle == raid)):
				return false
		elif defeated != -1.0:
			var defeated_phase := _phase(system, defeated)
			if defeated < 0.0 or _cycle(system, defeated) != raid or defeated_phase < APPROACH or defeated_phase >= DEPARTURE:
				return false
			var volley_damage := 0.0
			for shot: Array in NPC_BEAMS:
				if shot[2] == "raider" and float(shot[0]) <= defeated_phase + 0.000001:
					volley_damage += _volley_damage(shot, profile)
			if not record.has("impact") and float(amount) + volley_damage < health:
				return false
		damage[system] = {"cycle": raid, "damage": float(amount), "defeated": float(defeated)}
		if record.has("impact"):
			if record.impact < APPROACH or record.impact > RETREAT or record.impact > epoch - raid * PERIOD + 0.000001:
				return false
			damage[system]["impact"] = float(record.impact)
	var orders := {}
	if has_orders:
		if not allow_loadouts or not raw.sorties is Dictionary or raw.sorties.is_empty() or raw.sorties.size() > Catalog.DosFlight.Index.all_systems.size():
			return false
		for key: Variant in raw.sorties:
			if not key is String or not key.is_valid_int() or key != str(int(key)) or not _historical_lane(int(key)):
				return false
			var system := int(key)
			var order: Variant = raw.sorties[key]
			if not order is Dictionary or order.size() != 3 + int(order.has("divert")) or not _number(order.get("withdraw")):
				return false
			var raid := _integer(order.get("cycle"), -1)
			var spent := _integer(order.get("spent"), -1)
			var withdraw := float(order.withdraw)
			if raid < 0 or raid > _cycle(system, epoch) or spent < 0 or (spent == 0 and withdraw == -1.0 and not order.has("divert")):
				return false
			var available := epoch - raid * PERIOD
			var fit := Npc.plan(system, raid, "raider")
			if spent > fit.missiles or (spent > 0 and available < RAID + FIRST_ATTACK_DELAY):
				return false
			var validated := {"cycle":raid, "spent":spent, "withdraw":withdraw}
			if order.has("divert"):
				if not order.divert is Array or order.divert.is_empty() or order.divert.size() > 16:
					return false
				var previous := -INF
				var beam_delay := minf(FIRST_ATTACK_DELAY, Npc.combat(system, raid, LOADOUTS).cadence)
				var times := []
				for stamp: Variant in order.divert:
					if not _number(stamp) or stamp < RAID + FIRST_ATTACK_DELAY - 0.000001 or stamp > available + 0.000001 \
							or stamp >= fit.leave or stamp - previous < beam_delay - 0.000001 or (withdraw >= 0.0 and stamp > withdraw):
						return false
					previous = float(stamp)
					times.append(previous)
				if spent > times.size():
					return false
				validated["divert"] = times
			if withdraw != -1.0:
				var entry: Dictionary = damage.get(system, {})
				if withdraw < APPROACH or withdraw >= fit.leave or withdraw > available + 0.000001 or entry.get("cycle", -1) != raid:
					return false
				var damage_at_exit := float(entry.damage)
				var profile := _profile_for(system, raid, legacy_raids)
				for beam: Array in NPC_BEAMS:
					if beam[2] == "raider" and float(beam[0]) <= withdraw:
						damage_at_exit += _volley_damage(beam, profile)
				if not entry.has("impact") and RAIDER_HULL + float(profile.shield) - damage_at_exit > CRITICAL_HULL + 0.00001:
					return false
			orders[system] = validated
	# Rebuild the same tactical volleys before accepting defeat or retreat.
	# Legacy damage records above still use their original fixed shots.
	for system: int in damage.keys() + orders.keys().filter(func(region: int) -> bool: return not damage.has(region)):
		var entry: Dictionary = damage.get(system, {})
		var order: Dictionary = orders.get(system, {})
		if not entry.has("impact") and not order.has("divert"):
			continue
		var raid := int(order.get("cycle", entry.get("cycle", -1)))
		var times: Array = order.get("divert", [])
		var plan := _new_encounter(system, raid, times)
		if not times.is_empty() and float(times.back()) >= plan.leave:
			return false
		if not entry.has("impact"):
			if not entry.is_empty():
				return false
			continue
		if entry.cycle != raid or entry.impact > plan.leave + 0.000001:
			return false
		var shield: float = Npc.combat(system, entry.cycle, LOADOUTS).shield
		var exit := float(order.get("withdraw", -1.0)) if entry.cycle == raid else -1.0
		if exit >= 0.0 and (entry.impact != exit or exit >= plan.leave or RAIDER_HULL + shield - entry.damage - plan.damage_to_raider(exit) > CRITICAL_HULL + 0.00001):
			return false
		if entry.defeated >= 0.0:
			var end := float(entry.impact)
			if end > _phase(system, entry.defeated) + 0.000001:
				return false
			if entry.cycle == raid and not times.is_empty() and times.back() > end + 0.000001:
				return false
			if entry.damage + plan.damage_to_raider(end + 0.000001) < RAIDER_HULL + shield:
				return false
	_plan = null
	_sorties = orders
	_raider_damage = damage
	_engaged_system = engaged
	_engaged_cycle = cycle
	_next_attack = float(next)
	_escort_support = support
	_legacy_raids = legacy_raids
	_beam_system = -1
	_epoch = epoch
	_enemy_beam.clear()
	_player_beam.clear()
	_support_beam.clear()
	return true


func _pirate(sim: RefCounted, port: int, epoch: float) -> Dictionary:
	if not airborne(sim):
		return {}
	var center: Vector3 = sim.target_position(port)
	var distance := center.distance_to(sim.position)
	if distance <= PORT_CLEARANCE or distance > AMBUSH_DISTANCE + AMBUSH_RADIUS + BEAM_RANGE:
		return {}
	var system: int = sim.system_id
	# Honour the no-fire perimeter of neighbouring docks as well as this one.
	for other: int in sim.local_ports():
		if other != port and sim.position.distance_squared_to(sim.target_position(other)) <= PORT_CLEARANCE * PORT_CLEARANCE:
			return {}
	var cycle := _cycle(system, epoch)
	if sim.has_method("pirate_truce") and sim.pirate_truce(cycle):
		return {}
	var hull := RAIDER_HULL - float(_damage_record(system, cycle).get("damage", 0.0))
	if hull <= 0.0:
		return {}
	# Orbit the departure lane, following the host's rotation at ground ports.
	# The path remains continuous at shift changes and is independent of the pilot.
	var frame := Ground.basis(port, epoch)
	var rate := TAU * 3.0 / PERIOD
	var angle := fposmod(epoch, PERIOD) * rate
	var offset := frame * Vector3(cos(angle), sin(angle), 0.0) * AMBUSH_RADIUS
	var at := center + frame.z * AMBUSH_DISTANCE + offset
	var tangent := frame.z.cross(offset) * rate
	var velocity: Vector3 = sim.surface_velocity(port, at) + tangent
	return {"id": "ambient-raider-%d-%d" % [system, cycle], "name": "Портовый пират",
		"role": "raider", "cycle": cycle, "position": at, "velocity": velocity,
		"forward": tangent.normalized(), "hull": hull, "phase": "attack", "hostile": true,
		"ambient": true, "pirate": true, "pilot":sim.roster.profile(system, "raider", cycle)}


func _raider(sim: RefCounted, port: int, phase: float, epoch: float) -> Dictionary:
	if phase < APPROACH or phase >= DEPARTURE:
		return {}
	var system: int = sim.system_id
	var damage := _damage_record(system, _cycle(system, epoch))
	var profile := _loadout(system, _cycle(system, epoch))
	var received := float(damage.get("damage", 0.0)) + _scheduled_damage("raider", system, phase, epoch)
	var hull := minf(RAIDER_HULL, maxf(0.0, RAIDER_HULL + float(profile.shield) - received))
	var leave := float(profile.get("leave", RETREAT))
	var stage := "retreat" if phase >= leave else ("approach" if phase < RAID else "attack")
	var contact := _contact(sim, port, phase, RAIDER, "raider", str(profile.name), stage, hull, leave if leave < RETREAT and phase >= leave else -1.0, profile)
	if profile.id != CLASSIC:
		contact["shield"] = maxf(0.0, float(profile.shield) - received)
		contact["shield_capacity"] = float(profile.shield)
		if not contact.has("outfit"):
			contact["hardened_missiles"] = bool(profile.hardened)
	return contact


func _contact(sim: RefCounted, port: int, phase: float, path: Array, role: String, name: String, stage: String, hull: float, relief_at := -1.0, profile: Dictionary = {}) -> Dictionary:
	var variant := str(profile.get("id", CLASSIC))
	var lane := _relief_lane(path, phase, relief_at, role, variant) if relief_at >= 0.0 and phase < DEPARTURE else _lane(path, phase)
	if not profile.is_empty() and profile.id != CLASSIC and relief_at < 0.0:
		lane = _formation_lane(lane, phase, role, str(profile.id))
	var cycle := _cycle(int(sim.system_id), float(sim.orbit_time))
	var ai := {}
	if phase >= RAID and _autonomous(sim.system_id, cycle):
		var end := _stop(sim.system_id, cycle)
		if end >= RAID:
			var moment := minf(phase, end)
			ai = _encounter(sim.system_id, cycle).sample(role, moment)
			if phase < DEPARTURE:
				lane = ai if phase < end else _rejoin(ai, _lane(path, DEPARTURE), phase, end)
			if role != "raider":
				hull = ai.hull
			if phase >= end:
				var plan := _encounter(sim.system_id, cycle)
				ai.mode = "retreat" if role == "raider" else "regroup"
				if end == plan.leave and plan.reason in ["loot", "lost"]:
					ai.mode = plan.reason
				ai.victim = ""
			elif role == "patrol":
				stage = "intercept"
	var anchor: Vector3 = sim.target_position(port)
	var drift: Vector3 = sim.target_velocity(port)
	var frame := Basis.IDENTITY
	if Ground.is_port(port) and _historical_lane(sim.system_id):
		# The local z axis is outward above a rotating surface pad.
		frame = Ground.basis(port, sim.orbit_time) * Basis(Vector3.UP, PI)
		anchor += Ground.basis(port, sim.orbit_time).z * 180.0
		drift = sim.surface_velocity(port, anchor + frame * lane.position)
	var sample := Traffic.clear_hulls(sim, anchor + frame * lane.position, drift + frame * lane.velocity, 28.0)
	var forward: Vector3 = frame * lane.forward
	var relative_velocity: Vector3 = sample.velocity - drift
	if relative_velocity.length_squared() > 0.001:
		forward = relative_velocity.normalized()
	if not ai.is_empty() and not ai.victim.is_empty():
		forward = frame * ai.forward
	var contact := {"id": "ambient-%s-%d-%d" % [role, sim.system_id, cycle], "name": name, "role": role, "cycle": cycle,
		"position": sample.position, "velocity": sample.velocity, "forward": forward,
		"hull": hull, "phase": stage, "hostile": role == "raider", "ambient": true,
		"pilot":sim.roster.profile(sim.system_id, role, cycle)}
	if not profile.is_empty() and profile.id != CLASSIC:
		contact["variant"] = str(profile.id)
		contact["formation"] = "flank" if profile.id == FLANKER else "screen"
		contact["weapon"] = str(profile.weapon) if role == "raider" else "Прикрывающий излучатель"
	if _historical_lane(sim.system_id):
		var fit := Npc.current(sim.system_id, cycle, role, phase)
		if role == "raider":
			var spent := int(_sortie(sim.system_id, cycle).spent)
			for i in range(spent):
				fit.equipment.erase(fit.missile_type)
			fit.missiles -= spent
			fit.mass -= spent
			contact.hardened_missiles = fit.missiles > 0 and fit.missile_type >= 3
		if not ai.is_empty():
			fit.mass += ai.cargo - fit.cargo
			fit.cargo = ai.cargo
			contact["tactic"] = ai.mode
			contact["objective"] = "player" if ai.mode == "divert" else ai.victim
			if role != "raider":
				contact["shield"] = ai.shield
				contact["shield_capacity"] = Convoy.SHIELD_UNIT * int(fit.generators)
		if fit.cargo > 0:
			contact["manifest_good"] = sim.roster.cargo(sim.system_id, cycle)
		contact.outfit = fit
		contact.name = fit.name
		contact.weapon = Npc.Fit.equipment(fit.laser).name
	return contact


static func _formation_lane(lane: Dictionary, phase: float, role: String, variant: String) -> Dictionary:
	var entering := clampf((phase - APPROACH) / (RAID - APPROACH), 0.0, 1.0)
	var leaving := clampf((phase - RETREAT) / (DEPARTURE - RETREAT), 0.0, 1.0)
	var rise := smoothstep(0.0, 1.0, entering)
	var fall := 1.0 - smoothstep(0.0, 1.0, leaving)
	var weight := rise * fall
	var rate := 6.0 * entering * (1.0 - entering) * fall / (RAID - APPROACH) - rise * 6.0 * leaving * (1.0 - leaving) / (DEPARTURE - RETREAT)
	var offset: Vector3
	var drift: Vector3
	if variant == SCREENED:
		var transport := _lane(TRANSPORT, phase)
		var spacing := Vector3(90, 28, -75) if role == "raider" else Vector3(-60, 32, -35)
		offset = Vector3(transport.position) + spacing - Vector3(lane.position)
		drift = Vector3(transport.velocity) - Vector3(lane.velocity)
	else:
		var angle := (phase - APPROACH) * 0.35
		var side := 1.0 if role == "raider" else 0.72
		offset = Vector3(96.0 * sin(angle), 20.0 * cos(angle * 0.6), -25.0 * cos(angle)) * side
		drift = Vector3(33.6 * cos(angle), -4.2 * sin(angle * 0.6), 8.75 * sin(angle)) * side
	return {"position": Vector3(lane.position) + offset * weight,
		"velocity": Vector3(lane.velocity) + drift * weight + offset * rate, "forward": lane.forward}


func _loadout(system: int, cycle: int) -> Dictionary:
	var profile := _profile_for(system, cycle, _legacy_raids)
	if _autonomous(system, cycle):
		profile.leave = _stop(system, cycle)
	elif _sorties.has(system):
		var withdraw := float(_sortie(system, cycle).withdraw)
		if withdraw >= 0.0:
			profile.leave = withdraw
	return profile


func _autonomous(system: int, cycle: int) -> bool:
	if not _historical_lane(system):
		return false
	var record := _damage_record(system, cycle)
	var order := _sortie(system, cycle)
	# 0.160.0 can have spent missiles even without a single received hit.
	return (record.is_empty() or record.has("impact")) and (order.spent == 0 or order.has("divert"))


static func _new_encounter(system: int, cycle: int, diverted: Array) -> Convoy:
	var profile := Npc.combat(system, cycle, LOADOUTS)
	var opening := {"trader":_lane(TRANSPORT, RAID),
		"patrol":_formation_lane(_lane(ESCORT, RAID), RAID, "patrol", profile.id),
		"raider":_formation_lane(_lane(RAIDER, RAID), RAID, "raider", profile.id)}
	return Convoy.new(system, cycle, opening, profile, diverted)


func _encounter(system: int, cycle: int) -> Convoy:
	if _plan == null or _plan.system != system or _plan.cycle != cycle:
		_plan = _new_encounter(system, cycle, _sortie(system, cycle).get("divert", []))
	return _plan


func _stop(system: int, cycle: int) -> float:
	var end := _encounter(system, cycle).leave
	var order := _sortie(system, cycle)
	if order.withdraw >= 0.0:
		end = minf(end, order.withdraw)
	var record := _damage_record(system, cycle)
	if record.has("impact"):
		if record.defeated >= 0.0:
			end = minf(end, record.impact)
		elif order.withdraw < 0.0:
			end = minf(end, _encounter(system, cycle).critical_at(record.damage, record.impact))
	return end


static func _profile_for(system: int, cycle: int, legacy: Dictionary) -> Dictionary:
	if _historical_lane(system):
		return Npc.combat(system, cycle, LOADOUTS)
	if cycle >= 1 and cycle > int(legacy.get(system, 0)):
		if system == Catalog.VELAR_SYSTEM: return LOADOUTS[FLANKER]
		if system == Catalog.FRINGE_SYSTEM: return LOADOUTS[SCREENED]
	return LOADOUTS[CLASSIC]


static func _volley_damage(shot: Array, profile: Dictionary) -> float:
	if float(shot[0]) >= float(profile.get("leave", INF)):
		return 0.0
	return float(profile.transport_damage) if shot[1] == "raider" else float(shot[3])


static func _lane(path: Array, phase: float) -> Dictionary:
	for i: int in range(1, path.size()):
		var first: Array = path[i - 1]
		var last: Array = path[i]
		if phase > float(last[0]):
			continue
		var duration := float(last[0]) - float(first[0])
		var progress := clampf((phase - float(first[0])) / duration, 0.0, 1.0)
		var start: Vector3 = first[1]
		var course: Vector3 = last[1] - start
		var velocity := course * (6.0 * progress * (1.0 - progress) / duration)
		return {"position": start + course * smoothstep(0.0, 1.0, progress),
			"velocity": velocity, "forward": course.normalized()}
	return {"position": path.back()[1], "velocity": Vector3.ZERO, "forward": Vector3.FORWARD}


static func _relief_lane(path: Array, phase: float, relief_at: float, role := "", variant := CLASSIC) -> Dictionary:
	# Rejoin the ordinary course directly when an attack ends early. Retain
	# position and velocity at diversion and merge without a jump in either.
	var start := _lane(path, relief_at)
	if variant != CLASSIC:
		start = _formation_lane(start, relief_at, role, variant)
	return _rejoin(start, _lane(path, DEPARTURE), phase, relief_at)


static func _rejoin(start: Dictionary, finish: Dictionary, phase: float, relief_at: float) -> Dictionary:
	var duration := DEPARTURE - relief_at
	var progress := clampf((phase - relief_at) / duration, 0.0, 1.0)
	var course: Vector3 = finish.position - start.position
	var tangent: Vector3 = start.velocity
	var easing := smoothstep(0.0, 1.0, progress)
	var fade := 1.0 - progress
	return {
		"position": start.position + course * easing + tangent * (duration * progress * fade * fade),
		"velocity": course * (6.0 * progress * fade / duration) + tangent * (fade * (1.0 - 3.0 * progress)),
		"forward": course.normalized(),
	}


func _relief_phase(system: int, phase: float, epoch: float) -> float:
	var record := _damage_record(system, _cycle(system, epoch))
	if _autonomous(system, _cycle(system, epoch)):
		var end := _stop(system, _cycle(system, epoch))
		return end if phase >= end else -1.0
	var defeated := float(record.get("defeated", -1.0))
	if defeated >= 0.0:
		return _phase(system, defeated)
	var profile := _loadout(system, _cycle(system, epoch))
	var leave := float(profile.get("leave", RETREAT))
	var hull := RAIDER_HULL + float(profile.shield) - float(record.get("damage", 0.0))
	for shot: Array in NPC_BEAMS:
		if phase < float(shot[0]):
			break
		if shot[2] == "raider":
			hull -= _volley_damage(shot, profile)
			if hull <= 0.0:
				return float(shot[0])
	return leave if leave < RETREAT and phase >= leave else -1.0


func _scheduled_damage(role: String, system: int, phase: float, epoch: float) -> float:
	if Havens.port_for(system) >= 0:
		return 0.0
	var cycle := _cycle(system, epoch)
	if _autonomous(system, cycle):
		# Merchant and patrol damage comes from the same trajectory sample.
		return _encounter(system, cycle).damage_to_raider(minf(phase, _stop(system, cycle))) if role == "raider" else 0.0
	var damage := _damage_record(system, _cycle(system, epoch))
	var defeated := float(damage.get("defeated", -1.0))
	var total := 0.0
	var profile := _loadout(system, _cycle(system, epoch))
	for shot: Array in NPC_BEAMS:
		if phase < float(shot[0]):
			break
		if defeated >= 0.0 and epoch - phase + float(shot[0]) > defeated:
			break
		if shot[2] == role:
			total += _volley_damage(shot, profile)
	return total


func _damage_record(system: int, cycle: int) -> Dictionary:
	var record: Dictionary = _raider_damage.get(system, {})
	return record if int(record.get("cycle", -1)) == cycle else {}


func _clear_engagement() -> void:
	_engaged_system = -1
	_engaged_cycle = -1
	_next_attack = 0.0
	_escort_support.clear()


func _sync_beams(system: int, epoch: float) -> void:
	if system != _beam_system:
		_enemy_beam.clear()
		_player_beam.clear()
		_support_beam.clear()
		_beam_system = system
	_epoch = epoch


static func _historical_lane(system: int) -> bool:
	return Catalog.has_dos_system(system) and Havens.port_for(system) < 0


static func _anchor(sim: RefCounted) -> int:
	var system: int = sim.system_id
	var haven := Havens.port_for(system)
	if haven >= 0:
		return haven if sim.system_known(system) and sim.station_operational(haven) else -1
	if _historical_lane(system) and sim.system_known(system):
		var pad := -1
		for port: int in Catalog.ports_for(system):
			if sim.station_operational(port):
				if not Catalog.site(port).has("ground_body"):
					return port
				if pad < 0:
					pad = port
		return pad
	if system < 0 or system >= Catalog.AUTHORED_SYSTEM_COUNT or not sim.system_known(system):
		return -1
	var port := int(Catalog.system(system).arrival_port)
	return port if sim.station_operational(port) else -1


static func airborne(sim: RefCounted) -> bool:
	var minimum := 0.0 if Havens.port_for(sim.system_id) >= 0 else 1.0
	return sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0 and sim.ship.hull > minimum


static func _cycle(system: int, epoch: float) -> int:
	return floori(_local_time(system, epoch) / PERIOD)


static func _phase(system: int, epoch: float) -> float:
	return fposmod(_local_time(system, epoch), PERIOD)


static func _local_time(system: int, epoch: float) -> float:
	# Generated DOS system IDs are addresses, not convoy schedule slots.
	return epoch if Catalog.has_dos_system(system) or Havens.port_for(system) >= 0 else epoch - float(system) * SECTOR_OFFSET


static func _by_role(contacts: Array[Dictionary], role: String) -> Dictionary:
	for contact: Dictionary in contacts:
		if contact.role == role:
			return contact
	return {}


static func _number(value: Variant) -> bool:
	return typeof(value) in [TYPE_FLOAT, TYPE_INT] and is_finite(float(value))


static func _integer(value: Variant, fallback: int) -> int:
	if _number(value) and absf(float(value)) < 1.0e12 and floorf(float(value)) == float(value):
		return int(value)
	return fallback
