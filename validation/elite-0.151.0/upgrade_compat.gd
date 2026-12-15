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
		_expect(f.restore(old) and f.legacy_galaxy(), "0.150 supports an explicit preserved legacy layout")
	return f


func _initialize() -> void:
	var flags := Array(OS.get_cmdline_user_args())
	var version := str(ProjectSettings.get_setting("application/config/version"))
	if _expect(flags.size() == 2 and int(flags[1]) == Flight.SAVE_SCHEMA, "Check actual save schema"):
		if flags[0] == "--old":
			if _expect(version == "0.150.0", "Verify previous version identity"):
				_prepare_home()
				for legacy in [true, false]:
					_select(legacy)
					_prepare_rim()
				_prepare_colonies()
				_prepare_solar()
				_prepare_bridge()
				_prepare_examples()
				var history := _prepare_history()
				var measurements := _reference.duplicate()
				measurements["history"] = history
				measurements["catalog"] = _measure_systems()
				_expect(Session.save_state(measurements, REFERENCE) == OK, "Persist reference measurements from the old package")
				print("Original measurements ", JSON.stringify(_reference, "", true, true))
		elif flags[0] == "--new":
			if _expect(version == "0.151.0", "Verify upgraded version identity"):
				_reference = Session.load_single_state(REFERENCE)
				if _expect(_reference.has_all(["near", "home", "current", "legacy", "ports", "solar", "edges", "history", "catalog", "bridge", "examples"]), "Read the old control data"):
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
			entries.append([site, Catalog.site(site).kind, _array(f.target_position(site)), _array(f.target_velocity(site))])
		sites += entries.size()
		result.append({"dos": key, "address": _address(f, id), "sites": entries})
	_expect(result.size() == 119 and sites == 481, "Original catalogue count matches release 0.150.0")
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
				and _json(_array(f.target_velocity(key))) == row[3], "Old target ID, kind, position and velocity at %d / %d" % [id, key])
		total += current.size()
		old_total += record.sites.size()
		ports += count
		if int(record.dos) == SOL_ID or int(record.dos) in EXAMPLES.values():
			samples[str(int(record.dos))] = {"id": id, "old_name": record.address.name, "name": address.name, "targets": current.size(),
				"prior_targets": record.sites.size(), "active_ports": count}
	_expect(_reference.catalog.size() == 119 and old_total == 481, "All 119 prior-system controls present")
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
	if not _expect(f != null and f.scan_deep_space(), "Seed an actual 0.150 expedition and scan"):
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
			"Restore a paid deep-space jump from 0.150 JSON and ZIP"):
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
