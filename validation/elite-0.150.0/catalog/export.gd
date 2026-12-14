extends SceneTree
## Loads the exact release APIs in an isolated runtime. No save is read or written.
## See catalog.py for the one-command build and validation.
const Profile := preload("res://scripts/dos_system_profile.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Names := preload("res://scripts/sector_names.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Flight := preload("res://scripts/flight_sim.gd")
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
			live = _campaign(live_id, id)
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


func _campaign(system: int, expected: int) -> Dictionary:
	# Reveal this address only to a disposable instance, then ask for the same
	# dossier, available targets and active services that the UI would see.
	var sim := Flight.new()
	if system == Catalog.SOLAR_SYSTEM:
		sim.start_solar_voyage()
	else:
		sim.cartography.mark_discovered(system, 0.0)
		sim.system_id = system
	var dossier := Dossier.read(sim, system)
	if not dossier.known or dossier.briefing.get("dos", {}).get("id", -1) != expected:
		return {}
	var brief: Dictionary = dossier.briefing
	var services := {}
	for service: Dictionary in brief.support:
		if not sim.station_operational(service.id):
			return {}
		services[service.id] = service
	var rows: Array[Dictionary] = []
	for id: int in sim.local_targets():
		var site := Catalog.site(id)
		if Catalog.system_of_site(id) != system:
			return {}
		var kind: String = site.kind
		if system == Catalog.SOLAR_SYSTEM and site.get("astronomy", {}).get("type", "") == "Карликовая планета":
			kind = "dwarf"
		if (kind == "port") != services.has(id):
			return {}
		var star_class := Dossier.stellar_class(id) if kind == "star" else ""
		rows.append({"name": sim.target_name(id), "id": id, "kind": kind, "service": services.get(id, {}),
			"spectrum": star_class, "resource": str(site.get("resource", "")) if Catalog.is_mine_site(id) else "",
			"hydrogen": kind in ["star", "gas"]})
	return {"name": brief.name, "id": system, "stars": brief.star_count, "bodies": brief.bodies,
		"ports": brief.support.size(), "rows": rows, "source": brief.source}
