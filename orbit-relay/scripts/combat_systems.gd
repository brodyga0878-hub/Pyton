extends RefCounted
## Ship combat equipment, energy and local ordnance.

const DosFit := preload("res://scripts/dos_outfitting.gd")
const Catalog = preload("res://scripts/sector_catalog.gd")
const Ordnance := preload("res://scripts/combat_ordnance.gd")
const CombatPulse := preload("res://scripts/combat_pulse.gd")

const PULSE := "pulse"
const FOCUS := "focus"
const ECM := "ecm"
const SHIELD_MODULE := "shield"
const AUXILIARY := {11:"auto_lock", 17:"computer", 19:"life_support", 20:"scanner",
	42:"capsule", 50:"launch_bay", 59:"fighter", 60:"jammer"}
const MISSION_KIT := [8, 61, 62, 63, 64]
const ALIEN_LASER := 65
const ALIEN_PROFILE := {"range_bonus": 220.0, "heat": 14.0, "cooldown": 0.13}
const HARDPOINTS := ["aft", "upper", "lower"]
const FAULT_NAMES := {"aft": "кормовое орудие", "upper": "верхняя турель", "lower": "нижняя турель",
	"auto_lock": "автозахват", "computer": "боевой компьютер",
	"life_support": "жизнеобеспечение трюма", "scanner": "сканер", "capsule": "аварийный маяк",
	"launch_bay": "ангар истребителя", "fighter": "Stowmaster", "jammer": "подавитель связи",
	"focus": "оптика", "ecm": "РЭБ", "launcher": "пусковая рама",
	"energy_pulse": "энергомодуль", "shield": "генератор щита",
	"pulse": "курсовое орудие", "cooler": "охлаждение", "booster": "усилитель щита"}
const LAUNCHER_MODULE := "launcher"
const PULSE_MODULE := "energy_pulse"
const SHIELD_COST := 120
const FOCUS_COST := 170
const ECM_COST := 90
const ECM_ADVANCED_COST := 170
const REPAIR_COST := 60
const MAX_HEAT := 100.0
const COOLING_RATE := 16.0
const SHIELD_CAPACITY := 36.0
const SHIELD_RECHARGE_RATE := 6.0
const SHIELD_RECHARGE_DELAY := 3.0
const SALVOS_PER_PROJECTILE := 2
const PROJECTILE_SPEED := 64.0
const PROJECTILE_LIFETIME := 6.0
const PROJECTILE_COOLDOWN := 6.0
const ECM_RANGE := 140.0
const ECM_COOLDOWN := 3.0
const ECM_ADVANCED_RANGE := 220.0
const ECM_ADVANCED_COOLDOWN := 4.0

const MAX_EPOCH := 3155760000.0
const CLOCK_TOLERANCE := 0.000002
const WORLD_LIMIT := 10000000.0
const PROFILES := {
	PULSE: {"range_bonus": 0.0, "heat": 17.0, "cooldown": 0.38, "name": "Каскад"},
	FOCUS: {"range_bonus": 80.0, "heat": 40.0, "cooldown": 0.60, "name": "Нить"},
}
const SAVE_FIELDS := ["heat", "shield", "shield_fitted", "ecm_fitted", "focus_owned", "weapon", "damaged",
	"fire_ready_at", "shield_recharge_at", "ecm_ready_at", "projectile_ready_at", "salvos", "projectile"]
const PROJECTILE_FIELDS := ["system", "position", "velocity", "expires"]

var weapon := PULSE
var dos_gun := -1
var dos_mounts := {}
var auxiliary: Array[int] = []
# Mission kit travels in the mission compartment, including on legacy saves.
var mission_kit: Array[int] = []
var cooler := false
var booster := false
var focus_owned := false
var heat := 0.0
var shield_fitted := false
var shield := 0.0
var ecm_fitted := false
var ecm_advanced := false
# First failure remains in its original field for existing flight instruments.
var damaged := ""
var _additional_faults: Array[String] = []
var ordnance := Ordnance.new()
var pulse := CombatPulse.new()

var _fire_ready_at := 0.0
var _shield_recharge_at := 0.0
var _ecm_ready_at := 0.0
var _projectile_ready_at := 0.0
var _salvos := 0
var _projectile: Dictionary = {}


func service_offer(action: String, credits: int) -> Dictionary:
	var cost := 0
	var installed := false
	match action:
		"combat_shield":
			cost = SHIELD_COST
			installed = shield_fitted
		"combat_focus":
			cost = FOCUS_COST
			installed = focus_owned
		"combat_ecm":
			cost = ECM_COST
			installed = ecm_fitted
		"combat_ecm_advanced":
			cost = ECM_ADVANCED_COST
			installed = ecm_advanced
			if not ecm_fitted:
				return {"allowed": false, "cost": cost, "installed": false, "reason": "Установите базовый модуль РЭБ."}
		"combat_repair":
			cost = REPAIR_COST if not damaged.is_empty() else 0
		"combat_energy_pulse":
			cost = CombatPulse.COST
			installed = pulse.count > 0
		_:
			return ordnance.offer(action, credits)
	return {"allowed": cost > 0 and not installed and credits >= cost, "cost": cost, "installed": installed}


func buy(action: String, credits: int) -> int:
	var offer := service_offer(action, credits)
	if not offer.allowed:
		return 0
	match action:
		"combat_shield":
			shield_fitted = true
			shield = SHIELD_CAPACITY
		"combat_focus":
			focus_owned = true
			weapon = FOCUS
		"combat_ecm":
			ecm_fitted = true
		"combat_ecm_advanced":
			ecm_advanced = true
		"combat_repair":
			repair_next()
		"combat_energy_pulse":
			pulse.count = 1
		_:
			return ordnance.buy(action, credits)
	return int(offer.cost)


func select_weapon(id: String) -> bool:
	if id == weapon or not PROFILES.has(id) or (id == FOCUS and (not focus_owned or disabled(FOCUS))):
		return false
	weapon = id
	return true


func profile() -> Dictionary:
	if weapon == PULSE and dos_gun >= 0:
		return dos_profile(dos_gun)
	return PROFILES[weapon].duplicate()


static func dos_profile(id: int) -> Dictionary:
	var gun: Dictionary = ALIEN_PROFILE.duplicate() if id == ALIEN_LASER else DosFit.WEAPONS[id].duplicate()
	gun["name"] = DosFit.equipment(id).name
	return gun


func mounted_denial(slot: String, epoch: float) -> String:
	if disabled(slot):
		return "Орудие повреждено. Требуется ремонт."
	var gun: Dictionary = dos_mounts[slot]
	if float(gun.heat) + float(dos_profile(gun.id).heat) > MAX_HEAT:
		return "Орудие перегрелось. Дождитесь охлаждения."
	return "Орудие перезаряжается." if epoch + CLOCK_TOLERANCE < gun.ready_at else ""


func fire_mounted(slot: String, epoch: float) -> void:
	if not mounted_denial(slot, epoch).is_empty():
		return
	var gun: Dictionary = dos_mounts[slot]
	var emitter := dos_profile(gun.id)
	gun.heat += float(emitter.heat)
	gun.ready_at = epoch + float(emitter.cooldown)


func dos_mass() -> int:
	var mass := int(DosFit.equipment(dos_gun).get("mass", 0))
	for gun: Dictionary in dos_mounts.values():
		mass += int(DosFit.equipment(gun.id).mass)
	for id: int in auxiliary:
		mass += int(DosFit.equipment(id).mass)
	return mass + int(cooler) * int(DosFit.equipment(18).mass) + int(booster) * int(DosFit.equipment(36).mass)


func auxiliary_ready(id: int) -> bool:
	return id in auxiliary and not disabled(AUXILIARY[id])


func unfit_auxiliary(id: int) -> void:
	if not auxiliary.has(id):
		return
	auxiliary.erase(id)
	var fault: String = AUXILIARY[id]
	if damaged == fault:
		repair_next()
	else:
		_additional_faults.erase(fault)


func dos_denial(model: int) -> String:
	if model < 0:
		if dos_gun >= 0 or cooler or booster or not auxiliary.is_empty() or not dos_mounts.is_empty():
			return "Снимите оборудование DOS"
		for kind: String in ordnance.slots:
			if not kind.is_empty() and kind not in [Ordnance.DART, Ordnance.LANCE]:
				return "Сдайте боеприпасы DOS"
	if model not in [46, 68] and (50 in auxiliary or 59 in auxiliary):
		return "Снимите ангар и истребитель"
	if model not in [46, 52]:
		if dos_gun == ALIEN_LASER or ordnance.slots.has("thargoid"):
			return "Снимите вооружение таргоидов"
		for gun: Dictionary in dos_mounts.values():
			if gun.id == ALIEN_LASER:
				return "Снимите лазер таргоидов"
	return ""


func fire_denial(epoch: float) -> String:
	if not _valid_epoch(epoch):
		return "Вооружение недоступно."
	if disabled(weapon):
		return "Вооружение повреждено. Выберите «Каскад» или выполните ремонт."
	if heat + float(profile().heat) > MAX_HEAT:
		return "Перегрев вооружения. Дождитесь охлаждения."
	if epoch + CLOCK_TOLERANCE < _fire_ready_at:
		return "Вооружение перезаряжается."
	return ""


func record_fire(epoch: float) -> void:
	if not fire_denial(epoch).is_empty():
		return
	var emitter: Dictionary = profile()
	heat = minf(MAX_HEAT, heat + float(emitter.heat))
	_fire_ready_at = epoch + float(emitter.cooldown)


func advance_energy(previous: float, now: float) -> void:
	if not _valid_epoch(previous) or not _valid_epoch(now) or now <= previous:
		return
	pulse.advance(now)
	var cooling := 1.5 if cooler and not disabled("cooler") else 1.0
	var dissipation := (now - previous) * COOLING_RATE * cooling
	heat = maxf(0.0, heat - dissipation)
	for gun: Dictionary in dos_mounts.values():
		gun.heat = maxf(0.0, gun.heat - dissipation)
	if shield_fitted and not disabled(SHIELD_MODULE) and shield < SHIELD_CAPACITY:
		var recharge_time := maxf(0.0, now - maxf(previous, _shield_recharge_at))
		var rate := 1.5 if booster and not disabled("booster") else 1.0
		shield = minf(SHIELD_CAPACITY, shield + recharge_time * SHIELD_RECHARGE_RATE * rate)


func absorb_hit(amount: float, epoch: float) -> float:
	if not is_finite(amount) or amount <= 0.0:
		return 0.0
	if not shield_fitted or disabled(SHIELD_MODULE) or not _valid_epoch(epoch):
		return amount
	var absorbed := minf(shield, amount)
	shield -= absorbed
	_shield_recharge_at = epoch + SHIELD_RECHARGE_DELAY
	return amount - absorbed


func disabled(id: String) -> bool:
	return not id.is_empty() and (damaged == id or id in _additional_faults)


func failures() -> Array[String]:
	var result: Array[String] = []
	if not damaged.is_empty():
		result.append(damaged)
	result.append_array(_additional_faults)
	return result


func damage_module() -> String:
	# Each penetrating strike disables at most one working system. Prioritise
	# the selected laser, otherwise the currently exposed defence electronics.
	var failure := ""
	if weapon == PULSE and dos_gun >= 0 and not disabled(PULSE):
		failure = PULSE
	elif weapon == FOCUS and not disabled(FOCUS):
		failure = FOCUS
	elif ecm_fitted and not disabled(ECM):
		failure = ECM
	elif focus_owned and not disabled(FOCUS):
		failure = FOCUS
	elif ordnance.fitted and not disabled(LAUNCHER_MODULE):
		failure = LAUNCHER_MODULE
	elif pulse.count > 0 and not disabled(PULSE_MODULE):
		failure = PULSE_MODULE
	elif cooler and not disabled("cooler"):
		failure = "cooler"
	elif booster and not disabled("booster"):
		failure = "booster"
	elif dos_gun >= 0 and not disabled(PULSE):
		failure = PULSE
	elif shield_fitted and not disabled(SHIELD_MODULE):
		failure = SHIELD_MODULE
		shield = 0.0
	else:
		for id: int in auxiliary:
			if auxiliary_ready(id):
				failure = AUXILIARY[id]
				break
	if failure.is_empty():
		for slot: String in HARDPOINTS:
			if slot in dos_mounts and not disabled(slot):
				failure = slot
				break
	if not failure.is_empty():
		if damaged.is_empty():
			damaged = failure
		else:
			_additional_faults.append(failure)
	return failure


func repair_next() -> String:
	var previous := damaged
	damaged = "" if _additional_faults.is_empty() else _additional_faults.pop_front()
	return previous


func incoming_shot(source: Vector3, ship_position: Vector3, system: int, epoch: float, hardened := false) -> bool:
	if not _valid_epoch(epoch) or not Catalog.is_system_id(system):
		return false
	if not _valid_position(source) or not _valid_position(ship_position) or source.distance_squared_to(ship_position) <= 0.000001:
		return false
	_salvos = mini(SALVOS_PER_PROJECTILE, _salvos + 1)
	if _salvos < SALVOS_PER_PROJECTILE or not _projectile.is_empty() or epoch + CLOCK_TOLERANCE < _projectile_ready_at:
		return false
	_projectile = {
		"system": system, "position": source, "velocity": source.direction_to(ship_position) * PROJECTILE_SPEED,
		"expires": epoch + PROJECTILE_LIFETIME, "hardened": hardened,
	}
	_projectile_ready_at = epoch + PROJECTILE_COOLDOWN
	reset_salvos()
	return true


func reset_salvos() -> void:
	_salvos = 0


func projectile_status() -> Dictionary:
	return _projectile.duplicate()


func has_active_ordnance() -> bool:
	return not _projectile.is_empty() or not ordnance.missile.is_empty() or not ordnance.decoy.is_empty() or not pulse.wave.is_empty()


func advance_projectile(epoch: float, delta: float, aim := Vector3.INF) -> Dictionary:
	if _projectile.is_empty() or not _valid_epoch(epoch) or not is_finite(delta) or delta <= 0.0:
		return {}
	var earliest := float(_projectile.expires) - PROJECTILE_LIFETIME
	var start_at := maxf(epoch - delta, earliest)
	var finish_at := minf(epoch, float(_projectile.expires))
	if start_at >= finish_at:
		if epoch >= float(_projectile.expires):
			clear_projectile()
		return {}
	var from: Vector3 = _projectile.position
	var duration := finish_at - start_at
	if aim.is_finite():
		_projectile.velocity = Ordnance.guide(_projectile.velocity, from.direction_to(aim), Ordnance.HOSTILE_TURN * duration)
	var to: Vector3 = from + _projectile.velocity * duration
	var system := int(_projectile.system)
	_projectile.position = to
	if epoch >= float(_projectile.expires):
		clear_projectile()
	return {"from": from, "to": to, "system": system,
		"start": (start_at - (epoch - delta)) / delta, "finish": (finish_at - (epoch - delta)) / delta}


func clear_projectile() -> void:
	_projectile.clear()


func clear_transients() -> void:
	clear_projectile()
	ordnance.missile.clear()
	ordnance.decoy.clear()
	pulse.wave.clear()


func ecm_denial(ship_position: Vector3, epoch: float) -> String:
	if not ecm_fitted:
		return "Модуль РЭБ не установлен."
	if disabled(ECM):
		return "Модуль РЭБ повреждён. Требуется ремонт."
	if not _valid_epoch(epoch) or not _valid_position(ship_position) or _projectile.is_empty() or epoch >= float(_projectile.expires):
		return "Нет ракеты для подавления."
	if epoch + CLOCK_TOLERANCE < _ecm_ready_at:
		return "Модуль РЭБ перезаряжается."
	if _projectile.hardened and not ecm_advanced:
		return "Ракета защищена от базовых помех. Используйте ловушку или усиленную РЭБ."
	var reach := ECM_ADVANCED_RANGE if ecm_advanced else ECM_RANGE
	if ship_position.distance_squared_to(_projectile.position) > reach * reach:
		return "Дождитесь сближения ракеты до %d м." % int(reach)
	return ""


func use_ecm(ship_position: Vector3, epoch: float) -> bool:
	if not ecm_denial(ship_position, epoch).is_empty():
		return false
	clear_projectile()
	_ecm_ready_at = epoch + (ECM_ADVANCED_COOLDOWN if ecm_advanced else ECM_COOLDOWN)
	return true


func snapshot() -> Dictionary:
	var encoded: Dictionary = {}
	if not _projectile.is_empty():
		var position: Vector3 = _projectile.position
		var velocity: Vector3 = _projectile.velocity
		encoded = {
			"system": _projectile.system, "position": [position.x, position.y, position.z],
			"velocity": [velocity.x, velocity.y, velocity.z], "expires": _projectile.expires,
			"hardened": _projectile.hardened,
		}
	var result := {
		"heat": heat, "shield": shield, "shield_fitted": shield_fitted, "ecm_fitted": ecm_fitted,
		"focus_owned": focus_owned, "weapon": weapon, "damaged": damaged, "fire_ready_at": _fire_ready_at,
		"shield_recharge_at": _shield_recharge_at, "ecm_ready_at": _ecm_ready_at,
		"projectile_ready_at": _projectile_ready_at, "salvos": _salvos, "projectile": encoded,
		"ecm_advanced": ecm_advanced, "ordnance": ordnance.snapshot(), "energy_pulse": pulse.snapshot(),
	}
	if dos_gun >= 0 or cooler or booster:
		result["dos_arms"] = {"gun": dos_gun, "cooler": cooler, "booster": booster}
	if not dos_mounts.is_empty():
		result["dos_mounts"] = dos_mounts.duplicate(true)
	if not auxiliary.is_empty():
		result["auxiliary"] = auxiliary.duplicate()
	if not mission_kit.is_empty():
		result["mission_kit"] = mission_kit.duplicate()
	if not _additional_faults.is_empty():
		result["additional_faults"] = _additional_faults.duplicate()
	return result


func restore(raw: Variant, epoch: float, system: int, legacy := false, pre_pulse := false,
		rack_capacity := Ordnance.SLOT_COUNT, legacy_rack := false) -> bool:
	if not _valid_epoch(epoch) or not Catalog.is_system_id(system):
		return false
	var extra_fields := 0 if legacy else (2 if pre_pulse else 3)
	if not raw is Dictionary or not raw.has_all(SAVE_FIELDS):
		return false
	var extended: bool = raw.has("additional_faults")
	var arms: Variant = raw.get("dos_arms", {"gun": -1, "cooler": false, "booster": false})
	if raw.has("dos_arms"):
		if legacy or pre_pulse or not arms is Dictionary or arms.size() != 3 or not arms.has_all(["gun", "cooler", "booster"]) \
				or not arms.cooler is bool or not arms.booster is bool or not _integer(arms.gun, -1, ALIEN_LASER) \
				or (arms.gun != -1 and arms.gun != ALIEN_LASER and not DosFit.WEAPONS.has(int(arms.gun))) or (arms.gun == -1 and not arms.cooler and not arms.booster):
			return false
	var mounts := {}
	if raw.has("dos_mounts"):
		if legacy or pre_pulse or not raw.dos_mounts is Dictionary or raw.dos_mounts.is_empty():
			return false
		for slot: Variant in raw.dos_mounts:
			var gun: Variant = raw.dos_mounts[slot]
			if slot not in HARDPOINTS or not gun is Dictionary or gun.size() != 3 or not _integer(gun.get("id"), 0, 65):
				return false
			var id := int(gun.id)
			if id not in DosFit.WEAPONS and id != ALIEN_LASER:
				return false
			if not _number(gun.get("heat"), 0, MAX_HEAT) or not _timestamp(gun.get("ready_at"), epoch, dos_profile(id).cooldown):
				return false
			mounts[slot] = {"id": id, "heat": float(gun.heat), "ready_at": float(gun.ready_at)}
		extra_fields += 1
	var modules: Array[int] = []
	var kit: Array[int] = []
	for key: String in ["auxiliary", "mission_kit"]:
		if not raw.has(key):
			continue
		var ids := modules if key == "auxiliary" else kit
		var valid: Array = AUXILIARY.keys() if key == "auxiliary" else MISSION_KIT
		if legacy or pre_pulse or not raw[key] is Array or raw[key].is_empty() or raw[key].size() > valid.size():
			return false
		for value: Variant in raw[key]:
			if not _integer(value, 0, 65) or int(value) not in valid or int(value) in ids:
				return false
			ids.append(int(value))
		extra_fields += 1
	if 59 in modules and 50 not in modules:
		return false
	if raw.size() != SAVE_FIELDS.size() + extra_fields + int(extended) + int(raw.has("dos_arms")):
		return false
	if not raw.shield_fitted is bool or not raw.ecm_fitted is bool or not raw.focus_owned is bool:
		return false
	if not raw.weapon is String or not PROFILES.has(raw.weapon) or (raw.weapon == FOCUS and not raw.focus_owned):
		return false
	var damage_types := ["", FOCUS, ECM] if legacy or pre_pulse else [""] + FAULT_NAMES.keys()
	if not raw.damaged is String or raw.damaged not in damage_types:
		return false
	var faults: Array[String] = []
	if extended:
		if legacy or pre_pulse or raw.damaged.is_empty() or not raw.additional_faults is Array or raw.additional_faults.is_empty() or raw.additional_faults.size() >= FAULT_NAMES.size():
			return false
		for id: Variant in raw.additional_faults:
			if not id is String or not FAULT_NAMES.has(id) or raw.damaged == id or id in faults:
				return false
			faults.append(id)
	var restored_ordnance := Ordnance.new()
	var restored_pulse := CombatPulse.new()
	var advanced := false
	if not legacy:
		if not raw.get("ecm_advanced") is bool or (raw.ecm_advanced and not raw.ecm_fitted):
			return false
		if not restored_ordnance.restore(raw.get("ordnance"), epoch, system, rack_capacity, legacy_rack):
			return false
		if not pre_pulse and not restored_pulse.restore(raw.get("energy_pulse"), epoch, system):
			return false
		advanced = raw.ecm_advanced
	elif not restored_ordnance.resize_rack(rack_capacity):
		return false
	var installed := {FOCUS: raw.focus_owned, ECM: raw.ecm_fitted, LAUNCHER_MODULE: restored_ordnance.fitted,
		PULSE_MODULE: restored_pulse.count > 0, SHIELD_MODULE: raw.shield_fitted,
		PULSE: arms.gun >= 0, "cooler": arms.cooler, "booster": arms.booster}
	for code: int in AUXILIARY:
		installed[AUXILIARY[code]] = code in modules
	for slot: String in HARDPOINTS:
		installed[slot] = slot in mounts
	for id: String in installed:
		if id == raw.damaged or id in faults:
			if not installed[id] or (id == SHIELD_MODULE and raw.shield != 0.0):
				return false
	var shield_limit := SHIELD_CAPACITY if raw.shield_fitted else 0.0
	if not _number(raw.heat, 0.0, MAX_HEAT) or not _number(raw.shield, 0.0, shield_limit):
		return false
	var recharge_limit := SHIELD_RECHARGE_DELAY if raw.shield_fitted else 0.0
	var ecm_limit := ECM_ADVANCED_COOLDOWN if advanced else (ECM_COOLDOWN if raw.ecm_fitted else 0.0)
	if not _timestamp(raw.fire_ready_at, epoch, float(PROFILES[FOCUS].cooldown)):
		return false
	if not _timestamp(raw.shield_recharge_at, epoch, recharge_limit) or not _timestamp(raw.ecm_ready_at, epoch, ecm_limit):
		return false
	if not _timestamp(raw.projectile_ready_at, epoch, PROJECTILE_COOLDOWN) or not _integer(raw.salvos, 0, SALVOS_PER_PROJECTILE):
		return false
	if not raw.projectile is Dictionary:
		return false
	var restored_projectile: Dictionary = {}
	if not raw.projectile.is_empty():
		restored_projectile = _restore_projectile(raw.projectile, epoch, system, float(raw.projectile_ready_at), legacy)
		if restored_projectile.is_empty():
			return false
	dos_mounts = mounts
	auxiliary = modules
	mission_kit = kit
	dos_gun = int(arms.gun)
	cooler = arms.cooler
	booster = arms.booster
	heat = float(raw.heat)
	shield = float(raw.shield)
	shield_fitted = raw.shield_fitted
	ecm_fitted = raw.ecm_fitted
	ecm_advanced = advanced
	ordnance = restored_ordnance
	pulse = restored_pulse
	focus_owned = raw.focus_owned
	weapon = raw.weapon
	damaged = raw.damaged
	_additional_faults = faults
	_fire_ready_at = float(raw.fire_ready_at)
	_shield_recharge_at = float(raw.shield_recharge_at)
	_ecm_ready_at = float(raw.ecm_ready_at)
	_projectile_ready_at = float(raw.projectile_ready_at)
	_salvos = int(raw.salvos)
	_projectile = restored_projectile
	return true


static func _restore_projectile(raw: Dictionary, epoch: float, system: int, ready_at: float, legacy: bool) -> Dictionary:
	if raw.size() != PROJECTILE_FIELDS.size() + (0 if legacy else 1) or not raw.has_all(PROJECTILE_FIELDS):
		return {}
	if not legacy and not raw.get("hardened") is bool:
		return {}
	if not _integer(raw.system, system, system) or not _number(raw.expires, epoch, epoch + PROJECTILE_LIFETIME + CLOCK_TOLERANCE):
		return {}
	var expires := float(raw.expires)
	if expires <= epoch or absf(expires - ready_at - (PROJECTILE_LIFETIME - PROJECTILE_COOLDOWN)) > CLOCK_TOLERANCE:
		return {}
	var position := _decode_vector(raw.position, WORLD_LIMIT + PROJECTILE_SPEED * PROJECTILE_LIFETIME)
	var velocity := _decode_vector(raw.velocity, PROJECTILE_SPEED + 0.001)
	if not position.is_finite() or not velocity.is_finite() or absf(velocity.length() - PROJECTILE_SPEED) > 0.001:
		return {}
	return {"system": system, "position": position, "velocity": velocity, "expires": expires,
		"hardened": false if legacy else raw.hardened}


static func _decode_vector(raw: Variant, limit: float) -> Vector3:
	if not raw is Array or raw.size() != 3:
		return Vector3.INF
	for value: Variant in raw:
		if not _number(value, -limit, limit):
			return Vector3.INF
	return Vector3(raw[0], raw[1], raw[2])


static func _valid_position(position: Vector3) -> bool:
	return position.is_finite() and maxf(absf(position.x), maxf(absf(position.y), absf(position.z))) <= WORLD_LIMIT


static func _valid_epoch(epoch: float) -> bool:
	return is_finite(epoch) and epoch >= 0.0 and epoch <= MAX_EPOCH


static func _timestamp(value: Variant, epoch: float, horizon: float) -> bool:
	return _number(value, 0.0, epoch + horizon + CLOCK_TOLERANCE) if horizon > 0.0 else _number(value, 0.0, 0.0)


static func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum


static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return _number(value, minimum, maximum) and value == floorf(float(value))
