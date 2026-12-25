extends SceneTree
## The prior APK builds live saves without editing the pilot JSON. Each
## continuation restores the prior JSON and ZIP in the candidate process.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const MARS := 1764891747
const BASE := 1764890562
const OFFICE := 1764891732
const LABELS := ["Trade", "Factory", "Haven", "Patrol", "Guild"]
const CASES := ["cargo", "tip", "raid", "claim", "jump_base", "jump_mars", "jump_guild", "day", "week"]
const STEP := 1.0 / 60.0
const STABLE := ["credits", "system_id", "orbit_time", "docked", "landed_site", "galaxy_layout",
	"target", "jump_target", "ship", "combat", "military_drive", "mining", "crew", "cargo_pods",
	"turner", "dos_assignments", "wiccan_ware", "jump_transit", "ambient", "freight", "supply_network",
	"piracy", "law", "career", "state_finance", "cartography", "market", "pilot_roster", "underworld", "guild",
	"trade_director", "industrial_development", "trade_ledger", "thargoids", "diplomacy", "first_contact"]
var checks := 0
var failures: Array[String] = []
var checkpoints := {}
var continued := {}


func _initialize() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version"))
	var args := OS.get_cmdline_user_args()
	var schema := 95 if version == "0.162.0" else 96
	if _check(args.size() == 1 and args[0] == version and Flight.SAVE_SCHEMA == schema, "game version and schema"):
		if schema == 95:
			_build()
		else:
			for key: String in LABELS + CASES:
				_import(key)
	_check(checkpoints.size() == LABELS.size() + CASES.size(), "all snapshots")
	for message: String in failures:
		printerr("FAIL ", message)
	print("UPGRADE_RESULT ", JSON.stringify({"version":version, "schema":Flight.SAVE_SCHEMA, "checks":checks,
		"failures":failures.size(), "checkpoints":checkpoints, "continued":continued}))
	quit(int(not failures.is_empty()))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	return ok


func _load(stem: String) -> Flight:
	var pilot := Flight.new()
	var copy := Flight.new()
	if _check(Import.load_file(stem + ".json", pilot.restore).error == OK, "JSON " + stem) and \
			_check(Import.load_report(stem + ".zip", copy.restore) == OK, "ZIP " + stem):
		_check(pilot.snapshot() == copy.snapshot(), "same pilot from both formats " + stem)
	return copy  # Continue the pilot restored from the actual ZIP.


func _demo(name: String) -> Flight:
	return _load(OS.get_environment("ELITE_DEMO_ROOT").path_join(name))


func _summary(pilot: Flight) -> Dictionary:
	return {"system":pilot.system_id, "credits":pilot.credits, "model":pilot.ship.dos_model, "docked":pilot.docked,
		"clock_ms":roundi(pilot.orbit_time * 1000), "jump":pilot.jump_target, "contraband_t":pilot.underworld.tonnes(),
		"pirate_sales_t":pilot.underworld.bases.get(str(BASE),{}).get("sold",0), "claims":pilot.guild.claims,
		"trades":pilot.piracy.total, "seized_t":pilot.underworld.bases.get(str(BASE),{}).get("seized",0)}


func _save(pilot: Flight, key: String, previous := true) -> void:
	var stem := ("user://prior-" if previous else "user://current-") + key
	var state := pilot.snapshot()
	var out := Session.new().export_report(state, stem + ".zip")
	_check(out.ok and out.includes_flight_state and out.flight_state_source == "live", "report " + key)
	_check(Session.save_state(state, stem + ".json") == OK, "save " + key)
	var again := _load(stem)
	_check(_summary(again) == _summary(pilot), "cold replay " + key)
	if previous:
		checkpoints[key] = _summary(pilot)
	else:
		continued[key] = _summary(again)
		var loaded := again.snapshot()
		# Compare the encoded close time. Godot parses the JSON decimal
		# with a possible sub-microsecond difference from the live clock.
		if state.has("guild") and loaded.has("guild"):
			_check(absf(loaded.guild.closed_at - state.guild.closed_at) <= 0.000002, "guild payout time " + key)
			loaded.guild.closed_at = state.guild.closed_at
		for field: String in ["pilot_roster", "underworld", "guild", "trade_director", "company", "territory", "cartels", "hive_council"]:
			_check(loaded.get(field) == state.get(field), "persist " + field + " after continuation " + key)


func _tick(pilot: Flight) -> void:
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)


func _wait(sim: Flight, seconds: float) -> void:
	sim._advance_world_calendar(seconds)
	if sim.docked >= 0:
		sim._hold_docked_pose()


func _select(sim: Flight) -> bool:
	for i in 6:
		if sim.underworld._current(sim) == BASE:
			return true
		sim.underworld.act(sim, "next_base")
	return false


func _report(sim: Flight) -> void:
	_check(_select(sim) and sim.underworld.act(sim, "report_base"), "alert police")
	_check(not sim.underworld.act(sim, "report_base"), "no duplicate report")


func _raid(sim: Flight) -> void:
	_wait(sim, 300.0)
	var row: Dictionary = sim.underworld.bases[str(BASE)]
	_check(row.seized == 8 and row.closed == 2 and row.tip == 0, "eight tonnes confiscated, two shifts closed")


func _load_cargo(sim: Flight) -> void:
	var free := sim.mining.free_capacity()
	_check(sim.docked == BASE and sim.underworld.act(sim, "take_job") and sim.underworld.act(sim, "plot_job"), "Wolf 359 manifest")
	_check(sim.underworld.tonnes() == 4 and sim.mining.free_capacity() == free - 4 and not sim.underworld.act(sim, "take_job"),
		"four tonnes loaded once")


func _fight(sim: Flight) -> void:
	_check(sim.guild.hunting() and sim.docked == BASE and sim.dock_action(), "depart for warrant")
	for n in range(900):
		if sim.docked < 0:
			break
		_tick(sim)
	sim.change_throttle(0.10)
	for step in range(390):
		_tick(sim)
		if sim.ambient_status().hostile:
			break
	sim.change_throttle(-0.10)
	for n in range(360):
		var contact := sim.ambient_status()
		if not contact.hostile:
			break
		var facing := sim.position.direction_to(contact.position)
		sim.yaw = atan2(-facing.x, -facing.z)
		sim.pitch = asin(facing.y)
		if n == 0:
			_check(sim.guild.act(sim, "locate"), "lock Dirk Perry")
		if sim.fire_status().ok:
			sim.fire_action()
		_tick(sim)
	_check(sim.guild.status(sim).stage == "claim" and sim.guild.act(sim, "locate") and sim.jump_target == Catalog.SOLAR_SYSTEM,
		"defeat named pirate and plot return")


func _commit(sim: Flight, port: int) -> void:
	var goal := Catalog.system_of_site(port)
	if not _check(sim.jump_target == goal and Catalog.is_dos_site(port), "DOS destination " + str(port)):
		return
	if sim.docked >= 0:
		sim._launch()
		sim.position = sim.target_gate(Catalog.star_for(sim.system_id))
		sim.velocity = Vector3.ZERO
	var fuel := sim.ship.active_jump_fuel()
	if not _check(sim.start_jump(), "start jump " + str(port)):
		return
	for n in range(360):
		_tick(sim)
		if sim._jump_transit_duration > 0.0:
			break
	_check(sim._jump_transit_duration > 0.0 and sim._jump_paid_fare > 0 and sim.ship.active_jump_fuel() == fuel - sim._jump_paid_fare,
		"paid once on departure " + str(port))


func _finish(sim: Flight, port: int) -> void:
	var fuel := sim.ship.active_jump_fuel()
	_check(sim._jump_transit_duration > 0.0 and not sim.start_jump(), "no second jump")
	for n in range(360):
		if sim.jump_seconds_left <= 0.0:
			break
		_tick(sim)
	_check(sim.ship.active_jump_fuel() == fuel and sim.system_id == Catalog.system_of_site(port), "arrive on original fare")
	_check(sim.select_target(port) or sim.target == port, "select destination")
	sim._dock()
	_check(sim.docked == port and sim.station_services_available(), "DOS berth " + str(port))
	if port == MARS:
		var cash := sim.credits
		var free := sim.mining.free_capacity()
		_check(sim.underworld.act(sim, "deliver_job") and sim.credits == cash + 127 and sim.mining.free_capacity() == free + 4,
			"sell four tonnes to Mars High")
		_check(not sim.underworld.act(sim, "deliver_job") and sim.credits == cash + 127, "pay courier once")
	elif port == OFFICE:
		var cash := sim.credits
		_check(sim.guild.act(sim, "claim") and sim.credits == cash + 825 and sim.guild.earnings() == 1075, "return with proof")
		_check(not sim.guild.act(sim, "claim") and sim.credits == cash + 825, "pay bounty once")
	else:
		_load_cargo(sim)


func _build() -> void:
	for label: String in LABELS:
		var old := _demo(label)
		_save(old, label)
		match label:
			"Haven":
				_load_cargo(old)
				_save(old, "cargo")
				_commit(old, MARS)
				_save(old, "jump_mars")
			"Patrol":
				_report(old)
				_save(old, "tip")
				_raid(old)
				_save(old, "raid")
				var smuggler := _demo(label)
				_check(_select(smuggler) and smuggler.underworld.act(smuggler, "plot_base"), "route to Lomas Orbiter")
				_commit(smuggler, BASE)
				_save(smuggler, "jump_base")
			"Guild":
				_fight(old)
				_save(old, "claim")
				_commit(old, OFFICE)
				_save(old, "jump_guild")
			"Factory":
				_wait(old, 86400.0 - old.orbit_time)
				_save(old, "day")
				_wait(old, 604800.0 - old.orbit_time)
				_save(old, "week")


func _import(key: String) -> void:
	var stem := "user://prior-" + key
	var pilot := _load(stem)
	var old := Session.load_single_state(stem + ".json")
	var state: Dictionary = JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true))
	_check(old.schema == 95 and state.schema == 96, "save schema " + key)
	for field: String in STABLE:
		_check(old.get(field) == state.get(field), "unchanged " + field + " in " + key)
	for field: String in ["territory", "company", "cartels", "hive_council"]:
		_check(not state.has(field), "no historical " + field + " on import " + key)
	checkpoints[key] = _summary(pilot)
	if key in LABELS:
		var published := _demo(key)
		_check(published.snapshot() == pilot.snapshot(), "published ZIP and embedded JSON agree with old game " + key)
		pilot = published
	match key:
		"Trade":
			_check(pilot.piracy.routes.size() == 1 and pilot.piracy.routes[0].quantity == 8, "eight tonnes pending")
			_wait(pilot, 600.0)
			_check(pilot.piracy.total == 1, "settle Lave to Diso once")
		"Factory":
			var cash := pilot.supply_network.available_cash(MARS)
			_check(pilot.director.act(pilot, "collect_trade") and not pilot.director.act(pilot, "collect_trade")
				and pilot.credits == 49780 and cash - pilot.supply_network.available_cash(MARS) == 20, "collect once from factory")
		"Patrol":
			_report(pilot)
			_raid(pilot)
		"Haven", "cargo", "jump_mars":
			if key == "Haven":
				_load_cargo(pilot)
			if key != "jump_mars":
				_commit(pilot, MARS)
			_finish(pilot, MARS)
		"Guild", "claim", "jump_guild":
			if key == "Guild":
				_fight(pilot)
			if key != "jump_guild":
				_commit(pilot, OFFICE)
			_finish(pilot, OFFICE)
		"jump_base":
			_finish(pilot, BASE)
		"tip":
			_raid(pilot)
		"raid":
			_wait(pilot, 600.0)
			var row: Dictionary = pilot.underworld.bases[str(BASE)]
			_check(row.closed == 0 and row.seized == 8, "lift blockade without repeat confiscation")
		"day", "week":
			var before := int(pilot.industrial_development_status().rounds)
			_wait(pilot, 3600.0)
			_check(pilot.industrial_development_status().rounds == before + 1 and pilot.docked == MARS, "one fresh hour " + key)
			_check(pilot.director.act(pilot, "collect_trade") and not pilot.director.act(pilot, "collect_trade"), "profit " + key)
	_save(pilot,key,false)
