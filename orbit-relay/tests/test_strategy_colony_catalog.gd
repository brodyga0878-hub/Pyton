extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Generated := preload("res://scripts/procedural_systems.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Map := preload("res://scripts/sector_map.gd")
const Ground := preload("res://scripts/ground_port.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_addresses_and_legacy_geometry()
	for colony: Dictionary in Catalog.strategy_colonies():
		_test_orbit(colony)
		_test_economy(colony)
		_test_map(colony)
	print("Strategy colony catalogue: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_addresses_and_legacy_geometry() -> void:
	_expect(Catalog.FIRST_STRATEGY_PORT_SITE == 1764890071 and Catalog.FIRST_DOS_SITE == 1764890076 and Catalog.FIRST_THARGOID_SITE == 1764891752 and Catalog.FIRST_STORY_SITE == 1764891758 and Catalog.FIRST_TERRITORY_SITE == 1764891908 and Catalog.SITE_ID_LIMIT == 1764891912
		and Catalog.is_settlement_port(Catalog.FIRST_STRATEGY_PORT_SITE - 1)
		and not Catalog.is_strategy_port(Catalog.FIRST_STRATEGY_PORT_SITE - 1)
		and not Catalog.is_site_id(Catalog.SITE_ID_LIMIT),
		"Five station addresses append after all prior site IDs")
	var baseline := Generated.build(Catalog.AUTHORED_DESTINATION_COUNT)
	for system in range(Catalog.AUTHORED_SYSTEM_COUNT, Catalog.PRE_BINARY_SYSTEM_COUNT):
		var original: Dictionary = baseline.systems[system - Catalog.AUTHORED_SYSTEM_COUNT]
		var current := Catalog.system(system)
		for old_site: int in original.targets:
			_expect(Catalog.site(old_site) == baseline.sites[old_site - Catalog.AUTHORED_DESTINATION_COUNT],
				"Original generated descriptor %d remains exactly unchanged" % old_site)
		var reconstructed := current.duplicate(true)
		if reconstructed.has("strategy_port"):
			reconstructed.erase("strategy_port")
			reconstructed.targets = original.targets
			reconstructed.ports = original.ports
			reconstructed.description = original.description
		_expect(reconstructed == original,
			"System %d keeps its seed, original arrival, resources, coordinates and all other original metadata" % system)
	var seen_systems: Array[int] = []
	var seen_ports: Array[int] = []
	for colony: Dictionary in Catalog.STRATEGY_COLONIES:
		var system := int(colony.system)
		var port := int(colony.port)
		var original: Dictionary = baseline.systems[system - Catalog.AUTHORED_SYSTEM_COUNT]
		_expect(system == [7, 8, 10, 5, 9][seen_systems.size()]
			and port == Catalog.FIRST_STRATEGY_PORT_SITE + seen_ports.size()
			and (seen_ports.size() < 3 or colony.name.begins_with(original.name + " · ")),
			"Original sponsor addresses stay fixed and the second wave uses local system names")
		_expect(original.ports.is_empty() and not seen_systems.has(system) and not seen_ports.has(port)
			and system not in [Catalog.HEATHER_SYSTEM, Catalog.LIMIT_SYSTEM]
			and Catalog.is_port(port) and Catalog.is_procedural_port(port)
			and not Catalog.is_settlement_port(port) and not Ground.is_port(port)
			and not Catalog.is_mine_site(port) and Catalog.system_of_site(port) == system
			and Catalog.targets_for(system) == original.targets + [port]
			and Catalog.ports_for(system) == [port] and Catalog.system(system).strategy_port == port,
			"Colony %d reserves one new orbital terminal without repurposing an inhabited or old quest target" % system)
		seen_systems.append(system)
		seen_ports.append(port)
		for source: int in colony.source_ports:
			var origin := Catalog.system_of_site(source)
			_expect(Catalog.is_port(source) and Catalog.jump_distance(origin, system) <= Catalog.GENERATED_SCAN_RANGE
				and Catalog.jump_cost(origin, system) > 0 and Catalog.jump_cost(origin, system) < 100,
				"Colony %d is within normal scanner range and fuel budget from source port %d (%.3f ly)" % [
					system, source, Catalog.jump_distance(origin, system)])
	var copied := Catalog.strategy_colonies()
	copied[0].materials.ore = 9999
	copied[0].source_ports.append(99)
	_expect(Catalog.STRATEGY_COLONIES[0].materials.ore == 12
		and Catalog.strategy_colonies()[0].source_ports == [0, 10],
		"Published strategy candidates return independent material and source-port records")


func _test_orbit(colony: Dictionary) -> void:
	var port := int(colony.port)
	var system := int(colony.system)
	var primary := Catalog.star_for(system)
	var radius := float(colony.orbit_radius)
	var descriptor := Catalog.site(port)
	var start := Orbit.sample(port, 0.0)
	var period := Orbit.period(port)
	var extrema := Orbit.extrema(port)
	_expect(Orbit.orbit_parent(port) == primary and period > 0.0
		and start.position == descriptor.center and start.velocity.is_finite()
		and absf(extrema.x - radius) < 0.005 and absf(extrema.y - radius) < 0.005
		and Orbit.body_gravity_parameter(port) == 0.0,
		"Station %d has a circular outer orbit around its real local primary and introduces no fictitious gravity" % port)
	var original_envelope := float(Catalog.site(primary).radius)
	for body: int in Catalog.mines_for(system):
		var old := Catalog.site(body)
		original_envelope = maxf(original_envelope, Orbit.extrema(body).y + float(old.radius) + float(old.gate_offset))
	# Include station hull, its approach gate and the normal 90 m jump arrival offset.
	var inbound_envelope := radius - float(descriptor.radius) - float(descriptor.gate_offset) - 90.0
	_expect(inbound_envelope > original_envelope + 500.0,
		"Station %d clears every old body's complete radial envelope, independent of phase (%.1f m margin)" % [
			port, inbound_envelope - original_envelope])
	for epoch: float in [-100000.0, 0.0, 1000.0, 100000.0, 92000000.0]:
		var sample := Orbit.sample(port, epoch)
		var center: Vector3 = Orbit.sample(primary, epoch).position
		_expect(sample.position.is_finite() and sample.velocity.is_finite()
			and absf(sample.position.distance_to(center) - radius) < 0.008,
			"Station %d stays on its safe orbit at epoch %.0f" % [port, epoch])
	var end := Orbit.sample(port, period)
	var previous: Vector3 = Orbit.sample(port, 999.75).position
	var following: Vector3 = Orbit.sample(port, 1000.25).position
	var analytic: Vector3 = Orbit.sample(port, 1000.0).velocity
	_expect(end.position.distance_to(start.position) < 0.008
		and ((following - previous) / 0.5).distance_to(analytic) < 0.003,
		"Station %d closes its period and has a velocity matching actual motion" % port)


func _test_economy(colony: Dictionary) -> void:
	var port := int(colony.port)
	var local := Economy.profile(port, 0, 1, 0, false)
	_expect(local.get("streamed", false) and local.specialty == colony.specialty
		and Economy.repair_price(port) > 0 and Catalog.refuel_price(port) > 0,
		"Station %d supports its distinct service/economy specialty after authorization" % port)
	for good: String in ["ore", "circuits", "rations", "hydrogen"]:
		_expect(Economy.price(port, good, "buy", local) > Economy.price(port, good, "sell", local)
			and Economy.price(port, good, "sell", local) > 0,
			"Station %d has usable %s market spreads" % [port, good])
	var market := Economy.new()
	var initial := market.stock(port, "circuits")
	_expect(initial >= 2 and market.change_stock(port, "circuits", -2)
		and market.stock(port, "circuits") == initial - 2,
		"Station %d uses independently mutable sparse procedural stock" % port)
	var resumed := Economy.new()
	var permission := func(site: int) -> bool: return site == port
	_expect(resumed.restore(market.snapshot(), false, false, false, false, false,
		market.hidden_snapshot(), permission) and resumed.stock(port, "circuits") == initial - 2,
		"Station %d inventory cold-loads through the existing authorized-port economy API" % port)
	var forbidden := Economy.new()
	_expect(not forbidden.restore(market.snapshot(), false, false, false, false, false,
		market.hidden_snapshot(), func(_site: int) -> bool: return false),
		"Dormant or unauthorized station %d inventory is rejected by restore" % port)


func _test_map(colony: Dictionary) -> void:
	var port := int(colony.port)
	var chart := Map.SectorChart.new()
	chart.size = Vector2(1080, 520)
	chart.selected_site = port
	chart.ship_position = Catalog.site(port).center
	for target: int in Catalog.targets_for(int(colony.system)):
		chart.centers[target] = Orbit.sample(target, 1000.0).position
	chart.orbit = Orbit.orbit_points(port, 1000.0)
	_expect(chart.orbit.size() == Orbit.ORBIT_SEGMENTS + 1 and chart.orbit[0].distance_to(chart.orbit[-1]) < 0.008,
		"Station %d publishes a closed 97-point map orbit" % port)
	for side: bool in [false, true]:
		chart.side_view = side
		var bounds: Rect2 = chart._bounds()
		var plot: Rect2 = chart._plot_bounds()
		var visible := bounds.position.is_finite() and bounds.size.is_finite()
		for point: Vector3 in chart.orbit:
			visible = visible and plot.grow(0.01).has_point(chart._project(point, plot, bounds))
		for point: Vector3 in chart.centers.values():
			visible = visible and plot.grow(0.01).has_point(chart._project(point, plot, bounds))
		_expect(visible, "Station %d's full outer orbit and all old bodies fit the actual %s chart projection" % [
			port, "side" if side else "top"])
	chart.free()


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition
