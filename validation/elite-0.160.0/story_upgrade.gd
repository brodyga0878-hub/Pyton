extends SceneTree
## The two packages run this same probe. Arrivals are controlled, while every
## campaign transition, mining tick, save and import uses packaged game code.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Turner := preload("res://scripts/ffe_investigation.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const CASES := {
	"before": "offer", "letter": "letter", "requiem": "requiem", "briefing": "briefing",
	"refusal": "done_declined", "search": "wreck", "evidence": "recorder",
	"shuttle": "inra", "payment": "done_inra", "negotiation": "offer_aid",
	"refused": "done_refused", "bunker": "breach", "opened": "excavate",
	"deploy": "excavate", "drill": "excavate", "ready": "excavate", "recover": "excavate",
	"case": "return", "choice": "reward", "trade": "done_trade",
	"service": "service", "paid": "done_service",
}
var checks := 0
var failures: Array[String] = []
var checkpoints := {}
var continued := {}
var rejected: Array[String] = []


func _initialize() -> void:
	var version := str(ProjectSettings.get_setting("application/config/version"))
	var args := OS.get_cmdline_user_args()
	if _check(args.size() == 1 and args[0] == version and Flight.SAVE_SCHEMA == 93, "package identity"):
		if version == "0.159.0":
			_prepare()
		elif version == "0.160.0":
			for key: String in CASES:
				_import(key)
	_check(checkpoints.size() == CASES.size(), "all checkpoints")
	for message: String in failures:
		printerr("FAIL ", message)
	print("STORY_RESULT ", JSON.stringify({"version": version, "schema": Flight.SAVE_SCHEMA, "checks": checks,
		"failures": failures.size(), "checkpoints": checkpoints, "continued": continued, "rejected": rejected}))
	quit(int(not failures.is_empty()))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	return ok


func _stage(f: Flight) -> String:
	return f.operation_status("turner").stage


func _act(f: Flight, command: String, next: String) -> void:
	var prior := _stage(f)
	_check(f.operation_action("turner", command) and _stage(f) == next, prior + " -> " + command + " -> " + next)


func _dock(f: Flight, port: int) -> void:
	if f.landed:
		f._lift()
	f.cancel_route()
	f.system_id = Catalog.system_of_site(port)
	f.frame.reset_on_arrival()
	f.target = port
	f.planned_target = -1
	f._dock()
	_check(f.station_services_available(), "dock %d" % port)


func _approach(f: Flight, site: int) -> void:
	if f.docked >= 0:
		f._launch()
	f.system_id = Catalog.system_of_site(site)
	f.frame.reset_on_arrival()
	f.target = site
	f.position = f.target_position(site) + f._surface_axis(site, f.orbit_time) * (float(Catalog.site(site).radius) + 60.0)
	f.velocity = f.target_velocity(site)


func _save(f: Flight, stem: String) -> void:
	var state := f.snapshot()
	var saved := Session.save_state(state, stem + ".json")
	var report := Session.new().export_report(state, stem + ".zip")
	_check(saved == OK and report.ok and report.includes_flight_state and report.flight_state_source == "live", "save " + stem)


func _old(f: Flight, key: String) -> void:
	if not _check(_stage(f) == CASES[key], "prepare " + key):
		return
	_save(f, "user://turner-old-" + key)
	checkpoints[key] = _stage(f)


func _fork(key: String) -> Flight:
	var pilot := Flight.new()
	_check(Import.load_report("user://turner-old-" + key + ".zip", pilot.restore) == OK, "fork " + key)
	return pilot


func _advance_rig(f: Flight, phase: int) -> void:
	for frame in range(1200):
		if f.mining.phase == phase:
			break
		f.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	_check(f.mining.phase == phase, "rig phase %d" % phase)


func _prepare() -> void:
	var f := Flight.new()
	f.credits = 2000
	f._advance_world_calendar(600.0)
	_old(f, "before")
	_act(f, "accept", "letter")
	_old(f, "letter")
	_dock(f, Turner.AAAI)
	_act(f, "deliver", "requiem")
	_dock(f, Turner.CULLODEN)
	_old(f, "requiem")
	_act(f, "buy", "briefing")
	_dock(f, Turner.AAAI)
	_old(f, "briefing")
	var separate := _fork("briefing")
	_act(separate, "decline", "done_declined")
	_old(separate, "refusal")
	_act(f, "accept", "wreck")
	_old(f, "search")
	_approach(f, Turner.WRECK)
	_act(f, "survey", "recorder")
	_old(f, "evidence")
	_dock(f, Turner.AAAI)
	_act(f, "report", "polaris")
	_dock(f, Turner.SHUTTLE)
	_act(f, "proof", "inra")
	_old(f, "shuttle")
	separate = _fork("shuttle")
	_act(separate, "inra", "done_inra")
	_old(separate, "payment")
	_act(f, "cooperate", "clones")
	_dock(f, Turner.HIVE)
	_act(f, "contact", "offer_aid")
	_old(f, "negotiation")
	separate = _fork("negotiation")
	_act(separate, "decline", "done_refused")
	_old(separate, "refused")
	_act(f, "accept", "breach")
	_approach(f, Turner.BUNKER)
	_old(f, "bunker")
	_act(f, "breach", "excavate")
	f.gear_deployed = true
	f.gear_extension = 1.0
	# Legacy rigs could be deployed even on the opposite hemisphere.
	f._arrive(Vector3.FORWARD)
	_check(f.landed_offpad(), "legacy off-pad landing")
	_old(f, "opened")
	var supply := f.mining.reserve
	_act(f, "drill", "excavate")
	_old(f, "deploy")
	_advance_rig(f, Rig.DRILLING)
	_old(f, "drill")
	_advance_rig(f, Rig.READY)
	_old(f, "ready")
	_act(f, "recover", "excavate")
	_old(f, "recover")
	_advance_rig(f, Rig.STOWED)
	_check(f.mining.reserve == supply, "old cargo does not consume ore")
	_old(f, "case")
	_dock(f, Turner.HIVE)
	_act(f, "deliver", "reward")
	_old(f, "choice")
	separate = _fork("choice")
	_act(separate, "cargo", "done_trade")
	_old(separate, "trade")
	_act(f, "service", "service")
	_old(f, "service")
	f._advance_world_calendar(Turner.SERVICE_DELAY)
	f._hold_docked_pose()
	_act(f, "report", "done_service")
	_old(f, "paid")


func _reject(f: Flight, state: Dictionary, label: String) -> void:
	# Malformed copies go only to a separate file. The real import must
	# reject them without replacing or partially mutating the live pilot.
	var before := f.snapshot()
	var path := "user://invalid-" + label + ".json"
	if _check(Session.save_state(state, path) == OK and Import.load_file(path, f.restore).error != OK
			and f.snapshot() == before, "reject " + label):
		rejected.append(label)


func _import(key: String) -> void:
	var stem := "user://turner-old-" + key
	var f := Flight.new()
	var copy := Flight.new()
	var old := Session.load_single_state(stem + ".json")
	if not _check(not old.is_empty() and Import.load_file(stem + ".json", f.restore).error == OK
			and Import.load_report(stem + ".zip", copy.restore) == OK, "import " + key):
		return
	var current := f.snapshot()
	_check(current == copy.snapshot(), "same restored state via both formats " + key)
	_check(_stage(f) == CASES[key] and current.get("turner", []) == old.get("turner", []), "preserve choices " + key)
	# A live snapshot stores typed arrays and integer cargo quantities. The
	# serializer represents them as JSON arrays and numbers. Compare both
	# complete inventories in that same representation, without rounding.
	var mining_json: Dictionary = JSON.parse_string(JSON.stringify(current.mining, "", true, true))
	_check(mining_json == old.mining, "inventory, reserves, rig timer unchanged " + key)
	for field: String in ["credits", "system_id", "target", "docked", "landed_site"]:
		_check(old.has(field) and current[field] == old[field], field + " unchanged " + key)
	checkpoints[key] = _stage(f)
	var cash := f.credits
	match key:
		"before": _act(f, "accept", "letter")
		"letter":
			_dock(f, Turner.AAAI)
			_act(f, "deliver", "requiem")
		"requiem":
			_act(f, "buy", "briefing")
			_check(cash - f.credits == Turner.TICKET, "single ticket fee")
		"briefing":
			_act(f, "quest", "photograph")
			_check(f.ship.dos_model == 46, "old pilot receives the new Quest")
		"search":
			_approach(f, Turner.WRECK)
			_act(f, "survey", "recorder")
		"evidence":
			_dock(f, Turner.AAAI)
			_act(f, "report", "polaris")
		"shuttle":
			_act(f, "inra", "done_inra")
			_check(f.credits == cash + Turner.BOUNTY, "INRA payment")
		"negotiation": _act(f, "accept", "breach")
		"bunker":
			_act(f, "breach", "missile")
			for frame in range(240):
				if _stage(f) == "excavate":
					break
				f.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
			_check(_stage(f) == "excavate", "new rocket impacts")
		"opened", "deploy", "drill", "ready", "recover":
			_check(f.landed_offpad(), "legacy off-pad direction " + key)
			var reserve := f.mining.reserve
			var cargo := f.mining.ore_hold
			if key == "opened":
				_act(f, "drill", "excavate")
			if key != "recover":
				_advance_rig(f, Rig.READY)
				_act(f, "recover", "excavate")
			_advance_rig(f, Rig.STOWED)
			_check(_stage(f) == "return" and reserve == f.mining.reserve and cargo == f.mining.ore_hold, "recover old case " + key)
		"case":
			var impossible := old.duplicate(true)
			impossible.turner.back()["at"] = impossible.turner[-2].at
			_reject(f, impossible, "instant-vaccine")
			f._lift()
			f.update(0.01, Vector2.ZERO, 0.0, false, false)
			_check(_stage(f) == "ultimatum", "interception after old takeoff")
			_act(f, "surrender", "stolen")
			_dock(f, Turner.HIVE)
			_check(not f.operation_action("turner", "deliver"), "no delivery after loss")
			_act(f, "track", "pursuit")
		"choice":
			var invalid := old.duplicate(true)
			invalid.turner.remove_at(1)
			_reject(f, invalid, "missing-letter")
			_act(f, "build", "construction")
			_check(not f.operation_action("turner", "report"), "no early warship")
			f._advance_world_calendar(7200.0)
			f._hold_docked_pose()
			_act(f, "report", "homecoming")
			_check(f.ship.dos_model == 52 and f.mining.cargo_amount("alien_artefacts") == 1, "new warship for old pilot")
		"service":
			var invalid := old.duplicate(true)
			invalid.turner.append({"action": "report", "at": old.orbit_time})
			_reject(f, invalid, "early-payment")
			_check(not f.operation_action("turner", "report"), "service delay preserved")
			f._advance_world_calendar(Turner.SERVICE_DELAY)
			f._hold_docked_pose()
			_act(f, "report", "done_service")
			_check(f.credits == cash + Turner.BOUNTY, "old service paid once")
		_:
			for action: String in ["accept", "inra", "cargo", "build", "report"]:
				_check(not f.operation_action("turner", action), "no repeated reward " + key + " " + action)
			_check(f.snapshot() == current, "completed save stayed unchanged " + key)
	var after := "user://turner-new-" + key
	_save(f, after)
	var pilot := Flight.new()
	var fresh := Flight.new()
	_check(Import.load_report(after + ".zip", pilot.restore) == OK and Import.load_file(after + ".json", fresh.restore).error == OK
		and pilot.snapshot() == fresh.snapshot() and _stage(pilot) == _stage(f) and pilot.credits == f.credits
		and pilot.ship.dos_model == f.ship.dos_model, "cold resume after upgrade " + key)
	continued[key] = _stage(pilot)
