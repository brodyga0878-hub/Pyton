extends RefCounted
## FFE ship index, equipment index and drive index are three distinct namespaces.
const Tables := preload("res://scripts/dos_outfitting_data.gd")

# Android render and utility hardpoint profiles. Identity, crew and drive come
# from the separate original record. Special-purpose models stay out of trade.
const QUEST := 46
const WARSHIP := 52
const STORY_NAMES := {QUEST: "Argent's Quest", WARSHIP: "Thargoid War Ship"}
const SHELLS := {
	QUEST:"hauler", WARSHIP:"ark",
	15:"isthmus", 18:"caisson", 19:"glint", 20:"spark", 21:"sandpiper",
	22:"fin", 23:"outline", 24:"dash", 25:"tealwing", 26:"cadence",
	27:"lumen", 28:"chisel", 29:"surveyor", 30:"interceptor", 31:"dispatch",
	32:"squall", 33:"bank", 34:"cordon", 35:"cobalt", 36:"stingray",
	37:"azimuth", 38:"courier", 39:"quartz", 40:"horizon", 41:"reverse",
	42:"perigee", 43:"moonpath", 44:"pressure_ridge", 45:"bastion", 47:"titanite",
	48:"utility", 53:"granule", 54:"caravan", 55:"anchor", 56:"albedo",
	57:"freighter", 58:"winch", 59:"hauler", 60:"ark", 61:"echelon",
	62:"whale", 64:"elm", 65:"trunkline", 67:"junction", 68:"breakwater",
}

# Ports charge their current service rates. Raw DOS prices are never debited
# a second time for modules already bought in a service bay.
const SERVICES := {
	2:"combat_missile_dart", 3:"combat_missile_lance", 12:"combat_decoy",
	10:"missile_telemetry", 14:"fuel_pump", 15:"heat_shield", 16:"navigation_computer",
	22:"radar_mapper", 23:"combat_ecm", 24:"autopilot", 25:"passenger_cabin",
	26:"hyperspace_analyzer", 27:"combat_shield", 29:"hydrogen_scoop",
	30:"fragment_collector", 32:"buy_rig", 35:"cargo_tractor", 37:"mining_laser",
	39:"combat_ecm_advanced", 40:"combat_auto_repair", 41:"combat_energy_pulse",
}


# Calibrated to the Android encounter distances and heat scale. The table
# above supplies original names, trade prices and tonnage.
const WEAPONS := {
	21: {"range_bonus": 5.0, "heat": 12.0, "cooldown": 0.35},
	28: {"range_bonus": 36.0, "heat": 22.0, "cooldown": 0.31},
	33: {"range_bonus": 20.0, "heat": 9.0, "cooldown": 0.23},
	38: {"range_bonus": 50.0, "heat": 13.0, "cooldown": 0.21},
	43: {"range_bonus": 85.0, "heat": 17.0, "cooldown": 0.18},
	45: {"range_bonus": 125.0, "heat": 22.0, "cooldown": 0.15},
	52: {"range_bonus": 170.0, "heat": 30.0, "cooldown": 0.24},
	55: {"range_bonus": 225.0, "heat": 44.0, "cooldown": 0.28},
}
const UPGRADES := {18:"cooler", 36:"booster"}


static func ship(model: int) -> Dictionary:
	return Tables.SHIPS[model - 15] if model >= 15 and model <= 71 else {}


static func shell_id(model: int) -> String:
	return SHELLS.get(model, "")


static func equipment(id: int) -> Dictionary:
	return Tables.EQUIPMENT[id] if id >= 0 and id < Tables.EQUIPMENT.size() else {}


static func drive(index: int) -> Dictionary:
	return equipment(Tables.DRIVES[index].item) if index >= 1 and index <= 13 else {}


static func drive_for_item(id: int) -> int:
	for index in range(1, 14):
		if Tables.DRIVES[index].item == id:
			return index
	return -1


static func accepts(model: int, index: int) -> bool:
	var spec := ship(model)
	var unit := drive(index)
	return not spec.is_empty() and (spec.regular or STORY_NAMES.has(model)) and not unit.is_empty() \
		and (index == spec.drive or (not spec.fixed and unit.mass <= spec.capacity))


static func available_mass(model: int, index: int) -> int:
	if not accepts(model, index):
		return -1
	return int(ship(model).capacity) - int(drive(index).mass)


@warning_ignore("integer_division")
static func maximum(model: int, index: int) -> int:
	if not accepts(model, index):
		return 0
	return int(Tables.DRIVES[index].power) / int(ship(model).mass)


# F903 uses hundredths of a light year and Q16 days. In the range of
# buyable hulls max_distance * mass never exceeds 12,000,000.
@warning_ignore("integer_division")
static func jump(model: int, index: int, distance: float) -> Dictionary:
	var limit := maximum(model, index)
	if limit <= 0 or distance <= 0 or not is_finite(distance) or distance > limit / 100.0 + 0.000001:
		return {"fuel": 0, "time": 0}
	var units := maxi(1, ceili(distance * 100.0 - 0.0001))
	var fuel := units * int(ship(model).mass) / 30001 + 1
	fuel -= (fuel * int(Tables.DRIVES[index].correction)) >> 16
	var duration := (((units << 16) - 1) & 0xffffffff) / limit * 7
	return {"fuel": maxi(1, fuel), "time": duration}


@warning_ignore("integer_division")
static func range_ly(model: int, index: int, budget: float) -> float:
	var low := 0
	var high := maximum(model, index)
	while low < high:
		var mid := (low + high + 1) / 2
		if jump(model, index, mid / 100.0).fuel <= budget:
			low = mid
		else:
			high = mid - 1
	return low / 100.0
