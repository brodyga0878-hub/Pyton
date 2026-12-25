extends SceneTree
## Controlled docking, loadout and aiming. Jumps use the ship drive. No log edits.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Convoy := preload("res://scripts/civilian_traffic.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const COBRA_MK_III := 38
const NAME := "Elite-0.162.0-Guild.zip"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not _generate(args[0].path_join(NAME)):
		printerr("Guild demonstration failed")
		quit(1)
		return
	quit(0)


func _dock(sim: Flight, site: int) -> void:
	sim.cancel_route()
	sim.system_id = Catalog.system_of_site(site)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.target = site
	sim.planned_target = -1
	sim._dock()


func _shoot(sim: Flight) -> bool:
	if sim.system_id == Catalog.SOLAR_SYSTEM:
		var first := sim.ambient_status()
		sim.position = first.position + 100.0 * Vector3.BACK
		sim.velocity = first.velocity
	for n in range(360):
		var contact := sim.ambient_status()
		if not contact.hostile:
			break
		var facing := sim.position.direction_to(contact.position)
		sim.yaw = atan2(-facing.x, -facing.z)
		sim.pitch = asin(facing.y)
		if n == 0 and not sim.guild.act(sim, "locate"):
			return false
		if sim.fire_status().ok:
			sim.fire_action()
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	return sim.guild.status(sim).stage == "claim"


func _jump(sim: Flight, goal: int) -> bool:
	if sim.jump_target != goal:
		return false
	if sim.docked >= 0:
		sim._launch()
		sim.position = sim.target_gate(Catalog.star_for(sim.system_id))
		sim.velocity = Vector3.ZERO
	var fuel := sim.ship.active_jump_fuel()
	var fare := sim.jump_tariff(sim.system_id, goal)
	if not sim.start_jump():
		printerr(sim.status_message)
		return false
	for step in range(300):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if sim.jump_seconds_left <= 0.0:
			break
	print("Jump · ", Catalog.system(sim.system_id).name, " · ", fuel, " → ", sim.ship.active_jump_fuel())
	return sim.system_id == goal and sim.ship.active_jump_fuel() == fuel - fare


func _generate(path: String) -> bool:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 5000
	var station := Convoy._anchor(sim)
	_dock(sim, station)
	if not sim.apply_dos_ship(COBRA_MK_III) or not sim.guild.act(sim, "join") or not sim.guild.act(sim, "accept"):
		return false
	print("Local · ", sim.guild.status(sim).text)
	sim._launch()
	sim._advance_world_calendar(40.0)
	if not _shoot(sim):
		printerr(sim.status_message)
		return false
	_dock(sim, station)
	if not sim.guild.act(sim, "claim") or sim.guild.claims != 1 or sim.guild.earnings() != 250:
		return false
	if not sim.guild.act(sim, "raid") or not sim.guild.act(sim, "locate"):
		return false
	var site := int(sim.guild.status(sim).site)
	print("Raid · ", sim.guild.status(sim).text)
	if not _jump(sim, Catalog.system_of_site(site)):
		return false
	_dock(sim, site)
	var result := Session.new().export_report(sim.snapshot(), path)
	var pilot := Flight.new()
	if not result.ok or result.flight_state_source != "live" or Import.load_report(path, pilot.restore) != OK:
		printerr("Export/import failed ", NAME)
		return false
	var post := pilot.guild.status(pilot)
	print(NAME, " · ", pilot.target_name(pilot.docked), " · ", pilot.ship.active_name(), " · ", pilot.credits, " · ", post.title)
	if pilot.docked != site or post.rank != 1 or post.reward != 825 or not pilot.guild.hunting() or not Fixture.depart(pilot):
		return false
	pilot.change_throttle(0.10)
	for step in range(390):
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if pilot.ambient_status().hostile:
			break
	pilot.change_throttle(-0.10)
	print("Pirate · ", pilot.ambient_status().get("pilot", {}), " · ", pilot.guild.status(pilot).hint)
	if not pilot.ambient_status().hostile or not _shoot(pilot):
		printerr("Pirate combat failed ", pilot.status_message)
		return false
	if not pilot.guild.act(pilot, "locate") or pilot.jump_target != Catalog.SOLAR_SYSTEM:
		return false
	if not _jump(pilot, Catalog.SOLAR_SYSTEM):
		return false
	_dock(pilot, station)
	return pilot.guild.act(pilot, "claim") and pilot.guild.earnings() == 1075 and pilot.guild.raids == 1
