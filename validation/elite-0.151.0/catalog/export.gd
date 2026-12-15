extends SceneTree
## Loads the exact release APIs in an isolated runtime. No save is read or written.
## See catalog.py for the one-command build and validation.
const Profile := preload("res://scripts/dos_system_profile.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Names := preload("res://scripts/sector_names.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Economy := preload("res://scripts/port_economy.gd")
const SOL_ID := 5912 | (5412 << 13)
const CORE_ID := 4096 | (4096 << 13)


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("One output JSON path required.")
		quit(1)
		return
	var fixed := Names.exact_names()
	var ids := fixed.keys()
	ids.append(Names.GATEWAY_ID)
	ids.append(CORE_ID)
	var systems: Array[Dictionary] = []
	for id: int in ids:
		var profile := Profile.read(id)
		var header := Profile.Definition.header(id)
		if profile.is_empty() or header.is_empty() or not fixed.get(id, header.system_name) == header.system_name:
			printerr("Failed historical address ", id)
			quit(1)
			return
		var cell := Vector2i(id & 8191, (id >> 13) & 8191)
		var slot := id >> 26
		var ordinals := Catalog.StreamedGalaxy.sector_ordinals(cell - Catalog.Density.OFFSET)
		var live_id := -1
		if id == SOL_ID:
			live_id = Catalog.SOLAR_SYSTEM
		elif slot < ordinals.size():
			live_id = Catalog.SYSTEM_COUNT + ordinals[slot]
		var live := {}
		if live_id >= 0:
			var ref := Catalog.sector_reference(live_id)
			live = _campaign(live_id, profile)
			if ref.get("id", -1) != id or live.is_empty() or (id == CORE_ID and live_id != Catalog.GALAXY_CENTER_SYSTEM):
				printerr("Failed in-game link ", id, " -> ", live_id)
				quit(1)
				return
		systems.append({"profile": profile, "live": live, "x": cell.x, "y": cell.y, "slot": slot,
			"name_type": "fixed" if fixed.has(id) else "gateway" if id == Names.GATEWAY_ID else "core",
			"handcrafted": header.seed_a == 0, "source_name": header.system_name})
	var output := FileAccess.open(args[0], FileAccess.WRITE)
	if not output:
		printerr("Cannot open ", args[0])
		quit(1)
		return
	output.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version"),
		"variant": Profile.Builder.SOURCE_VARIANT, "systems": systems}, "", true, true))
	output.close()
	print("System catalogue exported · ", systems.size())
	quit()


func _campaign(system: int, profile: Dictionary) -> Dictionary:
	# Ask the running simulation for the same targets, port services and orbital
	# hierarchy presented to a pilot. No landing, docking or spending is simulated.
	var sim := Flight.new()
	if system == Catalog.SOLAR_SYSTEM:
		sim.start_solar_voyage()
	else:
		sim.system_id = system
		sim.cartography.mark_discovered(system, sim.orbit_time)
		sim.docked = -1
		sim._port_account.leave()
		sim.target = Catalog.star_for(system)
		sim.position = sim.target_position(sim.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
		sim.velocity = sim.target_velocity(sim.target)
	var dossier := Dossier.read(sim, system)
	if not dossier.known or dossier.briefing.get("dos", {}).get("id", -1) != profile.id:
		return {}
	var brief: Dictionary = dossier.briefing
	var services := {}
	for service: Dictionary in brief.support:
		var id := int(service.id)
		if services.has(id) or not sim.station_operational(id):
			return {}
		var port := service.duplicate()
		var market := sim.market_profile(id)
		if market.is_empty() or market.label != port.get("specialty", ""):
			printerr("Missing or inconsistent market at ", id)
			return {}
		port["refuel_cost"] = Catalog.refuel_price(id)
		port["repair_cost"] = Economy.repair_price(id)
		port["hydrogen_stock"] = sim.market.stock(id, Economy.HYDROGEN)
		port["hydrogen_quote"] = sim.market.trade_value(id, Economy.HYDROGEN, "buy", 1, market) if port.hydrogen_stock > 0 else 0
		services[id] = port
	var rows: Array[Dictionary] = []
	var local := sim.local_targets()
	var primary := Catalog.star_for(system)
	var mapped := {}
	for record: Dictionary in profile.rows:
		var key := Catalog.dos_target(system, record.index)
		if record.kind == "barycenter":
			if key != -1:
				printerr("Unexpected barycentre target ", key)
				return {}
			continue
		if key < 0 or not key in local or mapped.has(key):
			printerr("Missing or duplicate DOS target ", record.name, " ", key)
			return {}
		var site := Catalog.site(key)
		if not (site.get("dos_index") == record.index and site.get("dos_parent") == record.parent
				and site.get("dos_type") == record.type_code and site.get("dos_name") == record.name_en):
			printerr("Incorrect DOS back-reference ", record.name, " ", key)
			return {}
		mapped[key] = record.index
	for id: int in local:
		if Catalog.system_of_site(id) != system or not sim.select_target(id) or sim.target != id:
			printerr("Unselectable target ", id)
			return {}
		var site := Catalog.site(id)
		var kind: String = site.kind
		if system == Catalog.SOLAR_SYSTEM and site.get("astronomy", {}).get("type", "") == "Карликовая планета":
			kind = "dwarf"
		if (kind == "port") != services.has(id) or mapped.get(id, 0) != site.get("dos_index", 0):
			printerr("Target and service data differ ", id)
			return {}
		var parent := Orbit.orbit_parent(id)
		# The inertial frame is centred on the primary unless another parent
		# is specified. The zero-parent primary itself has no parent.
		if parent < 0 and id != primary:
			parent = primary
		if parent >= 0 and (parent == id or parent not in local):
			printerr("Invalid orbital parent ", parent, " for ", id)
			return {}
		var star_class := Dossier.stellar_class(id) if kind == "star" else ""
		rows.append({"name": sim.target_name(id), "id": id, "kind": kind, "service": services.get(id, {}),
			"spectrum": star_class, "resource": str(site.get("resource", "")) if Catalog.is_mine_site(id) else "",
			"hydrogen": kind in ["star", "gas"], "dos": mapped.get(id, 0),
			"parent": parent, "added": Catalog.is_dos_site(id)})
	return {"name": brief.name, "id": system, "stars": brief.star_count, "bodies": brief.bodies,
		"ports": brief.support.size(), "rows": rows, "source": brief.source, "primary": primary}
