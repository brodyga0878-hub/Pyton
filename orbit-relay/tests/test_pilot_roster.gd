extends SceneTree
# Persistent crews are tested through the same simulation, contact and
# mission hooks used by the game. Time jumps use the public world clock.
const Flight := preload("res://scripts/flight_sim.gd")
const Roster := preload("res://scripts/pilot_roster.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const SOL := Catalog.SOLAR_SYSTEM
const OUT := "user://pilots.zip"
const SHIP := 2
var checks := 0
var failures := 0


func _initialize() -> void:
	_identity()
	_intervention()
	_guild()
	_loot()
	_shift()
	_history()
	print("Persistent crews: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		if failures < 12:
			printerr(label)
		failures += 1
	return ok


func _sol() -> Flight:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	return pilot


func _after(sim: Flight, at: float) -> void:
	sim._advance_world_calendar(at - sim.orbit_time)


func _copy(sim: Flight, label: String) -> Flight:
	var trial := Flight.new()
	var result := Session.new().export_report(sim.snapshot(), OUT)
	_check(result.ok and Import.load_report(OUT, trial.restore) == OK and trial.roster.snapshot() == sim.roster.snapshot(), "Roster ZIP " + label)
	return trial


func _identity() -> void:
	var sim := _sol()
	_after(sim, 46)
	var original := sim.roster.snapshot()
	var actors := sim.ambient.contacts(sim)
	for item in actors:
		var record := sim.roster.profile(SOL, item.role, 0)
		_check(item.pilot == record and item.pilot.name.length() > 0 and item.pilot.registration.length() == 6, "Identifiable crew")
		var later := sim.roster.profile(SOL, item.role, 10)
		_check(record.id == later.id and record.name == later.name and later.shifts == 10, "Pilot retains identity across fitted hull rotation")
		record.name = "bogus"
		_check(item.pilot == sim.roster.profile(SOL, item.role, 0), "No leaking references into identity cache")
		sim.position = item.position + Vector3.UP * 100.0
		_check(sim.comms_action("report", item.id) and sim.comms_status(item.id).receipt.contains(item.pilot.name), "Pilot names via actual radio")
		_check(sim.roster.act(sim, item.role) and sim.roster.status(sim).title.contains(item.pilot.name), "Biographical entry")
	_check(sim.roster.snapshot() == original and sim.ambient.contacts(sim).size() == 3, "Read-only profile and radio queries")
	_check(not sim.roster.act(sim, "call_escort"), "Unacquainted escort")
	_check(not sim.roster.act(sim, "cheat"), "Unknown command rejected")
	for system: int in Catalog.DosFlight.Index.all_systems:
		if Catalog.ports_for(system).is_empty():
			continue
		var ids := {}
		for role: String in Roster.ROLES:
			var person := sim.roster.profile(system, role, 0)
			_check(not ids.has(person.id) and not person.name.is_empty() and not person.name.contains("[") and person.registration.length() == 6, "DOS identifier %d · %s" % [system, role])
			ids[person.id] = true


func _intervention() -> void:
	var sim := _sol()
	_after(sim, SHIP * Traffic.PERIOD + 43.5)
	var enemy := sim.ambient.status(sim)
	var target := sim.roster.profile(SOL, "raider", SHIP)
	_check(sim.ambient.missile_hit(sim, enemy.id, 76.0 + enemy.shield).event == "ambient_fire", "Intervene for the trader")
	_after(sim, SHIP * Traffic.PERIOD + Traffic.DEPARTURE)
	var rec: Dictionary = sim.roster.snapshot().regions[str(SOL)]
	_check(rec.saved == 1 and rec.result == "guard" and rec.last_stolen == 0, "One rescue and no stolen goods")
	_after(sim, (SHIP + 1) * Traffic.PERIOD + 40.2)
	enemy = sim.ambient.status(sim)
	_check(enemy.pilot.id == target.id and sim.roster.friendly(SOL, SHIP + 1) and sim.roster.wary(SOL, SHIP + 1), "Encounter consequences persist")
	sim.position = enemy.position + Vector3.UP * 110.0
	if _check(sim.ambient.step(sim, 0.1).get("event") == "ambient_engaged", "Raider sees player"):
		_check(is_equal_approx(sim.ambient._next_attack, sim.orbit_time + Traffic.FIRST_ATTACK_DELAY + 0.6), "Survivor reassesses attack")
	var cold := _copy(sim, "wary raider")
	if not _check(cold.roster.act(cold, "call_escort"), "Call saved patrol before enemy fires"):
		return
	_check(not cold.roster.act(cold, "call_escort"), "Single use of earned favour")
	var cover := _copy(cold, "escort call")
	_check(cover.ambient.step(cover, 0.01).get("event") == "ambient_support_hit", "Escort actually opens fire")
	_check(cover.roster.snapshot().regions[str(SOL)].called == 1, "Spent favour stays spent")


func _guild() -> void:
	var sim := _sol()
	_after(sim, 43.0)
	var enemy := sim.ambient.status(sim)
	var roster := sim.roster
	var before := roster.profile(SOL, "raider", 0)
	var shot := sim.ambient.missile_hit(sim, enemy.id, 200.0)
	_check(shot.event == "ambient_victory" and roster.last_kill(SOL) == 0 and roster.last_player_kill(SOL) == 0, "Record actual player victory")
	_check(roster.profile(SOL,"raider",0) == before and not sim.ambient.status(sim).hostile, "Original pilot remains associated with bounty proof")
	sim._apply_ambient_result(shot)
	var next := roster.profile(SOL,"raider",1)
	_check(before.id != next.id and next.name != before.name and next.shifts == 0, "Replace dead crew next shift")
	var saved := _copy(sim, "deceased")
	_after(saved, Traffic.PERIOD + 41.0)
	_check(saved.ambient.status(saved).pilot == next and saved.roster.last_player_kill(SOL) == 0, "Successor in the actual formation")
	var relief := saved.ambient._take_hit(saved, 210.0, true)
	_check(relief.event == "ambient_victory" and saved.roster.last_kill(SOL) == 1 and saved.roster.last_player_kill(SOL) == 0, "Patrol kill is not player proof")
	_copy(saved, "escort kill")


func _loot() -> void:
	var sim := _sol()
	_after(sim, SHIP * Traffic.PERIOD + 65.0)
	var raider := sim.ambient.status(sim)
	_check(raider.outfit.cargo == 4 and raider.manifest_good == Roster.cargo(SOL, SHIP), "Named cargo in raider hold")
	var stopped := _copy(sim, "after robbery")
	var until := SHIP * Traffic.PERIOD + Traffic.DEPARTURE
	var prior := sim.roster.snapshot()
	var old := sim.underworld.inbound.duplicate(true)
	_after(sim, until)
	var record: Dictionary = sim.roster.snapshot().regions[str(SOL)]
	_check(record.sold == prior.regions[str(SOL)].sold + 4 and record.result == "loot", "Actual transfer to the pirate network")
	var delta := 0
	for k: String in sim.underworld.inbound:
		var item: Dictionary = sim.underworld.inbound[k]
		if item.good == raider.manifest_good:
			delta += int(item.quantity) - int(old.get(k, {}).get("quantity", 0))
	_check(delta == 4, "One incoming consignment")
	var copy := _copy(sim, "after departure")
	_check(copy.underworld.inbound == sim.underworld.inbound, "Physical transfer survives restoration")
	copy.roster.advance(copy, until - 2)
	_check(copy.underworld.inbound == sim.underworld.inbound, "No double arrival")
	_check(stopped.ambient.missile_hit(stopped, raider.id, 200.0).event == "ambient_victory", "Shoot retreating pirate")
	_after(stopped, until)
	_check(stopped.roster.snapshot().regions[str(SOL)].result == "stopped" and old == stopped.underworld.inbound, "Destroyed ship does not reach a pirate base")


func _shift() -> void:
	var near := _sol()
	var far := _sol()
	_check(far.roster.act(far, "watch"), "Enable remote channel")
	_after(far, 51.0)
	var saved := _copy(far, "remote channel")
	saved.system_id = Catalog.HOME_SYSTEM
	saved.frame.reset_on_arrival()
	saved.target = Catalog.star_for(Catalog.HOME_SYSTEM)
	_after(saved, 1600.0)
	for t in range(1, 1601):
		_after(near, t)
	_check(near.roster.snapshot().regions == saved.roster.snapshot().regions, "Remote channel simulation agrees with local clock at 1s steps")
	_check(near.underworld.inbound == saved.underworld.inbound, "Same arrivals at piracy network")
	_check(saved.roster.status(saved).hint.contains("Sol") and saved.roster.act(saved, "watch"), "Monitor from another system and disconnect")
	var previous := saved.roster.snapshot()
	_after(saved, 2000.0)
	_check(previous.regions == saved.roster.snapshot().regions, "Stop distant simulation")
	var rec: Dictionary = previous.regions[str(SOL)]
	_check(rec.destroyed > 0 and rec.runs == rec.delivered + rec.destroyed and rec.sold <= rec.taken, "Account for transport deaths and lost goods")
	_check(saved.roster.profile(SOL,"trader",20).generation == rec.destroyed, "Replace lost freighters")
	var away := _sol()
	_after(away, 45.0)
	away.system_id = Catalog.HOME_SYSTEM
	away.frame.reset_on_arrival()
	away.target = Catalog.star_for(Catalog.HOME_SYSTEM)
	_after(away, 500.0)
	_check(away.roster.snapshot().regions[str(SOL)].runs == 1, "Finish exactly the seen convoy after jumping away")


func _history() -> void:
	var sim := _sol()
	_after(sim, 940.0)
	var state := sim.roster.snapshot()
	var fresh := Roster.new()
	_check(fresh.restore(JSON.parse_string(JSON.stringify(state)), 940.0), "Restore normal history")
	var original := fresh.snapshot()
	_check(not fresh.restore(state, 940.0, [Catalog.HOME_SYSTEM]), "Unknown flight history")
	_check(fresh.restore(state, 940.0, [SOL]), "Known flight history")
	for item: Array in [["saved",100], ["sold",999], ["runs",-1], ["destroyed",0.5], ["result","bogus"], ["last",44], ["patrol",999], ["by_player",5], ["taken","5"]]:
		var broken := state.duplicate(true)
		broken.regions[str(SOL)][item[0]] = item[1]
		_check(not fresh.restore(broken, 940.0) and fresh.snapshot() == original, "Reject forged history " + item[0])
	var invalid := sim.snapshot()
	invalid.pilot_roster.watch = -5
	_check(not Flight.new().restore(invalid), "Reject impossible watched system")
	invalid = sim.snapshot()
	invalid.pilot_roster.pending[str(SOL)] = 6
	_check(not Flight.new().restore(invalid), "Reject stale unsettled fight")
	_check(fresh.restore({}, 940.0) and fresh.snapshot().is_empty(), "Accept absent legacy crew history")
