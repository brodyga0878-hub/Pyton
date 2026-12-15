extends SceneTree
## Run once with each signed APK in the same isolated user-data directory.
## Seed the departure near a star for each of the two supported maps. The scan,
## observation, booking, departure, transit and charge are handled by the game.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Library := preload("res://scripts/voyage_library.gd")
const Session := preload("res://scripts/session_io.gd")
const Names := preload("res://scripts/sector_names.gd")
const Expedition := preload("res://scripts/deep_expedition.gd")
const SOL_ID := 5912 | (5412 << 13)
const CORE_ID := 4096 | (4096 << 13)
const EXAMPLES := {"lave": 44291861, "gateway": Names.GATEWAY_ID, "core": CORE_ID}
const Economy := preload("res://scripts/port_economy.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const HOME := Catalog.HOME_SYSTEM
const LEGACY := Vector2i(4000, 3200)
const MODERN := Vector2i(-60, -55)
const EDGES := [Vector2i(20, 0), Vector2i(21, 0), Vector2i(0, -20), Vector2i(0, -21)]
const COLONY := "user://old-colonies.json"
const SUN := "user://old-solar.json"
const REFERENCE := "user://reference.json"
const STEP := 1.0 / 60.0

var _checks := 0
var _failures: Array[String] = []
var _reference := {}
var _legacy_map := false
var _cell := Vector2i.ZERO
var _slot := ""
var _rim_save := ""
var _rim_zip := ""
var _transit_save := ""
var _transit_zip := ""
var _label := ""


func _select(legacy: bool) -> void:
	_legacy_map = legacy
	_cell = LEGACY if legacy else MODERN
	_label = "legacy" if legacy else "current"
	_slot = "Дальний сектор " + _label
	_rim_save = "user://old-" + _label + "-rim.json"
	_rim_zip = "user://old-" + _label + "-rim.zip"
	_transit_save = "user://old-" + _label + "-transit.json"
	_transit_zip = "user://old-" + _label + "-transit.zip"


func _fresh(legacy: bool) -> Flight:
	var f := Flight.new()
	if legacy:
		var old := f.snapshot()
		old.galaxy_layout = 1
		_expect(f.restore(old) and f.legacy_galaxy(), "0.152 supports an explicit preserved legacy layout")
	return f


func _initialize() -> void:
	var flags := Array(OS.get_cmdline_user_args())
	var version := str(ProjectSettings.get_setting("application/config/version"))
	if _expect(flags.size() == 2 and int(flags[1]) == Flight.SAVE_SCHEMA, "Check actual save schema"):
		if flags[0] == "--old":
			if _expect(version == "0.152.0", "Verify previous version identity"):
				_prepare_home()
				for legacy in [true, false]:
					_select(legacy)
					_prepare_rim()
				_prepare_colonies()
				_prepare_solar()
				_prepare_bridge()
				_prepare_examples()
				_prepare_voyages()
				_prepare_warehouses()
				_prepare_sol_supply()
				var history := _prepare_history()
				var measurements := _reference.duplicate()
				measurements["history"] = history
				measurements["catalog"] = _measure_systems()
				_expect(Session.save_state(measurements, REFERENCE) == OK, "Persist reference measurements from the old package")
				print("Original measurements ", JSON.stringify(_reference, "", true, true))
		elif flags[0] == "--new":
			if _expect(version == "0.153.0", "Verify upgraded version identity"):
				_reference = Session.load_single_state(REFERENCE)
				if _expect(_reference.has_all(["near", "home", "current", "legacy", "ports", "solar", "edges", "history", "catalog", "bridge", "examples", "voyages", "warehouses", "sol_supply"]), "Read the old control data"):
					_resume_home()
					_resume_history()
					for legacy in [true, false]:
						_select(legacy)
						_resume_rim()
						_resume_transit()
					_resume_colonies()
					_resume_solar()
					_resume_bridge()
					_resume_examples()
					_compare_systems()
					_resume_voyages()
					_resume_warehouses()
					_resume_sol_supply()
		else:
			_expect(false, "Supply --old or --new")
	for failure: String in _failures:
		printerr(failure)
	print("Save compatibility %s: %d checks, %d failures" % [version, _checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition


func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _legacy(f: Flight) -> bool:
	return bool(f.call("legacy_galaxy")) if f.has_method("legacy_galaxy") else true


func _chart(f: Flight, method: String, arg: Variant) -> Variant:
	var args := [arg]
	if f.has_method("legacy_galaxy"):
		args.append(_legacy(f))
	return Callable(Catalog, method).callv(args)


func _near_fingerprint(f: Flight) -> Dictionary:
	# A fixed order collapses all close positions to one reproducible signature.
	var count := 0
	var blocks := PackedStringArray()
	for y in range(-20, 21):
		for x in range(-20, 21):
			var sector := Vector2i(x, y)
			var ids: Array = _chart(f, "sector_system_ids", sector)
			ids.sort()
			var rows := []
			for id: int in ids:
				var p: Vector3 = _chart(f, "system_position3", id)
				if _chart(f, "sector_coordinates", id) != sector:
					_expect(false, "Inconsistent address in %s" % sector)
					return {}
				rows.append([id, p.x, p.y, p.z])
			count += ids.size()
			blocks.append(JSON.stringify([x, y, rows], "", true, true))
	return {"sectors": blocks.size(), "systems": count, "sha256": "\n".join(blocks).sha256_text()}


func _address(f: Flight, id: int) -> Dictionary:
	var p: Vector3 = _chart(f, "system_position3", id)
	var sector: Vector2i = _chart(f, "sector_coordinates", id)
	return {"id": id, "position": [p.x, p.y, p.z], "sector": [sector.x, sector.y],
		"star": Catalog.star_for(id), "name": Catalog.system(id).name}


func _route(f: Flight) -> Dictionary:
	var route := f.planned_route()
	if not route.available:
		return {}
	return {"here": _address(f, f.system_id), "there": _address(f, f.jump_target),
		"goal": _address(f, int(route.goal)), "path": route.path, "distance": route.distance, "fuel": route.fuel,
		"known": f.known_systems().size(), "time": route.seconds}


func _save_report(f: Flight, path: String) -> bool:
	var journal := Session.new()
	journal.trace("upgrade_voyage", {"origin": f.system_id, "target": f.jump_target})
	var result := journal.export_report(f.snapshot(), path)
	return result.ok and result.includes_flight_state and result.flight_state_source == "live" and FileAccess.file_exists(path)


func _prepare_home() -> void:
	var f := Flight.new()
	if not _expect(f.docked == 0 and f.system_id == HOME and f.scan_galaxy(), "Home port radio discovery"):
		return
	var goal := -1
	for id: int in f.known_systems():
		if Catalog.is_extended_system(id) and f.jump_tariff(HOME, id) <= f.ship.active_jump_fuel():
			goal = id
			break
	if not _expect(goal >= 0 and f.plan_route(goal) and f.planned_route().goal == goal, "Plan a home route to a generated system"):
		return
	_reference["home"] = _route(f)
	_reference["near"] = _near_fingerprint(f)
	_expect(Session.save_state(f.snapshot()) == OK, "Save course in the normal auto-save slot")


func _prepare_rim() -> void:
	var first := Catalog.sector_system_ids(_cell, _legacy_map)
	var second := Catalog.sector_system_ids(_cell + Vector2i.RIGHT, _legacy_map)
	if not _expect(not first.is_empty() and not second.is_empty(), "Locate two occupied sectors in " + _label + " layout"):
		return
	var origin := first[0]
	var destination := second[0]
	var f := _fresh(_legacy_map)
	f._launch()
	f.system_id = origin
	f.cartography.mark_discovered(origin, f.orbit_time)
	f.target = Catalog.star_for(origin)
	f.velocity = f.target_velocity(f.target)
	f.position = f.target_position(f.target) + Vector3.UP * (float(Catalog.site(f.target).radius) + 115.0)
	if not _expect(f.survey_action(f.target) and f.body_dossier(f.target).known, "Record an actual stellar survey on the old rim"):
		return
	if not _expect(f.scan_galaxy() and f.system_known(destination) and f.plan_route(destination)
			and f.jump_target == destination and f.planned_route().distance == 8.0,
			"Discover and plan the ordinary eight-light-year jump across sector boundaries"):
		return
	_reference[_label] = {"route": _route(f), "layout": f.snapshot().galaxy_layout}
	_expect(_legacy(f) == _legacy_map, "Prior flight uses its intended galaxy layout")
	var snapshot := f.snapshot()
	if not _expect(Flight.new().restore(_json(snapshot)) and Session.save_state(snapshot, _rim_save) == OK
			and Library.create_slot(_slot, snapshot).get("ok", false), "Create a validated distant save and named library voyage"):
		return
	_expect(_save_report(f, _rim_zip), "Create a distant diagnostic ZIP with a live course")
	f.yaw = 0.0
	f.pitch = PI * 0.5
	f.change_throttle(0.18)
	for tick in range(1500):
		if f.jump_status(destination).ok:
			break
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	var before := f.ship.active_jump_fuel()
	if not _expect(f.start_jump(), "Leave the stellar envelope and initiate a normal paid jump"):
		return
	for tick in range(240):
		if f.jump_progress_status().is_transit:
			break
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	var progress := f.jump_progress_status()
	if not _expect(progress.is_transit and progress.fare > 0 and f.ship.active_jump_fuel() == before - progress.fare,
			"Store a genuinely charged transit"):
		return
	_reference[_label]["paid"] = {"fuel": f.ship.active_jump_fuel(), "fare": progress.fare, "duration": progress.duration}
	_expect(Session.save_state(f.snapshot(), _transit_save) == OK and _save_report(f, _transit_zip), "Persist paid transit as JSON and ZIP")


func _ports(f: Flight) -> Array:
	var result := []
	for faction: Dictionary in f.faction_strategy_status():
		for port: int in faction.completed_ports:
			var system := Catalog.system_of_site(port)
			result.append({"id": port, "owner": f.factions.owner(system), "system": system,
				"opened": f._faction_strategy.commissioned_at(system)})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	return result


func _prepare_colonies() -> void:
	var f := Flight.new()
	f._advance_world_calendar(14400.0)
	_reference["ports"] = _ports(f)
	_expect(_reference.ports.size() == 5 and f.industrial_development_status().upgrades.size() == 5
		and Session.save_state(f.snapshot(), COLONY) == OK, "Persist all five commissioned and upgraded stations")


func _prepare_solar() -> void:
	var f := Flight.new()
	f.start_solar_voyage()
	_reference["solar"] = _address(f, f.system_id)
	_expect(f.target == Catalog.SOLAR_EARTH and Session.save_state(f.snapshot(), SUN) == OK and _save_report(f, "user://old-solar.zip"), "Save the Earth approach with its Sol address")


func _prepare_history() -> Array:
	# Each independent save is at the original dock. Only one past discovery differs.
	var controls := []
	_reference["edges"] = []
	for legacy in [true, false]:
		for sector: Vector2i in EDGES:
			var f := _fresh(legacy)
			var id := -1
			for candidate: int in Catalog.sector_system_ids(sector, legacy):
				if Catalog.is_extended_system(candidate):
					id = candidate
					break
			if not _expect(id >= 0 and f.cartography.mark_discovered(id, f.orbit_time)
					and Flight.new().restore(_json(f.snapshot())), "Old game accepts a discovery in %s" % sector):
				return []
			controls.append(f.snapshot())
			_reference.edges.append({"id": id, "sector": [sector.x, sector.y], "legacy": legacy})
	return controls


func _resume_history() -> void:
	if not _expect(_reference.history.size() == 2 * EDGES.size() and _reference.edges.size() == 2 * EDGES.size(),
			"Read all old atlas boundary controls"):
		return
	for index in range(_reference.history.size()):
		var f := Flight.new()
		var sector: Vector2i = EDGES[index % EDGES.size()]
		var id := int(_reference.edges[index].id)
		var legacy := bool(_reference.edges[index].legacy)
		var state: Dictionary = _reference.history[index]
		if not _expect(f.restore(state) and f.system_id == HOME and f.docked == 0 and f.system_known(id),
				"Read home dock and one old atlas item in %s" % sector):
			continue
		_expect(_legacy(f) == legacy and f.snapshot().galaxy_layout == (1 if legacy else 2)
			and _chart(f, "sector_coordinates", id) == sector and _json(f.snapshot().cartography) == state.cartography,
			"An existing discovery in %s keeps layout %d at the original dock" % [sector, 1 if legacy else 2])


func _resume_home() -> void:
	var f := Flight.new()
	if not _expect(Session.load_valid_state(Session.SAVE_PATH, f.restore) == Session.LoadResult.PRIMARY,
			"Load a genuine prior home autosave with no fallback"):
		return
	_expect(not _legacy(f) and f.snapshot().galaxy_layout == 2, "Home-only flight retains the current chart")
	var previous := Session.load_single_state(Session.SAVE_PATH)
	_expect(f.docked == 0 and f.system_id == HOME and _json(_route(f)) == _reference.home
		and _json(f.snapshot().cartography) == previous.cartography, "Keep course, distance and all home discoveries")
	var near := _near_fingerprint(f)
	_expect(_json(near) == _reference.near, "Preserve IDs and exact positions in all 1,681 close sectors")
	_expect(Flight.new().restore(_json(f.snapshot())), "Re-save the migrated home voyage")


func _resume_rim() -> void:
	var old := Session.load_single_state(_rim_save)
	var f := Flight.new()
	if not _expect(f.restore(old), "Read the old outer-rim position and route"):
		return
	_expect(_legacy(f) == _legacy_map and f.snapshot().galaxy_layout == _reference[_label].layout, "The distant voyage keeps the original chart")
	_expect(_json(_route(f)) == _reference[_label].route and f.jump_target == int(old.jump_target),
		"Match the actual previous rim coordinates, names, IDs, travel time and fare")
	_expect(_chart(f, "sector_coordinates", f.system_id) == _cell and f.system_id in _chart(f, "sector_system_ids", _cell)
		and f.jump_target in _chart(f, "sector_system_ids", _cell + Vector2i.RIGHT), "Find both saved systems in their original sectors")
	_expect(_json(f.snapshot().cartography) == old.cartography and f.body_dossier(f.target).known,
		"Preserve scanner epochs and old outer-rim observation")
	var fresh := Flight.new()
	_expect(not _legacy(fresh) and fresh.snapshot().galaxy_layout == 2 and _legacy(f) == _legacy_map, "A fresh chart cannot change the active rim chart")
	_expect(_json(_route(f)) == _reference[_label].route, "The original rim course still resolves while a new flight coexists")
	var state := f.snapshot()
	var named := Flight.new()
	var slots := Library.list_slots().filter(func(entry: Dictionary) -> bool: return entry.name == _slot)
	_expect(slots.size() == 1 and Library.load_slot(str(slots[0].id), named.restore)
		and named.snapshot() == state, "Recover the same complete state from the named slot")
	var from_zip := Flight.new()
	_expect(Import.load_report(_rim_zip, from_zip.restore) == OK and from_zip.snapshot() == state, "Recover the same state and route from a ZIP")
	var saved := Flight.new()
	_expect(saved.restore(_json(state)) and _json(_route(saved)) == _reference[_label].route,
		"Re-saving the distant voyage retains the coordinates and target")
	var through_zip := Flight.new()
	_expect(_save_report(saved, "user://new-" + _label + "-rim.zip") and Import.load_report("user://new-" + _label + "-rim.zip", through_zip.restore) == OK
		and _json(_route(through_zip)) == _reference[_label].route, "A new ZIP preserves the old route on another cold launch")


func _resume_transit() -> void:
	var old := Session.load_single_state(_transit_save)
	var f := Flight.new()
	if not _expect(f.restore(old), "Load the old paid transition without recalculating it on the new chart"):
		return
	_expect(_legacy(f) == _legacy_map and f.snapshot().galaxy_layout == _reference[_label].layout, "Paid transit retains the same chart as departure")
	var progress := f.jump_progress_status()
	_expect(progress.is_transit and progress.fare == _reference[_label].paid.fare and progress.duration == _reference[_label].paid.duration
		and f.ship.active_jump_fuel() == _reference[_label].paid.fuel, "Retain the original charge, balance and travel time")
	var cold := Flight.new()
	if not _expect(Import.load_report(_transit_zip, cold.restore) == OK and cold.snapshot() == f.snapshot(),
			"The paid ZIP and JSON agree"):
		return
	for tick in range(240):
		if cold.jump_seconds_left <= 0.0:
			break
		cold.update(STEP, Vector2.ZERO, 0.0, false, false)
	_expect(_json(_address(cold, cold.system_id)) == _reference[_label].route.there and cold.jump_target == -1
		and not cold.jump_progress_status().active and cold.ship.active_jump_fuel() == _reference[_label].paid.fuel,
		"Finish exactly at the original destination with no second fare")
	_expect(Flight.new().restore(_json(cold.snapshot())), "The arrival can be saved and loaded again")


func _resume_colonies() -> void:
	var f := Flight.new()
	var old := Session.load_single_state(COLONY)
	if not _expect(f.restore(old), "Restore the five-station strategy"):
		return
	_expect(_network_fresh(f), "First load with five commissioned ports must not replay old supply rounds")
	var strategy: Dictionary = _json(f.snapshot().faction_strategy)
	_expect(strategy.projects.size() == 5 and strategy.projects == old.faction_strategy.projects,
		"Keep all five projects and their exact shipment history")
	_expect(_json(_ports(f)) == _reference.ports and _json(f.snapshot().industrial_development) == old.industrial_development,
		"Original owners, opening times and upgrade history survive")
	_expect(_json(f.snapshot().state_finance) == old.state_finance and _json(f.snapshot().trade_ledger) == old.trade_ledger
		and f.credits == old.credits and _json(f.snapshot().market) == old.market, "No retroactive charges or receipts at restore time")
	for member: Dictionary in strategy.factions:
		var original: Dictionary = old.faction_strategy.factions[int(member.id)]
		_expect(member.credits == original.credits and member.spent == original.spent and member.income == original.income,
			"Sponsor %d keeps the original balance and cumulative spending" % int(member.id))
	for row: Dictionary in _reference.ports:
		_expect(f.station_operational(int(row.id)), "Original port %d is accessible" % int(row.id))
	var next := Flight.new()
	if not _expect(next.restore(_json(f.snapshot())) and _json(_ports(next)) == _reference.ports, "Re-save before continuing the simulation"):
		return
	next._advance_world_calendar(3600.0)
	var ports := _ports(next)
	print("Settlements after 1h ", JSON.stringify({"epoch": next.orbit_time, "ports": ports}, "", true, true))
	_expect(ports.size() == 5 and _json(ports) == _reference.ports
		and Flight.new().restore(_json(next.snapshot())), "Advance the economy, retain the five ports and cold-load the result")


func _resume_solar() -> void:
	var f := Flight.new()
	_expect(f.restore(Session.load_single_state(SUN)) and f.system_id == Catalog.SOLAR_SYSTEM
		and f.target == Catalog.SOLAR_EARTH and _address_equal(_address(f, f.system_id), _reference.solar),
		"Resolve the unchanged Solar ID and the selected Earth body after distant saves")

	var cold := Flight.new()
	_expect(Import.load_report("user://old-solar.zip", cold.restore) == OK and cold.snapshot() == f.snapshot(),
		"Earth voyage agrees between the old JSON and ZIP")
	_expect(Flight.new().restore(_json(cold.snapshot())), "Re-save the migrated Earth approach")


func _address_equal(left: Dictionary, right: Dictionary) -> bool:
	# Names can be localized in the new catalogue. Compare identity by stable key.
	var a := left.duplicate()
	var b := right.duplicate()
	a.erase("name")
	b.erase("name")
	return _json(a) == _json(b)


func _live_id(source_id: int) -> int:
	if source_id == SOL_ID:
		return Catalog.SOLAR_SYSTEM
	var cell := Vector2i(source_id & 8191, (source_id >> 13) & 8191) - Catalog.Density.OFFSET
	var choices := Catalog.StreamedGalaxy.sector_ordinals(cell)
	var slot := source_id >> 26
	return Catalog.SYSTEM_COUNT + choices[slot] if choices.size() > slot else -1


func _locate(system: int) -> Flight:
	var pilot := Flight.new()
	pilot.system_id = system
	pilot.cartography.mark_discovered(system, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = Catalog.star_for(system)
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	pilot.velocity = pilot.target_velocity(pilot.target)
	return pilot


func _array(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _measure_systems() -> Array:
	var result := []
	var addresses := Names.exact_names().keys()
	addresses.append_array([Names.GATEWAY_ID, CORE_ID])
	var sites := 0
	for key: int in addresses:
		var id := _live_id(key)
		if not _expect(id >= 0 and Catalog.sector_reference(id).get("id", -1) == key,
				"Resolve prior DOS address %d" % key):
			continue
		var f := _locate(id)
		var entries := []
		for site: int in f.local_targets():
			var here := Catalog.site(site)
			entries.append([site, here.kind, _array(f.target_position(site)), _array(f.target_velocity(site)),
				here.get("dos_index", 0), here.get("dos_name", ""), f.station_operational(site)])
		sites += entries.size()
		result.append({"dos": key, "address": _address(f, id), "sites": entries})
	_expect(result.size() == 119 and sites == 2157, "Original catalogue count matches release 0.152.0")
	return result


func _compare_systems() -> void:
	var total := 0
	var old_total := 0
	var ports := 0
	var changes := 0
	var samples := {}
	for record: Dictionary in _reference.catalog:
		var id := int(record.address.id)
		if not _expect(id == _live_id(int(record.dos)) and Catalog.sector_reference(id).get("id", -1) == int(record.dos),
				"Keep DOS address %d and campaign ID %d" % [record.dos, id]):
			continue
		var f := _locate(id)
		var address := _address(f, id)
		_expect(_address_equal(address, record.address), "Preserve sector coordinates and star at %d" % id)
		changes += int(address.name != record.address.name)
		var current := f.local_targets()
		var count := 0
		var unique := {}
		for key: int in current:
			var valid := Catalog.is_site_id(key) and Catalog.system_of_site(key) == id and not unique.has(key)
			_expect(valid, "Unique resolvable local target %d at %d" % [key, id])
			if valid:
				unique[key] = true
				count += int(f.station_operational(key))
		for row: Array in record.sites:
			var key := int(row[0])
			_expect(key in current and Catalog.site(key).kind == row[1] and _json(_array(f.target_position(key))) == row[2]
				and _json(_array(f.target_velocity(key))) == row[3]
				and Catalog.site(key).get("dos_index", 0) == row[4] and Catalog.site(key).get("dos_name", "") == row[5]
				and f.station_operational(key) == row[6], "Old target ID, kind, position, velocity, DOS row and service at %d / %d" % [id, key])
		total += current.size()
		old_total += record.sites.size()
		ports += count
		if int(record.dos) == SOL_ID or int(record.dos) in EXAMPLES.values():
			samples[str(int(record.dos))] = {"id": id, "old_name": record.address.name, "name": address.name, "targets": current.size(),
				"prior_targets": record.sites.size(), "active_ports": count}
	_expect(_reference.catalog.size() == 119 and old_total == 2157, "All 119 prior-system controls present")
	print("Historical targets ", JSON.stringify({"systems": _reference.catalog.size(), "prior_targets": old_total,
		"targets": total, "ports": ports, "updated_names": changes, "examples": samples}, "", true, true))


func _prepare_examples() -> void:
	_reference["examples"] = {}
	for label: String in EXAMPLES:
		var id := _live_id(EXAMPLES[label])
		var f := _locate(id)
		var body := -1
		for target: int in f.local_targets():
			if Catalog.site(target).kind == "planet":
				body = target
				break
		if not _expect(body >= 0 and f.select_target(body), "Original planet target in " + label):
			continue
		_reference.examples[label] = {"id": id, "target": body, "position": _array(f.position), "velocity": _array(f.velocity)}
		var prefix := "user://old-" + label
		_expect(Session.save_state(f.snapshot(), prefix + ".json") == OK and _save_report(f, prefix + ".zip"),
			"Persist " + label + " planet approach in two old formats")


func _resume_examples() -> void:
	for label: String in EXAMPLES:
		var prior: Dictionary = _reference.examples[label]
		var prefix := "user://old-" + label
		var f := Flight.new()
		var cold := Flight.new()
		if not _expect(f.restore(Session.load_single_state(prefix + ".json")) and Import.load_report(prefix + ".zip", cold.restore) == OK
				and f.snapshot() == cold.snapshot(), "Same old JSON and ZIP pilot at " + label):
			continue
		_expect(f.target == int(prior.target) and f.system_id == int(prior.id) and f.system_known(f.system_id)
			and f.target in f.local_targets() and _json(_array(f.position)) == prior.position
			and _json(_array(f.velocity)) == prior.velocity, "Keep prior planet and ship coordinates at " + label)
		var saved := Flight.new()
		_expect(saved.restore(_json(f.snapshot())) and saved.snapshot() == f.snapshot(), "Round trip new save at " + label)


func _prepare_bridge() -> void:
	var f := Expedition.create()
	if not _expect(f != null and f.scan_deep_space(), "Seed an actual 0.152 expedition and scan"):
		return
	var target := Catalog.deep_exits(f.system_id)[0]
	if not _expect(f.plan_route(target) and f.start_jump(), "Depart through the first available bridge"):
		return
	for tick in range(360):
		if f.jump_progress_status().is_transit:
			break
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	var receipt := f.jump_progress_status()
	_expect(receipt.is_transit and f.jump_uses_bridge(), "Original game accepted and debited the bridge")
	_reference["bridge"] = {"target": target, "origin": f.system_id, "charge": receipt.fare, "time": receipt.duration,
		"reserve": f.ship.active_jump_fuel()}
	_expect(Session.save_state(f.snapshot(), "user://old-bridge.json") == OK and _save_report(f, "user://old-bridge.zip"),
		"Persist a live deep-space receipt")


func _resume_bridge() -> void:
	var f := Flight.new()
	var cold := Flight.new()
	if not _expect(f.restore(Session.load_single_state("user://old-bridge.json"))
			and Import.load_report("user://old-bridge.zip", cold.restore) == OK and f.snapshot() == cold.snapshot(),
			"Restore a paid deep-space jump from 0.152 JSON and ZIP"):
		return
	var receipt := f.jump_progress_status()
	var original: Dictionary = _reference.bridge
	_expect(f.system_id == original.origin and f.jump_target == original.target and receipt.is_transit and f.jump_uses_bridge()
		and receipt.fare == original.charge and receipt.duration == original.time and f.ship.active_jump_fuel() == original.reserve,
		"Preserve bridge fee, flight duration, destination and fuel")
	for tick in range(360):
		if cold.jump_seconds_left <= 0.0:
			break
		cold.update(STEP, Vector2.ZERO, 0.0, false, false)
	_expect(cold.system_id == original.target and cold.ship.active_jump_fuel() == original.reserve and not cold.jump_progress_status().active
		and Flight.new().restore(_json(cold.snapshot())), "No duplicate bridge charge on arrival")


# Let the original version create two actual journeys, with no repositioning,
# injected money or altered clocks. Stop twice during each journey.
func _advance(f: Flight, done: Callable, seconds: float) -> bool:
	for frame in range(ceili(seconds / STEP)):
		if done.call():
			return true
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	return done.call()


func _voyage_control(f: Flight) -> Dictionary:
	return {"system": f.system_id, "target": f.target, "docked": f.docked, "destination": f.jump_target,
		"position": _array(f.position), "velocity": _array(f.velocity), "credits": f.credits, "cargo": f.mining.cargo_amount("rations"),
		"rations_stock_lave": f.market.stock(Catalog.dos_target(Catalog.LAVE_SYSTEM, 3), "rations"),
		"fuel": f.ship.fuel, "jump_fuel": f.ship.jump_fuel, "hull": f.ship.hull, "time": f.orbit_time,
		"departing": f.departure_status().active, "autopilot": f.autopilot, "deliveries": f.deliveries,
		"contract": f.contract_route_id, "contract_destination": f.contract_destination,
		"contract_payment": f.contract_reward() if f.contract_stage == 1 else 0}


func _write_voyage(label: String, f: Flight) -> bool:
	var path := "user://old-" + label
	_reference.voyages[label] = _voyage_control(f)
	return _expect(Session.save_state(f.snapshot(), path + ".json") == OK and _save_report(f, path + ".zip"),
		"Persist a live voyage as JSON and a diagnostic ZIP " + label)


func _read_voyage(label: String) -> Flight:
	var path := "user://old-" + label
	var f := Flight.new()
	var cold := Flight.new()
	if not _expect(f.restore(Session.load_single_state(path + ".json")) and Import.load_report(path + ".zip", cold.restore) == OK
			and f.snapshot() == cold.snapshot(), "A genuine previous pilot agrees in JSON and diagnostic ZIP " + label):
		return null
	var snapshot := cold.snapshot()
	_expect(snapshot.schema == Flight.SAVE_SCHEMA and Flight.new().restore(_json(snapshot)),
		"Re-save the voyage under the new schema " + label)
	var actual: Dictionary = _json(_voyage_control(cold))
	var previous: Dictionary = _reference.voyages[label]
	# Both releases deliberately disengage powered assistance on restore.
	# Retain the course, then re-engage it through the public command.
	_expect(not cold.autopilot, "Restored pilot has manual control " + label)
	_expect(_network_fresh(cold), "Initial network does not backfill " + label)
	for key: String in previous:
		if key == "autopilot":
			continue
		_expect(actual[key] == previous[key], "Migrate %s / %s without changing its value" % [label, key])
	return cold


func _prepare_voyages() -> void:
	_reference["voyages"] = {}
	var trade := Lave.create()
	if not _expect(trade != null and trade.scan_galaxy() and trade.market_trade("rations", "buy", 2),
			"Buy two rations at Lave Station from the standard budget"):
		return
	var destination := -1
	for id: int in trade.known_systems():
		if Catalog.sector_reference(id).get("name") == "Diso":
			destination = id
			break
	if not _expect(destination >= 0 and trade.plan_jump(destination), "Plot a trade voyage from the Lave dock"):
		return
	if not _write_voyage("trade", trade):
		return
	if not _expect(trade.dock_action() and trade.departure_status().active, "Obtain actual departure clearance"):
		return
	if not _write_voyage("gate", trade):
		return
	var job := Flight.new()
	job.start_solar_voyage()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	if not _expect(job.select_target(london), "Select London at the ordinary Earth start"):
		return
	job.set_autopilot(true)
	if not _expect(_advance(job, func() -> bool: return not job.autopilot, 180.0) and job.docked == london,
			"Fly to London's surface pad"):
		return
	var offer := job.courier_offer()
	if not _expect(not offer.is_empty() and offer.allowed and job.accept_courier(offer.id),
			"Accept a courier order at the actual surface desk"):
		return
	if not _write_voyage("london", job):
		return
	if not _expect(job.dock_action() and _advance(job, func() -> bool: return job.docked < 0, 20.0)
			and job.select_target(job.contract_destination), "Depart the surface port under contract"):
		return
	job.set_autopilot(true)
	for tick in range(150):
		job.update(STEP, Vector2.ZERO, 0.0, false, false)
	_expect(job.autopilot and job.contract_stage == 1 and _write_voyage("courier", job),
		"Persist active courier flight before delivery")


func _resume_voyages() -> void:
	var result := {}
	var trade := _read_voyage("trade")
	if not _expect(trade != null and trade.station_services_available() and trade.mining.cargo_amount("rations") == 2,
			"Resume the Lave dock with cargo and services"):
		return
	var gate := _read_voyage("gate")
	if not _expect(gate != null and gate.departure_status().active and not gate.station_services_available()
			and _advance(gate, func() -> bool: return gate.docked < 0, 20.0), "Leave an existing clearance without a second order"):
		return
	var destination := gate.jump_target
	var arrival := Catalog.dos_target(destination, 3)
	var before := gate.ship.jump_fuel
	var fare := gate.jump_tariff(gate.system_id, destination)
	gate.change_throttle(0.18)
	if not _expect(_advance(gate, func() -> bool: return gate.jump_status(destination).ok, 25.0)
			and gate.start_jump() and _advance(gate, func() -> bool: return gate.system_id == destination, 7.0)
			and gate.ship.jump_fuel == before - fare and gate.select_target(arrival), "Enter Diso on the planned course"):
		return
	gate.set_autopilot(true)
	if not _expect(_advance(gate, func() -> bool: return not gate.autopilot, 240.0)
			and gate.docked == arrival and gate.station_services_available(), "Reach the chosen station after the upgrade"):
		return
	var quote := gate.market_quote("rations", "sell", 2)
	var starting := gate.credits
	if not _expect(quote.ok and gate.market_trade("rations", "sell", 2) and gate.mining.cargo_amount("rations") == 0
			and gate.credits > starting and Flight.new().restore(_json(gate.snapshot())), "Sell precisely the retained cargo and re-save"):
		return
	result["diso"] = {"port": Catalog.site(arrival).dos_name, "credits": gate.credits, "sale": gate.credits - starting,
		"fare": fare, "hull": gate.ship.hull}
	var london := _read_voyage("london")
	if not _expect(london != null and london.docked == Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
			and london.contract_stage == 1 and london.station_services_available(), "Keep the accepted London courier order"):
		return
	var f := _read_voyage("courier")
	if not _expect(f != null and not f.autopilot and _reference.voyages.courier.autopilot and f.target == london.contract_destination,
			"Resume the saved flight with manual controls and its original navigation target"):
		return
	f.set_autopilot(true)
	if not _expect(f.autopilot and f.contract_destination == london.contract_destination
			and _advance(f, func() -> bool: return not f.autopilot, 240.0) and f.docked == london.contract_destination,
			"Resume the autopilot approach at the contracted destination"):
		return
	var credits := f.credits
	var reward := london.contract_reward()
	var count := f.deliveries
	if not _expect(f.contract_action() and f.credits == credits + reward and f.deliveries == count + 1,
			"Pay exactly the old courier reward, once"):
		return
	var check := Flight.new()
	_expect(check.restore(_json(f.snapshot())) and check.credits == f.credits and check.deliveries == f.deliveries,
		"Keep earnings and delivery count after a new-format save")
	result["london_delivery"] = {"port": Catalog.site(f.docked).dos_name, "credits": f.credits,
		"reward": reward, "deliveries": f.deliveries, "hull": f.ship.hull}
	print("Migrated voyages ", JSON.stringify(result, "", true, true))


const EXPECT_PIRACY := true


func _network_fresh(f: Flight) -> bool:
	var state := f.snapshot()
	if state.has("piracy") != EXPECT_PIRACY:
		return false
	if not state.has("supply_network") or not f.has_method("supply_status"):
		return false
	if not state.supply_network is Dictionary:
		return false
	for region: Dictionary in state.supply_network.values():
		if region.get("rounds", -1) != 0:
			return false
	var network: Dictionary = f.call("supply_status")
	if not f.station_services_available() or not Catalog.is_dos_site(f.docked):
		return network.get("available", true) == false
	return network.get("available", false) and network.get("rounds", -1) == 0


func _warehouses(f: Flight) -> Array:
	var result := []
	for id in range(Catalog.FIRST_DOS_SITE, Catalog.FIRST_DOS_SITE + Catalog.DosFlight.Index.COUNT):
		if Catalog.is_port(id):
			result.append(id)
	return result


func _prepare_warehouses() -> void:
	# Synthetic warehouse fixture. Let the previous game advance four hours
	# at home, then place the pilot at the Lave berth before its first round.
	var f := Flight.new()
	f._advance_world_calendar(14400.0)
	f._port_account.leave()
	f.system_id = Catalog.LAVE_SYSTEM
	f.cartography.mark_discovered(f.system_id, f.orbit_time)
	f.docked = Catalog.dos_target(f.system_id, Lave.STATION_ROW)
	f.target = f.docked
	f._port_account.anchor(f.docked, f.orbit_time)
	f._hold_docked_pose()
	f.credits = Lave.STARTING_CREDITS
	if not _expect(f != null and f.market_trade("rations", "buy", 2), "Real Lave debit in the market migration fixture"):
		return
	var sites := _warehouses(f)
	var addresses := {}
	for site: int in sites:
		var id := Catalog.system_of_site(site)
		if not f.system_known(id):
			f.cartography.mark_discovered(id, f.orbit_time)
		addresses[id] = true
	if not _expect(sites.size() == 330 and addresses.size() == 73 and Economy.GOODS.size() == 33,
			"Resolve the prior 330 DOS ports and all 33 commodities"):
		return
	# Synthetic stock stress fixture after four simulated hours. The old
	# market API writes legal non-default inventory, including 0 and 96.
	var count := 0
	var limit := Economy.MAX_STOCK
	for port: int in sites:
		var no := 0
		if not _expect(f.station_operational(port), "Old port is active %d" % port):
			return
		for good: String in Economy.GOODS:
			var before := f.market.stock(port, good)
			var wanted := [0, limit, 1, limit - 1, 13, 52][(port + no) % 6] as int
			if wanted == before:
				wanted = (wanted + 1) % (limit + 1)
			if not f.market.change_stock(port, good, wanted - before) or f.market.stock(port, good) != wanted:
				_expect(false, "Old market rejects %s at %d" % [good, port])
				return
			count += 1
			no += 1
	var state := f.snapshot()
	var check := Flight.new()
	if not _expect(count == 10890 and state.has("supply_network") and not state.has("piracy") and check.restore(_json(state))
			and check.market.snapshot() == f.market.snapshot(), "Check the old non-default inventories before export"):
		return
	_reference["warehouses"] = {"goods": Economy.GOODS, "ports": sites.size(), "systems": addresses.size(),
		"overrides": count, "elapsed": f.orbit_time, "credits": f.credits}
	_expect(Session.save_state(state, "user://old-warehouses.json") == OK and _save_report(f, "user://old-warehouses.zip"),
		"Persist the previous game's entire DOS market fixture")


func _resume_warehouses() -> void:
	var f := Flight.new()
	var old := Session.load_single_state("user://old-warehouses.json")
	var cold := Flight.new()
	if not _expect(old.has("supply_network") and not old.has("piracy") and f.restore(old)
			and Import.load_report("user://old-warehouses.zip", cold.restore) == OK and cold.snapshot() == f.snapshot(),
			"New package reads the authentic JSON and ZIP with all DOS inventories"):
		return
	var state: Dictionary = _json(f.snapshot())
	for key: String in ["credits", "market", "market_contacts", "trade_ledger", "state_finance", "orbit_time", "deliveries", "freight", "supply_network"]:
		_expect(state[key] == old[key], "No offline settlement for the old " + key)
	var ref: Dictionary = _reference.warehouses
	var sites := _warehouses(f)
	if not _expect(sites.size() == ref.ports and Economy.GOODS == ref.goods and f.mining.cargo_amount("rations") == 2,
			"Preserve the visible goods and pilot cargo after four hours"):
		return
	var counts := {}
	var compared := 0
	for site: int in sites:
		var key := str(site)
		if not _expect(f.station_operational(site) and old.market.has(key), "Preserve initial port %d" % site):
			return
		for good: String in ref.goods:
			var stock := f.market.stock(site, good)
			if not old.market[key].has(good) or stock != int(old.market[key][good]) or cold.market.stock(site, good) != stock:
				_expect(false, "Migrated inventory differs for %s / %d" % [good, site])
				return
			compared += 1
			if stock in [0, Economy.MAX_STOCK]:
				counts[str(stock)] = int(counts.get(str(stock), 0)) + 1
	_expect(compared == ref.overrides and counts.size() == 2, "All 10,890 market entries include empty and full shelves")
	_expect(_network_fresh(f) and _network_fresh(cold), "Do not apply retroactive supply rounds via JSON or ZIP")
	var saved := Flight.new()
	if not _expect(saved.restore(state) and _network_fresh(saved) and _json(saved.snapshot()) == state,
			"A second load preserves the starting network epoch and all old assets"):
		return
	var report := {"ports": sites.size(), "systems": ref.systems, "goods": ref.goods.size(), "overrides": compared,
		"extreme_stock_counts": counts, "elapsed": f.orbit_time, "credits": f.credits, "cargo": f.mining.cargo_amount("rations")}
	var status: Dictionary = f.call("supply_status")
	report["rounds_on_import"] = status.rounds
	report["available_at_lave"] = status.available
	_expect(status.available, "Network is available at the migrated Lave berth")
	# Advance by the game clock to one second before the first supply event.
	# With the pilot still at the original berth, only the active region
	# should begin a new round. No past rounds can be retroactively applied.
	f._advance_world_calendar(Economy.SUPPLY_INTERVAL - 1.0)
	f._hold_docked_pose()
	var before: Dictionary = f.call("supply_status")
	_expect(before.get("rounds", -1) == 0, "No round one second before the next market period")
	f._advance_world_calendar(1.0)
	f._hold_docked_pose()
	var after: Dictionary = f.call("supply_status")
	if not _expect(after.get("rounds", -1) == 1, "Exactly one round at the first new market tick"):
		return
	var resumed := Flight.new()
	if not _expect(_save_report(f, "user://new-supply.zip")
			and Import.load_report("user://new-supply.zip", resumed.restore) == OK
			and _json(resumed.snapshot().supply_network) == _json(f.snapshot().supply_network)
			and resumed.credits == f.credits and resumed.market.snapshot() == f.market.snapshot(),
			"Retain the first active supply turn, cash and stocks through a new diagnostic ZIP"):
		return
	resumed._advance_world_calendar(1.0)
	var reread: Dictionary = resumed.call("supply_status")
	_expect(reread.get("rounds", -1) == 1, "Restoring the first shift does not replay a market period")
	report["rounds_before_tick"] = before.rounds
	report["rounds_after_tick"] = after.rounds
	report["rounds_after_reopen"] = reread.rounds
	report["interval"] = Economy.SUPPLY_INTERVAL
	print("Supply migration ", JSON.stringify(report, "", true, true))


# A second control uses a regular flight and actual Sol bookings, without
# editing the stock or hand-building routes. Calculate both checkpoints in
# the prior APK. The old second checkpoint is a reference, never a save.
func _sol_control(f: Flight) -> Dictionary:
	var region: Dictionary = f.supply_network.snapshot()[str(Catalog.SOLAR_SYSTEM)]
	var quantity := 0
	var escrow := 0
	for order: Dictionary in region.routes:
		quantity += int(order.quantity)
		escrow += int(order.sale)
	var inventories := {}
	for key: String in region.ports:
		var goods := {}
		for good: String in Economy.GOODS:
			goods[good] = f.market.stock(int(key), good)
		inventories[key] = goods
	return {"system": f.system_id, "berth": f.docked, "elapsed": f.orbit_time,
		"credits": f.credits, "rounds": region.rounds, "households": region.households,
		"carrier": region.carrier, "profit": region.profit, "shipments": region.shipments,
		"routes": region.routes.size(), "quantity": quantity, "escrow": escrow,
		"ports": region.ports.size(), "stock_counts": region.ports.size() * Economy.GOODS.size(),
		"network_sha256": JSON.stringify(region, "", true, true).sha256_text(),
		"inventory_sha256": JSON.stringify(inventories, "", true, true).sha256_text()}


func _sol_tick(f: Flight) -> void:
	f._advance_world_calendar(float(f.supply_status().next_in))
	f._hold_docked_pose()


func _prepare_sol_supply() -> void:
	var f := Flight.new()
	f.start_solar_voyage()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	if not _expect(f.select_target(london), "Target the London pad for the active Sol supply test"):
		return
	f.set_autopilot(true)
	if not _expect(_advance(f, func() -> bool: return not f.autopilot, 180.0)
			and f.docked == london and f.supply_status().available, "Reach an active Sol terminal in the old build"):
		return
	var ready := false
	for turn in range(24):
		_sol_tick(f)
		var status := f.supply_status()
		if status.shipments > 0 and not status.routes.is_empty() and status.routes.any(
				func(order: Dictionary) -> bool: return order.turns == 1):
			ready = true
			break
	if not _expect(ready, "Observe settled, pending and due cargo in the old build"):
		return
	var state := f.snapshot()
	var before := _sol_control(f)
	if not _expect(not state.has("piracy") and before.escrow > 0 and before.quantity > 0
			and Session.save_state(state, "user://old-sol-supply.json") == OK and _save_report(f, "user://old-sol-supply.zip"),
			"Save previously dispatched lots and their escrow as real JSON and diagnostic ZIP"):
		return
	_sol_tick(f)
	var after := _sol_control(f)
	_expect(after.rounds == before.rounds + 1 and after.shipments > before.shipments,
		"Old package really settles at least one active shipment during the next shift")
	_reference["sol_supply"] = {"before": before, "after": after}


func _resume_sol_supply() -> void:
	var old := Session.load_single_state("user://old-sol-supply.json")
	var f := Flight.new()
	var cold := Flight.new()
	if not _expect(not old.has("piracy") and f.restore(old)
			and Import.load_report("user://old-sol-supply.zip", cold.restore) == OK
			and f.snapshot() == cold.snapshot() and f.supply_status().available,
			"Retain active supply via both JSON and ZIP"):
		return
	var state: Dictionary = _json(f.snapshot())
	var control: Dictionary = _reference.sol_supply
	if not _expect(state.schema == Flight.SAVE_SCHEMA and state.has("piracy") == EXPECT_PIRACY
			and (not EXPECT_PIRACY or state.piracy is Dictionary), "Migrate the schema and create piracy only on new save"):
		return
	for key: String in ["market", "credits", "freight", "orbit_time", "state_finance", "supply_network"]:
		_expect(state[key] == old[key], "Sol at import retains every entry in " + key)
	var before := _sol_control(f)
	if not _expect(_json(before) == control.before, "Preserve the exact cargo, history, escrow and all Sol stock at upgrade"):
		return
	var reopened := Flight.new()
	if not _expect(_save_report(f, "user://new-sol-supply.zip")
			and Import.load_report("user://new-sol-supply.zip", reopened.restore) == OK
			and _json(reopened.snapshot()) == state,
			"Diagnostic ZIP safely round-trips the migrated active schedule"):
		return
	var after := {}
	for pilot: Flight in [f, cold, reopened]:
		pilot._advance_world_calendar(float(pilot.supply_status().next_in) - 1.0)
		pilot._hold_docked_pose()
		var waiting := _sol_control(pilot)
		if not _expect(waiting.network_sha256 == before.network_sha256 and waiting.credits == before.credits,
				"No double settlement before the next shift"):
			return
		_sol_tick(pilot)
		after = _sol_control(pilot)
		_expect(_json(after) == control.after, "Sol stock, route details, settlement, escrow and cash follow the prior APK")
	var report := {"before": before, "after": after, "piracy_field": state.has("piracy"), "paths_checked": 3}
	print("Active Sol supply ", JSON.stringify(report, "", true, true))
