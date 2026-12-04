extends RefCounted
## A single optional incident whose progress survives travel and reloads.

const Catalog = preload("res://scripts/sector_catalog.gd")
const Traffic = preload("res://scripts/sector_traffic.gd")
const IDLE := 0
const OUTBOUND := 1
const ENGAGED := 2
const RETURN := 3
const COMPLETE := 4
const SIGNAL_OFFSET := Vector3(112.0, 62.0, 560.0)
const TRIGGER_RANGE := 180.0
const RETREAT_RANGE := 490.0
const BEAM_RANGE := 300.0
const AIM_COSINE := cos(deg_to_rad(24.0))
const PLAYER_DELAY := 0.38
const ENEMY_DELAY := 2.2
const FIRST_ATTACK_DELAY := 3.0
const BEAM_DURATION := 0.18
const MAX_ENEMY_HULL := 100.0
const PLAYER_DAMAGE := 24.0
const SAVE_FIELDS := ["phase", "origin", "enemy_hull", "encounter_time", "completed"]
const CLASSIC := "classic"
const PURSUER := "pursuer"
const SKIRMISHER := "skirmisher"
const ARTILLERY := "artillery"
const BULWARK := "bulwark"
const ARTILLERY_HOLD := "artillery_hold"
const SHIELDED_PUSH := "shielded_push"
const ARTILLERY_DISTANCE := 330.0
const ARTILLERY_OFFSET := 280.0
const ENEMY_SHIELD_CAPACITY := 32.0
const ENEMY_SHIELD_DELAY := 4.5
const ENEMY_SHIELD_RECHARGE := 4.0
const BREAKAWAY := "breakaway"
const STAND_OFF := "stand_off"
const CLOSE_PASS := "close_pass"
const WOUNDED_HULL := 40.0
const BREAKAWAY_CLEARANCE := 166.0
const STAND_OFF_MINIMUM := 108.0
const STAND_OFF_DISTANCE := 188.0
const CLOSE_PASS_APPROACH := 152.0
const CLOSE_PASS_RANGE := 128.0
const CLOSE_PASS_DAMAGE := 3.0
const LOADOUTS := {
	CLASSIC: {"name": "Рейдер «Шип»", "weapon": "Импульсный лазер", "rate": 0.72, "cadence": ENEMY_DELAY,
		"orbit": Vector3(34.0, 14.0, 35.0), "speed": 0.0, "damage": 0.0, "hardened": false},
	PURSUER: {"name": "Перехватчик «Гранит»", "weapon": "Тяжёлый излучатель", "rate": 0.83, "cadence": 2.7,
		"orbit": Vector3(26.0, 12.0, 28.0), "speed": 42.0, "damage": 3.0, "hardened": true,
		"reaction_range": 150.0, "break_depth": 105.0, "break_side": 42.0, "reacquire": 0.8},
	SKIRMISHER: {"name": "Маневровый рейдер «Зигзаг»", "weapon": "Скоростной излучатель", "rate": 1.02, "cadence": 1.8,
		"orbit": Vector3(45.0, 21.0, 42.0), "speed": 37.0, "damage": -1.0, "hardened": false,
		"reaction_range": 205.0, "break_depth": 62.0, "break_side": -109.0, "reacquire": 0.55},
	ARTILLERY: {"name": "Дальнобойный рейдер «Веретено»", "weapon": "Дальнобойный излучатель", "rate": 0.58, "cadence": 3.2,
		"orbit": Vector3(16.0, 8.0, 18.0), "speed": 30.0, "damage": 4.0, "hardened": true, "beam_range": 410.0,
		"reaction_range": 170.0, "break_depth": 88.0, "break_side": -60.0, "reacquire": 1.0},
	BULWARK: {"name": "Штурмовой рейдер «Заслон»", "weapon": "Ближний излучатель и щит", "rate": 0.76, "cadence": 1.7,
		"orbit": Vector3(22.0, 10.0, 20.0), "speed": 35.0, "damage": 2.0, "hardened": false, "beam_range": 145.0,
		"reaction_range": 110.0, "break_depth": 68.0, "break_side": 54.0, "reacquire": 0.75},
}
const MAX_TACTICAL_OFFSET := 160.0
const MAX_TACTICAL_SPEED := 43.0
const TACTICS_FIELDS := ["variant", "mode", "offset", "velocity"]

var phase := IDLE
var origin := -1
var enemy_hull := MAX_ENEMY_HULL
var completed := 0
var _encounter_time := 0.0
var _shot_delay := 0.0
var _attack_delay := FIRST_ATTACK_DELAY
var _player_flash := 0.0
var _enemy_flash := 0.0
var _player_beam := {}
var _enemy_beam := {}
var _variant := CLASSIC
var _mode := "orbit"
var _tactical_offset := Vector3.ZERO
var _tactical_velocity := Vector3.ZERO
var _enemy_shield := 0.0
var _shield_recharge_delay := 0.0


func accept(port: int) -> bool:
	if phase not in [IDLE, COMPLETE] or not can_issue_from(port):
		return false
	origin = port
	phase = OUTBOUND
	enemy_hull = MAX_ENEMY_HULL
	_encounter_time = 0.0
	var system := Catalog.system_of_site(port)
	_variant = CLASSIC if system == Catalog.HOME_SYSTEM else (PURSUER if system % 2 == 1 else SKIRMISHER)
	if port == Catalog.HEATHER_PORT:
		_variant = ARTILLERY
	elif port == Catalog.LIMIT_PORT:
		_variant = BULWARK
	_enemy_shield = ENEMY_SHIELD_CAPACITY if _variant == BULWARK else 0.0
	_shield_recharge_delay = 0.0
	_reset_tactics()
	_clear_effects()
	return true


static func can_issue_from(port: int) -> bool:
	# Patrol origins use the finite destination bank in existing saved ledgers.
	return port >= 0 and port < Catalog.DESTINATION_COUNT and Catalog.is_port(port)


func finish(port: int) -> int:
	if phase != RETURN or port != origin:
		return 0
	phase = COMPLETE
	completed += 1
	return _reward()


func signal_position(sim: RefCounted) -> Vector3:
	return _signal_pose(sim).position if origin >= 0 else Vector3.ZERO


func status(sim: RefCounted) -> Dictionary:
	var outbound := phase == OUTBOUND
	var local := _same_system(sim)
	var in_flight := _airborne(sim)
	var point := Vector3.ZERO
	var caption := "Дозор"
	var reason := "Примите заявку на перехват в порту"
	var available := false
	var visible := true
	match phase:
		IDLE, COMPLETE:
			available = can_issue_from(sim.docked)
			visible = available
		OUTBOUND, ENGAGED:
			point = signal_position(sim) if outbound else _enemy_position(sim)
			if outbound:
				caption = "Выкл. курс" if sim.patrol_course else "К сигналу"
			else:
				caption = "Выкл. прицел" if sim.patrol_course else "Навести"
			available = local and in_flight and sim.ship.hull > 1.0
			visible = outbound or (local and in_flight)
			reason = "Подойдите к источнику сигнала" if outbound else "Наведитесь на рейдера"
			if local and in_flight and sim.ship.hull <= 1.0:
				reason = "Восстановите корпус в порту"
			elif local and not in_flight and outbound:
				reason = "Выйдите в открытый космос"
		RETURN:
			point = sim.target_gate(origin)
			var report: bool = sim.docked == origin
			caption = "Доложить" if report else "К порту"
			available = report or (local and in_flight)
			reason = "Доложите о перехвате в порту «%s»" % sim.target_name(origin)
	if phase in [OUTBOUND, ENGAGED, RETURN] and not local:
		reason = "Вернитесь в систему «%s»" % Catalog.system(Catalog.system_of_site(origin)).name
	var result := {
		"phase": phase, "origin": origin, "available": available, "visible": visible,
		"caption": caption, "reason": reason, "point": point, "same_system": local,
		"distance": sim.position.distance_to(point) if local else -1.0,
		"enemy_hull": enemy_hull, "reward": _reward(), "tactic": _mode, "variant": _variant,
		"missile_defence": phase == ENGAGED and local and in_flight and not _threatening_missile(sim, point).is_empty(),
	}
	if _variant in [ARTILLERY, BULWARK]:
		result["enemy_range"] = float(LOADOUTS[_variant].beam_range)
		result["enemy_shield"] = _enemy_shield
		result["enemy_shield_capacity"] = ENEMY_SHIELD_CAPACITY if _variant == BULWARK else 0.0
	return result


func in_danger(sim: RefCounted) -> bool:
	return phase == ENGAGED and _same_system(sim) and _airborne(sim)


func contacts(sim: RefCounted) -> Array[Dictionary]:
	if not in_danger(sim):
		return []
	var at := _enemy_position(sim)
	var profile: Dictionary = LOADOUTS[_variant]
	var defending := not _threatening_missile(sim, at).is_empty()
	var manoeuvring := defending or _mode == BREAKAWAY
	var facing := _tactical_velocity.normalized() if manoeuvring and _tactical_velocity.length_squared() > 1.0 else at.direction_to(sim.position)
	var contact := {
		"id": "raider-%d" % origin, "name": profile.name, "role": "raider",
		"position": at, "velocity": _enemy_velocity(sim), "hull": enemy_hull,
		"forward": facing, "tactic": _mode, "weapon": profile.weapon,
		"variant": _variant, "hardened_missiles": profile.hardened,
		"missile_defence": defending,
	}
	if _variant in [ARTILLERY, BULWARK]:
		contact["beam_range"] = float(profile.beam_range)
		contact["shield"] = _enemy_shield
		contact["shield_capacity"] = ENEMY_SHIELD_CAPACITY if _variant == BULWARK else 0.0
	return [contact]


func step(sim: RefCounted, delta: float) -> Dictionary:
	if delta <= 0.0 or not is_finite(delta):
		return {}
	_shot_delay = maxf(0.0, _shot_delay - delta)
	_player_flash = maxf(0.0, _player_flash - delta)
	_enemy_flash = maxf(0.0, _enemy_flash - delta)
	if phase not in [OUTBOUND, ENGAGED]:
		return {}
	if not _same_system(sim) or not _airborne(sim):
		return _retreat() if phase == ENGAGED else {}
	var distance: float = sim.position.distance_to(signal_position(sim))
	if phase == OUTBOUND:
		if distance <= TRIGGER_RANGE and sim.ship.hull > 1.0:
			phase = ENGAGED
			_attack_delay = FIRST_ATTACK_DELAY
			return {"event": "patrol_engaged", "message": "Рейдер обнаружен. Наведите корабль и откройте огонь."}
		return {}
	if distance > RETREAT_RANGE or sim.ship.hull <= 1.0:
		return _retreat()
	_encounter_time += delta
	if _variant == BULWARK:
		var recharge_seconds := maxf(0.0, delta - _shield_recharge_delay)
		_shield_recharge_delay = maxf(0.0, _shield_recharge_delay - delta)
		_enemy_shield = minf(ENEMY_SHIELD_CAPACITY, _enemy_shield + ENEMY_SHIELD_RECHARGE * recharge_seconds)
	var holding_fire := _advance_tactics(sim, delta)
	_attack_delay -= delta
	var profile: Dictionary = LOADOUTS[_variant]
	if holding_fire:
		_attack_delay = maxf(_attack_delay, float(profile.reacquire))
		return {}
	if _attack_delay > 0.0:
		return {}
	var source := _enemy_position(sim)
	var reach := CLOSE_PASS_RANGE if _mode == CLOSE_PASS else float(profile.get("beam_range", BEAM_RANGE))
	if source.distance_squared_to(sim.position) > reach * reach or not sim.combat_line_clear(source, sim.position):
		_attack_delay = 0.25
		return {}
	_attack_delay = float(profile.cadence)
	_enemy_flash = BEAM_DURATION
	_enemy_beam = {"from": source, "to": sim.position, "hostile": true}
	var damage := 6.0 + float(sim.system_id) + float(profile.damage)
	var message := "Импульс рейдера повредил корпус."
	if _mode == CLOSE_PASS:
		damage += CLOSE_PASS_DAMAGE
		message = "Рейдер атаковал в ближнем проходе."
	elif _mode == STAND_OFF:
		message = "Рейдер развернулся и ответил огнём."
	elif _mode == ARTILLERY_HOLD:
		message = "Дальнобойный рейдер обстрелял корабль с дистанции."
	elif _mode == SHIELDED_PUSH:
		message = "Штурмовой рейдер прорвался на короткую дистанцию."
	return {"event": "patrol_enemy_hit", "message": message,
		"damage": damage, "source": source, "hardened": profile.hardened}


func fire_status(sim: RefCounted, range_bonus := 0.0, weapon_pose: Variant = null, own_cooldown := false) -> Dictionary:
	if not in_danger(sim):
		return {"ok": false, "reason": "Нет цели для огня", "distance": -1.0}
	var at := _enemy_position(sim)
	var origin: Vector3 = sim.position if weapon_pose == null else weapon_pose.origin
	var direction: Vector3 = sim.forward() if weapon_pose == null else -weapon_pose.basis.z
	var offset := at - origin
	var distance := offset.length()
	var effective_range := BEAM_RANGE + (maxf(0.0, range_bonus) if is_finite(range_bonus) else 0.0)
	var reason := "Можно стрелять"
	if distance > effective_range:
		reason = "Сблизьтесь до %d м" % int(effective_range)
	elif distance <= 0.01 or direction.dot(offset / distance) < AIM_COSINE:
		reason = "Наведите нос на рейдера" if weapon_pose == null else "Наведите турель на рейдера"
	elif not sim.combat_line_clear(origin, at):
		reason = "Цель закрыта препятствием"
	elif not own_cooldown and _shot_delay > 0.0:
		reason = "Перезарядка"
	return {"ok": reason == "Можно стрелять", "reason": reason, "distance": distance}


func fire(sim: RefCounted, range_bonus := 0.0, weapon_pose: Variant = null, own_cooldown := false) -> Dictionary:
	var ready := fire_status(sim, range_bonus, weapon_pose, own_cooldown)
	if not ready.ok:
		return {"ok": false, "event": "", "message": ready.reason}
	_shot_delay = PLAYER_DELAY
	_player_flash = BEAM_DURATION
	var muzzle: Vector3 = sim.position + sim.forward() * 2.5 if weapon_pose == null else weapon_pose.origin
	_player_beam = {"from": muzzle, "to": _enemy_position(sim), "hostile": false}
	return _take_hit(sim, PLAYER_DAMAGE)


func missile_hit(sim: RefCounted, id: String, damage: float) -> Dictionary:
	if not in_danger(sim) or id != "raider-%d" % origin:
		return {}
	return _take_hit(sim, damage)


func _take_hit(sim: RefCounted, damage: float) -> Dictionary:
	var absorbed := 0.0
	if _variant == BULWARK:
		if not is_finite(damage) or damage <= 0.0:
			return {}
		absorbed = minf(_enemy_shield, damage)
		_enemy_shield -= absorbed
		damage -= absorbed
		_shield_recharge_delay = ENEMY_SHIELD_DELAY
	enemy_hull = maxf(0.0, enemy_hull - damage)
	if enemy_hull > 0.0:
		if absorbed > 0.0:
			return {"ok": true, "event": "patrol_fire", "message": "Щит рейдера поглотил %.0f ед. Осталось %.0f/%.0f; корпус %.0f%%." % [absorbed, _enemy_shield, ENEMY_SHIELD_CAPACITY, enemy_hull]}
		return {"ok": true, "event": "patrol_fire", "message": "Попадание. Корпус рейдера %.0f%%." % enemy_hull}
	phase = RETURN
	_shield_recharge_delay = 0.0
	return {"ok": true, "event": "patrol_victory", "message": "Рейдер обезврежен. Вернитесь в порт «%s»." % sim.target_name(origin)}


func beams() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _player_flash > 0.0:
		result.append(_player_beam)
	if _enemy_flash > 0.0:
		result.append(_enemy_beam)
	return result


func snapshot() -> Dictionary:
	var saved := {"phase": phase, "origin": origin, "enemy_hull": enemy_hull, "encounter_time": _encounter_time, "completed": completed,
		"tactics": {"variant": _variant, "mode": _mode,
			"offset": [_tactical_offset.x, _tactical_offset.y, _tactical_offset.z],
			"velocity": [_tactical_velocity.x, _tactical_velocity.y, _tactical_velocity.z]}}
	if _variant == BULWARK:
		saved["equipment"] = {"shield": _enemy_shield, "recharge_delay": _shield_recharge_delay}
	return saved


func combat_clock() -> Dictionary:
	return {"shot": _shot_delay, "attack": _attack_delay} if phase == ENGAGED else {}


func restore_combat_clock(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if phase != ENGAGED:
		return value.is_empty()
	var maximum := maxf(FIRST_ATTACK_DELAY, float(LOADOUTS[_variant].cadence))
	if value.size() != 2 or not _number(value.get("shot"), 0.0, PLAYER_DELAY) or not _number(value.get("attack"), 0.0, maximum):
		return false
	_shot_delay = float(value.shot)
	_attack_delay = float(value.attack)
	return true


func restore(value: Variant, legacy := false, allow_extended_modes := true, allow_loadouts := true) -> bool:
	var has_equipment: bool = value is Dictionary and value.has("equipment")
	if not value is Dictionary or value.size() != SAVE_FIELDS.size() + (0 if legacy else 1) + int(has_equipment) or not value.has_all(SAVE_FIELDS):
		return false
	if not _integer(value.phase, IDLE, COMPLETE) or not _integer(value.origin, -1, Catalog.DESTINATION_COUNT - 1):
		return false
	if not _number(value.enemy_hull, 0.0, MAX_ENEMY_HULL) or not _number(value.encounter_time, 0.0, 3155760000.0):
		return false
	if not _integer(value.completed, 0, 10000000):
		return false
	var restored_phase := int(value.phase)
	var restored_origin := int(value.origin)
	var restored_hull := float(value.enemy_hull)
	if restored_phase == IDLE:
		if restored_origin != -1 or restored_hull != MAX_ENEMY_HULL or value.encounter_time != 0.0 or value.completed != 0:
			return false
	elif not can_issue_from(restored_origin):
		return false
	elif (restored_phase >= RETURN) != (restored_hull == 0.0):
		return false
	if restored_phase == COMPLETE and value.completed == 0:
		return false
	var restored_variant := CLASSIC
	var restored_mode := "orbit"
	var restored_offset := Vector3.ZERO
	var restored_velocity := Vector3.ZERO
	var restored_shield := 0.0
	var restored_recharge := 0.0
	if not legacy:
		var tactics: Variant = value.get("tactics")
		if not tactics is Dictionary or tactics.size() != TACTICS_FIELDS.size() or not tactics.has_all(TACTICS_FIELDS):
			return false
		if not tactics.variant is String or not LOADOUTS.has(tactics.variant) or not tactics.mode is String:
			return false
		restored_variant = tactics.variant
		restored_mode = tactics.mode
		if restored_variant in [ARTILLERY, BULWARK]:
			var expected_origin := Catalog.HEATHER_PORT if restored_variant == ARTILLERY else Catalog.LIMIT_PORT
			var role_mode := ARTILLERY_HOLD if restored_variant == ARTILLERY else SHIELDED_PUSH
			if not allow_loadouts or restored_origin != expected_origin or restored_mode not in ["orbit", "evade", role_mode]:
				return false
		elif restored_mode not in ["orbit", "pursuit", "strafe", "evade"]:
			if not allow_extended_modes or restored_mode not in [BREAKAWAY, STAND_OFF, CLOSE_PASS]:
				return false
			if restored_mode == CLOSE_PASS and restored_variant != SKIRMISHER:
				return false
			if restored_mode in [BREAKAWAY, STAND_OFF] and restored_hull > WOUNDED_HULL:
				return false
		restored_offset = _read_vector(tactics.offset, ARTILLERY_OFFSET if restored_variant == ARTILLERY else MAX_TACTICAL_OFFSET)
		restored_velocity = _read_vector(tactics.velocity, MAX_TACTICAL_SPEED)
		if not restored_offset.is_finite() or not restored_velocity.is_finite():
			return false
		if restored_variant == CLASSIC and (restored_mode != "orbit" or restored_offset != Vector3.ZERO or restored_velocity != Vector3.ZERO):
			return false
		if restored_phase <= OUTBOUND and (restored_mode != "orbit" or restored_offset != Vector3.ZERO or restored_velocity != Vector3.ZERO):
			return false
		if restored_phase == IDLE and restored_variant != CLASSIC:
			return false
	if restored_variant == BULWARK:
		var equipment: Variant = value.get("equipment")
		if not equipment is Dictionary or equipment.size() != 2 \
				or not _number(equipment.get("shield"), 0.0, ENEMY_SHIELD_CAPACITY) \
				or not _number(equipment.get("recharge_delay"), 0.0, ENEMY_SHIELD_DELAY):
			return false
		restored_shield = float(equipment.shield)
		restored_recharge = float(equipment.recharge_delay)
		if restored_phase >= RETURN and (restored_shield != 0.0 or restored_recharge != 0.0):
			return false
	elif has_equipment:
		return false
	phase = restored_phase
	origin = restored_origin
	enemy_hull = restored_hull
	_encounter_time = float(value.encounter_time)
	completed = int(value.completed)
	_variant = restored_variant
	_mode = restored_mode
	_tactical_offset = restored_offset
	_tactical_velocity = restored_velocity
	_enemy_shield = restored_shield
	_shield_recharge_delay = restored_recharge
	_clear_effects()
	return true


func _retreat() -> Dictionary:
	phase = OUTBOUND
	_reset_tactics()
	_clear_effects()
	return {"event": "patrol_retreat", "message": "Контакт прерван. Рейдер остался у сигнала."}


func _clear_effects() -> void:
	_shot_delay = 0.0
	_attack_delay = FIRST_ATTACK_DELAY
	_player_flash = 0.0
	_enemy_flash = 0.0
	_player_beam.clear()
	_enemy_beam.clear()


func _enemy_position(sim: RefCounted) -> Vector3:
	if _variant in [ARTILLERY, BULWARK]:
		return _loadout_pose(sim).position
	var profile: Dictionary = LOADOUTS[_variant]
	var rate := float(profile.rate)
	var orbit: Vector3 = profile.orbit
	var angle := fposmod(_encounter_time, TAU / rate) * rate
	return signal_position(sim) + Vector3(orbit.x * sin(angle), orbit.y * sin(angle * 2.0), orbit.z * cos(angle)) + _tactical_offset


func _enemy_velocity(sim: RefCounted) -> Vector3:
	if _variant in [ARTILLERY, BULWARK]:
		return _loadout_pose(sim).velocity
	var profile: Dictionary = LOADOUTS[_variant]
	var rate := float(profile.rate)
	var orbit: Vector3 = profile.orbit
	var angle := fposmod(_encounter_time, TAU / rate) * rate
	return _signal_pose(sim).velocity + Vector3(orbit.x * cos(angle), 2.0 * orbit.y * cos(angle * 2.0), -orbit.z * sin(angle)) * rate + _tactical_velocity


func _loadout_pose(sim: RefCounted) -> Dictionary:
	var profile: Dictionary = LOADOUTS[_variant]
	var rate := float(profile.rate)
	var orbit: Vector3 = profile.orbit
	var angle := fposmod(_encounter_time, TAU / rate) * rate
	var anchor := _signal_pose(sim)
	var at: Vector3 = anchor.position + Vector3(orbit.x * sin(angle), orbit.y * sin(angle * 2.0), orbit.z * cos(angle)) + _tactical_offset
	var drift: Vector3 = anchor.velocity + Vector3(orbit.x * cos(angle), 2.0 * orbit.y * cos(angle * 2.0), -orbit.z * sin(angle)) * rate + _tactical_velocity
	return Traffic.clear_hulls(sim, at, drift, 38.0, Catalog.system_of_site(origin))


func _reset_tactics() -> void:
	_mode = "orbit"
	_tactical_offset = Vector3.ZERO
	_tactical_velocity = Vector3.ZERO


func _threatening_missile(sim: RefCounted, position: Vector3) -> Dictionary:
	if _variant == CLASSIC or sim.combat.ordnance.missile.is_empty():
		return {}
	return sim.combat.ordnance.threatening_missile(sim.orbit_time, sim.system_id, "raider-%d" % origin,
		position, LOADOUTS[_variant].reaction_range)


func _advance_tactics(sim: RefCounted, delta: float) -> bool:
	if _variant == CLASSIC:
		return false
	var profile: Dictionary = LOADOUTS[_variant]
	var anchor := _signal_pose(sim)
	var offset: Vector3 = sim.position - anchor.position
	var toward := offset.normalized() if not offset.is_zero_approx() else Vector3.BACK
	var flank := toward.cross(Vector3.UP if absf(toward.y) < 0.95 else Vector3.RIGHT).normalized()
	var destination := Vector3.ZERO
	var incoming: Dictionary = {}
	if not sim.combat.ordnance.missile.is_empty():
		incoming = _threatening_missile(sim, _enemy_position(sim))
	if not incoming.is_empty():
		_mode = "evade"
		var heading: Vector3 = Vector3(incoming.velocity).normalized()
		var slip := heading.cross(Vector3.UP if absf(heading.y) < 0.95 else Vector3.RIGHT).normalized()
		destination = heading * float(profile.break_depth) + slip * float(profile.break_side)
	elif _variant == ARTILLERY:
		_mode = ARTILLERY_HOLD
		destination = (offset - toward * ARTILLERY_DISTANCE + flank * (28.0 * sin(_encounter_time * 0.46))).limit_length(ARTILLERY_OFFSET)
	elif _variant == BULWARK:
		_mode = SHIELDED_PUSH
		destination = (offset - toward * 78.0 + flank * (24.0 * sin(_encounter_time * 0.9))).limit_length(144.0)
	elif enemy_hull <= WOUNDED_HULL:
		var gap := _enemy_position(sim).distance_to(sim.position)
		if gap >= BREAKAWAY_CLEARANCE or (_mode == STAND_OFF and gap >= STAND_OFF_MINIMUM):
			_mode = STAND_OFF
			destination = (offset - toward * STAND_OFF_DISTANCE + flank * (26.0 * sin(_encounter_time * 0.64))).limit_length(152.0)
		else:
			_mode = BREAKAWAY
			destination = -toward * 138.0 + flank * (36.0 * sin(_encounter_time * 0.85))
	elif _variant == PURSUER:
		_mode = "pursuit"
		var drift: Vector3 = sim.velocity - anchor.velocity
		destination = (offset * 0.58 + drift.limit_length(85.0) * 0.6).limit_length(125.0)
	elif offset.length_squared() <= CLOSE_PASS_APPROACH * CLOSE_PASS_APPROACH and sim.combat.shield > 0.0:
		_mode = CLOSE_PASS
		destination = (offset - toward * 53.0 + flank * (69.0 * sin(_encounter_time * 0.92)) - Vector3.UP * 10.0).limit_length(144.0)
	else:
		_mode = "strafe"
		destination = toward * 42.0 + flank * (77.0 * sin(_encounter_time * 0.72))
	var before := _tactical_offset
	_tactical_offset = _tactical_offset.move_toward(destination, float(profile.speed) * delta)
	_tactical_velocity = (_tactical_offset - before) / delta
	return not incoming.is_empty() or _mode == BREAKAWAY


static func _read_vector(raw: Variant, limit: float) -> Vector3:
	if not raw is Array or raw.size() != 3:
		return Vector3.INF
	for item: Variant in raw:
		if not _number(item, -limit, limit):
			return Vector3.INF
	var vector := Vector3(raw[0], raw[1], raw[2])
	return vector if vector.length() <= limit else Vector3.INF


func _signal_pose(sim: RefCounted) -> Dictionary:
	return Traffic.clear_hulls(sim, sim.target_position(origin) + SIGNAL_OFFSET, sim.target_velocity(origin), 68.0, Catalog.system_of_site(origin))


func _same_system(sim: RefCounted) -> bool:
	return origin >= 0 and Catalog.system_of_site(origin) == sim.system_id


func _airborne(sim: RefCounted) -> bool:
	return sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0


func _reward() -> int:
	return 450 + Catalog.system_of_site(origin) * 75 if origin >= 0 else 0


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))
