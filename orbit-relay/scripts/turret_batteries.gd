extends RefCounted
## Optional weapons, with an independent thermal cycle at each hardpoint.

const Combat := preload("res://scripts/combat_systems.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const Mounts := preload("res://scripts/hull_outfitting.gd")
const SLOTS := {"upper": Mounts.UPPER, "lower": Mounts.LOWER, "aft": Mounts.AFT}
const LABELS := {"upper": "Верхняя турель", "lower": "Нижняя турель", "aft": "Кормовое орудие"}
const ACTION_PREFIX := "combat_turret_"
const PULSE_COST := 95

var _fitted := {}
var _reserve := {Combat.PULSE: 0, Combat.FOCUS: 0}


func _init(mounts := Mounts.BOTH) -> void:
	for slot: String in SLOTS:
		if (mounts & int(SLOTS[slot])) != 0:
			_fitted[slot] = _new_gun(Combat.PULSE)


static func _new_gun(weapon: String) -> Dictionary:
	return {"weapon": weapon, "heat": 0.0, "ready_at": 0.0}


func weapon_at(slot: String) -> String:
	return _fitted[slot].weapon if _fitted.has(slot) else ""


func heat_at(slot: String) -> float:
	return _fitted[slot].heat if _fitted.has(slot) else 0.0


func status(mounts: int) -> Dictionary:
	var result := {}
	for slot: String in SLOTS:
		var weapon := weapon_at(slot)
		result[slot] = {"compatible": (mounts & int(SLOTS[slot])) != 0, "weapon": weapon,
			"name": Combat.PROFILES[weapon].name if not weapon.is_empty() else "Свободное крепление",
			"heat": heat_at(slot)}
	return result


func stows_for(mounts: int) -> Array[String]:
	var slots: Array[String] = []
	for slot: String in SLOTS:
		if _fitted.has(slot) and (mounts & int(SLOTS[slot])) == 0:
			slots.append(slot)
	return slots


func adapt_to(mounts: int) -> void:
	for slot in stows_for(mounts):
		_stow(slot)


func offer(action: String, mounts: int, credits: int) -> Dictionary:
	var quote := {"allowed": false, "cost": 0, "installed": false, "compatible": false,
		"stored": false, "reason": "Крепление недоступно"}
	var parts := action.trim_prefix(ACTION_PREFIX).split("_")
	if parts.size() != 2 or not SLOTS.has(parts[0]) or (mounts & int(SLOTS[parts[0]])) == 0:
		return quote
	var slot := parts[0]
	var choice := parts[1]
	quote.compatible = true
	quote.reason = ""
	if choice == "remove":
		quote.allowed = _fitted.has(slot)
		return quote
	if not Combat.PROFILES.has(choice):
		return quote
	quote.installed = weapon_at(slot) == choice
	quote.stored = int(_reserve[choice]) > 0
	quote.cost = 0 if quote.stored else (PULSE_COST if choice == Combat.PULSE else Combat.FOCUS_COST)
	quote.allowed = not quote.installed and credits >= int(quote.cost)
	if not quote.allowed and not quote.installed:
		quote.reason = "Не хватает средств"
	return quote


func fit(action: String, mounts: int, credits: int) -> int:
	var quote := offer(action, mounts, credits)
	if not quote.allowed:
		return -1
	var parts := action.trim_prefix(ACTION_PREFIX).split("_")
	var slot := parts[0]
	var choice := parts[1]
	_stow(slot)
	if choice != "remove":
		if quote.stored:
			_reserve[choice] = int(_reserve[choice]) - 1
		_fitted[slot] = _new_gun(choice)
	return int(quote.cost)


func _stow(slot: String) -> void:
	if not _fitted.has(slot):
		return
	var weapon := weapon_at(slot)
	_reserve[weapon] = int(_reserve[weapon]) + 1
	_fitted.erase(slot)


func fire_denial(slot: String, epoch: float) -> String:
	var weapon := weapon_at(slot)
	if weapon.is_empty():
		return FlightText.text("COMBAT_AFT_EMPTY_HINT" if slot == "aft" else "COMBAT_TURRET_EMPTY_HINT")
	var gun: Dictionary = _fitted[slot]
	if float(gun.heat) + float(Combat.PROFILES[weapon].heat) > Combat.MAX_HEAT:
		return "Орудие перегрелось. Дождитесь охлаждения."
	if epoch + Combat.CLOCK_TOLERANCE < float(gun.ready_at):
		return "Орудие перезаряжается."
	return ""


func record_fire(slot: String, epoch: float) -> void:
	var gun: Dictionary = _fitted[slot]
	var profile: Dictionary = Combat.PROFILES[gun.weapon]
	gun.heat = minf(Combat.MAX_HEAT, float(gun.heat) + float(profile.heat))
	gun.ready_at = epoch + float(profile.cooldown)


func cool(seconds: float) -> void:
	for gun: Dictionary in _fitted.values():
		gun.heat = maxf(0.0, float(gun.heat) - seconds * Combat.COOLING_RATE)


func snapshot() -> Dictionary:
	return {"fitted": _fitted.duplicate(true), "reserve": _reserve.duplicate()}


func restore(raw: Variant, mounts: int, epoch: float, pre_aft := false) -> bool:
	if not raw is Dictionary or raw.size() != 2 or not raw.get("fitted") is Dictionary or not raw.get("reserve") is Dictionary:
		return false
	var restored := {}
	var reserve := {}
	if raw.reserve.size() != Combat.PROFILES.size():
		return false
	var limit := SLOTS.size() - int(pre_aft)
	var total := {}
	for weapon: String in Combat.PROFILES:
		var count: Variant = raw.reserve.get(weapon)
		if not _number(count, float(limit)) or float(count) != floorf(float(count)):
			return false
		reserve[weapon] = int(count)
		total[weapon] = int(count)
	for slot: Variant in raw.fitted:
		if not SLOTS.has(slot) or (pre_aft and slot == "aft") or (mounts & int(SLOTS[slot])) == 0:
			return false
		var gun: Variant = raw.fitted[slot]
		if not gun is Dictionary or gun.size() != 3 or not gun.get("weapon") is String or not Combat.PROFILES.has(gun.weapon):
			return false
		var latest_ready := epoch + float(Combat.PROFILES[gun.weapon].cooldown) + Combat.CLOCK_TOLERANCE
		if not _number(gun.get("heat"), Combat.MAX_HEAT) or not _number(gun.get("ready_at"), latest_ready):
			return false
		total[gun.weapon] = int(total[gun.weapon]) + 1
		if int(total[gun.weapon]) > limit:
			return false
		restored[slot] = {"weapon": gun.weapon, "heat": float(gun.heat), "ready_at": float(gun.ready_at)}
	_fitted = restored
	_reserve = reserve
	return true


static func _number(value: Variant, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0.0 and value <= maximum
