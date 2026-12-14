extends SceneTree
# Exhaustive scan, route eligibility and price check. No movement or refueling.
# Run headless as an external script with --path orbit-relay, or pass --main-pack
# pointing to the release verification archive of compiled game assets.
const C := preload("res://scripts/sector_catalog.gd")
const D := preload("res://scripts/sector_density.gd")
const Links := preload("res://scripts/deep_space_links.gd")
const Survey := preload("res://scripts/cartography.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const HASH := "61e51953733777c81133b843ddfbe53e83867d15805ebdd4df419c76a90bd091"


func _cell(key: int) -> Vector2i:
	return Vector2i(key & 8191, key >> 13) - D.OFFSET


func _initialize() -> void:
	var raw := FileAccess.get_file_as_bytes(Links.PATH)
	if raw.size() != 8 + 16 * Links.COUNT or FileAccess.get_sha256(Links.PATH) != HASH:
		printerr("Incorrect link table or digest")
		quit(1)
		return
	var survey := Survey.new()
	var ship := Ship.new()
	var capacity := ship.active_jump_capacity()
	var budget := ship.base_jump_budget(capacity, 0, capacity)
	var endpoints := 0
	var directions := 0
	var failures := 0
	var max_distance := 0.0
	var min_fare := 1 << 30
	var max_fare := 0
	var fares := {}
	var index := 8
	while index < raw.size():
		var origin_key := raw.decode_u32(index)
		var cell := _cell(origin_key)
		var first := C.StreamedGalaxy.sector_ordinals(cell)
		if first.is_empty():
			printerr("Origin has no campaign anchor ", cell)
			quit(1)
			return
		var origin := C.SYSTEM_COUNT + first[0]
		var report := survey.deep_contacts(origin)
		var exits: Array[int] = report.exits
		var candidates := C.jump_candidates(origin, budget, true)
		var n := 0
		if report.anchor != origin or not C.deep_exits(origin, true).is_empty():
			failures += 1
		while index < raw.size() and raw.decode_u32(index) == origin_key:
			var target_cell := _cell(raw.decode_u32(index + 4))
			var targets := C.StreamedGalaxy.sector_ordinals(target_cell)
			if targets.is_empty():
				printerr("Target has no campaign anchor ", target_cell)
				quit(1)
				return
			var target := C.SYSTEM_COUNT + targets[0]
			var distance := C.jump_distance(origin, target)
			var fare := ship.jump_tariff(C.jump_cost(origin, target), 0, capacity)
			if (n >= exits.size() or exits[n] != target or report.targets.count(target) != 1
					or candidates.count(target) != 1 or not C.is_deep_link(origin, target)
					or not C.is_deep_link(target, origin) or C.is_deep_link(origin, target, true)
					or not is_equal_approx(distance, Vector2(cell - target_cell).length() * C.SECTOR_SIZE)
					or distance <= C.GENERATED_SCAN_RANGE or fare < 1 or fare > capacity):
				failures += 1
				if failures < 5:
					printerr("Failed direction ", cell, " to ", target_cell)
			max_distance = maxf(distance, max_distance)
			min_fare = mini(fare, min_fare)
			max_fare = maxi(fare, max_fare)
			fares[str(fare)] = int(fares.get(str(fare), 0)) + 1
			n += 1
			index += 8
			directions += 1
		if exits.size() != n:
			failures += 1
		endpoints += 1
		if endpoints % 50000 == 0:
			print("Endpoints checked ", endpoints)
	if directions != Links.COUNT * 2 or endpoints != 264759:
		failures += 1
	print(JSON.stringify({"link_table_sha256": HASH, "endpoints_checked": endpoints,
		"directions_checked": directions, "full_tank": capacity, "payload": 0,
		"peak_distance_ly": max_distance, "minimum_fare": min_fare, "maximum_fare": max_fare,
		"directions_by_fare": fares, "failures": failures,
		"scope": "Godot campaign anchor survey, jump candidates, symmetry, legacy exclusion and starting hull full-tank fares. No continuous flight."}))
	quit(int(failures > 0))
