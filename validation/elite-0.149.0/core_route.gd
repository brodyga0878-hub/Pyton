extends SceneTree
# The new voyage starts at Helion. Each leg is checked independently at
# full tank with the default hull and payload, without advancing the clock.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Streamed := preload("res://scripts/streamed_galaxy.gd")

func _initialize() -> void:
	var sim := Flight.new()
	var path := _core_path(Catalog.GALAXY_CENTER_SECTOR)
	var output := OS.get_cmdline_user_args()[0]
	var table := FileAccess.open(output, FileAccess.WRITE)
	table.store_csv_line(["Прыжок", "Сектор X", "Сектор Y", "ID", "Цель в кампании", "Имя DOS по адресу", "Систем кампании в секторе", "Св. лет", "Топливо при полном баке"])
	var origin := Catalog.HOME_SYSTEM
	var total := 0.0
	var fuel := 0
	var peak := 0
	var hops := 0
	var budget := sim.ship.active_jump_capacity()
	for cell: Vector2i in path:
		var id := Catalog.SYSTEM_COUNT + Streamed.sector_ordinals(cell)[0]
		var distance := Catalog.jump_distance(origin, id)
		var tariff := sim.ship.jump_tariff(Catalog.jump_cost(origin, id), sim.mining.ore_hold, budget)
		var neighbors := Catalog.generated_systems_near(origin, Catalog.GENERATED_SCAN_RANGE, true)
		if not neighbors.has(id) or tariff < 1 or tariff > budget or Catalog.sector_coordinates(id) != cell:
			printerr("Inaccessible target ", id, " in ", cell)
			quit(1)
			return
		var candidate := Catalog.jump_candidates(origin, sim.ship.base_jump_budget(budget, sim.mining.ore_hold, budget), true)
		if not candidate.has(id):
			printerr("Missing jump to ", id)
			quit(1)
			return
		hops += 1
		total += distance
		fuel += tariff
		peak = maxi(peak, tariff)
		var label: String = Catalog.system(id).name
		var ref: String = Catalog.sector_reference(id).get("name", "")
		table.store_csv_line([str(hops), str(cell.x), str(cell.y), str(id), label, ref, str(Catalog.campaign_sector_count(cell)), "%.5f" % distance, str(tariff)])
		origin = id
	table.close()
	var record := {"departure": Catalog.HOME_SYSTEM, "endpoint": origin, "jumps": hops, "between_sectors": hops - 1,
		"radio_neighbors_checked": hops, "jump_candidates_checked": hops, "total_light_years": total, "peak_fare": peak,
		"sum_of_fares_full_tank": fuel, "capacity": budget, "sha256_csv": FileAccess.get_sha256(output)}
	print(JSON.stringify(record))
	quit(int(hops != 3134 or origin != Catalog.GALAXY_CENTER_SYSTEM))


func _core_path(center: Vector2i) -> Array[Vector2i]:
	# Empty sectors rule out a single straight corridor. Search only cardinal
	# steps that approach the core, backtracking at holes in the star field.
	var path: Array[Vector2i] = [Vector2i.ZERO]
	var visited := {Vector2i.ZERO: true}
	while not path.is_empty():
		var current: Vector2i = path.back()
		if current == center:
			break
		var delta := center - current
		var steps := [Vector2i(signi(delta.x), 0), Vector2i(0, signi(delta.y))]
		if absi(delta.y) > absi(delta.x):
			steps.reverse()
		for step: Vector2i in steps:
			var candidate := current + step
			if visited.has(candidate):
				continue
			visited[candidate] = true
			if Streamed.sector_count(candidate) > 0:
				path.append(candidate)
				break
		if path.back() == current:
			path.pop_back()
	return path
