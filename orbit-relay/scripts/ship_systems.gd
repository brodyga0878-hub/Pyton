extends RefCounted

const DOS := preload("res://scripts/dos_outfitting.gd")
## Hull profile, fuel, condition and compatible installed equipment for one ship.

const FleetCatalog := preload("res://scripts/fleet_catalog.gd")
const Outfitting := preload("res://scripts/hull_outfitting.gd")
const AFT_MOUNT := Outfitting.AFT
const UTILITY_FIT_MODULES := ["mining_laser", "fragment_collector", "cargo_tractor"]
const FIT_MODULES := ["mining_laser", "fragment_collector", "cargo_tractor", "hydrogen_scoop"]
const MOUNT_MODULE_NAMES := Outfitting.NAMES
const BASE_CAPACITY := 100.0
const EXTRA_CAPACITY := 50.0
const HYDROGEN_UNITS_PER_CANISTER := 10
const TANK_COST := 260
const ECO_COST := 320
const CARGO_COST := 300
const HEAT_SHIELD_COST := 340
const MINING_LASER_COST := 140
const FRAGMENT_COLLECTOR_COST := 90
const CARGO_TRACTOR_COST := 230
const SCOOP_COST := 150
const SCOOP_RESALE := 75
const FUEL_PUMP_COST := 110
const FUEL_PUMP_RESALE := 55
const PASSENGER_CABIN_COST := 200
const CLOUD_ANALYZER_COST := 380
const PREMIUM_CABIN_COST := 420
const SURVEY_SCANNER_COST := 310
const PASSENGER_CABIN_MASS := 1.45
const CLOUD_ANALYZER_MASS := 0.18
const PREMIUM_CABIN_MASS := 0.32
const SURVEY_SCANNER_MASS := 0.24
const SPECIALIST_MODULES := ["passenger_cabin", "cloud_analyzer", "premium_cabin", "survey_scanner"]
const SPECIALIST_PREREQUISITES := {"premium_cabin": "passenger_cabin", "survey_scanner": "cloud_analyzer"}
const RANGE_DRIVE_COST := 450
const DRIVE_STANDARD := "standard"
const DRIVE_RANGE := "range"
const DRIVE_MILITARY := "military"
const MILITARY_DRIVE_NAME := "Арсенал"
const MILITARY_DRIVE_COST := 680
const MILITARY_CAPACITY := 120.0
const MILITARY_WASTE_CAPACITY := 18
const MILITARY_WASTE_INTERVAL := 10.0
const MILITARY_FUEL_SURCHARGE := 3
const MILITARY_DISPOSAL_PRICE := 2
const MILITARY_TARIFF_FACTOR := 0.56
const MILITARY_MASS_SENSITIVITY := 0.70
const RANGE_TARIFF_FACTOR := 0.75
const RANGE_MASS_SENSITIVITY := 0.82
const STANDARD_MASS_SENSITIVITY := 1.0
const COURIER_DRY_MASS := 50.0
const COURIER_ROLL_RATE := 1.9
const FREIGHTER_DRY_MASS := 64.0
const FUEL_UNIT_MASS := 0.004
const CARGO_UNIT_MASS := 0.28
const TANK_HARDWARE_MASS := 0.9
const SCOOP_MASS := 0.16
const CARGO_TRACTOR_MASS := 0.36
const AUTOPILOT_MASS := 0.12
const REFERENCE_MASS := COURIER_DRY_MASS + 2.0 * BASE_CAPACITY * FUEL_UNIT_MASS
const RESERVE_THRUST_FRACTION := 20.0 / 34.0
const TARIFF_TOLERANCE := 0.000000001
const STANDARD_DRIVE_NAME := "Штатный"
const RANGE_DRIVE_NAME := "Вектор"
const PUMP_OFF := "off"
const PUMP_REACTION := "reaction"
const PUMP_JUMP := "jump"
const PUMP_MODES := [PUMP_OFF, PUMP_REACTION, PUMP_JUMP]
const HEAT_SHIELD_REDUCTION := 48
const BASE_CARGO_CAPACITY := 24
const EXPANDED_CARGO_CAPACITY := 40
const MAX_HULL := 100.0
const MIN_HULL := 1.0
const STARTER_HULL := "courier"
const FREIGHTER_HULL := "freighter"
const SURVEY_HULL := "surveyor"
const UTILITY_HULL := "utility"
const INTERCEPTOR_HULL := "interceptor"
const HAULER_HULL := "hauler"
const EXPLORER_HULL := "horizon"
const MINER_HULL := "quartz"
const ESCORT_HULL := "bastion"
const SCOUT_HULL := "lumen"
const TENDER_HULL := "anchor"
const MAX_CARGO_CAPACITY := 80
const TRADE_IN_PERCENT := 68
const CORE_HULLS := {
	STARTER_HULL: {"id": STARTER_HULL, "name": "Курьер «Стриж»",
		"description": "Курьерский корабль для одиночного пилота. Быстро меняет курс и скорость.",
		"price": 1000, "cargo": BASE_CARGO_CAPACITY, "expanded_cargo": EXPANDED_CARGO_CAPACITY,
		"dry_mass": COURIER_DRY_MASS, "roll_rate": COURIER_ROLL_RATE,
		"thrust_positive": Vector3(1600.2, 1625.6, 1651.0), "thrust_negative": Vector3(1574.8, 1320.8, 1727.2),
		"crew_required": 0, "missile_rails": 4, "speed_factor": 1.0, "accel_factor": 1.0, "burn_factor": 1.0},
	FREIGHTER_HULL: {"id": FREIGHTER_HULL, "name": "Фрахтовик «Кедр»",
		"model": "freighter", "wide_camera": true,
		"description": "Фрахтовик с вместительным трюмом и местом специалиста. Медленнее разгоняется и расходует больше топлива.",
		"price": 2200, "cargo": 44, "expanded_cargo": 60,
		"dry_mass": FREIGHTER_DRY_MASS, "roll_rate": 1.35,
		"thrust_positive": Vector3(1250.0, 1310.0, 1180.0), "thrust_negative": Vector3(1130.0, 1070.0, 1674.432),
		"crew_required": 1, "missile_rails": 6, "speed_factor": 0.80, "accel_factor": 0.76, "burn_factor": 1.18},
	SURVEY_HULL: {"id": SURVEY_HULL, "name": "Разведчик «Отклик»",
		"model": "survey",
		"description": "Лёгкий разведчик с быстрым разворотом и небольшим трюмом.",
		"price": 1680, "cargo": 18, "expanded_cargo": 32, "dry_mass": 43.0, "roll_rate": 2.35,
		"thrust_positive": Vector3(1780.0, 1560.0, 1840.0), "thrust_negative": Vector3(1650.0, 1420.0, 2110.0),
		"crew_required": 0, "missile_rails": 4, "speed_factor": 1.12, "accel_factor": 1.16, "burn_factor": 0.92},
	UTILITY_HULL: {"id": UTILITY_HULL, "name": "Буксир «Призма»",
		"model": "utility", "wide_camera": true,
		"description": "Рабочий корабль с мощными боковыми двигателями. Нужен один специалист.",
		"price": 2450, "cargo": 34, "expanded_cargo": 50, "dry_mass": 58.0, "roll_rate": 1.48,
		"thrust_positive": Vector3(2690.0, 2850.0, 1540.0), "thrust_negative": Vector3(2710.0, 2600.0, 1630.0),
		"crew_required": 1, "missile_rails": 4, "speed_factor": 0.89, "accel_factor": 0.81, "burn_factor": 1.08},
	INTERCEPTOR_HULL: {"id": INTERCEPTOR_HULL, "name": "Перехватчик «Сокол»",
		"model": "interceptor",
		"description": "Перехватчик для одного пилота. Быстро разгоняется и разворачивается, но расходует больше топлива и берёт мало груза.",
		"price": 2950, "cargo": 12, "expanded_cargo": 22, "dry_mass": 48.0, "roll_rate": 2.70,
		"thrust_positive": Vector3(1620.0, 1750.0, 2020.0), "thrust_negative": Vector3(1550.0, 1490.0, 2670.0),
		"crew_required": 0, "missile_rails": 6, "speed_factor": 1.23, "accel_factor": 1.29, "burn_factor": 1.32},
	HAULER_HULL: {"id": HAULER_HULL, "name": "Тяжеловоз «Меридиан»",
		"model": "hauler", "wide_camera": true, "chase": Vector3(0.0, 4.0, 13.0),
		"description": "Тяжеловоз с самым большим трюмом. Медленно меняет курс и требует двух специалистов.",
		"price": 3820, "cargo": 58, "expanded_cargo": MAX_CARGO_CAPACITY, "dry_mass": 84.0, "roll_rate": 0.92,
		"thrust_positive": Vector3(1500.0, 1770.0, 1910.0), "thrust_negative": Vector3(1440.0, 1560.0, 2170.0),
		"crew_required": 2, "missile_rails": 8, "speed_factor": 0.73, "accel_factor": 0.68, "burn_factor": 1.37},
	EXPLORER_HULL: {"id": EXPLORER_HULL, "name": "Дальник «Горизонт»",
		"description": "Лёгкий корабль для дальних перелётов. Держит хороший прыжковый радиус с небольшим грузом.",
		"price": 2750, "cargo": 16, "expanded_cargo": 28, "dry_mass": 35.0, "roll_rate": 1.92,
		"thrust_positive": Vector3(1240.0, 1280.0, 1440.0), "thrust_negative": Vector3(1190.0, 1140.0, 1540.0),
		"crew_required": 0, "missile_rails": 4, "speed_factor": 1.06, "accel_factor": 0.97, "burn_factor": 0.87,
		"model": "specialist", "model_name": "HorizonHull", "paint": Color("#468e8c"),
		"body": Vector3(0.53, 0.37, 2.15), "engines": Vector3(1.25, 0.08, 1.40), "pod": Vector2(0.26, 0.22)},
	MINER_HULL: {"id": MINER_HULL, "name": "Шахтёр «Кварц»",
		"description": "Широкий корпус с сильной боковой тягой и вместительным трюмом для работы у месторождений.",
		"price": 3260, "cargo": 46, "expanded_cargo": 62, "dry_mass": 66.0, "roll_rate": 1.19,
		"thrust_positive": Vector3(3440.0, 2920.0, 1360.0), "thrust_negative": Vector3(3310.0, 2610.0, 1770.0),
		"crew_required": 1, "missile_rails": 4, "speed_factor": 0.83, "accel_factor": 0.84, "burn_factor": 1.12,
		"model": "specialist", "model_name": "QuartzHull", "paint": Color("#bf843f"), "wide_camera": true,
		"chase": Vector3(0.0, 3.8, 12.4),
		"body": Vector3(0.86, 0.62, 1.58), "engines": Vector3(2.03, -0.31, 0.94), "pod": Vector2(0.58, 0.43)},
	ESCORT_HULL: {"id": ESCORT_HULL, "name": "Эскортник «Бастион»",
		"description": "Корабль охранения с восемью ракетными местами. Быстро набирает ход, но уступает перехватчику в крене.",
		"price": 3680, "cargo": 22, "expanded_cargo": 36, "dry_mass": 60.0, "roll_rate": 1.90,
		"thrust_positive": Vector3(1960.0, 1810.0, 1780.0), "thrust_negative": Vector3(1820.0, 1590.0, 3030.0),
		"crew_required": 1, "missile_rails": 8, "speed_factor": 1.14, "accel_factor": 1.13, "burn_factor": 1.27,
		"model": "specialist", "model_name": "BastionHull", "paint": Color("#844a51"), "wide_camera": true,
		"chase": Vector3(0.0, 3.6, 11.6),
		"body": Vector3(1.01, 0.43, 1.94), "engines": Vector3(1.65, 0.16, 1.58), "pod": Vector2(0.38, 0.27)},
	SCOUT_HULL: {"id": SCOUT_HULL, "name": "Разведчик «Луч»",
		"description": "Быстрый одиночный разведчик с малой массой и экономичными двигателями. Дальний перелёт оплачивается высоким ценником и самым маленьким трюмом.",
		"price": 3420, "cargo": 8, "expanded_cargo": 14, "dry_mass": 28.0, "roll_rate": 2.45,
		"thrust_positive": Vector3(1080.0, 1110.0, 1300.0), "thrust_negative": Vector3(1030.0, 980.0, 1530.0),
		"crew_required": 0, "missile_rails": 4, "speed_factor": 1.18, "accel_factor": 1.14, "burn_factor": 0.78,
		"model": "specialist", "model_name": "LumenHull", "paint": Color("#878dc4"),
		"body": Vector3(0.42, 0.30, 2.35), "engines": Vector3(1.15, -0.02, 1.65), "pod": Vector2(0.20, 0.18)},
	TENDER_HULL: {"id": TENDER_HULL, "name": "Тендер «Опора»",
		"description": "Рабочий корабль для длинных экспедиций с одним специалистом. Экономичные двигатели и мощная боковая тяга оплачены низкой скоростью и высокой ценой.",
		"price": 3580, "cargo": 38, "expanded_cargo": 54, "dry_mass": 62.0, "roll_rate": 1.12,
		"thrust_positive": Vector3(3720.0, 3650.0, 1660.0), "thrust_negative": Vector3(3820.0, 3480.0, 2020.0),
		"crew_required": 1, "missile_rails": 4, "speed_factor": 0.82, "accel_factor": 0.79, "burn_factor": 0.72,
		"model": "specialist", "model_name": "AnchorHull", "paint": Color("#c8ab72"), "wide_camera": true,
		"chase": Vector3(0.0, 3.9, 12.2),
		"body": Vector3(0.88, 0.58, 1.85), "engines": Vector3(2.12, -0.24, 1.34), "pod": Vector2(0.47, 0.38)},
}
const LEGACY_SAVE_FIELDS := ["fuel", "tank_upgraded", "eco_upgraded"]
static var HULLS := CORE_HULLS.merged(FleetCatalog.profiles())

const PRE_SHIELD_SAVE_FIELDS := ["fuel", "tank_upgraded", "eco_upgraded", "hull", "cargo_upgraded"]
const PRE_DUAL_FUEL_FIELDS := ["fuel", "tank_upgraded", "eco_upgraded", "hull", "cargo_upgraded", "heat_shield"]
const PRE_SHIPYARD_FIELDS := ["fuel", "jump_fuel", "tank_upgraded", "eco_upgraded", "hull", "cargo_upgraded", "heat_shield"]
const PRE_ORBITAL_MINING_FIELDS := ["hull_id", "fuel", "jump_fuel", "tank_upgraded", "eco_upgraded", "hull", "cargo_upgraded", "heat_shield"]
const PRE_FUEL_EQUIPMENT_FIELDS := ["hull_id", "fuel", "jump_fuel", "tank_upgraded", "eco_upgraded", "hull",
	"cargo_upgraded", "heat_shield", "mining_laser", "fragment_collector"]
const PRE_JUMP_DRIVE_FIELDS := ["hull_id", "fuel", "jump_fuel", "tank_upgraded", "eco_upgraded", "hull",
	"cargo_upgraded", "heat_shield", "mining_laser", "fragment_collector", "hydrogen_scoop", "fuel_pump", "pump_mode"]
const PRE_AUTOPILOT_EQUIPMENT_FIELDS := ["hull_id", "fuel", "jump_fuel", "tank_upgraded", "eco_upgraded", "hull",
	"cargo_upgraded", "heat_shield", "mining_laser", "fragment_collector", "hydrogen_scoop", "fuel_pump", "pump_mode",
	"range_drive", "drive_kind"]
const SAVE_FIELDS := ["hull_id", "fuel", "jump_fuel", "tank_upgraded", "eco_upgraded", "hull",
	"cargo_upgraded", "heat_shield", "mining_laser", "fragment_collector", "hydrogen_scoop", "fuel_pump", "pump_mode",
	"range_drive", "drive_kind", "autopilot_fitted"]

var fuel: float = BASE_CAPACITY
var jump_fuel: float = BASE_CAPACITY
var tank_upgraded := false
var eco_upgraded := false
var hull: float = MAX_HULL
var cargo_upgraded := false
var heat_shield := false
var mining_laser := false
var fragment_collector := false
var cargo_tractor := false
var _fittings_reserve: Array[String] = []
var passenger_cabin := false
var cloud_analyzer := false
var premium_cabin := false
var survey_scanner := false
var hydrogen_scoop := true
var fuel_pump := false
var pump_mode := PUMP_OFF
var range_drive := false
var military_drive := false
var military_fuel := 0.0
var military_waste := 0
var drive_kind := DRIVE_STANDARD
var autopilot_fitted := true
var hull_id: String:
	get:
		return _hull_id
var _hull_id := STARTER_HULL
var dos_model := -1
var dos_drive := -1


func fit_dos_model(model: int, index: int) -> bool:
	if not DOS.accepts(model, index) or DOS.shell_id(model) != _hull_id:
		return false
	dos_model = model
	military_fuel = minf(military_fuel, military_capacity())
	dos_drive = index
	drive_kind = DRIVE_MILITARY if index >= 10 else DRIVE_STANDARD
	if index >= 10:
		military_drive = true
	return true


func active_name() -> String:
	if DOS.STORY_NAMES.has(dos_model):
		return DOS.STORY_NAMES[dos_model]
	return DOS.ship(dos_model).name if dos_model >= 0 else HULLS[_hull_id].name


func missile_rails() -> int:
	return int(DOS.ship(dos_model).missiles) if dos_model >= 0 else missile_rails_for(_hull_id)


static func profile(id: String) -> Dictionary:
	var entry: Dictionary = HULLS.get(id, {})
	return entry.duplicate()


static func hull_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(HULLS.keys())
	return ids


static func missile_rails_for(id: String) -> int:
	return HULLS[id].missile_rails if HULLS.has(id) else 0


static func turret_mounts_for(id: String) -> int:
	return Outfitting.turrets(id)


static func gun_mounts_for(id: String) -> int:
	return Outfitting.gun_mounts(id)


static func aft_muzzle_for(id: String) -> Vector3:
	var extent: Vector3 = HULLS[id].get("body", Vector3(1.0, 0.6, 2.5)) if HULLS.has(id) else Vector3.ZERO
	return Vector3(0.0, 0.0, extent.z + 0.9)


static func mounts_module_for(id: String, module: String) -> bool:
	return Outfitting.supports(id, module)


func turret_mounts() -> int:
	return gun_mounts() & Outfitting.BOTH


func gun_mounts() -> int:
	return gun_mounts_for(_hull_id) if dos_model < 0 else dos_mounts_for(dos_model)


# The DOS object stores the nose, aft, upper and lower laser in that order.
# Earlier builds also intersected that list with the campaign shell's slots.
static func dos_mounts_for(model: int, legacy := false) -> int:
	var supported := gun_mounts_for(DOS.shell_id(model)) if legacy else (Outfitting.AFT | Outfitting.BOTH)
	var extra := int(DOS.ship(model).get("guns", 0)) - 1
	var mask := 0
	for slot: int in [Outfitting.AFT, Outfitting.UPPER, Outfitting.LOWER]:
		if extra > 0 and (supported & slot) != 0:
			mask |= slot
			extra -= 1
	return mask


func owns_fitting(module: String) -> bool:
	return module in FIT_MODULES and (bool(get(module)) or module in _fittings_reserve)


func fittings_to_store(id: String) -> Array[String]:
	var modules: Array[String] = []
	for module: String in FIT_MODULES:
		if bool(get(module)) and not mounts_module_for(id, module):
			modules.append(module)
	return modules


func store_fitting(module: String) -> bool:
	if module not in FIT_MODULES or not bool(get(module)) or module in _fittings_reserve:
		return false
	set(module, false)
	_fittings_reserve.append(module)
	return true


func install_reserved_fitting(module: String) -> bool:
	if not mounts_module_for(_hull_id, module) or module not in _fittings_reserve or bool(get(module)):
		return false
	_fittings_reserve.erase(module)
	set(module, true)
	return true


static func is_cargo_capacity(capacity: int) -> bool:
	for entry: Dictionary in HULLS.values():
		if capacity == entry.cargo or capacity == entry.expanded_cargo:
			return true
	return false


func capacity() -> float:
	return BASE_CAPACITY + EXTRA_CAPACITY if tank_upgraded else BASE_CAPACITY


func jump_capacity() -> float:
	return capacity()


func drive_name() -> String:
	if dos_model >= 0:
		return DOS.drive(dos_drive).name
	match drive_kind:
		DRIVE_RANGE: return RANGE_DRIVE_NAME
		DRIVE_MILITARY: return MILITARY_DRIVE_NAME
	return STANDARD_DRIVE_NAME


func select_drive(id: String) -> bool:
	if id == drive_kind or not drive_available(id):
		return false
	drive_kind = id
	return true


func drive_available(id: String) -> bool:
	if dos_model >= 0:
		return id == drive_kind
	return id == DRIVE_STANDARD or (id == DRIVE_RANGE and range_drive) or (id == DRIVE_MILITARY and military_drive)


func active_jump_fuel() -> float:
	return military_fuel if drive_kind == DRIVE_MILITARY else jump_fuel


# Model 46 must reach Hotice and return across an uninhabited gap.
# Its expedition tanks replace each spent military fuel unit with waste.
const QUEST_TANK := 240


func military_capacity() -> float:
	return float(QUEST_TANK) if dos_model == DOS.QUEST else MILITARY_CAPACITY


func waste_capacity() -> int:
	return QUEST_TANK if dos_model == DOS.QUEST else MILITARY_WASTE_CAPACITY


func active_jump_capacity() -> float:
	return military_capacity() if drive_kind == DRIVE_MILITARY else jump_capacity()


func waste_for_jump(cost: int) -> int:
	if dos_drive >= 10:
		return cost
	return ceili(float(cost) / MILITARY_WASTE_INTERVAL) if drive_kind == DRIVE_MILITARY else 0


func waste_budget(waste := -1) -> float:
	if drive_kind != DRIVE_MILITARY:
		return active_jump_capacity()
	var inventory := military_waste if waste < 0 else waste
	return float(waste_capacity() - inventory) * (1.0 if dos_drive >= 10 else MILITARY_WASTE_INTERVAL)


func pay_jump(cost: int) -> bool:
	if cost <= 0 or cost > active_jump_fuel() or cost > waste_budget():
		return false
	if drive_kind == DRIVE_MILITARY:
		military_fuel -= cost
		military_waste += waste_for_jump(cost)
	else:
		jump_fuel -= cost
	return true


func legacy_jump_tariff(base: int) -> int:
	return ceili(base * RANGE_TARIFF_FACTOR) if drive_kind == DRIVE_RANGE and base > 0 else base


func jump_tariff(base: int, payload: int, jump_reserve := -1.0, waste := -1, distance := -1.0) -> int:
	if base <= 0:
		return 0
	if dos_model >= 0:
		return DOS.jump(dos_model, dos_drive, distance).fuel
	return ceili(float(base) * _jump_mass_multiplier(payload, jump_reserve, waste) - TARIFF_TOLERANCE)


func base_jump_budget(budget: float, payload: int, jump_reserve := -1.0, waste := -1) -> int:
	return floori((floorf(budget) + TARIFF_TOLERANCE) / _jump_mass_multiplier(payload, jump_reserve, waste))


func _jump_mass_multiplier(payload: int, jump_reserve: float, waste: int) -> float:
	var relative_mass := flight_mass(payload, jump_reserve, waste) / REFERENCE_MASS
	if drive_kind == DRIVE_MILITARY:
		return MILITARY_TARIFF_FACTOR * (1.0 + (relative_mass - 1.0) * MILITARY_MASS_SENSITIVITY)
	if drive_kind == DRIVE_RANGE:
		return RANGE_TARIFF_FACTOR * (1.0 + (relative_mass - 1.0) * RANGE_MASS_SENSITIVITY)
	return 1.0 + (relative_mass - 1.0) * STANDARD_MASS_SENSITIVITY


static func minimum_jump_tariff(base: int, hull_id := STARTER_HULL) -> int:
	# A saved itinerary can outlive a hull or load change. This lower bound
	# rejects impossible legs while allowing a previously valid route to remain selected.
	var lightest_mass := float(HULLS[SCOUT_HULL].dry_mass) if hull_id == SCOUT_HULL else COURIER_DRY_MASS
	lightest_mass -= SCOOP_MASS + AUTOPILOT_MASS
	var relative_mass := lightest_mass / REFERENCE_MASS
	return ceili(float(base) * MILITARY_TARIFF_FACTOR * (1.0 + (relative_mass - 1.0) * MILITARY_MASS_SENSITIVITY) - TARIFF_TOLERANCE)


func jump_duration(distance: float, payload: int) -> float:
	if not is_finite(distance) or distance <= 0.0:
		return 0.0
	if dos_model >= 0:
		var result := DOS.jump(dos_model, dos_drive, distance)
		# One DOS travel day lasts eight seconds on the Android flight clock.
		return maxf(1.0, ceilf(result.time / 8192.0)) if result.fuel > 0 else 0.0
	var unloaded_seconds := 7.0 + 2.5 * distance if drive_kind == DRIVE_RANGE else 12.0 + 4.0 * distance
	if drive_kind == DRIVE_MILITARY:
		unloaded_seconds = 6.0 + 2.1 * distance
	var load_ratio := clampf(float(payload) / cargo_capacity(), 0.0, 1.0)
	return ceilf(unloaded_seconds * (1.0 + 0.6 * load_ratio))


func cargo_capacity() -> int:
	return cargo_capacity_for(_hull_id)


func cargo_capacity_for(id: String) -> int:
	var entry: Dictionary = HULLS.get(id, {})
	return int(entry.get("expanded_cargo" if cargo_upgraded else "cargo", 0))


func crew_required() -> int:
	if dos_model >= 0:
		return maxi(0, int(DOS.ship(dos_model).crew) - 1)
	return int(HULLS[_hull_id].crew_required)


func extra_passenger_seats() -> int:
	return 2 if passenger_cabin else 0


func speed_factor() -> float:
	return float(HULLS[_hull_id].speed_factor)


func dry_mass() -> float:
	if dos_model >= 0:
		return float(DOS.ship(dos_model).mass)
	return float(HULLS[_hull_id].dry_mass)


func flight_mass(payload: int, jump_reserve := -1.0, waste := -1) -> float:
	var military_selected := drive_kind == DRIVE_MILITARY
	var reserve := jump_fuel if jump_reserve < 0.0 or military_selected else jump_reserve
	var special := military_fuel if jump_reserve < 0.0 or not military_selected else jump_reserve
	var mass := dry_mass() + float(payload) * CARGO_UNIT_MASS + (fuel + reserve) * FUEL_UNIT_MASS
	if dos_model >= 0:
		mass += float(DOS.drive(dos_drive).mass)
	mass += 0.9 + special * 0.006 + float(military_waste if waste < 0 else waste) * 0.06 if military_drive else 0.0
	mass += TANK_HARDWARE_MASS if tank_upgraded else 0.0
	mass += 0.45 if cargo_upgraded else 0.0
	mass += 0.45 if heat_shield else 0.0
	mass += 0.35 if range_drive else 0.0
	mass += 0.2 if eco_upgraded else 0.0
	mass += 0.15 if mining_laser else 0.0
	mass += 0.16 if fragment_collector else 0.0
	mass += CARGO_TRACTOR_MASS if cargo_tractor else 0.0
	mass += PASSENGER_CABIN_MASS if passenger_cabin else 0.0
	mass += CLOUD_ANALYZER_MASS if cloud_analyzer else 0.0
	mass += PREMIUM_CABIN_MASS if premium_cabin else 0.0
	mass += SURVEY_SCANNER_MASS if survey_scanner else 0.0
	mass += 0.1 if fuel_pump else 0.0
	# A stowed scoop is still carried aboard, including during old paid transit.
	mass -= SCOOP_MASS if not hydrogen_scoop and "hydrogen_scoop" not in _fittings_reserve else 0.0
	mass -= AUTOPILOT_MASS if not autopilot_fitted else 0.0
	return mass


func thrust_acceleration(local_direction: Vector3, payload: int) -> Vector3:
	var profile: Dictionary = HULLS[_hull_id]
	var positive: Vector3 = profile.thrust_positive
	var negative: Vector3 = profile.thrust_negative
	var axes := Vector3(positive.x if local_direction.x >= 0.0 else negative.x,
		positive.y if local_direction.y >= 0.0 else negative.y, positive.z if local_direction.z >= 0.0 else negative.z)
	if dos_model >= 0:
		var spec := DOS.ship(dos_model)
		# Preserve the original ratio of forward to braking acceleration and
		# use Android lateral controls at the same mass fraction as a full ship.
		var reference := dry_mass() + float(DOS.drive(dos_drive).mass)
		axes *= reference / float(profile.dry_mass)
		axes.z = reference * float(spec.thrust if local_direction.z < 0.0 else -spec.reverse) / 545.0
	var power := 1.0 if fuel > 0.0 else RESERVE_THRUST_FRACTION
	return axes * (power / flight_mass(payload))


func roll_rate(payload: int) -> float:
	var nominal_mass := dry_mass() + 2.0 * BASE_CAPACITY * FUEL_UNIT_MASS
	return float(HULLS[_hull_id].roll_rate) * nominal_mass / flight_mass(payload)


func trade_in_value() -> int:
	var price := int(DOS.ship(dos_model).price) if dos_model >= 0 else int(HULLS[_hull_id].price)
	return floori(price * clampf(hull, MIN_HULL, MAX_HULL) * TRADE_IN_PERCENT / 10000.0)


func swap_hull(id: String) -> bool:
	if id == _hull_id or not HULLS.has(id):
		return false
	for module: String in fittings_to_store(id):
		store_fitting(module)
	_hull_id = id
	if dos_model >= 0:
		drive_kind = DRIVE_STANDARD
	dos_model = -1
	dos_drive = -1
	military_fuel = minf(military_fuel, military_capacity())
	hull = MAX_HULL
	return true


func entry_heat_factor() -> float:
	return 1.0 - HEAT_SHIELD_REDUCTION / 100.0 if heat_shield else 1.0


func burn(delta: float, load: float, boost: bool) -> void:
	if fuel <= 0.0 or delta <= 0.0 or not is_finite(delta) or not is_finite(load):
		return
	var throttle := clampf(load, 0.0, 1.0)
	if throttle == 0.0 and not boost:
		return
	var rate := (3.0 if boost else 0.2 + 0.9 * throttle) * float(HULLS[_hull_id].burn_factor)
	if eco_upgraded:
		rate *= 0.7
	fuel = maxf(0.0, fuel - delta * rate)


func add_fuel(amount: float) -> float:
	if amount <= 0.0 or not is_finite(amount):
		return 0.0
	var previous := fuel
	fuel = minf(capacity(), fuel + amount)
	return fuel - previous


func add_jump_fuel(amount: float) -> float:
	if amount <= 0.0 or not is_finite(amount):
		return 0.0
	var previous := jump_fuel
	jump_fuel = minf(jump_capacity(), jump_fuel + amount)
	return jump_fuel - previous


func quote_refill(unit_price: int) -> int:
	return _service_cost(ceili(capacity() - fuel), unit_price)


func quote_jump_refill(unit_price: int) -> int:
	return _service_cost(ceili(jump_capacity() - jump_fuel), unit_price)


func quote_repair(unit_price: int) -> int:
	return _service_cost(ceili(MAX_HULL - hull), unit_price)


func apply_damage(amount: float, can_destroy := false) -> float:
	if amount <= 0.0 or not is_finite(amount):
		return 0.0
	var previous := hull
	hull = maxf(0.0 if can_destroy else MIN_HULL, hull - amount)
	return previous - hull


static func _service_cost(missing_units: int, unit_price: int) -> int:
	if missing_units <= 0 or unit_price <= 0:
		return 0
	@warning_ignore("integer_division")
	if unit_price > 9223372036854775807 / missing_units:
		return 0
	return missing_units * unit_price


func service_offer(action: String, unit_price: int, credits: int) -> Dictionary:
	if dos_model >= 0 and action in ["range_drive", "military_drive"]:
		return {"allowed": false, "cost": 0, "units": 0, "installed": false, "reason": "Выберите класс привода на верфи в разделе DOS."}
	if action.begins_with("remove_") and action.trim_prefix("remove_") in FIT_MODULES:
		var module := action.trim_prefix("remove_")
		return {"cost": 0, "allowed": bool(get(module)), "installed": bool(get(module))}
	var cost := 0
	var units := 0
	var installed := false
	match action:
		"refuel":
			cost = quote_refill(unit_price)
		"jump_refuel":
			cost = quote_jump_refill(unit_price)
		"repair":
			cost = quote_repair(unit_price)
		"tank":
			cost = TANK_COST
			installed = tank_upgraded
		"eco":
			cost = ECO_COST
			installed = eco_upgraded
		"cargo":
			cost = CARGO_COST
			installed = cargo_upgraded
		"heat_shield":
			cost = HEAT_SHIELD_COST
			installed = heat_shield
		"mining_laser":
			cost = MINING_LASER_COST
			installed = mining_laser
		"fragment_collector":
			cost = FRAGMENT_COLLECTOR_COST
			installed = fragment_collector
		"cargo_tractor":
			cost = CARGO_TRACTOR_COST
			installed = cargo_tractor
		"passenger_cabin":
			cost = PASSENGER_CABIN_COST
			installed = passenger_cabin
		"cloud_analyzer":
			cost = CLOUD_ANALYZER_COST
			installed = cloud_analyzer
		"premium_cabin":
			cost = PREMIUM_CABIN_COST
			installed = premium_cabin
		"survey_scanner":
			cost = SURVEY_SCANNER_COST
			installed = survey_scanner
		"hydrogen_scoop":
			cost = SCOOP_COST
			installed = hydrogen_scoop
		"fuel_pump":
			cost = FUEL_PUMP_COST
			installed = fuel_pump
		"range_drive":
			cost = RANGE_DRIVE_COST
			installed = range_drive
		"military_drive":
			cost = MILITARY_DRIVE_COST
			installed = military_drive
		"military_refuel":
			var price := unit_price + MILITARY_FUEL_SURCHARGE
			if military_drive and price > 0:
				units = mini(int(military_capacity() - military_fuel), floori(float(credits) / price))
				cost = _service_cost(units, price)
		"military_waste":
			units = mini(military_waste, floori(float(credits) / MILITARY_DISPOSAL_PRICE))
			cost = _service_cost(units, MILITARY_DISPOSAL_PRICE)
	var prerequisite := str(SPECIALIST_PREREQUISITES.get(action, ""))
	if action in FIT_MODULES:
		var compatible := mounts_module_for(_hull_id, action)
		var stored := action in _fittings_reserve
		return {"cost": 0 if stored else cost, "units": units, "installed": installed, "stored": stored,
			"compatible": compatible, "mount_available": compatible, "allowed": compatible and not installed and (stored or cost <= credits),
			"reason": "" if compatible else "На этом корпусе нет подходящего крепления."}
	return {"cost": cost, "units": units, "allowed": cost > 0 and cost <= credits and not installed
		and (prerequisite.is_empty() or bool(get(prerequisite))), "installed": installed}


func buy(action: String, unit_price: int, credits: int) -> int:
	var offer := service_offer(action, unit_price, credits)
	if not offer.allowed or int(offer.cost) <= 0:
		return 0
	match action:
		"refuel":
			fuel = capacity()
		"jump_refuel":
			jump_fuel = jump_capacity()
		"repair":
			hull = MAX_HULL
		"tank":
			tank_upgraded = true
		"eco":
			eco_upgraded = true
		"cargo":
			cargo_upgraded = true
		"heat_shield":
			heat_shield = true
		"mining_laser":
			mining_laser = true
		"fragment_collector":
			fragment_collector = true
		"cargo_tractor":
			cargo_tractor = true
		"passenger_cabin":
			passenger_cabin = true
		"cloud_analyzer":
			cloud_analyzer = true
		"premium_cabin":
			premium_cabin = true
		"survey_scanner":
			survey_scanner = true
		"hydrogen_scoop":
			hydrogen_scoop = true
		"fuel_pump":
			fuel_pump = true
		"range_drive":
			range_drive = true
			drive_kind = DRIVE_RANGE
		"military_drive":
			military_drive = true
		"military_refuel":
			military_fuel += int(offer.units)
		"military_waste":
			military_waste -= int(offer.units)
	return offer.cost


func remove_fuel_module(module: String) -> int:
	if module == "hydrogen_scoop" and (hydrogen_scoop or module in _fittings_reserve):
		hydrogen_scoop = false
		_fittings_reserve.erase(module)
		return SCOOP_RESALE
	if module == "fuel_pump" and fuel_pump:
		fuel_pump = false
		pump_mode = PUMP_OFF
		return FUEL_PUMP_RESALE
	return 0


func set_pump_mode(mode: String) -> bool:
	if not fuel_pump or mode not in PUMP_MODES:
		return false
	pump_mode = mode
	return true


func set_autopilot_fitted(fitted: bool) -> bool:
	if autopilot_fitted == fitted:
		return false
	autopilot_fitted = fitted
	return true


func snapshot() -> Dictionary:
	var state := {
		"hull_id": _hull_id,
		"fuel": fuel, "jump_fuel": jump_fuel,
		"tank_upgraded": tank_upgraded, "eco_upgraded": eco_upgraded,
		"hull": hull, "cargo_upgraded": cargo_upgraded, "heat_shield": heat_shield,
		"mining_laser": mining_laser, "fragment_collector": fragment_collector,
		"hydrogen_scoop": hydrogen_scoop, "fuel_pump": fuel_pump, "pump_mode": pump_mode,
		"range_drive": range_drive, "drive_kind": drive_kind, "autopilot_fitted": autopilot_fitted,
	}
	if dos_model >= 0:
		state["dos_fit"] = {"model": dos_model, "drive": dos_drive}
	if cargo_tractor:
		state["cargo_tractor"] = true
	if not _fittings_reserve.is_empty():
		state["fittings_reserve"] = _fittings_reserve.duplicate()
	var specialist := {}
	for action: String in SPECIALIST_MODULES:
		if bool(get(action)):
			specialist[action] = true
	if not specialist.is_empty():
		state["specialist_modules"] = specialist
	return state


func military_snapshot() -> Dictionary:
	return {"installed": military_drive, "fuel": military_fuel, "waste": military_waste}


func restore(value: Variant, legacy := false, pre_shield := false, pre_dual_fuel := false,
		pre_shipyard := false, pre_orbital_mining := false, pre_fuel_equipment := false, pre_jump_drive := false,
		pre_autopilot_equipment := false, military: Variant = null, can_destroy := false,
		allow_specialist := true, allow_specialist_upgrades := true, enforce_mounts := true,
		enforce_scoop_mounts := true) -> bool:
	var fitted := false
	var reserve := 0.0
	var waste := 0
	if military != null:
		if not military is Dictionary or military.size() != 3 or not military.get("installed") is bool:
			return false
		if not _storage_units(military.get("fuel"), QUEST_TANK) or not _storage_units(military.get("waste"), QUEST_TANK):
			return false
		fitted = military.installed
		reserve = float(military.fuel)
		waste = int(military.waste)
		if not fitted and (reserve != 0.0 or waste != 0):
			return false
	var fields := SAVE_FIELDS
	if legacy:
		fields = LEGACY_SAVE_FIELDS
	elif pre_shield:
		fields = PRE_SHIELD_SAVE_FIELDS
	elif pre_dual_fuel:
		fields = PRE_DUAL_FUEL_FIELDS
	elif pre_shipyard:
		fields = PRE_SHIPYARD_FIELDS
	elif pre_orbital_mining:
		fields = PRE_ORBITAL_MINING_FIELDS
	elif pre_fuel_equipment:
		fields = PRE_FUEL_EQUIPMENT_FIELDS
	elif pre_jump_drive:
		fields = PRE_JUMP_DRIVE_FIELDS
	elif pre_autopilot_equipment:
		fields = PRE_AUTOPILOT_EQUIPMENT_FIELDS
	if not value is Dictionary:
		return false
	var current_fields := fields == SAVE_FIELDS
	# Earlier ships with the same base fields did not have the tractor module.
	if current_fields and value.has("cargo_tractor"):
		if not value.cargo_tractor is bool:
			return false
		fields = fields + ["cargo_tractor"]
	var fittings: Array[String] = []
	if value.has("fittings_reserve"):
		var stored: Variant = value.fittings_reserve
		if not current_fields or not enforce_mounts or not stored is Array or stored.is_empty() or stored.size() > FIT_MODULES.size():
			return false
		for module: Variant in stored:
			if not module is String or module not in FIT_MODULES or module in fittings:
				return false
			if module == "hydrogen_scoop" and not enforce_scoop_mounts:
				return false
			var mounted: Variant = value.get(module, false)
			if not mounted is bool or mounted:
				return false
			fittings.append(module)
		fields = fields + ["fittings_reserve"]
	var specialist := {}
	if value.has("specialist_modules"):
		var modules: Variant = value.specialist_modules
		if not current_fields or not allow_specialist or not modules is Dictionary or modules.is_empty():
			return false
		for action: Variant in modules:
			if not action is String or action not in SPECIALIST_MODULES or not modules[action] is bool or not modules[action]:
				return false
			if SPECIALIST_PREREQUISITES.has(action) and (not allow_specialist_upgrades or not modules.has(SPECIALIST_PREREQUISITES[action])):
				return false
		specialist = modules
		fields = fields + ["specialist_modules"]
	var restored_model := -1
	var restored_drive := -1
	if value.has("dos_fit"):
		var fit: Variant = value.dos_fit
		if not current_fields or not fit is Dictionary or fit.size() != 2 or not fit.has_all(["model", "drive"]) \
				or not _storage_units(fit.model, 71) or not _storage_units(fit.drive, 13):
			return false
		restored_model = int(fit.model)
		restored_drive = int(fit.drive)
		if not DOS.accepts(restored_model, restored_drive) or value.get("hull_id") != DOS.shell_id(restored_model) \
				or value.get("drive_kind") != (DRIVE_MILITARY if restored_drive >= 10 else DRIVE_STANDARD):
			return false
		fields = fields + ["dos_fit"]
	if restored_model != DOS.QUEST and (reserve > MILITARY_CAPACITY or waste > MILITARY_WASTE_CAPACITY):
		return false
	if value.size() != fields.size() or not value.has_all(fields):
		return false
	var restored_hull_id := STARTER_HULL
	if "hull_id" in fields:
		if not value.hull_id is String or not HULLS.has(value.hull_id):
			return false
		restored_hull_id = value.hull_id
	if not value.tank_upgraded is bool or not value.eco_upgraded is bool:
		return false
	if not (legacy or pre_shield) and not value.heat_shield is bool:
		return false
	if "mining_laser" in fields and (not value.mining_laser is bool or not value.fragment_collector is bool):
		return false
	for module: String in FIT_MODULES:
		if bool(value.get(module, module == "hydrogen_scoop")) and not mounts_module_for(restored_hull_id, module):
			if enforce_scoop_mounts if module == "hydrogen_scoop" else enforce_mounts:
				return false
			fittings.append(module)
	if "pump_mode" in fields and (not value.hydrogen_scoop is bool or not value.fuel_pump is bool
			or not value.pump_mode is String or value.pump_mode not in PUMP_MODES
			or (not value.fuel_pump and value.pump_mode != PUMP_OFF)):
		return false
	if "drive_kind" in fields and (not value.range_drive is bool or not value.drive_kind is String
			or value.drive_kind not in [DRIVE_STANDARD, DRIVE_RANGE, DRIVE_MILITARY]
			or (not value.range_drive and value.drive_kind == DRIVE_RANGE)
			or (not fitted and value.drive_kind == DRIVE_MILITARY)):
		return false
	if "autopilot_fitted" in fields and not value.autopilot_fitted is bool:
		return false
	if not (value.fuel is float or value.fuel is int):
		return false
	var restored_fuel := float(value.fuel)
	var restored_capacity := BASE_CAPACITY + EXTRA_CAPACITY if value.tank_upgraded else BASE_CAPACITY
	if not is_finite(restored_fuel) or restored_fuel < 0.0 or restored_fuel > restored_capacity:
		return false
	var restored_jump_fuel := restored_fuel
	if not (legacy or pre_shield or pre_dual_fuel):
		if not (value.jump_fuel is float or value.jump_fuel is int):
			return false
		restored_jump_fuel = float(value.jump_fuel)
		if not is_finite(restored_jump_fuel) or restored_jump_fuel < 0.0 or restored_jump_fuel > restored_capacity:
			return false
	var restored_hull := MAX_HULL
	var restored_cargo_upgrade := false
	if not legacy:
		if not value.cargo_upgraded is bool or not (value.hull is float or value.hull is int):
			return false
		restored_hull = float(value.hull)
		if not is_finite(restored_hull) or restored_hull < (0.0 if can_destroy else MIN_HULL) or restored_hull > MAX_HULL:
			return false
		restored_cargo_upgrade = value.cargo_upgraded
	fuel = restored_fuel
	jump_fuel = restored_jump_fuel
	tank_upgraded = value.tank_upgraded
	eco_upgraded = value.eco_upgraded
	_hull_id = restored_hull_id
	dos_model = restored_model
	dos_drive = restored_drive
	hull = restored_hull
	cargo_upgraded = restored_cargo_upgrade
	heat_shield = false if legacy or pre_shield else value.heat_shield
	_fittings_reserve = fittings
	for module: String in FIT_MODULES:
		set(module, bool(value.get(module, module == "hydrogen_scoop")) and module not in fittings)
	passenger_cabin = specialist.has("passenger_cabin")
	cloud_analyzer = specialist.has("cloud_analyzer")
	premium_cabin = specialist.has("premium_cabin")
	survey_scanner = specialist.has("survey_scanner")
	fuel_pump = value.get("fuel_pump", false)
	pump_mode = value.get("pump_mode", PUMP_OFF)
	autopilot_fitted = value.get("autopilot_fitted", true)
	range_drive = value.get("range_drive", false)
	drive_kind = value.get("drive_kind", DRIVE_STANDARD)
	military_drive = fitted
	military_fuel = reserve
	military_waste = waste
	return true


static func _storage_units(value: Variant, limit: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0 and value <= limit and value == int(value)
