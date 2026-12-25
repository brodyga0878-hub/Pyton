extends SceneTree
## The prior APK builds live saves without editing the pilot JSON. Each
## continuation restores the prior JSON and ZIP in the candidate process.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Race := preload("res://scripts/wiccan_ware.gd")
const Turner := preload("res://scripts/ffe_investigation.gd")
const LABELS := ["Convoy", "Junior", "Wiccan", "Werner"]
const CASES := ["agent", "passenger", "race", "jump", "robbed", "defended", "intercepted", "economy"]
const STEP := 1.0 / 60.0
const STABLE := ["credits", "system_id", "orbit_time", "docked", "landed_site", "galaxy_layout",
	"target", "jump_target", "ship", "combat", "military_drive", "mining", "crew", "cargo_pods",
	"turner", "dos_assignments", "wiccan_ware", "jump_transit", "ambient", "freight", "supply_network",
	"piracy", "law", "career", "state_finance", "cartography"]
var checks := 0
var failures: Array[String] = []
var checkpoints := {}
var continued := {}


func _initialize() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version"))
	var args := OS.get_cmdline_user_args()
	var schema := 94 if version == "0.161.0" else 95
	if _check(args.size() == 1 and args[0] == version and Flight.SAVE_SCHEMA == schema, "game version and schema"):
		if schema == 94:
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
	return pilot


func _demo(name: String) -> Flight:
	return _load(OS.get_environment("ELITE_DEMO_ROOT").path_join(name))


func _summary(pilot: Flight) -> Dictionary:
	return {"system":pilot.system_id, "credits":pilot.credits, "model":pilot.ship.dos_model, "docked":pilot.docked,
		"clock_ms":roundi(pilot.orbit_time * 1000), "turner":pilot.operation_status("turner").stage,
		"race":pilot.operation_status("race").stage, "junior":pilot.operation_status("junior").stage}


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
		_check(again.snapshot().get("pilot_roster", {}) == state.get("pilot_roster", {}), "crews after export " + key)
		_check(again.snapshot().get("underworld", {}) == state.get("underworld", {}), "piracy after export " + key)


func _tick(pilot: Flight) -> void:
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)


func _enter(pilot: Flight) -> void:
	_check(pilot.operation_action("race","enter") and pilot.operation_status("race").stage == "race", "join Wiccan")
	_check(pilot._race._field.size() == 49 and not pilot.operation_action("race","enter"), "49 rivals and single entry")


func _takeoff(pilot: Flight) -> void:
	var goal := Catalog.system_of_site(Race.GHANDI)
	_check(pilot.operation_action("race","follow") and pilot.jump_target == goal, "plot Wiccan race leg")
	_check(pilot.dock_action(), "request clearance at Old Curie")
	for i in range(900):
		if pilot.docked < 0:
			break
		_tick(pilot)
	_check(pilot.docked < 0, "clear pad")
	pilot.change_throttle(0.65)
	for i in range(600):
		if pilot.jump_status(goal).ok:
			break
		_tick(pilot)
	var fuel := pilot.ship.active_jump_fuel()
	_check(pilot.start_jump() and pilot.jump_seconds_left > 0.0, "begin charging for Alioth")
	for i in range(600):
		if pilot._jump_transit_duration > 0.0:
			break
		_tick(pilot)
	_check(pilot._jump_transit_duration > 0.0 and pilot.ship.active_jump_fuel() == fuel - pilot._jump_paid_fare \
		and pilot._jump_paid_fare > 0, "paid, committed jump to Alioth")


func _board(pilot: Flight) -> void:
	_check(pilot.operation_action("junior","accept") and pilot.operation_action("junior","board"), "Junior passenger boards")
	_check(pilot.operation_status("junior").stage == "carry" and not pilot.operation_action("junior","board"), "one passenger")


func _evacuate(pilot: Flight) -> void:
	for step: String in ["flowers","contact","agent"]:
		_check(pilot.operation_action("turner",step), "Werner " + step)
	_check(pilot._turner.occupied_seats() == 1 and pilot.operation_status("turner").stage == "evacuation", "agent aboard")


func _convoy(pilot: Flight, defend: bool) -> void:
	var enemy := pilot.ambient_status()
	if not _check(enemy.hostile and enemy.cycle == 2 and pilot.combat_lock_id() == enemy.id, "live target at Sol"):
		return
	var shots := 0
	for frame in range(900):
		if defend and frame % 30 == 0 and shots < 4 and pilot.fire_action():
			shots += 1
		_tick(pilot)
	var trader := Traffic._by_role(pilot.ambient.contacts(pilot), "trader")
	_check(not trader.is_empty() and pilot.comms_action("report",trader.id), "trader responds after attack")
	_check((shots == 4 and trader.tactic != "loot") if defend else (shots == 0 and trader.tactic == "loot"),
		"gunfire determines outcome")


func _build() -> void:
	for label: String in LABELS:
		var old := _demo(label)
		_save(old, label)
		match label:
			"Junior":
				_board(old)
				_save(old, "passenger")
			"Werner":
				_evacuate(old)
				_save(old, "agent")
			"Wiccan":
				_enter(old)
				_save(old, "race")
				_takeoff(old)
				_save(old, "jump")
			"Convoy":
				_convoy(old, false)
				_save(old, "robbed")
				var enemy := old.ambient_status()
				var hit := old.ambient.missile_hit(old, enemy.id, 200.0)
				_check(hit.get("event") == "ambient_victory", "fatal hit during pirate retreat")
				old._apply_ambient_result(hit)
				_save(old, "intercepted")
				var defended := _demo(label)
				_convoy(defended, true)
				_save(defended, "defended")
	var trader := Flight.new()
	trader.start_solar_voyage()
	trader._advance_world_calendar(3600.0)
	_save(trader, "economy")


func _arrival(pilot: Flight, port: int) -> void:
	# Two controlled berths keep the mission checks distinct from the race,
	# which uses clearance, a full jump, automatic approach and landing.
	pilot.cancel_route()
	pilot.system_id = Catalog.system_of_site(port)
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.frame.reset_on_arrival()
	pilot.target = port
	pilot.planned_target = -1
	pilot._dock()
	_check(pilot.station_services_available(), "berth services")


func _finish_race(pilot: Flight) -> void:
	var fuel := pilot.ship.active_jump_fuel()
	var credits := pilot.credits
	_check(pilot.jump_seconds_left > 0.0 and not pilot.start_jump(), "no second jump during transit")
	for i in range(600):
		if pilot.system_id == Catalog.system_of_site(Race.GHANDI):
			break
		_tick(pilot)
	_check(pilot.ship.active_jump_fuel() == fuel and pilot.credits == credits, "jump settled once")
	if not _check(pilot.operation_action("race","follow") and pilot.target == Race.GHANDI, "select race finish"):
		return
	pilot.set_autopilot(true)
	for i in range(470 * 60):
		if not pilot.autopilot:
			break
		_tick(pilot)
	var row := pilot.operation_status("race")
	_check(pilot.docked == Race.GHANDI and row.stage == "done_first" and row.rank == 1, "land and win")
	_check(pilot.credits == credits + row.reward and not pilot.operation_action("race","collect"), "receive prize once")


func _settlement(pilot: Flight, key: String) -> void:
	pilot._advance_world_calendar(2.0 * Traffic.PERIOD + Traffic.DEPARTURE - pilot.orbit_time)
	var state := pilot.snapshot()
	var book: Dictionary = state.get("pilot_roster", {}).get("regions", {}).get(str(pilot.system_id), {})
	if not _check(book.get("runs") == 1, "only finish convoy in progress " + key):
		return
	var expected := {"robbed":"loot", "defended":"guard", "intercepted":"stopped"}
	_check(book.result == expected[key], "actual boarding outcome " + key)
	_check(book.sold == (4 if key == "robbed" else 0), "only escaping pirate delivers loot")
	_check(book.saved == int(key == "defended"), "credit only effective aid")
	_check(book.by_player == -1, "never invent shooter for prior records")
	_check(book.deaths == int(key == "intercepted"), "identify lost raider from prior log")
	_check(state.get("underworld", {}).get("inbound", {}).is_empty() == (key != "robbed"), "inbound physical cargo")


func _import(key: String) -> void:
	var stem := "user://prior-" + key
	var pilot := _load(stem)
	var old := Session.load_single_state(stem + ".json")
	var state: Dictionary = JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true))
	_check(old.schema == 94 and state.schema == 95, "save schema " + key)
	for field: String in STABLE:
		_check(old.get(field) == state.get(field), "unchanged " + field + " in " + key)
	_check(not state.has("pilot_roster") and not state.has("guild") and not state.has("underworld"), "no prior awards " + key)
	checkpoints[key] = _summary(pilot)
	if key in LABELS:
		var published := _demo(key)
		_check(published.snapshot() == pilot.snapshot(), "published ZIP and embedded JSON agree with old game " + key)
	match key:
		"Werner": _evacuate(pilot)
		"Junior": _board(pilot)
		"Wiccan": _enter(pilot)
		"Convoy": _convoy(pilot, true)
		"agent":
			_check(pilot._turner.occupied_seats() == 1, "passenger retained")
			_arrival(pilot, Turner.AAAI)
			_check(pilot.operation_action("turner","deliver") and pilot._turner.occupied_seats() == 0, "agent safely delivered")
			_check(not pilot.operation_action("turner","deliver"), "no duplicate debrief")
		"passenger":
			_arrival(pilot, pilot.operation_status("junior").site)
			var cash := pilot.credits
			_check(pilot.operation_action("junior","deliver") and pilot.credits == cash + 2000, "Junior pay")
			_check(not pilot.operation_action("junior","deliver") and pilot.credits == cash + 2000, "no double pay")
		"race": _takeoff(pilot)
		"jump": _finish_race(pilot)
		"defended", "intercepted", "robbed": _settlement(pilot,key)
		"economy":
			pilot._advance_world_calendar(600.0)
			var book: Dictionary = pilot.snapshot().get("pilot_roster", {}).get("regions", {}).get(str(pilot.system_id), {})
			_check(book.get("runs") == 5 and book.get("first") == 27 and book.get("last") == 31, "two market ticks with no historical backfill")
	_save(pilot,key,false)
