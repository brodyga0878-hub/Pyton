extends RefCounted
## Flight coordinates are local to the current star system.

const MiningRig = preload("res://scripts/mining_rig.gd")
const DosFit := preload("res://scripts/dos_outfitting.gd")
const DosEquipment := preload("res://scripts/dos_equipment.gd")
const ShipSystems = preload("res://scripts/ship_systems.gd")
const Catalog = preload("res://scripts/sector_catalog.gd")
const Orbit = preload("res://scripts/orbit_ephemeris.gd")
const Dynamics = preload("res://scripts/orbital_dynamics.gd")
const Navigation = preload("res://scripts/orbital_navigation.gd")
const Rendezvous = preload("res://scripts/rendezvous_navigation.gd")
const Atmosphere = preload("res://scripts/atmosphere.gd")
const Terrain = preload("res://scripts/surface_terrain.gd")
const Diplomacy := preload("res://scripts/thargoid_diplomacy.gd")
const FirstContact := preload("res://scripts/first_contact.gd")
const Thargoids := preload("res://scripts/thargoid_civilization.gd")
const ThargoidSurvey := preload("res://scripts/thargoid_survey.gd")
const Piracy := preload("res://scripts/piracy.gd")
const Territory := preload("res://scripts/territory.gd")
const HiveCouncil := preload("res://scripts/hive_council.gd")
const Company := preload("res://scripts/company.gd")
const Underworld := preload("res://scripts/underworld.gd")
const PilotRoster := preload("res://scripts/pilot_roster.gd")
const HuntersGuild := preload("res://scripts/hunters_guild.gd")
const TradeDirector := preload("res://scripts/trade_director.gd")
const SupplyNetwork := preload("res://scripts/supply_network.gd")
const Economy = preload("res://scripts/port_economy.gd")
const NpcFreight = preload("res://scripts/npc_freight.gd")
const GalacticRoute = preload("res://scripts/galactic_route.gd")
const Traffic = preload("res://scripts/sector_traffic.gd")
const Patrol = preload("res://scripts/patrol_encounter.gd")
const Expedition = preload("res://scripts/expedition.gd")
const FactionFronts = preload("res://scripts/faction_fronts.gd")
const ConvoyOrders = preload("res://scripts/convoy_orders.gd")
const DockAccess = preload("res://scripts/dock_access.gd")
const Passengers = preload("res://scripts/passengers.gd")
const Crew = preload("res://scripts/crew.gd")
const Cartography = preload("res://scripts/cartography.gd")
const FlightFrame = preload("res://scripts/flight_frame.gd")
const Customs = preload("res://scripts/customs.gd")
const UnattendedMining = preload("res://scripts/unattended_mining.gd")
const OrbitalMining = preload("res://scripts/orbital_mining.gd")
const SurfaceProcessor = preload("res://scripts/surface_processor.gd")
const CargoPods = preload("res://scripts/cargo_pods.gd")
const HyperspaceTrails = preload("res://scripts/hyperspace_trails.gd")
const PortAccount = preload("res://scripts/port_account.gd")
const CivicReputation = preload("res://scripts/civic_reputation.gd")
const MissingPerson = preload("res://scripts/missing_person.gd")
const MissionCalendar = preload("res://scripts/mission_calendar.gd")
const CombatSystems = preload("res://scripts/combat_systems.gd")
const CombatOrdnance := preload("res://scripts/combat_ordnance.gd")
const CombatPulse := preload("res://scripts/combat_pulse.gd")
const TurretBatteries := preload("res://scripts/turret_batteries.gd")
const FactionStrategy := preload("res://scripts/faction_strategy.gd")
const SurfaceEva := preload("res://scripts/surface_eva.gd")
const SurfaceOutpost := preload("res://scripts/surface_outpost.gd")
const PlayerTransport := preload("res://scripts/player_transport.gd")
const InterstateIndustry := preload("res://scripts/interstate_industry.gd")
const IndustrialDevelopment := preload("res://scripts/industrial_development.gd")
const IndustrialExports := preload("res://scripts/industrial_exports.gd")
const IndustrialPowerSupply := preload("res://scripts/industrial_power_supply.gd")
const PilotPowerTender := preload("res://scripts/pilot_power_tender.gd")
const TradeLedger := preload("res://scripts/trade_ledger.gd")
const StateFinance := preload("res://scripts/state_finance.gd")
const InterstateProcurement := preload("res://scripts/interstate_procurement.gd")
const EscapePod := preload("res://scripts/escape_pod.gd")
const ShipMaintenance := preload("res://scripts/ship_maintenance.gd")
const CombatTargeting = preload("res://scripts/combat_targeting.gd")
const Ground = preload("res://scripts/ground_port.gd")
const SpeedHold = preload("res://scripts/speed_hold.gd")
const CivilianTraffic = preload("res://scripts/civilian_traffic.gd")
const PilotCareer = preload("res://scripts/pilot_career.gd")
const BranchingStory = preload("res://scripts/branching_story.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const SectorNews = preload("res://scripts/sector_news.gd")
const Turner = preload("res://scripts/ffe_investigation.gd")
const Assignments = preload("res://scripts/dos_assignments.gd")
const Race = preload("res://scripts/wiccan_ware.gd")
const Periodicals = preload("res://scripts/periodicals.gd")
const Reconnaissance = preload("res://scripts/reconnaissance.gd")
const OperationPrograms := preload("res://scripts/operation_programs.gd")
const RigFleet := preload("res://scripts/rig_fleet.gd")
const StationHull := preload("res://scripts/station_hull.gd")
const LawNetwork := preload("res://scripts/law_network.gd")
const FlightRadio := preload("res://scripts/flight_radio.gd")
const ShipHangar := preload("res://scripts/ship_hangar.gd")
const CommanderRecord := preload("res://scripts/commander_record.gd")
const SAVE_SCHEMA := 96
const INDUSTRY_SOURCE := 0
const INDUSTRY_SOURCES := [INDUSTRY_SOURCE, 1, Catalog.FRINGE_SECOND_PORT]
const INDUSTRY_DESTINATION := InterstateIndustry.MARKET_PORT
const INDUSTRY_AUTHORITY := 1
const INDUSTRY_LOT := InterstateProcurement.LOT
const INDUSTRY_GROSS := TradeLedger.ORE_GROSS
const INDUSTRY_DUTY := TradeLedger.ORE_DUTY
const INDUSTRY_CARRIER_NAME := InterstateProcurement.NAME
const INDUSTRY_CARRIER_ID := "freighter-velar-ore"
const INDUSTRY_EXPORT_ID := "freighter-velar-circuits"
const INDUSTRY_POWER_ID := "freighter-velar-power"
const POWER_TENDER_STOCK_LIMIT := 8
const BANK_LOAN := 300
const BANK_PAYMENT := 100
const CONTRACT_EXPIRED := 3
const FLYBY_SCAN_RANGE := 7800.0
const FLYBY_TRACK_RANGE := 1200.0
const INTERRUPTED_LABELS := {
	"autopilot": "автопилот", "rig_approach": "заход к буру", "orbit_maneuver": "орбитальный манёвр",
	"rendezvous": "автоматическое сближение", "patrol_course": "наведение дозора",
	"project_course": "наведение экспедиции", "convoy_course": "курс к конвою",
	"dock_roll_sync": "синхронизация крена", "unpaid_jump_charge": "зарядка прыжкового привода",
	"scoop": "сбор водорода", "time_scale": "ускорение времени",
}
const POWERED_ASSISTS := ["autopilot", "rig_approach", "orbit_maneuver", "rendezvous", "patrol_course", "project_course", "convoy_course"]
const REMOTE_RIG_ACCESS_DISTANCE := 20.0
const MINING_PULSE_RANGE := 200.0
const MINING_PULSE_FUEL := 0.4
const MINING_BEAM_DURATION := 0.24
const FRAGMENT_COLLECT_RANGE := 145.0
const FRAGMENT_COLLECT_SPEED := 7.0
const CARGO_TRACTOR_RANGE := 520.0
const CARGO_TRACTOR_MAX_SPEED := 18.0
const CARGO_TRACTOR_FUEL := 1.5
const CARGO_TRACTOR_CONE := 18.0 * PI / 180.0
const CARGO_TRACTOR_BEAM_SECONDS := 0.55
const FUEL_PUMP_THRESHOLD := 0.35
const MISSILE_DAMAGE := 28.0
const MISSILE_HIT_RADIUS := 3.0
const SHIPYARD_PORTS := [0, 10, Catalog.FRINGE_ARRIVAL_PORT]
const SPECIALIST_STOCK := {
	"passenger_cabin": [1, Catalog.LUNAR_OUTPOST_PORT], "premium_cabin": [1, Catalog.LUNAR_OUTPOST_PORT],
	"cloud_analyzer": [10, Catalog.LUNAR_OUTPOST_PORT], "survey_scanner": [10, Catalog.LUNAR_OUTPOST_PORT],
}
const CLOUD_ANALYZER_RANGE := 900.0
const SHIPYARD_STOCK_SECONDS := 600.0
const SHIPYARD_FEATURES_START := 5
const SHIPYARD_FEATURES_PERIOD := 8
const SHIPYARD_SPECIALTY_STOCK := {
	0: ShipSystems.EXPLORER_HULL, 10: ShipSystems.MINER_HULL,
	Catalog.FRINGE_ARRIVAL_PORT: ShipSystems.ESCORT_HULL,
}
const SHIPYARD_ROLE_PORTS := {
	"shuttle": 0, "courier": 0, "atmospheric": 0, "explorer": 0,
	"engineering": 10, "freighter": 10, "interceptor": Catalog.FRINGE_ARRIVAL_PORT,
	"heavy": Catalog.FRINGE_ARRIVAL_PORT, "carrier": Catalog.FRINGE_ARRIVAL_PORT,
}
const LEGACY_HULL_ROLES := {
	ShipSystems.STARTER_HULL: "courier", ShipSystems.FREIGHTER_HULL: "freighter",
	ShipSystems.SURVEY_HULL: "explorer", ShipSystems.UTILITY_HULL: "engineering",
	ShipSystems.INTERCEPTOR_HULL: "interceptor", ShipSystems.HAULER_HULL: "heavy",
	ShipSystems.EXPLORER_HULL: "explorer", ShipSystems.MINER_HULL: "engineering",
	ShipSystems.ESCORT_HULL: "interceptor", ShipSystems.SCOUT_HULL: "explorer",
	ShipSystems.TENDER_HULL: "engineering",
}
const TIME_SCALES := [1, 4, 16]
const SETTLED_TIME_SCALES := [1, 4, 16, 64, 256, 1024, 10000]
const COAST_TIME_SCALES := [1, 4, 16, 64, 128, 256]
const CALENDAR_WAIT_RATE := 1024
const COAST_TIME_STEP := 0.125
const FAST_WAIT_STEP := 4.0
const FAST_WAIT_DEADLINE_MARGIN := 15.0
const MAX_FLIGHT_STEP := 1.0 / 60.0
const JUMP_CHARGE := 2.5
const JUMP_TRANSIT_WALL := 0.45
const LEGACY_JUMP_PRICING := 0
const MASS_JUMP_PRICING := 1
const BRIDGE_PRICING := 2
const SAVE_CLOCK_LIMIT := 3155760000.0
const JUMP_BRAKE := 67.0
const NAVIGATOR_JUMP_CHARGE := 2.2
const EMERGENCY_HULL_LIMIT := 50.0
const EMERGENCY_FAULT_LIMIT := 25.0
const EMERGENCY_EXTRA_SECONDS := 12.0
const JUMP_SPEED := 42.0
const JUMP_CLEARANCE := 45.0
const ARRIVAL_OFFSET := 90.0
const MAX_SPEED := 145.0
const RESERVE_SPEED := 42.0
const SCOOP_RATE := 7.0
const GAS_SCOOP_RATE := 8.5
const GAS_SCOOP_MIN_ALTITUDE := 26.0
const GAS_SCOOP_MAX_ALTITUDE := 84.0
const GAS_SCOOP_SPEED := Catalog.GAS_SCOOP_SPEED
const SCOOP_PASS_SPEED := 8.0
const HEAT_SCOOP_SLOW := 55.0
const HEAT_SCOOP_LIMIT := 76.0
const HEAT_DAMAGE_LIMIT := 85.0
const MAX_STEER := 1.45
const MAX_PITCH := PI * 0.5
const LEGACY_MAX_PITCH := 1.42
const MAX_ROLL := ShipSystems.COURIER_ROLL_RATE
const DOCK_SPEED := 5.0
const DOCK_ROLL_ERROR := 0.16
const DOCK_AIM_ERROR := 0.15
const DOCK_GUIDE_DISTANCE := 180.0
const DOCK_SYNC_AIM := 32.0
const DOCK_AUTO_DISTANCE := 2.7
const DOCK_AUTO_SPEED := 3.0
const DEPARTURE_SECONDS := 3.2
const DEPARTURE_DISTANCE := 15.0
const DEPARTURE_SPEED := 6.0
# Conservative look-ahead bounds for orbital planning.
const HULL_X := 32.0
const HULL_Y := 27.0
const HULL_Z := 23.0
const ASTEROID_TARGET := 2
const ASTEROID_CENTER := Vector3(-215, -70, -415)
const ASTEROID_PAD := ASTEROID_CENTER + Vector3(0, 0, 43)
const ASTEROID_GATE := ASTEROID_CENTER + Vector3(0, 0, 105)
const LANDING_SPEED := 4.0
const LANDING_RADIUS := 8.0
const FREE_LANDING_MAX_HEIGHT := 10.0
const LANDING_GUIDE_HEIGHT := 90.0
const LANDING_ANGLE := 20.0
const GEAR_TRAVEL_SECONDS := 1.4
const IMPACT_DAMAGE_SPEED := 14.0
const PATROL_CRUISE_SPEED := 70.0
const CONVOY_CRUISE_SPEED := 105.0
const CONVOY_ESCORT_SPACING := 54.0
const CONVOY_AIM_SPACING := 142.0
const FRAME_MARGIN := 110.0
const STAR_WARP_MARGIN := 120.0
const MAX_SAVED_SPEED := MAX_SPEED * 1.56 + 8.0
const ORBIT_MIN_RADIUS := 520.0
const ORBIT_MAX_RADIUS := 1800.0
const ORBIT_MAX_SPEED := 30.0
const ORBIT_MIN_FUEL := 3.0
const ORBIT_CLEARANCE := 110.0
const ORBIT_BURN_ACCELERATION := 12.0
const ORBIT_SPEED_TOLERANCE := 0.12
const ORBIT_TIMEOUT := 11.0
const ORBIT_ALIGNMENT := cos(deg_to_rad(3.0))
const RENDEZVOUS_HOLD_DISTANCE := 4.0
const RENDEZVOUS_HOLD_SPEED := 1.0

var position := Vector3(0, 0, -152)
var velocity := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var throttle := 0.0
var boost := false
var flight_assist := true
var local_gravity := false
var dos_coast: Dynamics.DosCoast
var watch_calendar := false
var orbit_maneuver := false
var orbit_maneuver_focus := -1
var rendezvous_active := false
var docked := 0
var dock_roll_sync := -1
var dock_access := DockAccess.new()
var _departure_requested := false
var _departure_seconds := -1.0
var landed_site := -1
var _flyby_site := -1
var landing_direction := Vector3.ZERO
var _eva := SurfaceEva.new()
var _outpost := SurfaceOutpost.new()
var landed: bool:
	get:
		return landed_site >= 0
var gear_extension := 0.0
var gear_deployed := false
var mining := MiningRig.new()
var ship := ShipSystems.new()
var _ship_hangar := ShipHangar.new()
var _player_transport := PlayerTransport.new()
var market := Economy.new()
var thargoids := Thargoids.new()
var diplomacy := Diplomacy.new()
var first_contact := FirstContact.new()
var piracy := Piracy.new()
var territory := Territory.new()
var hive_council := HiveCouncil.new()
var company := Company.new()
var underworld := Underworld.new()
var roster := PilotRoster.new()
var guild := HuntersGuild.new()
var director := TradeDirector.new()
var supply_network := SupplyNetwork.new()
var _interstate_industry := InterstateIndustry.new()
var _state_finance := StateFinance.new()
var _interstate_procurement := InterstateProcurement.new()
var _development := IndustrialDevelopment.new()
var _industrial_exports := IndustrialExports.new()
var _industrial_power := IndustrialPowerSupply.new()
var _pilot_power_tender := PilotPowerTender.new()
var _trade_ledger := TradeLedger.new()
var _industry_order_id := 0
var _industry_order_settled := false
var _industry_order_source := -1
var freight := NpcFreight.new()
var patrol := Patrol.new()
var patrol_course := false
var expedition := Expedition.new()
var factions := FactionFronts.new()
var _faction_strategy := FactionStrategy.new()
var convoy_order := ConvoyOrders.new()
var passengers := Passengers.new()
var crew := Crew.new()
var cartography := Cartography.new()
var frame := FlightFrame.new()
var speed_hold := SpeedHold.new()
var customs := Customs.new()
var _port_account := PortAccount.new()
var _civic := CivicReputation.new()
var _missing_person := MissingPerson.new()
var _reconnaissance := Reconnaissance.new()
var _operations := OperationPrograms.new()
var _tracked_operation := ""
var _rig_fleet := RigFleet.new()
var remote_rig: UnattendedMining = _rig_fleet.current()
var orbital_mining := OrbitalMining.new()
var _processor := SurfaceProcessor.new()
var _cargo_pods := CargoPods.new()
var combat := CombatSystems.new()
var _turrets := TurretBatteries.new()
var _escape := EscapePod.new()
var _maintenance := ShipMaintenance.new()
var _targeting := CombatTargeting.new()
var _law := LawNetwork.new()
var _comms_receipt := ""
var navigation_computer_fitted := true
var missile_telemetry_fitted := true
var ambient := CivilianTraffic.new()
var career := PilotCareer.new()
var story := BranchingStory.new()
var news := SectorNews.new()
var _turner := Turner.new()
var _assignments := Assignments.new()
var _race := Race.new()
var _periodicals := Periodicals.new()
var _mining_beam: Dictionary = {}
var _wing_beam: Dictionary = {}
var _tractor_beam: Dictionary = {}
var convoy_course := false
var project_course := false
var _lunar_course := false
var scooping := false
var _scoop_body := -1
var _scoop_progress := 0.0
var star_heat := 0.0
var entry_heat := 0.0
var system_id := Catalog.HOME_SYSTEM
var jump_target := -1
var jump_seconds_left := 0.0
var _jump_charge_total := JUMP_CHARGE
var _jump_transit_duration := 0.0
var _jump_paid_fare := 0
var _jump_paid_pricing := MASS_JUMP_PRICING
var _jump_emergency := false
var _jump_requested := -1
var _hyperspace := HyperspaceTrails.new()
var _tracked_hyperspace_id := ""
var _jump_route: Array[int] = []
var target := 1
var planned_target := -1
var autopilot := false
var autopilot_phase := ""
var credits := 0
var deliveries := 0
var contract_stage := 0
var contract_origin := -1
var _contract_issuer := -1
var contract_destination := -1
var contract_route_id := ""
var _contract_started_at := -1.0
var _contract_due_at := INF
var contract_leg := -1
var elapsed := 0.0
var orbit_time := 0.0
var time_scale := 1
var time_paused := false
var _calendar_wait_until := -1.0
var status_event := ""
var status_message := ""
var _dos_commander: Dictionary = {}

var _approach_committed := false
var _rig_approach := false
var _processor_approach := false
var _outpost_approach := Vector3.ZERO
var _departure_site := -1
var _departure_leg := 0
var _departure_axis := Vector3.ZERO
var _sample_time := -1.0
var _samples: Dictionary[int, Dictionary] = {}
var _orientation := Quaternion.IDENTITY
var _orientation_angles := Vector3.ZERO
var _orbit_normal := Vector3.ZERO
var _orbit_seconds := 0.0
var _orbit_phase := ""
var _rendezvous_site := -1
var _rendezvous_gap := 150
var _rendezvous_offset := Vector3.ZERO
var _rendezvous_holding := false
var _entry_site := -1


func _init() -> void:
	_interstate_procurement.activate(orbit_time)
	_faction_strategy.configure(Catalog.strategy_colonies(), orbit_time)
	factions.bind_strategy(_faction_strategy)
	expedition.bind_strategy(_faction_strategy)
	factions.territory = territory
	expedition.territory = territory
	factions.civilization = thargoids
	expedition.civilization = thargoids


func start_solar_voyage() -> void:
	system_id = Catalog.SOLAR_SYSTEM
	cartography.mark_discovered(system_id, orbit_time)
	docked = -1
	_port_account.leave()
	target = Catalog.SOLAR_EARTH
	var earth := Catalog.site(target)
	var orbit := Orbit.sample(target, orbit_time)
	position = orbit.position + Vector3.BACK * (float(earth.radius) + 290.0)
	velocity = orbit.velocity


func start_commander_voyage(record: Dictionary, hull_id := ShipSystems.STARTER_HULL) -> bool:
	var normalized := CommanderRecord.normalize(record)
	if normalized.is_empty():
		return false
	if hull_id == CommanderRecord.World.SOURCE:
		return _start_source_voyage(normalized)
	if hull_id not in CommanderRecord.compatible_hulls():
		return false
	if hull_id != ship.hull_id and not _activate_yard_hull(hull_id):
		return false
	start_solar_voyage()
	_dos_commander = normalized
	credits = CommanderRecord.initial_credits(normalized)
	var supplies := CommanderRecord.initial_supplies(normalized, mining.free_capacity())
	if int(supplies.hydrogen) > 0:
		mining.insert_cargo(Economy.HYDROGEN, int(supplies.hydrogen))
	ship.fuel = ship.capacity() * float(supplies.reaction_percent) / 100.0
	return true


func _start_source_voyage(record: Dictionary) -> bool:
	var start := CommanderRecord.World.origin(record)
	if start.is_empty() or not apply_dos_ship(start.model, start.drive):
		return false
	system_id = start.system
	cartography.mark_discovered(system_id, orbit_time)
	_dos_commander = record
	credits = CommanderRecord.initial_credits(record)
	var flags := int(record.get("equipment", 0))
	var room := dos_free_mass(start.model, start.drive)
	if flags & 0x4000 and room >= 1:
		ship.heat_shield = true
		room -= 1
	if flags & 0x88 and room >= 2:
		combat.ecm_fitted = true
		combat.ecm_advanced = bool(flags & 0x80)
		room -= 2
	if int(record.get("shield_raw", 0)) > 0 and room >= 4:
		combat.shield_fitted = true
		combat.shield = CombatSystems.SHIELD_CAPACITY
		room -= 4
	if flags & 0x100 and room >= 1:
		_hyperspace.installed = true
		room -= 1
	var supplies := CommanderRecord.initial_supplies(record, mini(room, mining.free_capacity()))
	ship.fuel = ship.capacity() * float(supplies.reaction_percent) / 100.0
	if int(supplies.hydrogen) > 0:
		mining.insert_cargo(Economy.HYDROGEN, int(supplies.hydrogen))
		room -= int(supplies.hydrogen)
	for good: String in Economy.DosTrade.ITEMS:
		var amount := mini(mini(room, mining.free_capacity()), int(record.get("cargo", {}).get(good, 0)))
		if good != Economy.HYDROGEN and amount > 0 and mining.insert_cargo(good, amount):
			room -= amount
	docked = start.port
	_port_account.leave()
	if docked >= 0:
		target = docked
		gear_deployed = Ground.is_port(docked)
		gear_extension = 1.0 if gear_deployed else 0.0
		_port_account.anchor(docked, orbit_time)
		_hold_docked_pose()
	elif not CommanderRecord.World.Motion.resume(self, record):
		var region := Catalog.system(system_id)
		target = int(region.get("arrival_target", region.arrival_port))
		position = target_gate(target) + Vector3.BACK * ARRIVAL_OFFSET
		velocity = Vector3.ZERO
		_refresh_flyby(false)
	for port: int in start.stocks:
		for i in range(Economy.DosTrade.ITEMS.size()):
			var good: String = Economy.DosTrade.ITEMS[i]
			var desired := mini(Economy.MAX_STOCK, int(start.stocks[port][i]))
			market.change_stock(port, good, desired - market.stock(port, good))
	return true


func commander_record() -> Dictionary:
	return _dos_commander.duplicate(true)


func speed() -> float:
	return velocity.length()


func reference_site() -> int:
	return frame.reference_site(self)


func frame_status() -> Dictionary:
	var site := reference_site()
	var drift := _reference_velocity(site) if site >= 0 else Vector3.ZERO
	var relative := Vector3.ZERO if docked >= 0 or landed else velocity - drift
	var body_fixed := frame.rotating and frame.choice == site
	var reference_basis := _reference_basis(site, orbit_time) if body_fixed else Basis.IDENTITY
	var origin := target_position(site) if site >= 0 else Vector3.ZERO
	var local_frame := reference_basis.transposed()
	var mode := "body"
	if frame.choice == FlightFrame.AUTO:
		mode = "auto"
	elif frame.choice == FlightFrame.SYSTEM:
		mode = "system"
	return {
		"mode": mode, "choice": frame.choice, "reference": site,
		"name": Catalog.system(system_id).name if site < 0 else target_name(site),
		"available": jump_seconds_left <= 0.0 and not _departure_requested,
		"surface": body_fixed or (site >= 0 and _reference_ground_weight(site) > 0.0),
		"velocity": drift, "relative_velocity": relative, "relative_speed": relative.length(),
		"rotating": body_fixed, "basis": reference_basis, "origin": origin,
		"local_position": local_frame * (position - origin), "local_velocity": local_frame * relative,
		"local_attitude": local_frame * attitude(),
	}


func can_rotate_reference(site: int) -> bool:
	return site in local_targets() and FlightFrame.supports_rotation(site)


func set_reference_frame(selection: int, rotating := false) -> bool:
	if jump_seconds_left > 0.0 or _departure_requested or (selection == frame.choice and rotating == frame.rotating) \
			or not frame.select(selection, local_targets(), rotating):
		return false
	var chosen := "Автоматический выбор"
	if selection == FlightFrame.SYSTEM:
		chosen = "Система «%s»" % Catalog.system(system_id).name
	elif selection >= 0:
		chosen = target_name(selection)
		if rotating:
			chosen += " · по вращению"
	_announce("reference_frame", "Кадр полёта · %s." % chosen)
	return true


func cycle_reference_frame() -> bool:
	if frame.choice == FlightFrame.AUTO:
		return set_reference_frame(FlightFrame.SYSTEM)
	if frame.choice == FlightFrame.SYSTEM and target in local_targets():
		return set_reference_frame(target)
	return set_reference_frame(FlightFrame.AUTO)


func relative_speed() -> float:
	if docked >= 0 or landed:
		return 0.0
	var site := reference_site()
	return velocity.distance_to(_reference_velocity(site)) if site >= 0 else speed()


func speed_relative_to(index: int) -> float:
	return (velocity - target_velocity(index)).length()


func clock_status() -> Dictionary:
	var label := calendar_stamp(orbit_time)
	var parts := label.split(" · ", false, 1)
	return {
		"stamp": label, "date": parts[0] if parts.size() == 2 else "",
		"clock": parts[1] if parts.size() == 2 else "", "epoch": orbit_time,
		"paused": time_paused, "scale": time_scale, "next_midnight": MissionCalendar.next_midnight(orbit_time, watch_calendar),
		"wait_until": _calendar_wait_until,
	}


func calendar_stamp(epoch: float) -> String:
	return MissionCalendar.stamp(epoch, watch_calendar)


func set_watch_calendar(enabled: bool) -> bool:
	if watch_calendar == enabled:
		return false
	watch_calendar = enabled
	return true


func toggle_time_pause() -> bool:
	time_paused = not time_paused
	if time_paused:
		_announce("time_paused", "Ход времени приостановлен.")
	else:
		_announce("time_resumed", "Ход времени возобновлён.")
	return true


func time_status() -> Dictionary:
	if _eva.active():
		return {"allowed": false, "reason": "На поверхности вне корабля"}
	if _escape.active:
		return {"allowed": false, "reason": "Спасательная капсула ожидает буксир"}
	if _law.is_tracking():
		return {"allowed": false, "reason": "Вызов службы порядка"}
	if _jump_transit_duration > 0.0:
		return {"allowed": false, "reason": "Переход в гиперпространстве"}
	if jump_seconds_left > 0.0:
		return {"allowed": false, "reason": "Зарядка прыжкового привода"}
	if _departure_requested:
		return {"allowed": false, "reason": "Выход из дока"}
	if gear_extension != (1.0 if gear_deployed else 0.0):
		return {"allowed": false, "reason": "Шасси в движении"}
	if orbit_maneuver:
		return {"allowed": false, "reason": "Орбитальный манёвр"}
	if rendezvous_active:
		return {"allowed": false, "reason": "Сближение с объектом" if not _rendezvous_holding else "Удержание позиции"}
	if scooping:
		return {"allowed": false, "reason": "Сбор топлива"}
	if patrol.in_danger(self) or ambient.in_danger(self) or combat.has_active_ordnance():
		return {"allowed": false, "reason": "Боевой контакт"}
	if convoy_course or convoy_order.in_danger(self):
		return {"allowed": false, "reason": "Сближение с конвоем"}
	if docked >= 0 or landed:
		var fast_available := orbit_time < _fast_wait_stop_epoch()
		return {"allowed": true, "reason": "", "max_rate": SETTLED_TIME_SCALES[-1] if fast_available else TIME_SCALES[-1]}
	if Atmosphere.sample(self, position, velocity).inside:
		return {"allowed": false, "reason": "Полёт в атмосфере"}
	if maxf(star_heat, entry_heat) >= HEAT_SCOOP_LIMIT:
		return {"allowed": false, "reason": "Корпус ещё горячий"}
	for id: int in local_targets():
		var radius := Catalog.SCOOP_OUTER + STAR_WARP_MARGIN if Catalog.is_star(id) else float(Catalog.site(id).radius) + FRAME_MARGIN
		if position.distance_squared_to(target_position(id)) <= radius * radius:
			return {"allowed": false, "reason": "Рядом «%s»" % target_name(id)}
	var maximum: int = TIME_SCALES[-1]
	if _fast_coast_available():
		maximum = 64 if flight_assist else COAST_TIME_SCALES[-1]
	return {"allowed": true, "reason": "", "max_rate": maximum}


func _fast_coast_available() -> bool:
	if (autopilot or patrol_course or project_course or speed_hold.enabled or throttle != 0.0
		or not combat_lock_id().is_empty() or orbit_time >= _fast_wait_stop_epoch()):
		return false
	for id: int in local_targets():
		var separation := target_position(id) - position
		var radius := Catalog.SCOOP_OUTER + STAR_WARP_MARGIN if Catalog.is_star(id) else float(Catalog.site(id).radius) + FRAME_MARGIN
		var drift := velocity - target_velocity(id)
		if separation.length() <= radius + 240.0 + drift.length() * 4.0:
			return false
	return true


func cycle_time_scale() -> bool:
	if time_paused:
		_announce("time_denied", "Возобновите ход времени.")
		return false
	var availability := time_status()
	if not availability.allowed:
		_announce("time_denied", "Ускорение недоступно. %s." % availability.reason)
		return false
	var rates := TIME_SCALES
	if int(availability.max_rate) == SETTLED_TIME_SCALES[-1]:
		rates = SETTLED_TIME_SCALES
	elif int(availability.max_rate) > TIME_SCALES[-1]:
		rates = COAST_TIME_SCALES.slice(0, COAST_TIME_SCALES.find(int(availability.max_rate)) + 1)
	_calendar_wait_until = -1.0
	time_scale = rates[(rates.find(time_scale) + 1) % rates.size()]
	_announce("time_scale", "Скорость времени ×%d." % time_scale)
	return true


func reset_time_scale() -> bool:
	_calendar_wait_until = -1.0
	if time_scale == 1:
		return false
	time_scale = 1
	_announce("time_normal", "Возврат к обычному времени.")
	return true


func calendar_wait_status(epoch: float) -> Dictionary:
	var reason := ""
	if not is_finite(epoch) or epoch <= orbit_time or epoch > SAVE_CLOCK_LIMIT:
		reason = "Выберите будущую дату в пределах календаря."
	elif time_paused:
		reason = "Возобновите ход времени."
	elif docked < 0 and not landed:
		reason = "Ожидание по календарю доступно на стоянке."
	else:
		var available := time_status()
		if not available.allowed:
			reason = str(available.reason)
		elif int(available.max_rate) <= TIME_SCALES[-1]:
			reason = "До срока задания осталось слишком мало времени."
	return {"allowed": reason.is_empty(), "reason": reason}


func wait_on_calendar(epoch: float) -> bool:
	var status := calendar_wait_status(epoch)
	if not status.allowed:
		_announce("time_denied", status.reason)
		return false
	_calendar_wait_until = epoch
	time_scale = CALENDAR_WAIT_RATE
	_announce("calendar_wait_started", "Ожидание до %s." % calendar_stamp(epoch))
	return true


func station_axis(index: int) -> Vector3:
	return Ground.basis(index, orbit_time).z if Ground.is_port(index) else Vector3.BACK


func station_angle(index: int) -> float:
	var port := Catalog.site(index)
	return wrapf(elapsed * float(port.spin) + float(port.angle), -PI, PI)


func gate_position(index: int) -> Vector3:
	return target_gate(index)


func docking_position(index: int) -> Vector3:
	return target_contact(index)


func dock_hatch_position(index: int) -> Vector3:
	return docking_position(index) + station_axis(index) * DockAccess.HATCH_AXIS_OFFSET


func target_name(index: int) -> String:
	return str(Catalog.site(index).get("name", ""))


func system_known(index: int) -> bool:
	return expedition.known(index) or cartography.discovered(index)


func known_systems() -> Array[int]:
	return _known_systems(expedition, cartography)


func system_faction_name(index: int) -> String:
	return FactionFronts.faction_name(factions.controller(index))


func station_operational(index: int) -> bool:
	if index == Turner.HIVE and _turner.hive_quarantined():
		return false
	return Catalog.is_port(index) and _site_available(index, expedition)


func body_dossier(site: int) -> Dictionary:
	var dossier := cartography.body_status(self, site)
	if not ship.cloud_analyzer or not dossier.in_system or jump_seconds_left > 0.0:
		return dossier
	var layer := Atmosphere.profile(site)
	if layer.is_empty() or float(dossier.range) > float(Catalog.site(site).radius) + float(layer.height) + CLOUD_ANALYZER_RANGE:
		return dossier
	var radial := position - target_position(site)
	var relative := (velocity - Atmosphere.air_drift(site, radial, target_velocity(site))).length()
	var band := Atmosphere.entry_band(site, relative, ship.entry_heat_factor())
	var height := float(layer.height)
	dossier["cloud_scan"] = {"density": [
			Atmosphere.density_at_altitude(site, height * 0.75), Atmosphere.density_at_altitude(site, height * 0.50),
			Atmosphere.density_at_altitude(site, height * 0.25)],
		"relative_speed": relative, "boundary_low": band.minimum_altitude, "boundary_high": band.maximum_altitude,
		"hydrogen": Catalog.is_gas_giant(site)}
	return dossier


func system_dossier(system: int) -> Dictionary:
	return cartography.system_status(self, system)


func survey_action(site: int) -> bool:
	var scan := body_dossier(site)
	if not scan.can_scan or not cartography.record(site, orbit_time):
		return false
	var report := "Наблюдение объекта «%s» записано в атлас." % target_name(site)
	var first_local_scan := not cartography.surveyed_sites().any(
		func(observed: int) -> bool: return observed != site and Catalog.system_of_site(observed) == system_id)
	if first_local_scan:
		news.record("survey-%d" % system_id, SectorNews.SURVEY_KIND, system_id, orbit_time, report)
	_announce("survey_record", report)
	return true


func galaxy_scan_status() -> Dictionary:
	var count := cartography.neighbors_to_discover(system_id).size() if system_known(system_id) else 0
	var reason := ""
	if jump_seconds_left > 0.0 or _departure_requested:
		reason = "Дождитесь окончания манёвра"
	elif count == 0:
		reason = "В пределах радиуса нет неизвестных систем"
	return {"allowed": reason.is_empty(), "unseen_count": count, "range": Catalog.GENERATED_SCAN_RANGE, "reason": reason}


func deep_scan_status() -> Dictionary:
	var result := cartography.deep_contacts(system_id)
	var reason := ""
	if legacy_galaxy():
		reason = "Для дальнего поиска начните отдельный рейс на новой карте"
	elif Catalog.is_astronomical_system(system_id):
		reason = "В каталоге HYG действует обычный радиоскан"
	elif not system_known(system_id) or _escape.active:
		reason = "Дальний поиск с этого борта недоступен"
	elif jump_seconds_left > 0.0 or _departure_requested:
		reason = "Дождитесь окончания манёвра"
	elif result.unseen_count == 0:
		reason = "Новых дальних сигналов нет"
	result["reason"] = reason
	result["allowed"] = reason.is_empty()
	return result


func scan_deep_space() -> bool:
	var scan := deep_scan_status()
	if not scan.allowed:
		return false
	var count := 0
	for id: int in scan.targets:
		if cartography.mark_discovered(id, orbit_time):
			count += 1
	if count == 0:
		return false
	var note := "Дальний поиск · открыто систем %d." % count
	if not scan.exits.is_empty():
		note += " Мостов в секторе %d." % scan.exits.size()
	_announce("deep_scan", note)
	return true


func scan_galaxy() -> bool:
	if not galaxy_scan_status().allowed:
		return false
	var count := cartography.discover_from(system_id, orbit_time)
	if count <= 0:
		return false
	_announce("galaxy_scan", "Новые звёздные отметки на карте · %d." % count)
	return true


func local_targets() -> Array:
	var targets := Catalog.targets_for(system_id)
	if system_id >= Catalog.CORE_SYSTEM_COUNT and not expedition.commissioned(system_id):
		targets = targets.filter(func(id: int) -> bool: return not Catalog.is_port(id) or station_operational(id))
	if _flyby_site >= 0:
		return targets + [_flyby_site]
	return targets


func local_flyby() -> int:
	return _flyby_site


func flyby_status(id: int) -> Dictionary:
	if id < 0 or id != _flyby_site:
		return {}
	var remaining := maxf(0.0, Catalog.flyby_close_time(id) - orbit_time)
	return {"remaining": remaining, "receding": remaining == 0.0}


func _flyby_in_range(id: int, at: Vector3, epoch: float, distance: float) -> bool:
	var center: Vector3 = _orbital_state(id).position if epoch == orbit_time else Orbit.sample(id, epoch).position
	return at.distance_squared_to(center) <= distance * distance


func _encounter_site(sector: int, epoch: float, at: Vector3, tracked: int, landing: int) -> int:
	if Catalog.is_flyby(tracked) and Catalog.system_of_site(tracked) == sector and epoch >= Catalog.flyby_open_time(tracked):
		if tracked == landing or _flyby_in_range(tracked, at, epoch, FLYBY_TRACK_RANGE):
			return tracked
	var scheduled := Catalog.flyby_for(sector, epoch)
	if scheduled >= 0 and Catalog.flyby_open(scheduled, epoch) and _flyby_in_range(scheduled, at, epoch, FLYBY_SCAN_RANGE):
		return scheduled
	return -1


func _refresh_flyby(notify := true) -> void:
	var previous := _flyby_site
	_flyby_site = _encounter_site(system_id, orbit_time, position, previous, landed_site)
	if previous == _flyby_site:
		return
	if previous >= 0:
		orbital_mining.discard_fragment(previous)
		if planned_target == previous:
			planned_target = -1
		if target == previous:
			if autopilot or rendezvous_active or orbit_maneuver:
				set_autopilot(false)
				throttle = 0.0
			target = Catalog.star_for(system_id)
		elif (rendezvous_active and _rendezvous_site == previous) or orbit_maneuver_focus == previous:
			set_autopilot(false)
			throttle = 0.0
		if frame.choice == previous or frame.auto_site == previous:
			frame.reset_on_arrival()
			_release_speed_hold(false)
	if notify:
		if _flyby_site >= 0:
			_announce("flyby_detected", "Обнаружен пролётный астероид «%s»." % target_name(_flyby_site))
		else:
			_announce("flyby_departed", "Пролётный астероид вышел из зоны слежения.")


func local_ports() -> Array:
	return Catalog.ports_for(system_id).filter(station_operational)


func _site_available(index: int, progress: RefCounted, atlas: RefCounted = null) -> bool:
	var system := Catalog.system_of_site(index)
	if (index == Catalog.LUNAR_OUTPOST_PORT or Catalog.is_strategy_port(index) or Catalog.is_thargoid_port(index) or Catalog.is_territory_port(index)) and not progress.commissioned(system):
		return false
	if system >= 0 and system < Catalog.CORE_SYSTEM_COUNT:
		return true
	if Catalog.is_generated_system(system):
		return (cartography if atlas == null else atlas).discovered(system)
	return progress.known(system) and (not Catalog.is_port(index) or progress.commissioned(system))


func target_position(index: int) -> Vector3:
	return _orbital_state(index).position


func target_velocity(index: int) -> Vector3:
	return _orbital_state(index).velocity


func _orbital_state(index: int) -> Dictionary:
	if orbit_time != _sample_time:
		_samples.clear()
		_sample_time = orbit_time
	if not _samples.has(index):
		_samples[index] = Orbit.sample(index, orbit_time)
	return _samples[index]


func _surface_axis(index: int, epoch: float) -> Vector3:
	return Terrain.spin_basis(index, epoch).z


func _rig_landing_target(index: int) -> bool:
	return _rig_approach and remote_rig.site_id == index and remote_rig.active()


func _installation_direction(index: int) -> Vector3:
	if _rig_landing_target(index):
		return remote_rig.direction
	if _processor_approach and _processor.site == index:
		return _processor.direction
	if _outpost.site == index:
		return _outpost_approach
	return Vector3.ZERO


func _approach_axis(index: int, epoch: float) -> Vector3:
	if Ground.is_port(index):
		return Ground.basis(index, epoch).z
	var patch := _installation_direction(index)
	if patch != Vector3.ZERO:
		return Terrain.spin_basis(index, epoch) * patch
	return _surface_axis(index, epoch)


func target_gate(index: int) -> Vector3:
	return target_position(index) + _approach_axis(index, orbit_time) * float(Catalog.site(index).gate_offset)


func target_contact(index: int) -> Vector3:
	var center := target_position(index)
	var patch := _installation_direction(index)
	if patch != Vector3.ZERO:
		return center + Terrain.spin_basis(index, orbit_time) * Terrain.contact(index, patch)
	return center + _approach_axis(index, orbit_time) * float(Catalog.site(index).pad_offset)


func _surface_body(site: int) -> int:
	return Ground.body(site) if Ground.is_port(site) else site


func _surface_basis(site: int, epoch: float) -> Basis:
	return Ground.basis(site, epoch) if Ground.is_port(site) else Terrain.spin_basis(site, epoch)


func surface_velocity(site: int, at_point: Vector3) -> Vector3:
	return target_velocity(site) + Terrain.spin_velocity(_surface_body(site), at_point - target_position(site))


func _reference_ground_weight(site: int) -> float:
	if Terrain.spin_rate(_surface_body(site)) <= 0.0:
		return 0.0
	var altitude := position.distance_to(target_position(site)) - float(Catalog.site(site).radius)
	return 1.0 - smoothstep(LANDING_GUIDE_HEIGHT - 20.0, LANDING_GUIDE_HEIGHT, altitude)


func _reference_velocity(site: int) -> Vector3:
	if frame.rotating and frame.choice == site:
		if Catalog.is_port(site) and not Ground.is_port(site):
			var spin := float(Catalog.site(site).spin)
			return target_velocity(site) + station_axis(site).cross(position - target_position(site)) * spin
		return surface_velocity(site, position)
	var drift := target_velocity(site)
	return drift + Terrain.spin_velocity(_surface_body(site), position - target_position(site)) * _reference_ground_weight(site)


func _reference_basis(site: int, epoch: float) -> Basis:
	if Catalog.is_port(site) and not Ground.is_port(site):
		var roll_at := station_angle(site) + (epoch - orbit_time) * float(Catalog.site(site).spin)
		return Basis(station_axis(site), roll_at)
	return _surface_basis(site, epoch)


func intercept_time(index: int) -> float:
	if Catalog.system_of_site(index) != system_id:
		return 0.0
	var from_gate := target_gate(index) - position
	var drift := surface_velocity(index, target_gate(index))
	var cruise := _cruise_limit(118.0)
	var speed_difference := maxf(1.0, cruise * cruise - drift.length_squared())
	var projection := from_gate.dot(drift)
	return (projection + sqrt(projection * projection + speed_difference * from_gate.length_squared())) / speed_difference


func roll_error(index: int) -> float:
	return angle_difference(roll, station_angle(index) if Catalog.is_port(index) else 0.0)


func _match_target_roll(delta: float) -> void:
	var limit := ship.roll_rate(mining.ore_hold) * delta
	var turn := clampf(roll_error(target), -limit, limit)
	roll = wrapf(roll + turn, -PI, PI)


func attitude() -> Basis:
	if landed:
		return landed_basis()
	return Basis(_flight_orientation())


func forward() -> Vector3:
	return attitude() * Vector3.FORWARD


func _flight_orientation() -> Quaternion:
	# Approach controllers still set the individual aiming angles.
	var angles := Vector3(pitch, yaw, roll)
	return _orientation if angles == _orientation_angles else Quaternion.from_euler(angles)


func _rotate_manual(steer: Vector2, bank: float, delta: float) -> void:
	var rates := Vector3(steer.y * MAX_STEER, -steer.x * MAX_STEER, bank * ship.roll_rate(mining.ore_hold))
	var speed := rates.length()
	if speed <= 0.000001:
		return
	var turn := Quaternion(rates / speed, speed * delta)
	_set_orientation(_flight_orientation() * turn)


func _set_orientation(facing: Quaternion) -> void:
	_orientation = facing.normalized()
	var angles := Basis(_orientation).get_euler()
	pitch = clampf(angles.x, -MAX_PITCH, MAX_PITCH)
	yaw = clampf(angles.y, -PI, PI)
	roll = clampf(angles.z, -PI, PI)
	_orientation_angles = Vector3(pitch, yaw, roll)


func set_flight_assist(enabled: bool) -> bool:
	if enabled == flight_assist or jump_seconds_left > 0.0:
		return false
	reset_time_scale()
	set_autopilot(false)
	flight_assist = enabled
	throttle = 0.0
	boost = false
	_announce("flight_assist", "Стабилизация включена." if enabled else "Режим инерции. Тормоз гасит дрейф.")
	return true


func _flight_field(at: Vector3, epoch: float) -> Dynamics.LocalField:
	return Dynamics.local_field(system_id, at, epoch, PackedVector3Array(), PackedInt32Array(), dos_coast)


func gravity_at(at: Vector3) -> Vector3:
	if dos_coast != null:
		return _flight_field(at, orbit_time).acceleration
	return Dynamics.acceleration(self, at, local_gravity)


func set_local_gravity(enabled: bool, historical := false) -> bool:
	if jump_seconds_left > 0.0 or orbit_maneuver or (historical and (not enabled or not Catalog.has_dos_system(system_id))):
		return false
	if local_gravity == enabled and historical == (dos_coast != null):
		return false
	reset_time_scale()
	local_gravity = enabled
	dos_coast = Dynamics.DosCoast.new() if historical else null
	var label := "Тяготение главного тела." if enabled else "Суммарное тяготение."
	_announce("gravity_model", "Инерционный полёт по модели DOS." if historical else label)
	return true


func orbit_status(focus_id := -1) -> Dictionary:
	var star := Catalog.star_for(system_id)
	var focus := _orbit_focus(focus_id)
	var site := Catalog.site(focus)
	var mu := Dynamics.gravity_parameter(focus) if Catalog.system_of_site(focus) == system_id else 0.0
	var center := target_position(focus) if mu > 0.0 else Vector3.ZERO
	var relative_velocity := velocity - target_velocity(focus) if mu > 0.0 else Vector3.ZERO
	var radial := position - center
	var result := Navigation.elements(position, relative_velocity, center, mu)
	var normal := _orbit_normal if orbit_maneuver else Navigation.orbit_normal(radial, relative_velocity, forward())
	var delta_v := relative_velocity.distance_to(Navigation.circular_velocity(radial, normal, mu))
	var band := _orbit_band(focus, center) if mu > 0.0 else Vector2.ZERO
	var reason := "Выберите звезду, планету или луну этой системы"
	if mu > 0.0:
		reason = _orbit_block_reason(focus, radial.length(), relative_velocity.length(), band, not orbit_maneuver)
	if reason.is_empty() and not orbit_maneuver and delta_v <= _orbit_speed_tolerance(focus, float(result.circular_speed)):
		reason = "Скорость уже близка к круговой"
	var measurable: bool = result.valid and docked < 0 and not landed and jump_seconds_left <= 0.0
	var surface_radius := float(site.get("radius", 0.0))
	var collision_radius := surface_radius
	if Catalog.is_star(focus):
		collision_radius = Catalog.stellar_clearance(focus)
	elif Catalog.is_mine_site(focus):
		collision_radius = surface_radius * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
	result.merge({
		"star": star, "focus": focus, "focus_kind": site.get("kind", ""),
		"name": str(site.get("name", "")), "classification": (
			("bound" if result.bound else "escape") if measurable else "unavailable"
		),
		"altitude": maxf(0.0, float(result.radius) - surface_radius),
		"relative_speed": relative_velocity.length(),
		"collision_radius": collision_radius,
		"approach_min": band.x, "approach_max": band.y,
		"allowed": reason.is_empty() and not orbit_maneuver,
		"reason": "Можно выполнить орбитальный манёвр" if reason.is_empty() else reason,
		"maneuver": orbit_maneuver, "maneuver_phase": _orbit_phase, "delta_v": delta_v,
	})
	return result


func orbit_forecast(focus_id := -1, horizon := 180.0) -> Dictionary:
	return Navigation.forecast(self, horizon, _orbit_focus(focus_id))


func rendezvous_status(site_id := -1, gap := 150) -> Dictionary:
	var site := _rendezvous_site if rendezvous_active else (target if site_id == -1 else site_id)
	var separation := _rendezvous_gap if rendezvous_active else gap
	var reason := _rendezvous_block_reason(site, separation)
	var clear_to_proceed := reason.is_empty()
	var has_point := Rendezvous.supports(site) and site in local_targets() and separation in Rendezvous.GAPS
	var point := Vector3.ZERO
	var predicted := Vector3.ZERO
	var eta := -1.0
	var distance := -1.0
	var relative := -1.0
	if has_point:
		var offset := _rendezvous_offset if rendezvous_active else Rendezvous.choose_offset(self, site, separation)
		var plan := Rendezvous.plan(self, site, offset)
		point = plan.point
		predicted = plan.predicted
		eta = 0.0 if _rendezvous_holding else float(plan.eta)
		distance = position.distance_to(point)
		relative = speed_relative_to(site)
	var phase := "idle"
	if rendezvous_active:
		phase = "hold" if _rendezvous_holding else "approach"
	var settled := _rendezvous_holding and distance <= RENDEZVOUS_HOLD_DISTANCE and relative <= RENDEZVOUS_HOLD_SPEED
	if reason.is_empty():
		match phase:
			"idle": reason = "Можно начать сближение"
			"approach": reason = "Идём к точке встречи и снижаем относительную скорость"
			"hold": reason = "Скорость выровнена. Можно продолжить к цели" if settled else "Восстанавливаем позицию"
	return {
		"site": site, "name": target_name(site), "kind": str(Catalog.site(site).get("kind", "")),
		"allowed": not rendezvous_active and has_point and clear_to_proceed,
		"reason": reason, "active": rendezvous_active, "phase": phase,
		"gap": separation, "has_point": has_point, "point": point, "predicted": predicted, "eta": eta,
		"distance": distance, "relative_speed": relative,
		"can_finish": rendezvous_active and settled and clear_to_proceed,
	}


func start_rendezvous(site: int, gap := 150) -> bool:
	if rendezvous_active or not _rendezvous_block_reason(site, gap).is_empty():
		return false
	reset_time_scale()
	set_autopilot(false)
	_release_speed_hold(false)
	select_target(site)
	rendezvous_active = true
	_rendezvous_site = site
	_rendezvous_gap = gap
	_rendezvous_offset = Rendezvous.choose_offset(self, site, gap)
	_rendezvous_holding = false
	_reset_scoop()
	throttle = 0.0
	boost = false
	_announce("rendezvous_start", "Сближение с объектом «%s». Дистанция ожидания %d м." % [target_name(site), gap])
	return true


func cancel_rendezvous() -> bool:
	if not rendezvous_active:
		return false
	_clear_rendezvous()
	_announce("rendezvous_cancel", "Сближение отменено. Ручное управление.")
	return true


func finish_rendezvous() -> bool:
	var status := rendezvous_status()
	if not status.can_finish or not select_target(status.site):
		return false
	set_autopilot(true)
	var operation := "Стыковка" if Catalog.is_port(status.site) else "Посадка"
	_announce("rendezvous_finish", "%s. Автопилот ведёт к объекту «%s»." % [operation, status.name])
	return true


func _clear_rendezvous() -> void:
	if rendezvous_active:
		rendezvous_active = false
		_rendezvous_site = -1
		_rendezvous_holding = false
		throttle = 0.0


func _rendezvous_block_reason(site: int, gap: int) -> String:
	if not Rendezvous.supports(site) or site not in local_targets():
		return "Выберите действующий порт или твёрдое тело этой системы"
	if gap not in Rendezvous.GAPS:
		return "Выберите дистанцию ожидания"
	if docked >= 0 or landed or jump_seconds_left > 0.0:
		return "Выйдите в открытый космос"
	if not ship.autopilot_fitted:
		return "Автопилот снят. Его можно установить в порту."
	if patrol.in_danger(self) or convoy_order.in_danger(self) or ambient.in_danger(self):
		return "Отойдите от боевого контакта"
	if ship.hull <= ShipSystems.MIN_HULL:
		return "Восстановите корпус в порту"
	return ""


func start_orbit_maneuver(focus_id := -1) -> bool:
	if orbit_maneuver:
		return false
	var status := orbit_status(focus_id)
	if not status.allowed:
		return false
	var focus: int = status.focus
	_orbit_normal = Navigation.orbit_normal(position - target_position(focus), velocity - target_velocity(focus), forward())
	reset_time_scale()
	set_autopilot(false)
	_release_speed_hold(false)
	flight_assist = false
	throttle = 0.0
	boost = false
	orbit_maneuver = true
	orbit_maneuver_focus = focus
	_orbit_seconds = 0.0
	_orbit_phase = "turn"
	_announce("orbit_start", "Выход на круговую орбиту. Ориентир — «%s»." % status.name)
	return true


func cancel_orbit_maneuver() -> bool:
	if not orbit_maneuver:
		return false
	_clear_orbit_maneuver()
	_announce("orbit_cancel", "Манёвр отменён. Корабль продолжает полёт по инерции.")
	return true


func _clear_orbit_maneuver() -> void:
	if orbit_maneuver:
		orbit_maneuver = false
		orbit_maneuver_focus = -1
		_orbit_phase = ""
		throttle = 0.0


func _orbit_focus(requested: int) -> int:
	if orbit_maneuver:
		return orbit_maneuver_focus
	return Catalog.star_for(system_id) if requested == -1 else requested


func _orbit_band(focus: int, center: Vector3) -> Vector2:
	var star := Catalog.star_for(system_id)
	var system := Catalog.system(system_id)
	var frame: Dictionary = Catalog.site(focus).get("dos_frame", {})
	if Catalog.is_star(focus):
		if not frame.is_empty():
			var separation := float(frame.separation)
			if not focus in frame.pair:
				separation = center.distance_to(Orbit.frame_sample(frame, orbit_time).position)
			var ratio := Dynamics.gravity_parameter(focus) / (3.0 * float(frame.mu))
			var hill := minf(float(Catalog.site(focus).dos_band), separation * pow(ratio, 1.0 / 3.0))
			return Vector2(ORBIT_MIN_RADIUS, minf(ORBIT_MAX_RADIUS, Navigation.HILL_FRACTION * hill))
		if system.has("barycenter"):
			# A local circular burn would cross the shared gravitational region.
			return Vector2.ZERO
		if Catalog.is_streamed_companion(focus):
			var separation := center.distance_to(target_position(star))
			var mass_ratio := Dynamics.gravity_parameter(focus) / (3.0 * Dynamics.gravity_parameter(star))
			var hill := separation * pow(mass_ratio, 1.0 / 3.0)
			return Vector2(ORBIT_MIN_RADIUS, minf(ORBIT_MAX_RADIUS, Navigation.HILL_FRACTION * hill))
		return Vector2(ORBIT_MIN_RADIUS, ORBIT_MAX_RADIUS)
	var parent := Orbit.orbit_parent(focus)
	if parent >= 0:
		return Navigation.orbit_band(focus, center, target_position(parent), Dynamics.gravity_parameter(parent))
	if not frame.is_empty():
		return Navigation.orbit_band(focus, center, Orbit.frame_sample(frame, orbit_time).position, frame.mu)
	if system.has("barycenter"):
		var barycenter: Vector3 = system.barycenter
		return Navigation.orbit_band(focus, center, barycenter, Orbit.gravity_parameter(system_id))
	return Navigation.orbit_band(focus, center, target_position(star), Dynamics.gravity_parameter(star))


func _orbit_speed_tolerance(focus: int, circular_speed: float) -> float:
	if Catalog.is_star(focus):
		return ORBIT_SPEED_TOLERANCE
	return clampf(circular_speed * 0.025, 0.015, ORBIT_SPEED_TOLERANCE)


func _orbit_block_reason(focus: int, radius: float, relative_speed: float, band: Vector2, starting: bool) -> String:
	if docked >= 0 or landed or jump_seconds_left > 0.0:
		return "Выйдите в открытый космос"
	if not ship.autopilot_fitted:
		return "Автопилот снят. Его можно установить в порту."
	if patrol.in_danger(self) or convoy_order.in_danger(self) or ambient.in_danger(self):
		return "Отойдите от боевого контакта"
	if band.x >= band.y:
		return "Для круговой орбиты вокруг этого тела сейчас нет безопасного диапазона"
	if radius < band.x or radius > band.y:
		return "Держитесь в пределах %d–%d м от центра «%s»" % [ceili(band.x), floori(band.y), target_name(focus)]
	if local_gravity:
		var active := _flight_field(position, orbit_time).body
		if active >= 0 and active != focus:
			return "Главное тело сейчас «%s». Войдите в область тяготения цели." % target_name(active)
	if starting and relative_speed > ORBIT_MAX_SPEED:
		return "Снизьте скорость относительно цели до %d м/с" % int(ORBIT_MAX_SPEED)
	if ship.fuel <= 0.0 or (starting and ship.fuel < ORBIT_MIN_FUEL):
		return "Для манёвра нужно не менее %d ед. топлива" % int(ORBIT_MIN_FUEL)
	if ship.hull <= ShipSystems.MIN_HULL or maxf(star_heat, entry_heat) >= HEAT_SCOOP_LIMIT:
		return "Манёвр требует исправного и остывшего корпуса"
	if Atmosphere.sample(self, position, velocity).inside:
		return "Выйдите из атмосферы для орбитального манёвра"
	for id: int in local_targets():
		var clearance := Catalog.SCOOP_OUTER + 50.0 if Catalog.is_star(id) else float(Catalog.site(id).radius) + ORBIT_CLEARANCE
		if id != focus and position.distance_to(target_position(id)) <= clearance:
			return "Отойдите от объекта «%s»" % target_name(id)
	return ""


func offer_destination() -> int:
	if docked < 0:
		return -1
	if not Catalog.contract(docked, planned_target).is_empty():
		return planned_target
	var local := _default_port(docked)
	return local if not Catalog.contract(docked, local).is_empty() else Catalog.first_contract_destination(docked)


func _default_port(excluded := -1) -> int:
	var ports := local_ports()
	for id: int in ports:
		if id != excluded:
			return id
	if not ports.is_empty():
		return ports[0]
	var surfaces := Catalog.mines_for(system_id)
	for id: int in surfaces:
		if id != excluded:
			return id
	return surfaces[0]


func contract_cargo() -> String:
	var offer := _current_contract()
	return "" if offer.is_empty() else str(offer[0])


func contract_reward() -> int:
	var offer := _current_contract()
	return 0 if offer.is_empty() else int(offer[1])


func _current_contract() -> Array:
	if contract_stage == 1:
		if not contract_route_id.is_empty():
			var route := Economy.courier(contract_route_id)
			return [route.cargo, route.reward]
		return Catalog.contract(contract_origin, contract_destination)
	return Catalog.contract(docked, offer_destination())


func courier_offer() -> Dictionary:
	var offer := Economy.courier_at(docked, Economy.DosTrade.day(orbit_time))
	if offer.is_empty():
		return offer
	var required := int(CivicReputation.CONTRACT_REQUIREMENTS.get(offer.id, 0))
	var score := _civic.reputation(deliveries + _race.reputation())
	offer.allowed = station_services_available() and score >= required
	offer.access_hint = "Гражданская репутация %d / %d. Помогите фонду экипажей или завершите обычные рейсы." % [score, required] if score < required else ""
	var duration := float(offer.get("duration", 0.0))
	if duration > 0.0 and orbit_time + duration > SAVE_CLOCK_LIMIT:
		offer.allowed = false
		offer.access_hint = "Срок заказа выходит за пределы игрового календаря."
	return offer


func contract_itinerary() -> Dictionary:
	if contract_route_id.is_empty():
		return {}
	var route := Economy.courier(contract_route_id)
	route.leg = contract_leg
	route.completed = contract_stage == 2
	if _contract_started_at >= 0.0:
		route.deadline = _contract_due_at
		route.remaining = maxf(0.0, _contract_due_at - orbit_time) if contract_stage == 1 else 0.0
		route.expired = contract_stage == CONTRACT_EXPIRED
	return route


func accept_courier(route_id: String) -> bool:
	var offer := courier_offer()
	if offer.is_empty() or offer.id != route_id or contract_stage == 1:
		return false
	if not offer.allowed:
		if not str(offer.access_hint).is_empty():
			_announce("contract_reputation_denied", offer.access_hint)
		return false
	contract_origin = docked
	_contract_issuer = factions.owner(system_id)
	contract_stage = 1
	contract_route_id = route_id
	contract_leg = 0
	contract_destination = offer.stops[0]
	var duration := float(offer.get("duration", 0.0))
	_contract_started_at = orbit_time if duration > 0.0 else -1.0
	_contract_due_at = orbit_time + duration if duration > 0.0 else INF
	_plan_contract_leg()
	_announce("contract", "Курьерский рейс принят. Первая остановка в порту «%s»." % target_name(contract_destination))
	return true


func _plan_contract_leg() -> void:
	var destination_system := Catalog.system_of_site(contract_destination)
	if destination_system == system_id:
		target = contract_destination
		planned_target = contract_destination
	else:
		planned_target = -1
		if not plan_route(destination_system):
			_jump_route.clear()
			jump_target = -1


func contract_follow() -> bool:
	if _expire_contract_if_due() or contract_stage != 1 or not station_operational(contract_destination):
		return false
	var destination_system := Catalog.system_of_site(contract_destination)
	if destination_system == system_id:
		return select_target(contract_destination)
	return plan_route(destination_system)


func contract_action() -> bool:
	if _expire_contract_if_due() or not station_services_available():
		return false
	if contract_stage == 1:
		if docked != contract_destination:
			return false
		if not contract_route_id.is_empty():
			var stops: Array = Economy.courier(contract_route_id).stops
			if contract_leg + 1 < stops.size():
				contract_leg += 1
				contract_destination = stops[contract_leg]
				_plan_contract_leg()
				_announce("contract_leg", "Прибытие подтверждено. Следуйте в порт «%s»." % target_name(contract_destination))
				return true
		var reward := contract_reward()
		if reward <= 0 or credits > 1000000000 - reward or deliveries >= 10000000:
			return false
		credits += reward
		deliveries += 1
		news.record("freight-%d" % deliveries, SectorNews.FREIGHT_KIND, system_id, orbit_time,
			"Порт «%s» принял груз «%s». Сведения о завершении рейса внесены в накладную." % [
				target_name(docked), _current_contract()[0],
			])
		career.note_delivery(_contract_issuer)
		_contract_issuer = -1
		contract_stage = 2
		var message := "Груз принят. Начислено %d кр." % reward
		if deliveries == 1 and story_status().stage == "offer":
			message += " Новое поручение доступно в журнале на вкладке «Сюжет»."
		_announce("delivery", message)
	else:
		var destination := offer_destination()
		if not station_operational(destination):
			return false
		contract_stage = 1
		contract_route_id = ""
		contract_leg = -1
		_contract_started_at = -1.0
		_contract_due_at = INF
		contract_origin = docked
		_contract_issuer = factions.owner(system_id)
		contract_destination = destination
		_plan_contract_leg()
		_announce("contract", "Груз на борту. Доставьте его в порт «%s»." % target_name(contract_destination))
	return true


func _expire_contract_if_due() -> bool:
	if contract_stage != 1 or orbit_time < _contract_due_at:
		return false
	contract_stage = CONTRACT_EXPIRED
	_contract_issuer = -1
	_announce("contract_expired", "Срок доставки в порт «%s» истёк." % target_name(contract_destination))
	return true


func change_target() -> void:
	if docked < 0 and not landed:
		var options := local_targets()
		select_target(options[(options.find(target) + 1) % options.size()])


func select_target(index: int) -> bool:
	if jump_seconds_left > 0.0 or Catalog.system_of_site(index) != system_id or index == docked or index == landed_site or not _site_available(index, expedition):
		return false
	if Catalog.is_flyby(index) and index != _flyby_site:
		return false
	_tracked_operation = ""
	_cargo_pods.tracked = -1
	_tracked_hyperspace_id = ""
	if docked >= 0 or landed:
		planned_target = index
	else:
		_stop_convoy_course()
		_clear_orbit_maneuver()
		_clear_rendezvous()
		cancel_dock_sync()
		if target != index:
			dock_access.cancel(orbit_time)
		target = index
		_approach_committed = false
		if autopilot:
			set_autopilot(true)
	return true


func station_services_available() -> bool:
	return not _departure_requested and station_operational(docked)


func port_account_status() -> Dictionary:
	var account := _port_account.status(docked, orbit_time, credits)
	var available := station_services_available()
	account.can_pay = account.can_pay and available
	account.can_defer = account.can_defer and available
	return account


func civic_status() -> Dictionary:
	return _civic.status(deliveries + _race.reputation(), credits, station_services_available())


func autopilot_equipment_status() -> Dictionary:
	return {
		"installed": ship.autopilot_fitted,
		"available": station_services_available(),
		"can_engage": ship.autopilot_fitted and _manual_speed_available(),
	}


func navigation_computer_status() -> Dictionary:
	return {"installed": navigation_computer_fitted, "available": station_services_available()}


func missile_telemetry_status() -> Dictionary:
	return {"installed": missile_telemetry_fitted, "available": station_services_available()}


func missile_camera_record() -> Dictionary:
	return combat.ordnance.missile if missile_telemetry_fitted and docked < 0 and not landed and jump_seconds_left <= 0.0 else {}


func _toggle_navigation_computer() -> bool:
	if not station_services_available():
		return false
	navigation_computer_fitted = not navigation_computer_fitted
	var message := "Навигационный компьютер установлен." if navigation_computer_fitted else "Навигационный компьютер снят."
	_announce("navigation_computer", message)
	return true


func autopilot_equipment_action() -> bool:
	if not station_services_available():
		return false
	var fitted := not ship.autopilot_fitted
	ship.set_autopilot_fitted(fitted)
	_announce("autopilot_equipment", "Автопилот установлен." if fitted else "Автопилот снят в отсек.")
	return true


func _manual_speed_available() -> bool:
	return docked < 0 and not landed and jump_seconds_left <= 0.0


func nearby_pilot_target() -> bool:
	var radius := float(Catalog.site(target).radius)
	return position.distance_to(target_position(target)) < maxf(150.0, radius + FRAME_MARGIN)


func speed_hold_status() -> Dictionary:
	var controls := frame_status()
	return {
		"available": _manual_speed_available(), "enabled": speed_hold.enabled,
		"setpoint": speed_hold.setpoint, "name": controls.name,
		"actual": SpeedHold.projected_speed(velocity, controls.velocity, forward()) if _manual_speed_available() else 0.0,
		"step": 2.0 if nearby_pilot_target() else 10.0,
	}


func toggle_speed_hold() -> bool:
	if not _manual_speed_available():
		return false
	reset_time_scale()
	if speed_hold.enabled:
		_release_speed_hold()
	else:
		set_autopilot(false)
		throttle = 0.0
		boost = false
		speed_hold.set_enabled(true)
		_announce("speed_hold_on", "Удержание продольной скорости включено.")
	return true


func adjust_speed_hold(amount: float) -> bool:
	if not speed_hold.enabled or not _manual_speed_available() or not speed_hold.adjust(amount):
		return false
	reset_time_scale()
	return true


func change_speed_pilot_control(throttle_delta: float, speed_delta: float) -> void:
	if speed_hold.enabled:
		adjust_speed_hold(speed_delta)
	else:
		change_throttle(throttle_delta)


func _release_speed_hold(notify := true) -> void:
	if speed_hold.set_enabled(false) and notify:
		_announce("speed_hold_off", "Удержание скорости выключено. Ручная тяга.")


func change_throttle(amount: float) -> void:
	if docked < 0 and not landed and _jump_transit_duration <= 0.0:
		reset_time_scale()
		cancel_jump()
		_release_speed_hold()
		if dock_roll_sync < 0:
			set_autopilot(false)
		throttle = clampf(throttle + amount, 0.0, 1.0)


func set_autopilot(enabled: bool) -> void:
	if enabled and not ship.autopilot_fitted:
		_announce("autopilot_missing", "Автопилот снят. Его можно установить в порту.")
		return
	_rig_approach = false
	_processor_approach = false
	_outpost_approach = Vector3.ZERO
	cancel_dock_sync()
	patrol_course = false
	project_course = false
	_lunar_course = false
	_stop_convoy_course()
	_clear_orbit_maneuver()
	_clear_rendezvous()
	autopilot = enabled and docked < 0 and not landed and jump_seconds_left <= 0.0
	_approach_committed = false
	_departure_leg = 0
	_departure_axis = Vector3.ZERO
	autopilot_phase = "К створу" if autopilot else ""
	if not autopilot:
		return
	_cargo_pods.tracked = -1
	_tracked_hyperspace_id = ""
	_release_speed_hold(false)
	for index: int in local_targets():
		if Catalog.is_star(index):
			continue
		var center := target_position(index)
		var offset := position - center
		var near_distance := float(Catalog.site(index).radius) + 48.0
		if index != target and Ground.is_port(index) and offset.length_squared() < 1600.0 and offset.dot(station_axis(index)) >= -0.8:
			_departure_site = index
			_departure_axis = station_axis(index)
			_departure_leg = 1
			break
		if index != target and Catalog.is_mine_site(index) and offset.length_squared() < near_distance * near_distance and (Terrain.spin_rate(index) > 0.0 or offset.normalized().dot(Vector3.BACK) < 0.96):
			_departure_site = index
			_departure_axis = offset.normalized()
			_departure_leg = 1
			break
		if index != target and offset.length() < near_distance and offset.z >= 0.0 and target_position(target).z < center.z:
			_departure_site = index
			_departure_leg = 1
			break


func selected_dock_status() -> Dictionary:
	if docked >= 0:
		var exit := departure_status()
		return {"ok": exit.can_request or exit.can_cancel, "reason": exit.reason}
	if landed:
		var ready := mining.phase == MiningRig.STOWED
		return {"ok": ready, "reason": "Можно взлететь" if ready else "Сначала верните модуль на борт"}
	if jump_seconds_left > 0.0:
		return {"ok": false, "reason": "Идёт зарядка прыжкового привода"}
	if Catalog.is_star(target):
		return {"ok": false, "reason": "У звезды можно собирать топливо"}
	if Catalog.is_gas_giant(target):
		return {"ok": false, "reason": "В атмосфере гиганта можно собирать водород"}
	if Catalog.is_mine_site(target):
		return surface_status()
	return docking_guidance()


func docking_guidance() -> Dictionary:
	if docked >= 0 or landed or jump_seconds_left > 0.0 or Catalog.system_of_site(target) != system_id or not station_operational(target):
		return {"near": false, "in_front": false, "port": -1, "ok": false, "sync_available": false,
			"sync_active": false, "cleared": false, "access": dock_access_status(target),
			"reason": "Выберите действующий порт в текущей системе"}
	var ground := Ground.is_port(target)
	var hangar := Ground.is_hangar(target)
	var axis := station_axis(target)
	var displacement := position - docking_position(target)
	var relative_velocity := velocity - target_velocity(target)
	var dock_frame := _reference_basis(target, orbit_time).transposed()
	var local_offset := dock_frame * displacement
	var off_axis := Vector2(local_offset.x, local_offset.y)
	var axis_distance := displacement.dot(axis)
	var distance := displacement.length()
	var speed := relative_velocity.length()
	var nose_error := acos(clampf(forward().dot(-axis), -1.0, 1.0))
	var bank_error := roll_error(target)
	var in_front := axis_distance >= -0.8
	var near := distance <= DOCK_GUIDE_DISTANCE
	var position_ok := in_front and distance <= 7.0 and off_axis.length() <= (4.7 if ground and not hangar else 3.1)
	var has_hatch := not ground or hangar
	var margin := StationHull.hatch_clearance(off_axis, dock_frame * attitude(),
		StationHull.half_extents(ship.hull_id, gear_extension)) if has_hatch else 0.0
	var hull_clear := not has_hatch or margin >= 0.0
	var crossed_hatch := (ground and not hangar) or axis_distance <= DockAccess.HATCH_AXIS_OFFSET
	var speed_ok := speed <= (LANDING_SPEED if ground else DOCK_SPEED)
	var aim_ok := nose_error <= DOCK_AIM_ERROR
	var roll_ok := ground or absf(bank_error) <= DOCK_ROLL_ERROR
	var gear_ok := not ground or _gear_locked()
	var access := dock_access_status(target, displacement)
	var reason := "Можно садиться в порту" if ground else "Можно швартоваться"
	if not access.ready:
		reason = access.reason
	elif not hull_clear and in_front and distance <= 15.0:
		reason = "Корпус задевает край створа. Выровняйтесь по оси."
	elif not position_ok:
		reason = "Подойдите к посадочной отметке" if ground else "Подойдите к центру стыковочного кольца"
	elif not crossed_hatch:
		reason = "Войдите через открытый створ"
	elif not speed_ok:
		reason = "Снизьте скорость над площадкой до 4 м/с" if ground else "Снизьте скорость относительно станции до 5 м/с"
	elif not aim_ok:
		reason = "Направьте нос к площадке" if ground else "Направьте нос в створ"
	elif not roll_ok:
		reason = "Совместите крен с кольцом"
	elif not gear_ok:
		reason = "Дождитесь выпуска шасси" if gear_deployed else "Выпустите шасси"
	var manual_flight := not (autopilot or orbit_maneuver or rendezvous_active or patrol_course or project_course or convoy_course)
	return {
		"near": near, "in_front": in_front, "port": target,
		"port_tariff": PortAccount.TARIFFS.get(target, Vector2i.ZERO),
		"ground": ground, "ground_hangar": hangar, "gear_ok": gear_ok,
		"awaiting_gear": ground and access.ready and position_ok and hull_clear and crossed_hatch and speed_ok and aim_ok and not gear_ok,
		"ok": access.ready and position_ok and hull_clear and crossed_hatch and speed_ok and aim_ok and roll_ok and gear_ok,
		"hull_clear": hull_clear, "hatch_margin": margin,
		"access": access, "cleared": access.ready, "crossed_hatch": crossed_hatch,
		"axis_distance": axis_distance, "range": distance, "off_axis": off_axis, "lateral_error": off_axis.length(),
		"closing_speed": -relative_velocity.dot(axis), "relative_speed": speed, "aim_error_deg": rad_to_deg(nose_error),
		"roll_error_deg": rad_to_deg(bank_error),
		"spin_deg_sec": rad_to_deg(Terrain.spin_rate(_surface_body(target)) if ground else float(Catalog.site(target).spin)),
		"position_ok": position_ok, "speed_ok": speed_ok, "aim_ok": aim_ok, "roll_ok": roll_ok,
		"sync_available": not ground and manual_flight and near and in_front and nose_error <= deg_to_rad(DOCK_SYNC_AIM),
		"sync_active": dock_roll_sync == target, "reason": reason,
	}


func dock_access_status(site: int, displacement := Vector3.INF) -> Dictionary:
	var status := dock_access.status(site, orbit_time)
	status.request_available = false
	status.reason = "Выберите действующий порт в текущей системе"
	if Catalog.system_of_site(site) != system_id or not station_operational(site):
		return status
	if Ground.is_port(site) and not Ground.is_hangar(site):
		status.ready = true
		status.phase = "open"
		status.open_fraction = 1.0
		status.reason = "Открытая площадка"
		return status
	if not displacement.is_finite():
		displacement = position - docking_position(site)
	var in_range := displacement.length_squared() <= DOCK_GUIDE_DISTANCE * DOCK_GUIDE_DISTANCE
	var in_front := displacement.dot(station_axis(site)) >= -0.8
	status.request_available = (not landed and docked < 0 and jump_seconds_left <= 0.0
		and site == target and in_range and in_front and status.phase == "closed")
	match status.phase:
		"queued": status.reason = "Ожидайте допуска перед створом"
		"opening": status.reason = "Створ открывается"
		"open": status.reason = "Проход открыт"
		"closing": status.reason = "Створ закрывается. Дождитесь нового допуска"
		_:
			status.reason = "Запросите допуск" if status.request_available else "Подойдите к створу действующего порта"
	return status


func dock_clearance_action() -> bool:
	var status := dock_access_status(target)
	if not status.request_available or not dock_access.request(target, orbit_time, freight_status(target)):
		return false
	reset_time_scale()
	_announce("dock_request", "Запрос на швартовку. Ожидайте перед створом «%s»." % target_name(target))
	return true


func departure_status() -> Dictionary:
	var required := ship.crew_required()
	var hired: int = crew.status(orbit_time).count if docked >= 0 and required > 0 else 0
	var cleared := _port_account.clearance(docked, orbit_time, credits)
	var status := {"active": _departure_requested, "can_cancel": false, "phase": "idle",
		"progress": 0.0, "wait": 0.0, "reason": "Запросите выход", "port": docked,
		"can_request": docked >= 0 and not _departure_requested and hired >= required and cleared}
	if not _departure_requested:
		if docked >= 0 and hired < required:
			status.reason = "Для выхода нужен экипаж: %d из %d. Откройте Сервис → Экипаж." % [hired, required]
		elif docked >= 0 and not cleared:
			status.reason = "Просрочен счёт этого порта. Откройте Сервис → Сборы."
		elif Ground.is_port(docked) and not Ground.is_hangar(docked):
			status.reason = "Можно взлететь с площадки"
		return status
	var access := dock_access.status(docked, orbit_time)
	if _departure_seconds >= 0.0:
		status.phase = "transit"
		status.progress = _departure_seconds / DEPARTURE_SECONDS
		status.reason = "Корабль проходит через открытый створ"
	else:
		status.phase = "opening" if access.phase == "opening" else "waiting"
		status.can_cancel = true
		status.progress = access.open_fraction if access.phase == "opening" else 0.0
		status.wait = access.wait
		if access.phase == "closing":
			status.wait += DockAccess.HEADING_SECONDS + DockAccess.OPENING_SECONDS
		status.reason = "Створ открывается для выхода" if access.phase == "opening" else "Ожидайте разрешения на выход"
	return status


func _departure_action() -> bool:
	if _departure_requested:
		if _departure_seconds >= 0.0:
			return false
		dock_access.cancel(orbit_time)
		_departure_requested = false
		_announce("departure_canceled", "Выход отменён. Корабль остаётся в доке.")
		return true
	if not station_operational(docked):
		return false
	var status := departure_status()
	if not status.can_request:
		_announce("departure_crew_denied" if _port_account.clearance(docked, orbit_time, credits) else "departure_charge_denied", status.reason)
		return false
	reset_time_scale()
	if Ground.is_port(docked) and not Ground.is_hangar(docked):
		_launch()
		return true
	_departure_requested = true
	_request_departure_slot()
	_announce("departure_requested", "Запрос выхода из «%s» передан." % target_name(docked))
	return true


func _request_departure_slot() -> void:
	if dock_access.status(docked, orbit_time).phase == "closed":
		dock_access.request(docked, orbit_time, freight_status(docked))


func _advance_departure(delta: float) -> void:
	if _departure_seconds < 0.0:
		var access := dock_access.status(docked, orbit_time)
		if access.ready:
			_departure_seconds = 0.0
			_hold_departure_pose()
			var berth := "ангара" if Ground.is_hangar(docked) else "дока"
			_announce("departure_open", "Створ открыт. Корабль выходит из %s." % berth)
		else:
			_request_departure_slot()
			_hold_docked_pose()
		return
	_departure_seconds += delta
	if _departure_seconds >= DEPARTURE_SECONDS:
		dock_access.settle(orbit_time)
		_launch()
	else:
		_hold_departure_pose()


func _hold_departure_pose() -> void:
	var progress := clampf(_departure_seconds / DEPARTURE_SECONDS, 0.0, 1.0)
	# Cubic motion starts at rest in the moving dock and matches the release speed.
	var tangent := DEPARTURE_SPEED * DEPARTURE_SECONDS
	var a := 3.0 * DEPARTURE_DISTANCE - tangent
	var b := tangent - 2.0 * DEPARTURE_DISTANCE
	var distance := progress * progress * (a + b * progress)
	var rate := progress * (2.0 * a + 3.0 * b * progress) / DEPARTURE_SECONDS
	var axis := station_axis(docked)
	position = docking_position(docked) + axis * distance
	velocity = surface_velocity(docked, position) + axis * rate
	if Ground.is_port(docked):
		var outside := Ground.basis(docked, orbit_time) * Basis(Vector3.UP, PI)
		_set_orientation(outside.get_rotation_quaternion())
	else:
		yaw = PI
		pitch = 0.0
		roll = station_angle(docked)


func toggle_dock_sync() -> bool:
	if cancel_dock_sync():
		_announce("dock_sync_off", "Помощник крена выключен.")
		return true
	if not docking_guidance().sync_available:
		return false
	reset_time_scale()
	dock_roll_sync = target
	_announce("dock_sync_on", "Помощник крена следует вращению дока.")
	return true


func cancel_dock_sync() -> bool:
	if dock_roll_sync < 0:
		return false
	dock_roll_sync = -1
	return true


func gear_status() -> Dictionary:
	var reason := ""
	if docked >= 0:
		reason = "Корабль в наземном порту" if Ground.is_port(docked) else "Корабль в орбитальном доке"
	elif landed:
		reason = "Поднимитесь с поверхности"
	elif jump_seconds_left > 0.0:
		reason = "Идёт зарядка прыжкового привода"
	elif autopilot and (Catalog.is_mine_site(target) or Ground.is_port(target)):
		reason = "Выпуском управляет посадочный автопилот"
	var locked := _gear_locked()
	var caption := "Шасси убрано"
	if locked:
		caption = "Шасси выпущено"
	elif gear_deployed:
		caption = "Выпуск шасси · %d%%" % floori(gear_extension * 100.0)
	elif gear_extension > 0.0:
		caption = "Уборка шасси · %d%%" % floori(gear_extension * 100.0)
	return {
		"progress": gear_extension, "deployed": gear_deployed, "locked": locked,
		"allowed": reason.is_empty(), "reason": reason, "text": caption,
	}


func gear_action() -> bool:
	var status := gear_status()
	if not status.allowed:
		_announce("gear_denied", status.reason)
		return false
	_command_gear(not gear_deployed)
	return true


func _gear_locked() -> bool:
	return gear_deployed and gear_extension == 1.0


func _command_gear(deployed: bool) -> void:
	if gear_deployed == deployed:
		return
	reset_time_scale()
	gear_deployed = deployed
	if deployed:
		_announce("gear_deploy", "Выпускается шасси.")
	else:
		_announce("gear_retract", "Шасси убирается.")


func _advance_gear(delta: float) -> void:
	var stop := 1.0 if gear_deployed else 0.0
	if gear_extension == stop:
		return
	gear_extension = move_toward(gear_extension, stop, delta / GEAR_TRAVEL_SECONDS)
	if is_equal_approx(gear_extension, stop):
		gear_extension = stop
		if gear_deployed:
			_announce("gear_ready", "Шасси выпущено.")
		else:
			_announce("gear_stowed", "Шасси убрано.")


func surface_status() -> Dictionary:
	var status := {
		"ok": false, "near": false, "guide": false, "reason": "Подойдите к твёрдой поверхности",
		"altitude": 0.0, "slope": 0.0, "pad": false, "direction": Vector3.ZERO,
		"gear_ok": _gear_locked(), "awaiting_gear": false,
	}
	if docked >= 0 or landed or not Catalog.is_mine_site(target):
		return status
	var center := target_position(target)
	var rotation := Terrain.spin_basis(target, orbit_time)
	var relative := rotation.transposed() * (position - center)
	var distance := relative.length()
	if distance < 0.01 or distance > float(Catalog.site(target).radius) + FRAME_MARGIN:
		return status
	var pad_height := relative.z - float(Catalog.site(target).pad_offset)
	var over_pad := relative.z > 0.0 and Vector2(relative.x, relative.y).length() <= LANDING_RADIUS
	var direction := Vector3.BACK if over_pad else relative / distance
	var local_normal := Terrain.normal(target, direction)
	var normal := rotation * local_normal
	var ground_radius := Terrain.radius_at(target, direction)
	var ground_point := center + rotation * (direction * ground_radius)
	var altitude := pad_height + Terrain.CONTACT_CLEARANCE if over_pad else distance - ground_radius
	var relative_velocity := velocity - surface_velocity(target, ground_point)
	var speed := relative_velocity.length()
	var alignment := clampf(forward().dot(-normal), -1.0, 1.0)
	var height_ok := altitude >= Terrain.CONTACT_CLEARANCE - 0.1 and altitude <= (11.0 if over_pad else FREE_LANDING_MAX_HEIGHT)
	var speed_ok := speed <= LANDING_SPEED
	var slope_ok := over_pad or Terrain.landable(target, direction)
	var aim_ok := alignment >= cos(deg_to_rad(12.0 if over_pad else LANDING_ANGLE))
	status.near = true
	status.guide = altitude <= LANDING_GUIDE_HEIGHT and jump_seconds_left <= 0.0
	status.altitude = altitude
	status.slope = rad_to_deg(acos(clampf(local_normal.dot(direction), -1.0, 1.0)))
	status.pad = over_pad
	status.direction = direction
	status.ground_point = ground_point
	status.surface_normal = normal
	status.descent_speed = -relative_velocity.dot(normal)
	status.drift_speed = relative_velocity.slide(normal).length()
	status.relative_speed = speed
	status.aim_error_deg = rad_to_deg(acos(alignment))
	status.height_ok = height_ok
	status.speed_ok = speed_ok
	status.slope_ok = slope_ok
	status.aim_ok = aim_ok
	if jump_seconds_left > 0.0:
		status.reason = "Идёт зарядка прыжкового привода"
	elif autopilot and _approach_committed and not over_pad and _installation_direction(target) == Vector3.ZERO:
		status.reason = "Подойдите к отмеченной площадке"
	elif not height_ok:
		status.reason = "Подойдите к площадке" if over_pad else "Снизьтесь до 4–10 м над поверхностью"
	elif not speed_ok:
		status.reason = "Снизьте скорость относительно поверхности до 4 м/с"
	elif not slope_ok:
		status.reason = "Выберите участок с меньшим уклоном"
	elif not aim_ok:
		status.reason = "Направьте нос к площадке" if over_pad else "Направьте нос к поверхности"
	elif not status.gear_ok:
		status.awaiting_gear = true
		status.reason = "Дождитесь выпуска шасси" if gear_deployed else "Выпустите шасси"
	else:
		status.ok = true
		status.reason = "Можно садиться"
	return status


func landed_offpad() -> bool:
	return landed and not landing_direction.is_equal_approx(Vector3.BACK)


func landed_basis() -> Basis:
	return Terrain.spin_basis(landed_site, orbit_time) * Terrain.basis(landed_site, landing_direction) if landed else Basis.IDENTITY


func eva_status() -> Dictionary:
	var active := _eva.active()
	var available := landed and not Catalog.is_flyby(landed_site) and not _escape.active and jump_seconds_left <= 0.0
	var status := {"available": available, "active": active, "can_board": false, "distance": 0.0,
		"reason": "Посадите корабль на твёрдое тело", "site": landed_site, "position": position,
		"basis": Basis.IDENTITY, "forward": Vector3.FORWARD}
	if not active:
		return status
	var spin := Terrain.spin_basis(landed_site, orbit_time)
	var normal := spin * Terrain.normal(landed_site, _eva.direction)
	var facing := spin * _eva.heading
	var distance := _eva.distance_from(landed_site, landing_direction)
	status.can_board = distance <= SurfaceEva.BOARD_RANGE
	status.reason = "" if status.can_board else "Вернитесь к кораблю, чтобы подняться на борт"
	status.distance = distance
	status.position = target_position(landed_site) + spin * Terrain.point(landed_site, _eva.direction)
	status.basis = Basis.looking_at(facing, normal)
	status.forward = facing
	return status


func eva_action(action: String) -> bool:
	var status := eva_status()
	if action == "exit" and status.available and not status.active:
		if not _eva.exit_ship(landed_site, landing_direction):
			_announce("eva_denied", "У люка слишком крутой склон. Выберите более ровный участок.")
			return false
		reset_time_scale()
		_announce("eva_exit", "Вы на поверхности. Для взлёта сначала вернитесь на борт.")
		return true
	if action == "board" and status.active and status.can_board:
		_eva.clear()
		_announce("eva_boarded", "Вы на борту. Корабль готов к дальнейшим действиям.")
		return true
	return false


func eva_move(delta: float, local: Vector2, look: float) -> void:
	if not _eva.active() or not landed or time_paused:
		return
	var obstacle := _outpost.local_transform().origin if _outpost.site == landed_site else Vector3.ZERO
	_eva.walk(landed_site, landing_direction, delta, local, look, obstacle, SurfaceOutpost.FOOTPRINT_RADIUS)


func surface_outpost_status() -> Dictionary:
	var status := _outpost.status()
	var local: Transform3D = status.local_transform
	var same_system := _outpost.active() and Catalog.system_of_site(_outpost.site) == system_id
	var same_site := _eva.active() and _outpost.site == landed_site
	var near := same_site and _eva.distance_from(landed_site, _outpost.direction) <= 8.0
	status["available"] = _eva.active()
	status["can_route"] = _outpost.active() and not landed and not _departure_requested and not _escape.active and jump_seconds_left <= 0.0
	status["same_system"] = same_system
	status["site_name"] = target_name(_outpost.site)
	status["near"] = near
	status["position"] = Vector3.ZERO
	status["basis"] = Basis.IDENTITY
	status["stock"] = status.cargo
	var cargo := {}
	if _eva.active():
		for good: String in Economy.ALL_GOODS:
			var amount := mining.cargo_amount(good)
			if amount > 0:
				cargo[good] = amount
	status["cargo"] = cargo
	status["cargo_free"] = mining.free_capacity()
	status["can_build_beacon"] = false
	status["can_build_warehouse"] = false
	status["can_transfer"] = near and _outpost.stage == SurfaceOutpost.WAREHOUSE and mining.phase == MiningRig.STOWED
	status["reason"] = "Подойдите к маяку" if _outpost.active() and not near else ""
	if same_system:
		var spin := Terrain.spin_basis(_outpost.site, orbit_time)
		status.position = target_position(_outpost.site) + spin * local.origin
		status.basis = Basis(spin * local.basis.x, spin * local.basis.z, -(spin * local.basis.y))
	if _eva.active():
		if not _outpost.active():
			status.reason = _outpost_beacon_denial()
			status.can_build_beacon = str(status.reason).is_empty()
		elif _outpost.stage == SurfaceOutpost.BEACON and near:
			status.can_build_warehouse = _outpost.can_build_warehouse(mining)
			status.reason = "Нужны материалы в трюме и убранный бортовой бур" if not status.can_build_warehouse else ""
	return status


func _outpost_beacon_denial() -> String:
	if _eva.distance_from(landed_site, landing_direction) < 11.0:
		return "Отойдите от корабля минимум на 11 м"
	var placement := SurfaceOutpost.placement_status(landed_site, _eva.direction)
	if not placement.allowed:
		return placement.reason
	for unit: RefCounted in _rig_fleet.units:
		if unit.site_id == landed_site and _eva.distance_from(landed_site, unit.direction) < 8.0:
			return "Отойдите от установленного бура"
	if _processor.site == landed_site and _eva.distance_from(landed_site, _processor.direction) < 8.0:
		return "Отойдите от медлаборатории"
	if not _outpost.can_build_beacon(mining, landed_site, _eva.direction):
		return "Нужны материалы в трюме и убранный бортовой бур"
	return ""


func surface_outpost_action(action: String, good := "", count := 1) -> bool:
	if action == "route" and surface_outpost_status().can_route:
		var region := Catalog.system_of_site(_outpost.site)
		if region != system_id:
			return _plan_expedition_jump(region)
		if select_target(_outpost.site):
			if docked < 0 and ship.autopilot_fitted:
				var patch := _outpost_landing_patch()
				if patch != Vector3.ZERO:
					set_autopilot(true)
					_outpost_approach = patch
					var offset := position - target_position(_outpost.site)
					var clearance := float(Catalog.site(_outpost.site).radius) * Terrain.MAX_RADIUS_FACTOR + 20.0
					if offset.length() < clearance:
						_departure_site = _outpost.site
						_departure_axis = offset.normalized()
						_departure_leg = 1
			_announce("surface_outpost_route", "Выбрана база на «%s»." % target_name(_outpost.site))
			return true
		return false
	if not _eva.active():
		return false
	var status := surface_outpost_status()
	match action:
		"beacon":
			if not status.can_build_beacon or not _outpost.build_beacon(mining, landed_site, _eva.direction):
				return false
			_announce("surface_outpost_built", "Маяк базы установлен на «%s»." % target_name(landed_site))
		"warehouse":
			if not status.can_build_warehouse or not _outpost.build_warehouse(mining):
				return false
			_announce("surface_outpost_warehouse", "Склад базы готов. Вместимость 96 единиц.")
		"store":
			return status.can_transfer and _outpost.store(mining, good, count)
		"withdraw":
			return status.can_transfer and _outpost.withdraw(mining, good, count)
		_:
			return false
	return true


func _outpost_landing_patch() -> Vector3:
	var local := _outpost.local_transform()
	for tangent: Vector3 in [local.basis.x, -local.basis.x, local.basis.y, -local.basis.y]:
		var patch := (local.origin + tangent * 15.0).normalized()
		if SurfaceOutpost.placement_status(_outpost.site, patch).allowed \
				and Terrain.point(_outpost.site, patch).distance_to(local.origin) >= 10.0:
			return patch
	return Vector3.ZERO


func surface_deposit() -> Transform3D:
	if not landed:
		return Transform3D(Basis.IDENTITY, position)
	var surface := Transform3D(Terrain.spin_basis(landed_site, orbit_time), target_position(landed_site))
	return surface * Terrain.deposit(landed_site, landing_direction)


func dock_action() -> bool:
	if _eva.active():
		_announce("eva_board_first", "Перед взлётом вернитесь в корабль.")
		return false
	if docked >= 0:
		if not _law.can_depart():
			_announce("law_departure_denied", "Корабль задержан. Откройте связь для освобождения.")
			return false
		return _departure_action()
	var status := selected_dock_status()
	if status.get("awaiting_gear", false) and not gear_deployed and not autopilot:
		_command_gear(true)
		return false
	if Catalog.is_port(target) and dock_clearance_action():
		return false
	if not status.ok:
		_announce("dock_denied" if Catalog.is_port(target) else "landing_denied", status.reason)
		return false
	if landed:
		_lift()
	else:
		_arrive(status.get("direction", Vector3.BACK))
	return true


func remote_rig_transform() -> Transform3D:
	var site: int = remote_rig.site_id
	if not remote_rig.active() or Catalog.system_of_site(site) != system_id:
		return Transform3D.IDENTITY
	var surface := Transform3D(Terrain.spin_basis(site, orbit_time), target_position(site))
	return surface * Terrain.deposit(site, remote_rig.direction)


func _local_drill_available() -> bool:
	return landed and not remote_rig.active() and not _rig_fleet.active_at(landed_site)


func remote_rig_status() -> Dictionary:
	var active := remote_rig.active()
	var site: int = remote_rig.site_id
	var region := Catalog.system_of_site(site)
	var same_system := active and region == system_id
	var point := remote_rig_transform().origin if same_system else Vector3.ZERO
	var distance := position.distance_to(point) if same_system else -1.0
	var near := false
	if active and landed_site == site:
		var ground := Terrain.contact(site, landing_direction)
		var installation := Terrain.contact(site, remote_rig.direction)
		distance = ground.distance_to(installation)
		near = distance <= REMOTE_RIG_ACCESS_DISTANCE
	var good := str(Catalog.site(site).get("resource", ""))
	var local_drill := _local_drill_available()
	return {
		"active": active, "site": site, "system": region, "same_system": same_system,
		"stored": remote_rig.stored, "capacity": UnattendedMining.CAPACITY,
		"working": active and remote_rig.next_epoch >= 0.0,
		"remaining": maxf(0.0, remote_rig.next_epoch - orbit_time), "reserve": mining.reserve_at(site),
		"point": point, "direction": remote_rig.direction, "name": target_name(site),
		"resource": Catalog.resource_name(good), "distance": distance, "near": near,
		"local_drill": local_drill, "local_busy": mining.phase != MiningRig.STOWED,
		"can_deploy": local_drill and not Catalog.is_flyby(landed_site)
			and mining.phase == MiningRig.STOWED and mining.reserve_at(landed_site) > 0,
		"can_unload": near and remote_rig.stored > 0 and mining.free_capacity() > 0,
		"can_retrieve": near and remote_rig.stored == 0,
		"can_route": active and not landed and jump_seconds_left <= 0.0 and not _departure_requested,
		"navigating": _rig_landing_target(target),
	}


func rig_fleet_status() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for index in range(_rig_fleet.units.size()):
		var unit := _rig_fleet.units[index]
		var badge := "на борту" if not unit.active() else target_name(unit.site_id)
		if index == _rig_fleet.selected and mining.phase != MiningRig.STOWED:
			badge = "на грунте"
		rows.append({"slot": index, "name": "Бур %d · %s" % [index + 1, badge], "selected": index == _rig_fleet.selected})
	return rows


func select_rig_slot(slot: int) -> bool:
	if slot < 0 or slot >= _rig_fleet.units.size() or slot == _rig_fleet.selected or jump_seconds_left > 0.0 \
			or mining.phase != MiningRig.STOWED:
		return false
	if _rig_approach:
		set_autopilot(false)
	_rig_fleet.selected = slot
	remote_rig = _rig_fleet.current()
	_announce("remote_rig_selected", "Выбран бур %d." % (slot + 1))
	return true


func leave_remote_rig() -> bool:
	if not remote_rig_status().can_deploy or not remote_rig.deploy(mining, landed_site, landing_direction, orbit_time):
		return false
	_announce("remote_rig_deployed", "Бур оставлен на «%s». Можно взлетать." % target_name(landed_site) + _mining_notice(landed_site))
	return true


func unload_remote_rig() -> bool:
	if not remote_rig_status().can_unload:
		return false
	var units := remote_rig.unload(mining, orbit_time)
	if units <= 0:
		return false
	_announce("remote_rig_unloaded", "Из бура выгружено %d ед. сырья." % units)
	return true


func retrieve_remote_rig() -> bool:
	if not remote_rig_status().can_retrieve or not remote_rig.retrieve():
		return false
	_announce("remote_rig_retrieved", "Бур возвращён на борт.")
	return true


func track_remote_rig() -> bool:
	var status := remote_rig_status()
	if not status.can_route:
		return false
	if not status.same_system:
		return plan_route(int(status.system))
	if not select_target(int(status.site)):
		return false
	if docked < 0 and ship.autopilot_fitted:
		set_autopilot(true)
		_rig_approach = true
	_announce("remote_rig_route", "Курс к участку бурения на «%s»." % status.name)
	return true


func processor_transform() -> Transform3D:
	var site := _processor.site
	if not _processor.active() or Catalog.system_of_site(site) != system_id:
		return Transform3D.IDENTITY
	var surface := Transform3D(Terrain.spin_basis(site, orbit_time), target_position(site))
	return surface * Terrain.deposit(site, _processor.direction)


func processor_status() -> Dictionary:
	var active := _processor.active()
	var site := _processor.site
	var region := Catalog.system_of_site(site)
	var same_system := active and system_id == region
	var point := processor_transform().origin if same_system else Vector3.ZERO
	var near := false
	if active and landed_site == site:
		near = Terrain.contact(site, landing_direction).distance_to(Terrain.contact(site, _processor.direction)) <= SurfaceProcessor.ACCESS_DISTANCE
	var can_feed := _processor.can_feed(mining)
	return {
		"installed": _processor.installed, "active": active, "site": site, "system": region,
		"same_system": same_system, "near": near, "working": _processor.due >= 0,
		"point": point, "name": target_name(site), "remaining": _processor.remaining(orbit_time), "ready": _processor.ready,
		"can_deploy": landed and not Catalog.is_flyby(landed_site) and not active and can_feed, "can_feed": near and can_feed,
		"can_unload": near and _processor.ready > 0 and mining.free_capacity() > 0 and mining.phase == MiningRig.STOWED,
		"can_retrieve": near and _processor.ready == 0 and _processor.due < 0,
		"can_route": active and not landed and jump_seconds_left <= 0.0 and not _departure_requested,
		"navigating": _processor_approach and target == site,
	}


func processor_action(action: String) -> bool:
	var status := processor_status()
	match action:
		"processor_deploy":
			if not status.can_deploy or not _processor.deploy(mining, landed_site, landing_direction, orbit_time):
				return false
			_announce(action, "Медлаборатория установлена. Началась переработка первой партии.")
		"processor_feed":
			if not status.can_feed or not _processor.feed(mining, orbit_time):
				return false
			_announce(action, "Сырьё загружено. Началась переработка.")
		"processor_unload":
			if not status.can_unload:
				return false
			var units := _processor.unload(mining)
			if units <= 0:
				return false
			_announce(action, "Из лаборатории получено %d ед. медикаментов." % units)
		"processor_retrieve":
			if not status.can_retrieve or not _processor.retrieve():
				return false
			_announce(action, "Лаборатория возвращена на борт.")
		"processor_route":
			if not status.can_route:
				return false
			if not status.same_system:
				return plan_route(int(status.system))
			if not select_target(int(status.site)):
				return false
			if docked < 0 and ship.autopilot_fitted:
				set_autopilot(true)
			_processor_approach = autopilot
			_announce(action, "Курс к медлаборатории на «%s»." % status.name)
		_:
			return false
	return true


func mine_action() -> bool:
	if not _local_drill_available():
		return false
	var event := mining.action(_turner.at_storage(self))
	match event:
		"mining_deploy":
			_announce(event, "Модуль отделяется и идёт к залежи." + _mining_notice(landed_site))
		"mining_recover":
			_announce(event, "Модуль возвращается на борт.")
		_:
			return false
	return true


func sell_ore_action() -> bool:
	var earned := 0
	for order in _raw_sale_orders():
		if _sell_market_cargo(order.good, order.quantity):
			earned += int(order.payment)
			supply_network.pilot_payment(docked, order.good, -int(order.payment), order.quantity)
	if earned == 0:
		return false
	credits += earned
	_announce("ore_sold", "Сырьё продано. Начислено %d кр." % earned)
	return true

func raw_sale_quote() -> int:
	var total := 0
	for order in _raw_sale_orders():
		total += int(order.payment)
	return total


func _raw_sale_orders() -> Array[Dictionary]:
	var orders: Array[Dictionary] = []
	if not station_services_available() or mining.phase != MiningRig.STOWED:
		return orders
	var regional := Catalog.is_dos_site(docked)
	var budget := supply_network.available_cash(docked) if regional else 1000000000
	budget = mini(budget, 1000000000 - credits)
	var local := market_profile(docked) if regional else {}
	for good: String in Catalog.RESOURCES:
		var quantity := market_limit(good, "sell")
		while quantity > 0:
			var payment := market.trade_value(docked, good, "sell", quantity, local)
			if payment <= budget:
				orders.append({"good": good, "quantity": quantity, "payment": payment})
				budget -= payment
				break
			quantity -= 1
	return orders


func customs_status(system := -1) -> Dictionary:
	var region := system_id if system < 0 else system
	var authority := factions.owner(region) if system_known(region) else -1
	var status := customs.status(authority)
	var available := region == system_id and station_services_available() and authority >= 0
	status.merge({
		"authority": authority, "authority_name": FactionFronts.faction_name(authority),
		"medical_allowance": Customs.allowance(authority, "medical"),
		"medical_aboard": mining.cargo_amount("medical"), "available": available,
		"can_pay": available and credits > 0 and int(status.debt) > 0,
	})
	return status


func customs_pay() -> bool:
	var status := customs_status()
	return status.can_pay and _apply_service_result(customs.pay(int(status.authority), credits))


func _inspect_docked_cargo() -> void:
	var local_law := law_authority()
	if Catalog.is_dos_site(docked) and local_law >= 0:
		var taken := 0
		for good: String in Economy.DosTrade.ITEMS:
			var amount := mining.cargo_amount(good)
			if amount <= 0:
				continue
			var terms := Economy.DosTrade.terms(docked, good, Economy.DosTrade.day(orbit_time))
			if terms.get("illegal", false) and mining.remove_cargo(good, amount):
				taken += amount
		if taken > 0:
			_law.record(local_law, "smuggling", orbit_time, taken >= 6)
			career.note_customs_violation(local_law)
			_announce("law_seizure", "Таможня изъяла запрещённый груз, %d т. Штраф 140 кр." % taken)
	var authority := factions.owner(system_id)
	for good: String in Economy.ALLOWANCES:
		var excess := Customs.excess(authority, good, mining.cargo_amount(good))
		if excess > 0:
			_confiscate_market_cargo(authority, good, excess, false)


func _confiscate_market_cargo(authority: int, good: String, quantity: int, hidden: bool) -> bool:
	if not mining.remove_cargo(good, quantity):
		return false
	var result := customs.record(authority, docked, good, quantity, orbit_time)
	if hidden and result.ok:
		result.event = "market_contact_seized"
		result.message = "Тайная сделка сорвана. " + str(result.message)
	if not _apply_service_result(result):
		mining.insert_cargo(good, quantity)
		return false
	career.note_customs_violation(authority)
	_law.record(authority, "contraband", orbit_time, quantity >= 6)
	return true


func market_profile(port: int) -> Dictionary:
	var region := Catalog.system_of_site(port)
	if region < 0:
		return {}
	var control := factions.system_state(region)
	var settlements := 0
	for local_port: int in Catalog.ports_for(region):
		if station_operational(local_port):
			settlements += 1
	var disputed := diplomacy.contested(port)
	var profile := Economy.profile(port, int(control.owner), settlements, int(control.pressure), control.stage == "war" or disputed)
	if Catalog.is_dos_site(port):
		profile["day"] = Economy.DosTrade.day(orbit_time)
	if disputed:
		# Civilian access remains safe even when the supply lane is contested.
		profile["blockaded"] = true
		return profile
	if (Catalog.is_strategy_port(port) and _development.upgraded(port)) or thargoids.level(port) >= 2 \
			or (Catalog.is_territory_port(port) and territory.upgraded(port)):
		profile["upgraded"] = true
	return profile


func piracy_status() -> Dictionary:
	return piracy.status(self)


func piracy_action(action: String, good := "") -> bool:
	return piracy.action(self, action, good)


func pirate_truce(cycle: int) -> bool:
	return piracy.truce.get(str(system_id), -1) == cycle or (guild.bounty(system_id, cycle) == 0 and piracy.cartels.pass_valid(system_id, orbit_time))


func pirate_demand() -> Dictionary:
	return piracy.demand(self)


func surrender_pirates(id: String) -> Dictionary:
	var result := piracy.surrender(self, id)
	if not result.is_empty() and _targeting.lock_id == id:
		_targeting.lock_id = ""
	return result


func supply_status() -> Dictionary:
	return supply_network.status(self)


func market_contact() -> Dictionary:
	return Economy.contact(docked, factions.owner(system_id)) if station_services_available() else {}


func interstate_industry_status() -> Dictionary:
	var factory := _interstate_industry.status(market, orbit_time)
	var active_order := _industry_order_pending()
	var id := _industry_order_id if active_order else _industry_order_id + 1
	var quote := _state_finance.supply_quote(INDUSTRY_AUTHORITY, INDUSTRY_GROSS, INDUSTRY_DUTY, credits,
		_next_industry_invoice())
	var available := station_services_available()
	var room := int(factory.ore_capacity) - int(factory.ore) >= INDUSTRY_LOT
	var carrier_reserve := 0 if active_order else _interstate_procurement.loaded()
	var acceptance_room := int(factory.ore_capacity) - int(factory.ore) >= INDUSTRY_LOT + carrier_reserve
	var acceptance_funds := carrier_reserve == 0 or int(quote.treasury) >= INDUSTRY_GROSS * 2 - INDUSTRY_DUTY
	var enough_time := orbit_time <= SAVE_CLOCK_LIMIT - InterstateIndustry.CYCLE_SECONDS
	var owned := mining.cargo_amount(InterstateIndustry.ORE)
	var source := _industry_order_source if active_order else (docked if docked in INDUSTRY_SOURCES else INDUSTRY_SOURCE)
	var carrier := _interstate_procurement.status(orbit_time)
	carrier["source_name"] = _industry_port_name(int(carrier.source))
	carrier["last_source_name"] = _industry_port_name(int(carrier.last_source))
	var reason := ""
	if not quote.ok:
		reason = quote.reason
	elif not enough_time:
		reason = "Достигнут предел игрового календаря"
	elif not acceptance_room:
		reason = "Склад сырья завода полон"
	elif not acceptance_funds:
		reason = "Средства зарезервированы под груз в пути"
	elif active_order:
		reason = "Подготовьте %d ед. руды" % INDUSTRY_LOT if owned < INDUSTRY_LOT else "Доставьте руду в порт назначения"
	elif docked not in INDUSTRY_SOURCES:
		reason = "Заказ доступен на Маяке-7, в Тихом порту и на Своде"
	return {"visible": available, "active": factory.active,
		"phase": "in_transit" if active_order else ("settled" if _industry_order_settled else "open"),
		"id": id, "reason": reason, "factory_phase": factory.phase, "factory_reason": factory.reason,
		"source": source, "source_name": _industry_port_name(source),
		"destination": INDUSTRY_DESTINATION, "destination_name": _industry_port_name(INDUSTRY_DESTINATION), "npc": carrier,
		"quantity": INDUSTRY_LOT, "owned_ore": owned, "gross": INDUSTRY_GROSS, "duty": INDUSTRY_DUTY,
		"net": INDUSTRY_GROSS - INDUSTRY_DUTY, "treasury": quote.treasury,
		"can_accept": available and docked in INDUSTRY_SOURCES and not active_order and acceptance_room
			and acceptance_funds and quote.ok and enough_time,
		"can_route": available and active_order and docked != INDUSTRY_DESTINATION,
		"can_deliver": available and docked == INDUSTRY_DESTINATION and active_order and room and quote.ok and enough_time
			and owned >= INDUSTRY_LOT and mining.phase == MiningRig.STOWED,
		"ore": factory.ore, "ore_capacity": factory.ore_capacity, "power": factory.power, "circuits": factory.circuits,
		"produced": factory.produced, "eta": factory.eta, "next_at": factory.next_at}


func interstate_industry_action(action: String) -> bool:
	var offer := interstate_industry_status()
	match action:
		"accept":
			if not offer.can_accept or not _interstate_industry.activate(orbit_time):
				return false
			_industry_order_id += 1
			_industry_order_settled = false
			_industry_order_source = docked
			_announce("industry_order_accepted", "Заказ принят в порту «%s». Доставьте %d ед. руды на завод Веларской лиги." % [
				target_name(docked), INDUSTRY_LOT])
		"route":
			return offer.can_route and _route_to_expedition_sponsor(INDUSTRY_DESTINATION)
		"deliver":
			if not offer.can_deliver or not mining.remove_cargo(InterstateIndustry.ORE, INDUSTRY_LOT):
				return false
			var net := _settle_industry_ore(orbit_time, credits)
			if net < 0:
				mining.insert_cargo(InterstateIndustry.ORE, INDUSTRY_LOT)
				return false
			credits += net
			_industry_order_settled = true
			_trade_ledger.record("ore_player", _industry_order_id, _industry_order_source, INDUSTRY_GROSS, INDUSTRY_DUTY, orbit_time)
			if _interstate_procurement.phase() == "waiting_budget":
				_interstate_procurement.wake(orbit_time)
			var report := "Завод Велара принял %d ед. руды. Выплачено %d кр., пошлина %d кр." % [INDUSTRY_LOT, net, INDUSTRY_DUTY]
			news.record(_industry_reference(_industry_order_id), "industry_supply_received", Catalog.VELAR_SYSTEM, orbit_time, report)
			_announce("industry_supply_received", report)
		_:
			return false
	return true


func pilot_power_tender_status() -> Dictionary:
	var status := _pilot_power_tender.status(orbit_time)
	var source := PilotPowerTender.SOURCE
	var destination := PilotPowerTender.DESTINATION
	var good := PilotPowerTender.GOOD
	var lot := PilotPowerTender.LOT
	var stocked := market.stock(destination, good)
	var owned := mining.cargo_amount(good)
	var active := _pilot_power_tender.pending() and orbit_time < float(status.deadline)
	var services := station_services_available()
	var terminal := docked in [source, destination]
	var needed := _interstate_industry.has_feedstock() and stocked <= POWER_TENDER_STOCK_LIMIT
	var room := stocked <= Economy.MAX_STOCK - lot
	var payout_fits := credits <= StateFinance.MAX_CREDITS - PilotPowerTender.NET
	var pickup_cost := market.trade_value(source, good, "buy", lot, market_profile(source))
	var target_port := destination if owned >= lot else source
	var reason := ""
	if active:
		if owned < lot:
			reason = "Соберите %d ед. энергоячеек для поставки." % lot
		elif not room:
			reason = "Рынок Створа заполнен. Дождитесь освобождения места."
		elif not payout_fits:
			reason = "На счёте пилота нет места для выплаты."
		elif docked != destination:
			reason = "Сдайте партию на Створе до истечения срока."
	elif int(status.buyer_balance) < PilotPowerTender.GROSS:
		reason = "Резерв покупателя исчерпан."
	elif not needed:
		reason = "Заказ появляется при наличии руды и запасе не больше %d энергоячеек." % POWER_TENDER_STOCK_LIMIT
	elif not terminal:
		reason = "Заказ доступен на Маяке-7 и на Створе."
	status.merge({"visible": services and (terminal or active), "reason": reason,
		"source_name": _industry_port_name(source), "destination_name": _industry_port_name(destination),
		"target": target_port, "target_name": _industry_port_name(target_port), "owned_power": owned,
		"source_stock": market.stock(source, good), "source_cost": pickup_cost, "estimated_margin": PilotPowerTender.NET - pickup_cost,
		"factory_power": stocked, "can_accept": services and terminal and needed and bool(status.can_accept),
		"can_route": services and active and docked != target_port, "can_cancel": services and active,
		"can_deliver": services and active and docked == destination and owned >= lot and room and payout_fits
			and mining.phase == MiningRig.STOWED}, true)
	return status


func pilot_power_tender_action(action: String) -> bool:
	var offer := pilot_power_tender_status()
	match action:
		"accept":
			if not offer.can_accept or not _pilot_power_tender.accept(orbit_time):
				return false
			_announce("power_tender_accepted", "Заказ принят. Доставьте 4 энергоячейки на Створ за 12 игровых минут.")
		"route":
			return offer.can_route and _route_to_expedition_sponsor(int(offer.target))
		"deliver":
			return offer.can_deliver and _deliver_pilot_power()
		"cancel":
			if not offer.can_cancel or not _pilot_power_tender.cancel(orbit_time):
				return false
			_announce("power_tender_cancelled", "Заказ отменён. Резерв покупателя освобождён.")
		_:
			return false
	return true


func _deliver_pilot_power() -> bool:
	var good := PilotPowerTender.GOOD
	var lot := PilotPowerTender.LOT
	var port := PilotPowerTender.DESTINATION
	if not mining.remove_cargo(good, lot):
		return false
	if not market.change_stock(port, good, lot):
		mining.insert_cargo(good, lot)
		return false
	var receipt := _pilot_power_tender.settle(orbit_time)
	if not receipt.ok:
		market.change_stock(port, good, -lot)
		mining.insert_cargo(good, lot)
		return false
	credits += int(receipt.net)
	_update_trade_income()
	_trade_ledger.record("power_player", int(receipt.id), PilotPowerTender.SOURCE, int(receipt.gross), int(receipt.duty), orbit_time)
	var report := "Створ принял %d энергоячейки. Пилоту перечислено %d кр., пошлина %d кр." % [lot, int(receipt.net), int(receipt.duty)]
	news.record("pilot-power-%d" % int(receipt.id), "industry_power_delivered", Catalog.VELAR_SYSTEM, orbit_time, report)
	_announce("power_tender_delivered", report)
	return true


func industrial_ledger_status(kind := "") -> Dictionary:
	return _trade_ledger.status(kind, watch_calendar)


func industrial_ledger_csv(kind := "") -> String:
	return _trade_ledger.csv(kind)


static func _trade_history_limit(sequence: int, completed: int, gross: int, duties: int) -> Dictionary:
	return {"sequence": sequence, "completed": completed, "gross": gross, "duties": duties}


func _industry_order_pending() -> bool:
	return _industry_order_id > 0 and not _industry_order_settled


func _next_industry_invoice() -> String:
	return _industry_reference(_industry_order_id - int(_industry_order_pending()) + _interstate_procurement.completed() + 1)


func _settle_industry_ore(epoch: float, wallet: int) -> int:
	var checkpoint := _interstate_industry.snapshot()
	if not _interstate_industry.receive_ore(INDUSTRY_LOT, epoch):
		return -1
	var receipt := _state_finance.settle_supply(INDUSTRY_AUTHORITY, INDUSTRY_GROSS, INDUSTRY_DUTY, wallet,
		epoch, _next_industry_invoice())
	if not receipt.ok:
		_interstate_industry.restore(checkpoint, epoch)
		return -1
	_wake_industrial_power()
	return int(receipt.credit_delta)


func _industry_port_name(port: int) -> String:
	var region := Catalog.system_of_site(port)
	return "%s · %s" % [Catalog.system(region).name, target_name(port)] if region >= 0 else ""


func interstate_procurement_flight() -> Dictionary:
	var service := _interstate_procurement.flight()
	if not service.is_empty():
		service.merge({"id": INDUSTRY_CARRIER_ID, "name": INDUSTRY_CARRIER_NAME,
			"destination": INDUSTRY_DESTINATION, "holding": _interstate_procurement.phase() == "holding"})
	return service


func industrial_development_status() -> Dictionary:
	return _development.status(orbit_time)


func _refresh_industrial_income() -> void:
	if _development.rounds > 0:
		_state_finance.set_industrial_income(
			_development.mine_net(_interstate_procurement.status(orbit_time)),
			_development.factory_net(_industrial_exports.snapshot()))


func _advance_development(epoch: float) -> void:
	var settlements: Array[int] = [0, 0]
	for colony: Dictionary in Catalog.STRATEGY_COLONIES:
		var owner := _faction_strategy.owner(int(colony.system))
		if owner >= 0:
			settlements[owner] += 1
	var output := _interstate_industry.produced_units()
	_development.advance(market, _interstate_procurement.status(epoch),
		_industrial_exports.status(null, epoch, output), output,
		_state_finance.status(epoch).treasuries, settlements)
	_industrial_exports.reinvest(_development.consumed, epoch)
	# Only sold output can reimburse energy. Chips still in transit or stock
	# cannot be used to reimburse the buyer.
	var sold := _industrial_exports.completed() * IndustrialExports.LOT + _development.local_sales
	_industrial_power.reinvest(floori(float(sold) / InterstateIndustry.OUTPUT_PER_BATCH), epoch)
	_refresh_industrial_income()
	_development.invest(market, _faction_strategy, _state_finance.status(epoch).treasuries, epoch)
	_refresh_industrial_income()
	if _industry_dispatch_limit(epoch) == "ready":
		_interstate_procurement.resume_funded(epoch)
	_wake_industry_carrier_for_stock()
	_wake_industrial_exports()
	_wake_industrial_power()


func _exportable_production() -> int:
	return _interstate_industry.produced_units() - _development.local_sales


func industrial_export_status() -> Dictionary:
	return _industrial_exports.status(market, orbit_time, _exportable_production(),
		market_profile(IndustrialExports.SOURCE), market_profile(IndustrialExports.DESTINATION),
		station_operational(IndustrialExports.SOURCE) and station_operational(IndustrialExports.DESTINATION), true)


func industrial_export_flight() -> Dictionary:
	var service := _industrial_exports.flight()
	if not service.is_empty():
		service.merge({"id": INDUSTRY_EXPORT_ID, "name": IndustrialExports.NAME, "source": IndustrialExports.SOURCE,
			"destination": IndustrialExports.DESTINATION, "good": IndustrialExports.GOOD, "holding": _industrial_exports.phase() == "holding"})
	return service


func industrial_power_status() -> Dictionary:
	return _industrial_power.status(market, orbit_time, _industrial_power_requested(),
		market_profile(IndustrialPowerSupply.SOURCE), market_profile(IndustrialPowerSupply.DESTINATION),
		station_operational(IndustrialPowerSupply.SOURCE) and station_operational(IndustrialPowerSupply.DESTINATION))


func industrial_power_flight() -> Dictionary:
	var service := _industrial_power.flight()
	if not service.is_empty():
		service.merge({"id": INDUSTRY_POWER_ID, "name": IndustrialPowerSupply.NAME, "source": IndustrialPowerSupply.SOURCE,
			"destination": IndustrialPowerSupply.DESTINATION, "good": IndustrialPowerSupply.GOOD, "holding": _industrial_power.phase() == "holding"})
	return service


func _industrial_power_requested() -> bool:
	return _interstate_industry.has_feedstock() \
		and market.stock(IndustrialPowerSupply.DESTINATION, IndustrialPowerSupply.GOOD) <= IndustrialPowerSupply.DEMAND_STOCK_LIMIT


func _wake_industrial_power() -> void:
	if _industrial_power.phase() == "holding" or _industrial_power_requested():
		_industrial_power.wake(orbit_time)


func _advance_industrial_exports(epoch: float) -> void:
	var event := _industrial_exports.advance(market, epoch, _exportable_production(),
		market_profile(IndustrialExports.SOURCE), market_profile(IndustrialExports.DESTINATION),
		station_operational(IndustrialExports.SOURCE) and station_operational(IndustrialExports.DESTINATION), true)
	_record_industrial_trade(event, "circuits_npc", "industry-export", "industry_export_delivered")


func _advance_industrial_power(epoch: float) -> void:
	var event := _industrial_power.advance(market, epoch, _industrial_power_requested(),
		market_profile(IndustrialPowerSupply.SOURCE), market_profile(IndustrialPowerSupply.DESTINATION),
		station_operational(IndustrialPowerSupply.SOURCE) and station_operational(IndustrialPowerSupply.DESTINATION))
	_record_industrial_trade(event, "power_npc", "industry-power", "industry_power_delivered")


func _update_trade_income() -> void:
	_state_finance.set_trade_income(_industrial_exports.duties_paid(), _industrial_power.duties_paid() + _pilot_power_tender.duties_paid())


func _record_industrial_trade(event: Dictionary, lane: String, prefix: String, kind: String) -> void:
	if event.get("kind", "") != "delivered":
		return
	_update_trade_income()
	_refresh_industrial_income()
	_trade_ledger.record(lane, int(event.completed), int(event.source), int(event.payment), int(event.duty), float(event.at))
	var report := "Из порта «%s» в порт «%s» доставлено %d ед. товара «%s». По накладной уплачено %d кр." % [
		target_name(int(event.source)), target_name(int(event.destination)), int(event.amount),
		Economy.good_name(str(event.good)), int(event.payment)]
	if int(event.duty) > 0:
		report += " Перевозчику %d кр., пошлина %d кр." % [int(event.net), int(event.duty)]
	news.record("%s-%d" % [prefix, int(event.completed)], kind, Catalog.system_of_site(int(event.destination)), float(event.at), report)


func _wake_industrial_exports() -> void:
	if _exportable_production() - _industrial_exports.dispatched() >= IndustrialExports.LOT \
			or _industrial_exports.phase() == "holding":
		_industrial_exports.wake(orbit_time)


func _next_power_stock_event() -> float:
	if _industrial_power.phase() not in ["waiting_stock", "waiting_market", "waiting_funds"] \
			or is_finite(_industrial_power.next_event_time()) or not _industrial_power_requested():
		return INF
	var source := IndustrialPowerSupply.SOURCE
	var good := IndustrialPowerSupply.GOOD
	if market.stock(source, good) >= Economy.MAX_STOCK or Economy.supply_flow(good, market_profile(source)) <= 0:
		return INF
	var next_supply := (floorf(orbit_time / Economy.SUPPLY_INTERVAL) + 1.0) * Economy.SUPPLY_INTERVAL
	return next_supply if next_supply <= SAVE_CLOCK_LIMIT else INF

func _industry_dispatch_limit(epoch: float) -> String:
	if epoch + InterstateProcurement.TRANSIT_SECONDS + InterstateIndustry.CYCLE_SECONDS > SAVE_CLOCK_LIMIT:
		return "closed"
	var reserve := int(_industry_order_pending())
	var quote := _state_finance.supply_quote(INDUSTRY_AUTHORITY, INDUSTRY_GROSS, INDUSTRY_DUTY, 0, _next_industry_invoice())
	if not quote.ok:
		return "closed"
	if int(quote.treasury) < INDUSTRY_GROSS + reserve * (INDUSTRY_GROSS - INDUSTRY_DUTY):
		return "waiting_budget"
	var factory := _interstate_industry.status(market, epoch)
	return "ready" if int(factory.ore_capacity) - int(factory.ore) >= INDUSTRY_LOT * (1 + reserve) else "waiting_capacity"


func _industry_source_profile(port: int) -> Dictionary:
	return market_profile(port) if station_operational(port) else {}


func _carrier_ore_received(_source: int, amount: int, epoch: float) -> int:
	return _settle_industry_ore(epoch, 0) if amount == INDUSTRY_LOT else -1


func _advance_industry_carrier(epoch: float) -> void:
	var limit := _industry_dispatch_limit(epoch) if _interstate_procurement.loaded() == 0 else "ready"
	var event := _interstate_procurement.advance(market, epoch, limit, _carrier_ore_received, _industry_source_profile)
	match event.get("kind", ""):
		"departed":
			_interstate_industry.activate(epoch)
		"delivered":
			_refresh_industrial_income()
			_trade_ledger.record("ore_npc", int(event.completed), int(event.source), INDUSTRY_GROSS, INDUSTRY_DUTY, epoch)
			var report := "%s доставил на Велар %d ед. руды из порта «%s». Выплачено %d кр., пошлина %d кр." % [
				INDUSTRY_CARRIER_NAME, int(event.amount), target_name(int(event.source)), int(event.net), INDUSTRY_DUTY]
			news.record("npc-industry-%d" % int(event.completed), "industry_supply_received", Catalog.VELAR_SYSTEM, epoch, report)


func _next_industry_stock_event() -> float:
	if _interstate_procurement.phase() != "waiting_stock" or is_finite(_interstate_procurement.next_event_time()):
		return INF
	var due := INF
	for port: int in InterstateProcurement.SOURCES:
		due = minf(due, freight.next_supply_event_time(market, port, InterstateIndustry.ORE))
	return maxf(orbit_time + InterstateIndustry.CLOCK_TOLERANCE, due) if due <= orbit_time else due


func _wake_industry_carrier_for_stock() -> void:
	if _interstate_procurement.phase() != "waiting_stock":
		return
	for port: int in InterstateProcurement.SOURCES:
		if market.stock(port, InterstateIndustry.ORE) >= INDUSTRY_LOT + InterstateProcurement.STOCK_FLOOR:
			_interstate_procurement.wake(orbit_time)
			return


static func _industry_reference(id: int) -> String:
	return "industry-%d" % id


func state_finance_status() -> Dictionary:
	var status := _state_finance.status(orbit_time)
	status["available"] = _bank_available()
	status["wallet"] = credits
	status["quote"] = _state_finance.loan_quote(BANK_LOAN, orbit_time, credits)
	return status


func _bank_available() -> bool:
	return docked in [INDUSTRY_SOURCE, INDUSTRY_DESTINATION] and station_services_available()


func market_quote(good: String, side: String, quantity: int, hidden := false) -> Dictionary:
	var local := market_profile(docked)
	var owner := int(local.get("owner", -1))
	var allowance := Customs.allowance(owner, good)
	var historical := Economy.DosTrade.terms(docked, good, Economy.DosTrade.day(orbit_time))
	if historical.get("illegal", false):
		allowance = 0
	var listed := (Economy.GOODS.has(good) or not historical.is_empty()) and side in ["buy", "sell"] and not local.is_empty()
	if listed:
		listed = market_contact().get("goods", []).has(good) if hidden else allowance != 0
	var unit := market.trade_value(docked, good, side, 1, local, hidden) if listed else 0
	var stock := market.stock(docked, good, hidden)
	var owned := mining.cargo_amount(good)
	var capacity := Economy.MAX_HIDDEN_STOCK if hidden else Economy.MAX_STOCK
	var valid_quantity := quantity > 0 and quantity <= mini(ship.cargo_capacity(), capacity)
	var cost := market.trade_value(docked, good, side, quantity, local, hidden) if listed and valid_quantity else 0
	var intercepted_units := 0
	if hidden and allowance >= 0 and valid_quantity:
		if side == "buy":
			intercepted_units = maxi(0, quantity - maxi(0, allowance - owned))
		else:
			intercepted_units = mini(quantity, maxi(0, owned - allowance))
	var risk := mini(92, 13 + int(local.get("risk", 0)) * 6 + intercepted_units * 13) if intercepted_units > 0 else 0
	var reason := ""
	if not station_services_available():
		reason = "Рынок доступен после швартовки"
	elif not listed:
		reason = "Контакт не торгует этим товаром" if hidden else "Запрещено правилами порта" if allowance == 0 else "Этот товар недоступен"
	elif not valid_quantity or unit == 0:
		reason = "Выберите товар и количество"
	elif mining.phase != MiningRig.STOWED:
		reason = "Сначала верните добывающий модуль"
	elif side == "buy":
		if not hidden and allowance >= 0 and owned + quantity > allowance:
			reason = "Таможенный лимит на борту · %d ед." % allowance
		elif stock < quantity:
			reason = "У продавца недостаточно товара" if hidden else "В порту недостаточно товара"
		elif mining.free_capacity() < quantity:
			reason = "В трюме мало места"
		elif credits < cost:
			reason = "Недостаточно кредитов"
	elif owned < quantity:
		reason = "В трюме недостаточно товара"
	elif quantity > capacity - stock:
		reason = "Не хватает места на складе"
	elif not hidden and Catalog.is_dos_site(docked) and good in Economy.LOCAL_GOODS and cost > supply_network.available_cash(docked):
		reason = "Порт не может оплатить всю партию"
	elif credits < -cost:
		reason = "Недостаточно кредитов для утилизации"
	var balance_change := -cost if side == "buy" else cost
	if reason.is_empty() and balance_change > 1000000000 - credits:
		reason = "Достигнут лимит кредитов"
	return {"ok": reason.is_empty(), "listed": listed, "cost": cost, "unit": unit, "stock": stock,
		"owned": owned, "reason": reason, "risk": risk, "seizable": intercepted_units, "allowance": allowance, "dos": historical}


func market_limit(good: String, side: String, hidden := false) -> int:
	if not station_services_available() or not market_quote(good, side, 1, hidden).listed:
		return 0
	var stock := market.stock(docked, good, hidden)
	var capacity := Economy.MAX_HIDDEN_STOCK if hidden else Economy.MAX_STOCK
	var upper := mini(mining.cargo_amount(good), capacity - stock) if side == "sell" else mini(stock, mining.free_capacity())
	var lower := 0
	while lower < upper:
		var count := ceili((lower + upper) * 0.5)
		if market_quote(good, side, count, hidden).ok:
			lower = count
		else:
			upper = count - 1
	return lower


func freight_status(port: int) -> Array[Dictionary]:
	var services := freight.status_for(port, orbit_time)
	if not _interstate_industry.active():
		return services
	if port in [IndustrialExports.SOURCE, IndustrialExports.DESTINATION]:
		services.append(_industrial_freight_service(INDUSTRY_EXPORT_ID, industrial_export_status(), IndustrialExports.TRANSIT_SECONDS))
	if port in [IndustrialPowerSupply.SOURCE, IndustrialPowerSupply.DESTINATION]:
		services.append(_industrial_freight_service(INDUSTRY_POWER_ID, industrial_power_status(), IndustrialPowerSupply.TRANSIT_SECONDS))
	return services


static func _industrial_freight_service(id: String, status: Dictionary, transit: float) -> Dictionary:
	var on_route: bool = status.phase == "in_transit"
	var departure_eta := float(status.eta) if float(status.next_at) >= 0.0 else -1.0
	var arrival_eta := -1.0
	if on_route:
		arrival_eta = float(status.eta)
	elif departure_eta >= 0.0:
		arrival_eta = departure_eta + transit
	var last_delivered := int(status.lot) if int(status.completed) > 0 else 0
	var travel := 1.0 - clampf(float(status.eta) / transit, 0.0, 1.0)
	return {"id": id, "name": status.name, "origin": status.source,
		"destination": status.destination, "interstellar": true, "in_transit": on_route,
		"visual_phase": "transit" if on_route else "waiting", "good": status.good, "amount": status.loaded,
		"arrival_eta": arrival_eta,
		"departure_eta": 0.0 if on_route else departure_eta, "progress": travel if on_route else 0.0,
		"last_port": status.destination if last_delivered > 0 else -1,
		"last_good": status.good if last_delivered > 0 else "", "last_delivered": last_delivered,
		"export": status}


func passenger_board(premium := false, advance_percent := 25) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	if not station_services_available() or (premium and not ship.premium_cabin) or not Passengers.ADVANCE_REQUIREMENTS.has(advance_percent):
		return offers
	var current := passengers.status(orbit_time)
	if not premium:
		for port: int in local_ports():
			if port != docked:
				offers.append(Passengers.offer(docked, port, false, advance_percent, legacy_galaxy()))
	var interstellar := _nearest_interstellar_port()
	if interstellar >= 0:
		offers.append(Passengers.offer(docked, interstellar, premium, advance_percent, legacy_galaxy()))
	var seats_available := int(current.capacity) + ship.extra_passenger_seats() - _reserved_seats() - int(current.seats)
	offers = offers.filter(func(offer: Dictionary) -> bool: return not offer.is_empty())
	for offer in offers:
		var reason := ""
		if passengers.reserved(docked, offer.destination):
			reason = "Эта группа уже на борту."
		elif current.debt > 0:
			reason = "Верните долг по авансу."
		elif offer.seats > seats_available:
			reason = "Не хватает мест в каюте."
		elif current.reputation < offer.required_reputation:
			reason = "Нужна репутация от %d." % int(offer.required_reputation)
		elif orbit_time + float(offer.duration) > SAVE_CLOCK_LIMIT:
			reason = "Срок за пределами календаря."
		elif credits > StateFinance.MAX_CREDITS - int(offer.advance):
			reason = "Аванс превысит лимит счёта."
		offer.reason = reason
		offer.available = reason.is_empty()
	return offers


func _reserved_seats() -> int:
	return _missing_person.occupied_seats() + _turner.occupied_seats() + _assignments.occupied_seats()



func passenger_status() -> Dictionary:
	var status := passengers.status(orbit_time)
	status.capacity = int(status.capacity) + ship.extra_passenger_seats()
	status["premium_cabin"] = ship.premium_cabin
	status.rescue_seats = _reserved_seats()
	status.free_seats = int(status.capacity) - int(status.seats) - int(status.rescue_seats)
	var at_berth := station_services_available()
	var at_origin: bool = status.active and docked == status.origin and not status.overdue
	var at_destination: bool = status.active and docked == status.destination and not status.overdue
	status.canceling = at_berth and at_origin
	status.can_discharge = at_berth and status.active and (status.overdue or at_origin or at_destination)
	var payout_blocked: bool = at_destination and credits > StateFinance.MAX_CREDITS - (int(status.fare) - int(status.advance))
	if payout_blocked:
		status.can_discharge = false
	status.can_repay = at_berth and status.debt > 0 and credits > 0
	var route_port := int(status.destination) if status.active else -1
	if status.active and status.overdue:
		if at_berth:
			route_port = docked
		else:
			route_port = _nearest_passenger_berth()
	status.route_port = route_port
	status.can_follow = route_port >= 0 and route_port != docked and jump_seconds_left <= 0.0 and not _departure_requested
	status.reason = "Свободные места в каюте"
	if status.active and status.overdue:
		status.reason = "Срок истёк. Высадите пассажиров в любом действующем порту."
	elif payout_blocked:
		status.reason = "Освободите место на счёте для выплаты."
	elif at_destination:
		status.reason = "Рейс оплачен. Высадите пассажиров." if status.fare == status.advance else "Можно высадить пассажиров и получить остаток оплаты."
	elif status.active:
		status.reason = "Доставьте пассажиров в порт «%s» к сроку." % target_name(status.destination)
	elif status.debt > 0:
		status.reason = "Погасите остаток аванса перед новым рейсом."
	return status


func _nearest_passenger_berth() -> int:
	var selected := -1
	var distance := INF
	for port: int in local_ports():
		var separation := position.distance_squared_to(docking_position(port))
		if separation < distance:
			distance = separation
			selected = port
	return selected if selected >= 0 else _nearest_interstellar_port()


func _nearest_interstellar_port() -> int:
	var selected := -1
	var best_cost := 1000000
	for system: int in known_systems():
		var ports := Catalog.ports_for(system)
		if ports.is_empty():
			continue
		var cost := jump_tariff(system_id, system)
		if cost <= 0 or cost >= best_cost:
			continue
		for port: int in ports:
			if station_operational(port):
				selected = port
				best_cost = cost
				break
	return selected


func passenger_accept(destination: int, premium := false, advance_percent := 25) -> bool:
	for offer in passenger_board(premium, advance_percent):
		if int(offer.destination) == destination and offer.available:
			return _apply_service_result(passengers.begin(docked, destination, orbit_time, premium, advance_percent,
				Passengers.CABIN_CAPACITY + ship.extra_passenger_seats() - _reserved_seats()))
	return false


func passenger_discharge() -> bool:
	if not passenger_status().can_discharge:
		return false
	return _apply_service_result(passengers.discharge(docked, orbit_time, credits))


func passenger_repay() -> bool:
	if not passenger_status().can_repay:
		return false
	return _apply_service_result(passengers.repay(credits))


func passenger_follow() -> bool:
	var status := passenger_status()
	if not status.can_follow:
		return false
	var port := int(status.route_port)
	var destination := Catalog.system_of_site(port)
	var selected := select_target(port) if destination == system_id else plan_route(destination)
	if selected:
		_announce("passenger_course", "Курс пассажирского рейса на «%s»." % target_name(port))
	return selected


func search_status() -> Dictionary:
	var status := _missing_person.status(self)
	if status.stage == "evacuate" and not station_services_available():
		status.route_site = _nearest_passenger_berth()
	var site := int(status.route_site)
	status.can_follow = site >= 0 and site != docked and site != landed_site and jump_seconds_left <= 0.0 and not _departure_requested
	return status


func search_action(action: String) -> bool:
	if action != "follow":
		return _apply_service_result(_missing_person.act(action, self))
	var status := search_status()
	if not status.can_follow:
		return false
	var site := int(status.route_site)
	var destination := Catalog.system_of_site(site)
	var selected := select_target(site) if destination == system_id else plan_route(destination)
	if selected:
		_announce("missing_course", "Курс поискового рейса на «%s»." % target_name(site))
	return selected


func recon_status() -> Dictionary:
	var status := _reconnaissance.status(self)
	var site := _reconnaissance.course()
	status.can_plot = site >= 0 and site != docked and site != landed_site and jump_seconds_left <= 0.0 and not _departure_requested
	return status


func recon_action(action: String) -> bool:
	if action == "follow":
		if not recon_status().can_plot:
			return false
		var site := _reconnaissance.course()
		var destination := Catalog.system_of_site(site)
		var selected := select_target(site) if destination == system_id else plan_route(destination)
		if selected:
			_announce("recon_course", "Курс задания на съёмку к «%s»." % target_name(site))
		return selected
	var result := _reconnaissance.action(self, action)
	if result.event == "recon_denied":
		_announce(result.event, result.message)
		return false
	return _apply_service_result(result)


func _apply_service_result(result: Dictionary) -> bool:
	if result.is_empty() or not result.ok:
		return false
	credits += int(result.credits)
	_announce(result.event, result.message)
	return true


func operation_status(id: String) -> Dictionary:
	if id == "race":
		return _race.status(self)
	if id in Assignments.ORDERS:
		return _assignments.status(self, id)
	if id == "turner":
		return _turner.status(self)
	return _operations.status(self, id)


func operation_contact() -> Dictionary:
	var raider := _turner.contact(self)
	if raider.is_empty():
		raider = _assignments.contact(self)
	return _operations.courier(self) if raider.is_empty() else raider


func _operation_hit(id: String, damage: float) -> Dictionary:
	if id.begins_with(Assignments.CONTACT_PREFIX):
		return _assignments.hit(self, id, damage)
	if id == Turner.Tracker.ID:
		return _turner.hit(self, id, damage)
	return _operations.hit_courier(self, id, damage)


func operation_marker() -> Dictionary:
	var tracking := _turner.marker(self)
	if tracking.is_empty():
		tracking = _assignments.contact(self)
	if not tracking.is_empty():
		return tracking
	if _tracked_operation.is_empty() or docked >= 0 or landed:
		return {}
	return _operations.courier(self) if _tracked_operation == "courier" else _operations.relay(self)


func operation_action(id: String, action: String) -> bool:
	if id == "race":
		return _race.act(self, action)
	if id in Assignments.ORDERS:
		return _assignments.act(self, id, action)
	if id == "turner":
		return _turner.act(self, action)
	if action != "follow":
		var result := _operations.perform(self, id, action)
		var accepted := _apply_service_result(result)
		if accepted and result.has("trust"):
			career.note_story_result(result.trust)
		return accepted
	var status := operation_status(id)
	if status.is_empty() or int(status.site) < 0 or docked == int(status.site):
		return false
	var site := int(status.site)
	var system := Catalog.system_of_site(site)
	if not (select_target(site) if system == system_id else plan_route(system)):
		return false
	_tracked_operation = id if id in ["courier", "relay"] and status.stage in ["intercept", "neutralize"] else ""
	_announce("operation_course", "Прокладка курса · %s." % status.title)
	return true


func career_status() -> Dictionary:
	var result := career.status()
	var dispatch := career.dispatch_status(orbit_time)
	var order := career.order_status(orbit_time)
	var service := station_services_available()
	var destination := int(dispatch.destination)
	var issuer := factions.owner(system_id)
	result.dispatch = dispatch
	result.offer = career.dispatch_offer(issuer, docked, _default_port(docked), orbit_time) if service else {}
	result.can_submit = service and dispatch.active and docked == destination
	result.can_follow = dispatch.active and docked != destination and jump_seconds_left <= 0.0 and not _departure_requested
	result.order = order
	result.order_offers = {}
	if service:
		for kind: String in PilotCareer.ORDERS:
			var site := _career_survey_site() if kind in ["recon", "strike"] else -1
			var offer := career.order_offer(kind, issuer, docked, site, orbit_time)
			if kind == "strike" and offer.allowed and not _strike_launcher_ready():
				offer.allowed = false
				offer.reason = "Нужна исправная пусковая рама."
			result.order_offers[kind] = offer
	result.order_can_submit = order.active and order.proved and service and docked == int(order.origin) \
		and issuer == int(order.issuer) and credits <= PilotCareer.MAX_BOUNTY_CREDITS - int(order.reward)
	result.order_can_probe = _military_observation_ready(order)
	var route := _order_route_target(order)
	result.order_route = route
	result.order_can_follow = route >= 0 and route != docked and jump_seconds_left <= 0.0 and not _departure_requested
	result.wanted = _wanted_raider()
	return result


func career_dispatch_action(kind := "dispatch") -> bool:
	var order := career.order_status(orbit_time)
	if order.active:
		if kind != str(order.kind):
			return false
		if _military_observation_ready(order) and career.prove_order(kind, system_id, orbit_time):
			var report := "Ракета израсходована, база уничтожена." if kind == "strike" else "Разведданные записаны."
			_announce("career_order_proved", "%s Сдайте доклад в порту «%s»." % [report, target_name(int(order.origin))])
			return true
		var origin := int(order.origin)
		if not station_services_available() or docked != origin or credits > PilotCareer.MAX_BOUNTY_CREDITS - int(order.reward):
			return false
		var withdrawal := career.cancel_lost_jurisdiction(factions.owner(system_id))
		return _apply_service_result(withdrawal if not withdrawal.is_empty() else career.finish_order(docked, orbit_time))
	if not station_services_available():
		return false
	if kind != "dispatch":
		if kind == "strike" and not _strike_launcher_ready():
			return false
		var site := _career_survey_site() if kind in ["recon", "strike"] else -1
		return _apply_service_result(career.accept_order(kind, factions.owner(system_id), docked, site, orbit_time))
	var dispatch := career.dispatch_status(orbit_time)
	if dispatch.active:
		return _apply_service_result(career.finish_dispatch(docked, orbit_time))
	return _apply_service_result(career.accept_dispatch(factions.owner(system_id), docked, _default_port(docked), orbit_time))


func career_follow() -> bool:
	var status := career_status()
	if not status.can_follow and not status.order_can_follow:
		return false
	var destination := int(status.order_route) if status.order.active else int(status.dispatch.destination)
	var sector := Catalog.system_of_site(destination)
	if not (select_target(destination) if sector == system_id else plan_route(sector)):
		return false
	_announce("career_order_course" if status.order.active else "career_dispatch_course",
		"Служебный курс на «%s»." % target_name(destination))
	return true


func _career_survey_site() -> int:
	for site: int in Catalog.mines_for(system_id):
		if _site_available(site, expedition):
			return site
	return -1


func _order_route_target(order: Dictionary) -> int:
	if not order.active:
		return -1
	return int(order.site) if order.kind in ["recon", "strike"] and not order.proved else int(order.origin)


func _strike_launcher_ready() -> bool:
	return combat.ordnance.fitted and not combat.ordnance.slots.is_empty() and not combat.disabled(CombatSystems.LAUNCHER_MODULE)


func _military_observation_ready(order: Dictionary) -> bool:
	if not order.active or order.kind not in ["recon", "strike"] or order.proved or docked >= 0 or landed or jump_seconds_left > 0.0:
		return false
	if order.kind == "strike" and (not _strike_launcher_ready() or time_paused or not combat.ordnance.missile.is_empty() or _escape.active):
		return false
	var site := int(order.site)
	if Catalog.system_of_site(site) != system_id or orbit_time >= float(order.deadline):
		return false
	var point := target_position(site)
	var offset := point - position
	var range_from_surface := offset.length() - float(Catalog.site(site).radius)
	var minimum := 60.0 if order.kind == "strike" else 5.0
	return range_from_surface >= minimum and range_from_surface <= 180.0 and speed_relative_to(site) <= 45.0 \
		and forward().dot(offset.normalized()) >= 0.82


func _wanted_raider() -> Dictionary:
	var target := ambient_status()
	if not target.hostile:
		return {}
	var reward := PilotCareer.bounty_offer(system_id, int(target.get("cycle", -1)), factions.owner(system_id))
	reward += guild.bounty(system_id, int(target.get("cycle", -1)))
	return {"name": target.name, "id": target.id, "reward": reward} if reward > 0 else {}


func story_status() -> Dictionary:
	var berth := docked if station_services_available() else -1
	var result := story.status(berth, deliveries, cartography.surveyed_sites(), landed_site if landed else -1)
	result.merge(story.snapshot())
	result.merge(story.finale_snapshot())
	result.can_follow = result.can_follow and not _departure_requested and jump_seconds_left <= 0.0
	for action: Dictionary in result.actions:
		if credits > 1000000000 - story.reward_for(action.id):
			action.available = false
			action.detail = FlightText.text("STORY_PAYMENT_BLOCKED")
	return result


func story_action(action: String) -> bool:
	var berth := docked if station_services_available() else -1
	var field := landed_site if landed else -1
	var at_location := field >= 0 if action == BranchingStory.VERIFY else berth >= 0
	if not at_location or jump_seconds_left > 0.0 or credits > 1000000000 - story.reward_for(action):
		return false
	var receipt := story.perform(action, berth, deliveries, cartography.surveyed_sites(), orbit_time, field)
	if receipt.is_empty():
		return false
	credits += int(receipt.credits)
	career.note_story_result(receipt.trust)
	_record_story_news(news, story, str(receipt.action))
	_announce("story_" + str(receipt.action), receipt.message)
	return true


func story_follow() -> bool:
	var status := story_status()
	if not status.can_follow:
		return false
	var destination := int(status.target)
	var sector := Catalog.system_of_site(destination)
	if not (select_target(destination) if sector == system_id else plan_route(sector)):
		return false
	_announce("story_course", FlightText.text("STORY_COURSE") % target_name(destination))
	return true


func news_archive(sector := -1, limit := 12) -> Array[Dictionary]:
	var area := system_id if sector < 0 else sector
	if not system_known(area):
		return []
	return news.archive(area, orbit_time, limit)


func news_edition(sector: int, published_at: float) -> Dictionary:
	var area := system_id if sector < 0 else sector
	return news.edition(area, published_at, orbit_time) if system_known(area) else {}


func news_article(id: String) -> Dictionary:
	return news.article(id, orbit_time)


func news_publications() -> Array[Dictionary]:
	return _periodicals.publications(orbit_time, credits)


func news_publication_archive(id: String, limit := 12) -> Array[Dictionary]:
	return _periodicals.archive(id, orbit_time, limit)


func news_publication_issue(id: String, published_at: float) -> Dictionary:
	var edition := _periodicals.issue(id, published_at, orbit_time, known_systems(), news)
	_turner.enrich(self, id, edition)
	_assignments.enrich(self, id, edition)
	_race.enrich(self, id, edition)
	return edition


func news_subscription_offer(id: String, term: String) -> Dictionary:
	return _periodicals.status(id, orbit_time, credits, term)


func subscribe_news(id: String, term := "week") -> bool:
	var result := _periodicals.subscribe(id, orbit_time, credits, term)
	if not result.ok:
		_announce("periodical_denied", result.reason)
		return false
	credits -= int(result.price)
	_announce("periodical_subscribed", "Подписка на «%s» до %s. Списано %d кр." % [
		result.name, calendar_stamp(float(result.until)), int(result.price),
	])
	return true


static func _record_story_news(archive: SectorNews, ledger: BranchingStory, command: String) -> void:
	var branch := ledger.snapshot()
	match command:
		BranchingStory.BRIEF:
			if float(branch.briefed_at) >= 0.0:
				archive.record("story-brief", "story_brief", Catalog.HOME_SYSTEM, branch.briefed_at,
					"Диспетчеры обнаружили расхождение маячных координат у Сланца. Пилотов просят проверить расчёт курса.", "", "story")
		BranchingStory.REGISTRY, BranchingStory.MIRROR:
			if float(branch.chosen_at) >= 0.0:
				var title: String = BranchingStory.BRANCHES[branch.branch].name
				archive.record("story-choice", "story_choice", Catalog.HOME_SYSTEM, branch.chosen_at,
					"Для проверки выбрали план «%s». Диспетчеры ожидают подтверждения." % title, "story-brief", "story")
		BranchingStory.SUBMIT:
			if float(branch.settled_at) >= 0.0:
				var mirror: bool = branch.branch == BranchingStory.MIRROR
				var region := Catalog.VELAR_SYSTEM if mirror else Catalog.HOME_SYSTEM
				var headline := "story_mirror" if mirror else "story_registry"
				archive.record("story-result", headline, region, branch.settled_at,
					BranchingStory.BRANCHES[branch.branch].ending, "story-choice", "story")
		BranchingStory.FINALE:
			var finished_at := float(ledger.finale_snapshot().finished_at)
			if finished_at >= 0.0:
				var path: Dictionary = BranchingStory.BRANCHES[branch.branch]
				var kind := "story_mirror_finale" if branch.branch == BranchingStory.MIRROR else "story_registry_finale"
				archive.record("story-finale", kind, Catalog.system_of_site(int(path.final_port)), finished_at,
					path.conclusion, "story-result", "story")


func _record_front_news(result: Dictionary, epoch: float) -> void:
	news.record(result.news_id, result.event, result.news_system, epoch, result.message, result.news_related)


func crew_status() -> Dictionary:
	var status := crew.status(orbit_time, _crew_slots())
	status.engineer = crew.active_role("engineer")
	status.navigator = crew.active_role("navigator")
	var at_berth := station_services_available()
	for member: Dictionary in status.members:
		member.can_dismiss = at_berth and member.arrears == 0
		member.can_pay = at_berth and member.arrears > 0 and credits > 0
	return status


func crew_candidates() -> Array[Dictionary]:
	if not station_services_available():
		return []
	var status := crew.status(orbit_time, _crew_slots())
	var offers := Crew.candidates(docked, _crew_slots())
	for offer: Dictionary in offers:
		var hired: bool = status.members.any(func(member: Dictionary) -> bool: return member.id == offer.id)
		offer.available = not hired and status.count < status.capacity and credits >= offer.fee
	return offers


func _crew_slots() -> int:
	return ship.crew_required() if ship.dos_model >= 0 else Crew.CAPACITY


func crew_hire(id: int, weekly := 0) -> bool:
	if not station_services_available():
		return false
	return _apply_service_result(crew.hire(id, docked, orbit_time, credits, _crew_slots(), weekly))


func crew_dismiss(id: int) -> bool:
	if not station_services_available():
		return false
	return _apply_service_result(crew.dismiss(id))


func crew_pay(id: int) -> bool:
	if not station_services_available():
		return false
	return _apply_service_result(crew.pay(id, credits))


func shipyard_available() -> bool:
	return station_services_available() and _is_shipyard_port(docked) \
		and (docked in SHIPYARD_PORTS or Catalog.is_dos_site(docked) or factions.owner(system_id) >= 0)


static func _is_shipyard_port(port: int) -> bool:
	return port in SHIPYARD_PORTS or port in [Catalog.HEATHER_PORT, Catalog.LIMIT_PORT] \
		or (Catalog.is_dos_site(port) and Catalog.is_port(port))


func _shipyard_stock() -> Array[String]:
	if not shipyard_available():
		return []
	if Catalog.is_dos_site(docked):
		var policy := Catalog.dos_policy(system_id)
		var ids := ShipSystems.hull_ids()
		var start := posmod(docked + int(policy.political_word) + Economy.DosTrade.day(orbit_time), ids.size())
		var step := 7 if policy.allegiance_id == 2 else 11
		var stock: Array[String] = []
		for i in range(2 + int(policy.population_class) / 4):
			stock.append(ids[(start + i * step) % ids.size()])
		return stock
	var shift := floori(orbit_time / SHIPYARD_STOCK_SECONDS)
	if shift == 0:
		return [ShipSystems.STARTER_HULL, ShipSystems.FREIGHTER_HULL]
	var exploration_yard := docked in [0, 10, Catalog.HEATHER_PORT]
	if shift >= SHIPYARD_FEATURES_START:
		var featured := (shift - SHIPYARD_FEATURES_START) % SHIPYARD_FEATURES_PERIOD
		if featured == 1 and SHIPYARD_SPECIALTY_STOCK.has(docked):
			return [ShipSystems.STARTER_HULL, SHIPYARD_SPECIALTY_STOCK[docked]]
		if featured == 2 and docked == 0:
			return [ShipSystems.STARTER_HULL, ShipSystems.SCOUT_HULL]
		if featured == 2 and docked == 10:
			return [ShipSystems.STARTER_HULL, ShipSystems.TENDER_HULL]
		if featured == 0 or featured == 3:
			var interceptor := exploration_yard == (featured == 0)
			return [ShipSystems.STARTER_HULL, ShipSystems.INTERCEPTOR_HULL if interceptor else ShipSystems.HAULER_HULL]
	var specialty := ShipSystems.SURVEY_HULL if exploration_yard else ShipSystems.UTILITY_HULL
	var other := ShipSystems.UTILITY_HULL if specialty == ShipSystems.SURVEY_HULL else ShipSystems.SURVEY_HULL
	var rotating: Array[String] = [ShipSystems.FREIGHTER_HULL, specialty, specialty, other]
	var slot := posmod(shift + factions.owner(system_id) + local_ports().size(), rotating.size())
	return [ShipSystems.STARTER_HULL, rotating[slot]]


func shipyard_restock_time() -> float:
	if Catalog.is_dos_site(docked):
		return MissionCalendar.next_midnight(orbit_time)
	return (floorf(orbit_time / SHIPYARD_STOCK_SECONDS) + 1.0) * SHIPYARD_STOCK_SECONDS


func shipyard_offers() -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	for id: String in _shipyard_stock():
		offers.append(shipyard_offer(id))
	return offers


func shipyard_offer(id: String) -> Dictionary:
	return _shipyard_quote(id, false)


func shipyard_catalog_entries() -> Array[Dictionary]:
	var models: Array[Dictionary] = []
	for id: String in ShipSystems.hull_ids():
		var profile := ShipSystems.profile(id)
		models.append({"id": id, "name": str(profile.name), "role": _shipyard_role(profile)})
	return models


func shipyard_catalog_offer(id: String) -> Dictionary:
	return _shipyard_quote(id, true)


static func _shipyard_role(profile: Dictionary) -> String:
	return str(profile.get("role", LEGACY_HULL_ROLES.get(profile.id, "courier")))


# DOS tables are shared by Commander import, the yard, and route planning.
# All purchases re-quote after the UI event. Imports never alter credits.
static func _dos_fitted_mass(shell: String, systems: ShipSystems, defense: CombatSystems,
		rigs: RigFleet, radar: CombatTargeting, maintenance: ShipMaintenance, trails: HyperspaceTrails) -> int:
	var mass := defense.dos_mass() + defense.ordnance.loaded_count() + int(defense.ordnance.decoys > 0)
	for id: int in DosFit.SERVICES:
		var action: String = DosFit.SERVICES[id]
		var count := 0
		match action:
			"fuel_pump", "heat_shield", "passenger_cabin": count = int(systems.get(action))
			"hydrogen_scoop", "fragment_collector", "cargo_tractor", "mining_laser":
				count = int(bool(systems.get(action)) and ShipSystems.mounts_module_for(shell, action))
			"radar_mapper": count = int(radar.mapper_fitted)
			"hyperspace_analyzer": count = int(trails.installed)
			"combat_ecm": count = int(defense.ecm_fitted)
			"combat_shield": count = int(defense.shield_fitted)
			"combat_auto_repair": count = int(maintenance.auto_fitted)
			"combat_energy_pulse": count = int(defense.pulse.count > 0)
			"buy_rig": count = maxi(0, rigs.units.size() - 1)
		mass += count * int(DosFit.equipment(id).mass)
	return mass


func dos_free_mass(model: int, index: int) -> int:
	return DosFit.available_mass(model, index) - _dos_fitted_mass(DosFit.shell_id(model),
		ship, combat, _rig_fleet, _targeting, _maintenance, _hyperspace)


func _dos_load_denial(model: int, index: int) -> String:
	if model != DosFit.QUEST and ship.military_waste > ShipSystems.MILITARY_WASTE_CAPACITY:
		return "Перед обменом сдайте военные отходы."
	if not DosFit.accepts(model, index):
		return "Этот привод несовместим с корпусом"
	var spec := DosFit.ship(model)
	var shell := DosFit.shell_id(model)
	var incompatible := combat.dos_denial(model)
	if not incompatible.is_empty():
		return incompatible
	for slot: String in combat.dos_mounts:
		if (ShipSystems.dos_mounts_for(model) & int(TurretBatteries.SLOTS[slot])) == 0:
			return "Снимите орудие · %s" % TurretBatteries.LABELS[slot]
	if mining.phase != MiningRig.STOWED or mining.ore_hold > ship.cargo_capacity_for(shell):
		return "Освободите трюм и верните бур"
	if not combat.ordnance.can_resize_rack(int(spec.missiles)):
		return "Сдайте лишние ракеты или дождитесь их попадания"
	if spec.guns < 1 and combat.dos_gun >= 0:
		return "Сначала продайте курсовое орудие"
	var room := dos_free_mass(model, index)
	if room < 0:
		return "Снимите оборудование на %d т" % -room
	return ""


func apply_dos_ship(model: int, drive: int = -1) -> bool:
	var spec := DosFit.ship(model)
	if spec.is_empty() or not spec.regular or jump_seconds_left > 0.0:
		return false
	var index := int(spec.drive) if drive == -1 else drive
	if crew.status(orbit_time).count > int(spec.crew) - 1 or not _dos_load_denial(model, index).is_empty():
		return false
	var shell := DosFit.shell_id(model)
	var replacement := ship.dos_model != model
	if shell != ship.hull_id and not ship.swap_hull(shell):
		return false
	if not ship.fit_dos_model(model, index):
		return false
	if replacement:
		ship.hull = ShipSystems.MAX_HULL
	combat.ordnance.resize_rack(ship.missile_rails())
	_turrets.adapt_to(ship.gun_mounts())
	mining.cargo_capacity = ship.cargo_capacity()
	_clear_dos_route()
	return true


func _clear_dos_route() -> void:
	# A different range can make a previously paid-for plan invalid.
	_jump_route.clear()
	jump_target = -1


func dos_yard_offer(model: int) -> Dictionary:
	var spec := DosFit.ship(model)
	if spec.is_empty():
		return {}
	var cost := int(spec.price) - ship.trade_in_value()
	var reason := ""
	if not spec.regular:
		reason = "Специальный корпус, в продаже отсутствует"
	elif not shipyard_available():
		reason = "Требуется действующая верфь"
	elif ship.dos_model == model:
		reason = "Ваш корабль"
	elif crew.status(orbit_time).count > int(spec.crew) - 1:
		reason = "Сначала сократите экипаж"
	else:
		reason = _dos_load_denial(model, spec.drive)
	if reason.is_empty():
		reason = _dos_payment_denial(cost)
	return {"model": model, "cost": cost, "allowed": reason.is_empty(), "reason": reason}


func _dos_payment_denial(cost: int) -> String:
	if cost > credits:
		return "Недостаточно кредитов"
	if credits - cost > 1000000000:
		return "Для зачёта нужен запас по балансу"
	return ""


func dos_drive_offer(index: int) -> Dictionary:
	var item := DosFit.drive(index)
	if item.is_empty():
		return {}
	var cost := int(item.buy_raw) * 10
	var reason := ""
	if ship.dos_model < 0:
		reason = "Сначала выберите корпус DOS"
	elif not shipyard_available():
		reason = "Требуется действующая верфь"
	elif index == ship.dos_drive:
		reason = "Установлен"
	elif DosFit.ship(ship.dos_model).fixed:
		reason = "Встроенный привод закреплён в корпусе"
	else:
		cost -= int(DosFit.drive(ship.dos_drive).sell_raw) * 10
		reason = _dos_load_denial(ship.dos_model, index)
		if reason.is_empty():
			reason = _dos_payment_denial(cost)
	return {"index": index, "cost": cost, "allowed": reason.is_empty(), "reason": reason}


func set_story_equipment(index: int, installed: bool) -> bool:
	if index not in CombatSystems.MISSION_KIT:
		return false
	if installed and index not in combat.mission_kit:
		combat.mission_kit.append(index)
	elif not installed:
		combat.mission_kit.erase(index)
	return true


func has_story_equipment(index: int) -> bool:
	if _assignments.issued(index):
		return true
	# The special launch tube is sealed by headquarters. The order record
	# alone determines whether its one shot is still available.
	if index == 9:
		var order := career.order_status(orbit_time)
		return order.active and order.kind == "strike" and not order.proved and orbit_time < order.deadline
	return index in combat.mission_kit


func dos_item_offer(id: int, slot := "nose") -> Dictionary:
	var item := DosFit.equipment(id)
	if item.is_empty():
		return {}
	if slot != "nose" and (slot not in CombatSystems.HARDPOINTS or (id not in DosFit.WEAPONS and id != CombatSystems.ALIEN_LASER)):
		return {"allowed": false, "cost": 0, "reason": "Нет подходящего крепления"}
	var index := DosFit.drive_for_item(id)
	if index > 0:
		return dos_drive_offer(index)
	var action: String = DosFit.SERVICES.get(id, "")
	var reason := "Недоступно на этой верфи"
	if id == 13:
		reason = "Резерв DOS · в продаже отсутствует"
	elif _assignments.issued(id):
		reason = "Выдано для задания «Военный спутник»"
	elif id == 9:
		reason = "На борту по приказу" if has_story_equipment(id) else "Выдаётся по приказу «Удар»"
	elif id in CombatSystems.MISSION_KIT:
		reason = "На борту по заданию" if has_story_equipment(id) else "Выдаётся по заданию"
	elif ship.dos_model < 0:
		reason = "Сначала выберите корпус DOS"
	elif not shipyard_available():
		reason = "Требуется действующая верфь"
	elif id in CombatOrdnance.DOS_ROUNDS:
		return DosEquipment.round_offer(self, id)
	elif id in CombatSystems.AUXILIARY:
		return DosEquipment.module_offer(self, id)
	elif id == CombatSystems.ALIEN_LASER and ship.dos_model not in [46, 52]:
		reason = "Только для кораблей экспедиции"
	elif id in DosFit.WEAPONS or id == CombatSystems.ALIEN_LASER or id in DosFit.UPGRADES:
		var gun := id in DosFit.WEAPONS or id == CombatSystems.ALIEN_LASER
		var field: String = "pulse" if gun else DosFit.UPGRADES[id]
		var current := combat.dos_gun if gun else (id if combat.get(field) else -1)
		if slot != "nose":
			field = slot
			current = int(combat.dos_mounts.get(slot, {}).get("id", -1))
		var replaced := DosFit.equipment(current)
		var sale := current == id
		var cost := (0 if sale else int(item.buy_raw) * 10) - int(replaced.get("sell_raw", 0)) * 10
		if combat.disabled(field):
			reason = "Сначала отремонтируйте прибор"
		elif gun and DosFit.ship(ship.dos_model).guns < 1:
			reason = "Нет оружейных креплений"
		elif slot != "nose" and (ship.gun_mounts() & int(TurretBatteries.SLOTS[slot])) == 0:
			reason = "У корпуса нет такого крепления"
		elif not sale and int(item.mass) > dos_free_mass(ship.dos_model, ship.dos_drive) + int(replaced.get("mass", 0)):
			reason = "Недостаточно места в корпусе"
		else:
			reason = _dos_payment_denial(cost)
		return {"allowed": reason.is_empty(), "cost": cost, "reason": reason, "sale": sale, "current": current, "slot": slot}
	elif not action.is_empty():
		var quote := service_offer(action)
		if quote.allowed:
			return {"allowed": true, "cost": int(quote.cost), "reason": ""}
		reason = str(quote.get("reason", ""))
		if reason.is_empty():
			reason = "Установлено" if quote.installed else "Недоступно в этом порту"
	return {"allowed": false, "cost": 0, "reason": reason}


func _dos_yard_action(action: String, id: String, slot := "nose") -> bool:
	if not shipyard_available() or not id.is_valid_int() or str(int(id)) != id:
		return false
	var code := int(id)
	var quote := {}
	match action:
		"dos_exchange": quote = dos_yard_offer(code)
		"dos_drive": quote = dos_drive_offer(code)
		"dos_item":
			var item := dos_item_offer(code, slot)
			if not item.get("allowed", false):
				return false
			if code in CombatOrdnance.DOS_ROUNDS:
				if not combat.ordnance.load_round(CombatOrdnance.DOS_ROUNDS[code]):
					return false
				credits -= int(item.cost)
				_announce("dos_round", "%s · направляющая %d." % [DosFit.equipment(code).name, item.rail + 1])
				return true
			if code in DosFit.WEAPONS or code == CombatSystems.ALIEN_LASER or code in DosFit.UPGRADES or code in CombatSystems.AUXILIARY:
				if code in CombatSystems.AUXILIARY:
					if item.sale:
						combat.unfit_auxiliary(code)
					else:
						combat.auxiliary.append(code)
				elif slot != "nose":
					if item.sale:
						combat.dos_mounts.erase(slot)
					else:
						if not _turrets.weapon_at(slot).is_empty():
							_turrets.fit("combat_turret_%s_remove" % slot, ship.gun_mounts(), credits)
						combat.dos_mounts[slot] = {"id": code, "heat": 0.0, "ready_at": 0.0}
				elif code in DosFit.WEAPONS or code == CombatSystems.ALIEN_LASER:
					combat.dos_gun = -1 if item.sale else code
					combat.weapon = CombatSystems.PULSE
				else:
					combat.set(DosFit.UPGRADES[code], not item.sale)
				credits -= int(item.cost)
				_announce("dos_item", "%s · %s · %+d кр." % [
					"Продано" if item.sale else "Установлено", DosFit.equipment(code).name, -int(item.cost)])
				return true
			var index := DosFit.drive_for_item(code)
			if index < 0:
				return service_action(DosFit.SERVICES[code])
			return _dos_yard_action("dos_drive", str(index))
	if not quote.get("allowed", false):
		return false
	var exchange := action == "dos_exchange"
	if not apply_dos_ship(code if exchange else ship.dos_model, -1 if exchange else code):
		return false
	credits -= int(quote.cost)
	_announce(action, "%s · %s · %+d кр." % [ship.active_name(), ship.drive_name(), -int(quote.cost)])
	return true


func _shipyard_quote(id: String, catalog_order: bool) -> Dictionary:
	var offer := ShipSystems.profile(id)
	if offer.is_empty():
		return offer
	var yard_open := shipyard_available()
	var stocked := yard_open and id in _shipyard_stock()
	var supplier: int = SHIPYARD_ROLE_PORTS.get(_shipyard_role(offer), 0)
	if catalog_order:
		offer["supplier"] = supplier
		offer["stocked"] = stocked
		if not stocked:
			# The catalog commits the manufacturer delivery at their licensed yard.
			@warning_ignore("integer_division")
			offer.price = int(offer.price) + (int(offer.price) + 9) / 10
	offer.installed = ship.hull_id == id
	offer.trade_in = ship.trade_in_value()
	offer.net_cost = int(offer.price) - int(offer.trade_in)
	offer.cargo_capacity = ship.cargo_capacity_for(id)
	offer["stores_modules"] = ship.fittings_to_store(id)
	offer["stores_turrets"] = _yard_stored_turrets(id)
	var reason := ""
	if not yard_open:
		reason = "Обмен доступен на действующей верфи"
	elif offer.installed:
		reason = "Модель уже используется"
	elif not stocked and not (catalog_order and docked == supplier):
		reason = "Заказ принимает верфь «%s»" % target_name(supplier) if catalog_order \
			else "Этого корпуса нет в текущем предложении верфи"
	else:
		reason = _yard_load_denial(id)
	offer.reason = reason
	offer.purchase_reason = reason
	offer.purchase_cost = int(offer.price)
	if reason.is_empty():
		if offer.net_cost > credits:
			offer.reason = "Недостаточно кредитов"
		elif credits - int(offer.net_cost) > 1000000000:
			offer.reason = "Для зачёта нужен запас по балансу"
		if ship.dos_model >= 0:
			offer.purchase_reason = "Корпус DOS можно только обменять"
		elif not _ship_hangar.can_park():
			offer.purchase_reason = "Свободных мест хранения нет"
		elif int(offer.purchase_cost) > credits:
			offer.purchase_reason = "Недостаточно кредитов для покупки за полную цену"
	offer.available = offer.reason.is_empty()
	offer.purchase_ok = offer.purchase_reason.is_empty()
	return offer


func _yard_load_denial(hull_id: String) -> String:
	if ship.military_waste > ShipSystems.MILITARY_WASTE_CAPACITY:
		return "Перед обменом сдайте военные отходы."
	var incompatible := combat.dos_denial(-1)
	if not incompatible.is_empty():
		return incompatible
	if ship.dos_model >= 0 and crew.status(orbit_time).count > Crew.CAPACITY:
		return "Сначала сократите экипаж до двух специалистов"
	if mining.phase != MiningRig.STOWED or mining.ore_hold > ship.cargo_capacity_for(hull_id):
		return "Освободите место в трюме, чтобы груз поместился"
	var rails := ShipSystems.missile_rails_for(hull_id)
	if combat.ordnance.loaded_count() > rails:
		return "Сдайте в «Боезапасе» лишние ракеты. В новом корпусе %d мест" % rails
	if not combat.ordnance.can_resize_rack(rails):
		return "Дождитесь завершения полёта выпущенной ракеты"
	return ""


func _activate_yard_hull(id: String) -> bool:
	var former_dos := ship.dos_model >= 0
	var rails := ShipSystems.missile_rails_for(id)
	if not combat.ordnance.can_resize_rack(rails) or not ship.swap_hull(id):
		return false
	if former_dos:
		_clear_dos_route()
	combat.ordnance.resize_rack(rails)
	_turrets.adapt_to(ship.gun_mounts())
	mining.cargo_capacity = ship.cargo_capacity()
	return true


func _yard_stored_turrets(hull_id: String) -> Array[String]:
	var names: Array[String] = []
	for slot in _turrets.stows_for(ShipSystems.gun_mounts_for(hull_id)):
		names.append(TurretBatteries.LABELS[slot])
	return names


func shipyard_swap(id: String) -> bool:
	return _exchange_hull(id, false)


func _exchange_hull(id: String, catalog_order: bool) -> bool:
	var offer := _shipyard_quote(id, catalog_order)
	if offer.is_empty() or not offer.available or not _activate_yard_hull(id):
		return false
	credits -= int(offer.net_cost)
	_announce("ship_exchange", "Обмен завершён. Корабль %s." % offer.name)
	return true


func shipyard_storage_limit() -> int:
	return ShipHangar.LIMIT


func shipyard_storage() -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	for record: Dictionary in _ship_hangar.rows():
		offers.append(_stored_hull_offer(record))
	return offers


func _stored_hull_offer(record: Dictionary) -> Dictionary:
	var berth := int(record.port)
	var hull_id := str(record.hull)
	var name := str(ShipSystems.profile(hull_id).name)
	var price := ShipHangar.appraisal(record)
	var id := ShipHangar.key(record.slot)
	var reason := ""
	if _player_transport.locked(id):
		reason = "Корабль выполняет транспортный рейс"
	elif not shipyard_available() or docked != berth:
		reason = "Сделка доступна на верфи «%s»" % target_name(berth)
	var switch_reason := reason
	var sale_reason := reason
	if reason.is_empty():
		switch_reason = "Сначала обменяйте корпус DOS" if ship.dos_model >= 0 else _yard_load_denial(hull_id)
		if switch_reason.is_empty() and not _ship_hangar.can_replace():
			switch_reason = "Исчерпан журнал мест хранения"
		if price > 1000000000 - credits:
			sale_reason = "Для выплаты нужен запас по балансу"
	return {
		"id": id, "hull": hull_id, "name": name, "port": berth, "missile_rails": ShipSystems.missile_rails_for(hull_id),
		"condition": float(record.condition), "sell_price": price,
		"stores_modules": ship.fittings_to_store(hull_id),
		"stores_turrets": _yard_stored_turrets(hull_id),
		"can_switch": switch_reason.is_empty(), "switch_reason": switch_reason,
		"can_sell": sale_reason.is_empty(), "sell_reason": sale_reason,
	}


func shipyard_action(action: String, id: String) -> bool:
	if action.begins_with("dos_mount_"):
		var slot := action.trim_prefix("dos_mount_")
		return slot in CombatSystems.HARDPOINTS and _dos_yard_action("dos_item", id, slot)
	if action in ["dos_exchange", "dos_drive", "dos_item"]:
		return _dos_yard_action(action, id)
	if action in ["purchase", "catalog_purchase"]:
		return _purchase_hull(id, action == "catalog_purchase")
	if action == "catalog_exchange":
		return _exchange_hull(id, true)
	var record := _ship_hangar.find(id)
	if record.is_empty():
		return false
	var offer := _stored_hull_offer(record)
	if action == "switch" and offer.can_switch:
		var former_hull := ship.hull_id
		var former_condition := ship.hull
		if former_hull != offer.hull and not _activate_yard_hull(offer.hull):
			return false
		ship.hull = float(record.condition)
		_ship_hangar.release(id)
		_ship_hangar.park(former_hull, former_condition, docked)
		_announce("ship_switched", "Активный корабль · %s. Прежний корпус оставлен в ангаре." % offer.name)
		return true
	if action == "sell" and offer.can_sell:
		_ship_hangar.release(id)
		credits += int(offer.sell_price)
		_announce("ship_sold", "%s продан за %d кр." % [offer.name, int(offer.sell_price)])
		return true
	return false


func player_transport_status() -> Dictionary:
	var ships: Array[Dictionary] = []
	var destinations: Array[Dictionary] = []
	for record: Dictionary in _ship_hangar.rows():
		var profile := ShipSystems.profile(record.hull)
		var id := ShipHangar.key(record.slot)
		var present := int(record.port) == docked and shipyard_available()
		var usable := present and not _player_transport.locked(id) and float(record.condition) > ShipSystems.MIN_HULL
		ships.append({"id": id, "name": profile.name, "port": int(record.port), "capacity": int(profile.cargo),
			"available": usable, "reason": "На другой верфи" if not present else ("Недоступен" if not usable else "")})
	if shipyard_available() and _transport_port(docked):
		for port: int in local_ports():
			if port != docked and _transport_port(port):
				destinations.append({"id": port, "name": target_name(port)})
	var orders: Array[Dictionary] = []
	var active := _player_transport.status(orbit_time)
	if active.phase != "idle":
		active.can_cancel = active.can_cancel and shipyard_available() and docked == int(active.origin)
		orders.append(active)
	return {"ships": ships, "destinations": destinations,
		"goods": ["ore", "crystal", "ice", "circuits", "medical"], "orders": orders}


func player_transport_quote(slot: String, destination: int, good: String, quantity: int) -> Dictionary:
	var record := _ship_hangar.find(slot)
	if not shipyard_available() or not _transport_port(docked) or record.is_empty() or int(record.port) != docked:
		return {"allowed": false, "reason": "Выберите корабль на этой верфи", "limit": 0}
	if not _transport_port(destination) or destination == docked or Catalog.system_of_site(destination) != system_id:
		return {"allowed": false, "reason": "Выберите другой орбитальный порт в этой системе", "limit": 0}
	if float(record.condition) <= ShipSystems.MIN_HULL:
		return {"allowed": false, "reason": "Сначала восстановите корпус", "limit": 0}
	var quote := _player_transport.quote(slot, str(record.hull), docked, destination, good, quantity, orbit_time, market, credits)
	quote["revenue"] = int(quote.get("estimated_revenue", 0))
	quote["profit"] = int(quote.get("estimated_profit", 0))
	quote["captain_fee"] = int(quote.get("wages", 0)) + int(quote.get("hire_cost", 0))
	quote["limit"] = mini(8, mini(int(ShipSystems.profile(record.hull).cargo), market.stock(docked, good)))
	return quote


func player_transport_dispatch(slot: String, destination: int, good: String, quantity: int) -> bool:
	if not player_transport_quote(slot, destination, good, quantity).allowed:
		return false
	var record := _ship_hangar.find(slot)
	var booked := _player_transport.dispatch(slot, str(record.hull), docked, destination, good, quantity, orbit_time, market, credits)
	if not booked.ok:
		return false
	credits -= int(booked.cost)
	_announce("player_transport_booked", "Капитан принял груз. Маршрут через «%s», расходы %d кр." % [target_name(destination), int(booked.cost)])
	return true


func _transport_port(port: int) -> bool:
	return station_operational(port) and not Ground.is_port(port)


func _apply_transport_result(result: Dictionary) -> void:
	credits += int(result.get("credit_delta", 0))
	if str(result.get("event", "")) != "" and str(result.get("message", "")) != "":
		_announce(str(result.event), str(result.message))


func _purchase_hull(id: String, catalog_order: bool) -> bool:
	var offer := _shipyard_quote(id, catalog_order)
	if offer.is_empty() or not offer.purchase_ok:
		return false
	var former_hull := ship.hull_id
	var former_condition := ship.hull
	if not _activate_yard_hull(id):
		return false
	_ship_hangar.park(former_hull, former_condition, docked)
	credits -= int(offer.purchase_cost)
	_announce("ship_purchased", "Куплен %s за %d кр. Прежний корпус оставлен в ангаре." % [offer.name, int(offer.purchase_cost)])
	return true


func can_transfer_drive_cargo(good: String, quantity: int) -> bool:
	if not station_services_available() or not ship.military_drive or not Catalog.is_dos_site(docked) \
			or mining.phase != MiningRig.STOWED or quantity < 1:
		return false
	if good == "military_fuel":
		return quantity <= mining.cargo_amount(good) and ship.military_fuel + quantity * (1 if ship.dos_model >= 15 else 10) <= ship.military_capacity()
	return good == "radioactives" and quantity <= ship.military_waste and quantity <= mining.free_capacity()


func market_trade(good: String, side: String, quantity: int, hidden := false) -> bool:
	if side == "transfer" and not hidden and can_transfer_drive_cargo(good, quantity):
		if good == "military_fuel" and mining.remove_cargo(good, quantity):
			ship.military_fuel += quantity * (1 if ship.dos_model >= 15 else 10)
			_announce("military_loaded", "В военный бак заправлено %d ед." % (quantity * (1 if ship.dos_model >= 15 else 10)))
			return true
		if good == "radioactives" and mining.insert_cargo(good, quantity):
			ship.military_waste -= quantity
			_announce("military_unloaded", "В трюм выгружено %d ед. отходов." % quantity)
			return true
		return false
	var quote := market_quote(good, side, quantity, hidden)
	if not quote.ok:
		return false
	if hidden and int(quote.risk) > 0:
		var roll := posmod(hash([docked, good, side, quantity, int(quote.stock), floori(orbit_time / 30.0)]), 100)
		if roll < int(quote.risk):
			return _intercept_market_contact(good, side, int(quote.seizable))
	if side == "buy":
		if not mining.insert_cargo(good, quantity):
			return false
		if not market.change_stock(docked, good, -quantity, hidden):
			mining.remove_cargo(good, quantity)
			return false
		credits -= int(quote.cost)
	else:
		if not _sell_market_cargo(good, quantity, hidden):
			return false
		credits += int(quote.cost)
		if not hidden and good == InterstateIndustry.ORE and docked in InterstateProcurement.SOURCES:
			_wake_industry_carrier_for_stock()
	if not hidden:
		supply_network.pilot_payment(docked, good, int(quote.cost) if side == "buy" else -int(quote.cost), quantity)
	if not hidden and good == IndustrialExports.GOOD and docked in [IndustrialExports.SOURCE, IndustrialExports.DESTINATION]:
		_wake_industrial_exports()
	if not hidden and good == IndustrialPowerSupply.GOOD and docked in [IndustrialPowerSupply.SOURCE, IndustrialPowerSupply.DESTINATION]:
		_wake_industrial_power()
	var message: String
	var name := Economy.good_name(good)
	if side == "buy":
		message = "Куплено %d ед. товара «%s» за %d кр." % [quantity, name, quote.cost] if quote.cost > 0 else 			"Принято на вывоз: %s (%d ед.). Выплата %d кр." % [name, quantity, -quote.cost]
	else:
		message = "Продано %d ед. товара «%s» за %d кр." % [quantity, name, quote.cost] if quote.cost > 0 else 			"Принято на утилизацию: %s (%d ед.). Оплата %d кр." % [name, quantity, -quote.cost]
	_announce(("market_contact_" if hidden else "market_") + side, message)
	return true


func _intercept_market_contact(good: String, side: String, quantity: int) -> bool:
	var authority := factions.owner(system_id)
	if side == "sell":
		return _confiscate_market_cargo(authority, good, quantity, true)
	var result := customs.record(authority, docked, good, quantity, orbit_time)
	if not result.ok:
		return false
	market.change_stock(docked, good, -quantity, true)
	result.event = "market_contact_seized"
	result.message = "Тайная сделка сорвана. " + str(result.message)
	_apply_service_result(result)
	career.note_customs_violation(authority)
	_law.record(authority, "contraband", orbit_time, quantity >= 6)
	return true


func _sell_market_cargo(good: String, quantity: int, hidden := false) -> bool:
	if not mining.remove_cargo(good, quantity):
		return false
	if market.change_stock(docked, good, quantity, hidden):
		return true
	mining.insert_cargo(good, quantity)
	return false


func refuel_unit_price() -> int:
	var base := Catalog.refuel_price(docked)
	if Catalog.is_thargoid_port(docked) and first_contact.completed():
		base = maxi(1, base - 1)
	return maxi(1, base - int(_operations.port_terms(docked).fuel_discount)) if base > 0 else base


func repair_unit_price() -> int:
	var base := Economy.repair_price(docked)
	if base <= 0:
		return base
	var discount := 1 if Catalog.is_thargoid_port(docked) and thargoids.trust >= 5 else 0
	return maxi(1, base - discount - int(crew.active_role("engineer")) - int(_operations.port_terms(docked).repair_discount))


func traffic_contacts() -> Array[Dictionary]:
	var contacts := Traffic.contacts(self)
	contacts.append_array(_race.contacts(self))
	var fighter := DosEquipment.wing_contact(self)
	if not fighter.is_empty():
		contacts.append(fighter)
	contacts.append_array(patrol.contacts(self))
	var order := convoy_order.status(self)
	if order.active and order.local and order.kind == "intercept":
		for contact in contacts:
			if contact.id == order.id:
				contact.hull = order.enemy_hull
				break
	var issuer := factions.owner(system_id)
	for contact: Dictionary in ambient.contacts(self):
		if contact.role == "raider":
			var award := PilotCareer.bounty_offer(system_id, int(contact.cycle), issuer)
			award += guild.bounty(system_id, int(contact.cycle))
			if award > 0:
				contact.bounty = award
				contact.name += " · в розыске"
		contacts.append(contact)
	var courier := operation_contact()
	if not courier.is_empty():
		contacts.append(courier)
	var debris := _turner.debris(self)
	if not debris.is_empty():
		contacts.append(debris)
	var relay := _operations.relay(self)
	if not relay.is_empty():
		contacts.append(relay)
	var patrol_contact := _law.contact(self)
	if not patrol_contact.is_empty():
		contacts.append(patrol_contact)
	return contacts


func combat_beams() -> Array[Dictionary]:
	if docked >= 0 or landed or jump_seconds_left > 0.0:
		return []
	var beams := patrol.beams()
	var rocket := _turner.projectile(self)
	if not rocket.is_empty():
		beams.append(rocket)
	beams.append_array(convoy_order.beams())
	beams.append_array(ambient.beams(self))
	if _wing_beam.get("system", -1) == system_id and float(_wing_beam.until) > orbit_time:
		beams.append(_wing_beam)
	return beams


func combat_lock_id() -> String:
	_targeting.current(self)
	return _targeting.lock_id


func combat_lock_contact() -> Dictionary:
	return _targeting.current(self)


func combat_contact_for_weapon(id: String) -> Dictionary:
	return {} if id.is_empty() else CombatTargeting.attackable(self).get(id, {})


func combat_targetable_contacts() -> Dictionary:
	return CombatTargeting.attackable(self)


func select_combat_contact(id: String) -> bool:
	if id.is_empty():
		if combat_lock_id().is_empty():
			return false
		_targeting.lock_id = ""
		_announce("combat_lock_clear", "Боевой захват снят.")
		return true
	if not _targeting.select(self, id):
		return false
	_announce("combat_lock", "Боевой захват · %s." % combat_contact_for_weapon(id).name)
	return true


func scanner_status(contacts: Array[Dictionary]) -> Dictionary:
	return {"lock": combat_lock_id(), "radar_mapper": _targeting.mapper_fitted,
		"range": CombatTargeting.reach(self), "contacts": _targeting.scanner(self, contacts)}


func ambient_status() -> Dictionary:
	var status := ambient.status(self)
	status.fire_visible = status.hostile and _manual_speed_available() and status.distance <= 520.0
	return status


func law_authority() -> int:
	var owner := factions.owner(system_id)
	if owner >= 0 or not Catalog.has_dos_system(system_id):
		return owner
	# Existing human case files are shared with the two regional jurisdictions.
	var policy := Catalog.dos_policy(system_id)
	if policy.is_empty() or int(policy.government_id) == 0:
		return -1
	return 1 if int(policy.allegiance_id) == 1 else 0


func _mining_notice(body: int) -> String:
	if not Catalog.has_dos_system(system_id):
		return ""
	for port: int in local_ports():
		var site := Catalog.site(port)
		if int(site.get("ground_body", site.get("orbit_parent", -1))) == body:
			if _law.record(law_authority(), "mining", orbit_time):
				return " Месторождение охраняется. Штраф 110 кр."
			break
	return ""


func law_status() -> Dictionary:
	return _law.status(_law.case_owner(law_authority()), orbit_time)


func comms_status(contact_id := "") -> Dictionary:
	return FlightRadio.status(self, _law, contact_id, _comms_receipt)


func comms_action(action: String, contact_id := "") -> bool:
	var response := FlightRadio.execute(self, _law, action, contact_id)
	if not _apply_service_result(response):
		return false
	_comms_receipt = str(response.message)
	return true


func patrol_status() -> Dictionary:
	return patrol.status(self)


func frontier_status() -> Dictionary:
	return expedition.status(self)


func diplomacy_status() -> Dictionary:
	var state := diplomacy.status(self)
	state["contact"] = first_contact.status(self)
	return state


func diplomacy_action(action: String, faction: int) -> bool:
	if action == "contact":
		return faction == -1 and first_contact.act(self)
	return diplomacy.act(self, action, faction)


func thargoid_level(port: int) -> int:
	return thargoids.level(port)


func thargoid_status() -> Dictionary:
	return thargoids.status(self)


func thargoid_survey_status() -> Dictionary:
	return ThargoidSurvey.status(self)


func thargoid_action(action: String, port: int) -> bool:
	if action in ["survey_signal", "survey_route"]:
		return ThargoidSurvey.act(self, action, port)
	if not Catalog.is_thargoid_port(port) or thargoids.level(port) == 0:
		return false
	if action == "deliver":
		return thargoids.deliver(self, port)
	if action != "route" or _departure_requested or _escape.active or jump_seconds_left > 0.0 or docked == port:
		return false
	var region := Catalog.system_of_site(port)
	if not system_known(region):
		if not cartography.mark_discovered(region, orbit_time):
			return false
		_announce("thargoid_signal", "Сигнал «%s» нанесён на карту. Для перелёта проложите курс." % target_name(port))
		return true
	if not _route_to_expedition_sponsor(port):
		_announce("thargoid_range", "Нет пути по известным звёздам. Используйте дальний поиск и радиоскан.")
		return false
	if region == system_id:
		_announce("expedition_course", "Курс к станции «%s»." % target_name(port))
	return true


func faction_strategy_status() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row: Dictionary in _faction_strategy.status(orbit_time).rows:
		row.merge(_development.policy(int(row.id)))
		var ports: Array = row.completed_ports
		var port := int(ports.back()) if not ports.is_empty() else -1
		row["route_port"] = port
		row["can_route"] = port >= 0 and port != docked and system_known(Catalog.system_of_site(port)) and station_operational(port) \
			and not _departure_requested and not _escape.active and jump_seconds_left <= 0.0
		rows.append(row)
	return rows


func faction_strategy_follow(faction: int) -> bool:
	for row in faction_strategy_status():
		if int(row.id) != faction or not row.can_route:
			continue
		var port: int = row.route_port
		if not _route_to_expedition_sponsor(port):
			return false
		if Catalog.system_of_site(port) == system_id:
			_announce("expedition_course", "Курс к станции «%s»." % target_name(port))
		return true
	return false


func lunar_survey_complete() -> bool:
	return _reconnaissance.lunar_complete()


func lunar_status() -> Dictionary:
	return expedition.lunar.status(self)


func project_navigation_status() -> Dictionary:
	return lunar_status() if project_course and _lunar_course else frontier_status()


func lunar_action(action: String) -> bool:
	if _departure_requested or _escape.active or jump_seconds_left > 0.0:
		return false
	var status := lunar_status()
	match action:
		"accept":
			if not expedition.lunar.accept(self):
				return false
			_announce("lunar_accepted", "Строительство «Инея» открыто. Подготовьте первую партию материалов.")
		"follow":
			if not status.can_follow:
				return false
			if system_id != status.system:
				return _plan_expedition_jump(int(status.system))
			if not ship.autopilot_fitted:
				_announce("autopilot_missing", "Автопилот снят. Наводитесь на отметку стройплощадки вручную.")
				return false
			set_autopilot(false)
			_release_speed_hold(false)
			_lunar_course = true
			project_course = true
			_announce("expedition_course", "Курс к движущейся точке разгрузки «Инея».")
		"deliver":
			if not expedition.lunar.deliver(self):
				return false
			project_course = false
			_lunar_course = false
			if expedition.lunar.commissioned():
				_announce("lunar_commissioned", "Станция «Иней» введена в строй. Начислено %d кр." % int(status.reward))
			else:
				_announce("lunar_supply", "Первая партия принята. Доставьте лёд и кристаллы.")
		"sponsor":
			return status.can_sponsor and _route_to_expedition_sponsor(Reconnaissance.LUNAR_PORT)
		"dock":
			return status.can_dock and _route_to_expedition_sponsor(Catalog.LUNAR_OUTPOST_PORT)
		_:
			return false
	return true


func convoy_offers() -> Array[Dictionary]:
	return convoy_order.offers(self)


func convoy_status() -> Dictionary:
	var status := convoy_order.status(self)
	var patrol_engaged := patrol.in_danger(self)
	status.escort_time = status.formation_time
	status.escort_total = status.formation_required
	status.fire_visible = status.fire_visible and not patrol_engaged
	if status.local and patrol_engaged:
		status.can_route = false
		if status.active:
			status.reason = "Сначала выйдите из боевого контакта «Дозора»."
	return status


func convoy_action(system := -1, id := "") -> bool:
	if jump_seconds_left > 0.0:
		return false
	if not id.is_empty():
		var accepted := convoy_order.accept(self, system, id)
		if accepted.is_empty():
			return false
		_stop_convoy_course()
		if system != system_id:
			plan_jump(system)
		_apply_convoy_result(accepted)
		return true
	if convoy_course:
		_stop_convoy_course()
		_announce("convoy_order_course", "Сближение с конвоем отменено.")
		return true
	var status := convoy_status()
	if not status.can_route:
		return false
	if not status.local:
		return plan_jump(status.system)
	if not ship.autopilot_fitted:
		_announce("autopilot_missing", "Автопилот снят. Наводитесь на отметку конвоя вручную.")
		return false
	reset_time_scale()
	set_autopilot(false)
	_release_speed_hold(false)
	convoy_course = true
	_announce("convoy_order_course", "Проложен курс к конвою. «%s»." % status.name)
	return true


func _stop_convoy_course() -> void:
	if convoy_course:
		convoy_course = false
		throttle = 0.0


func project_action() -> bool:
	if _departure_requested or _escape.active or jump_seconds_left > 0.0:
		return false
	var status := frontier_status()
	if not status.can_act:
		if status.route_system >= 0 and status.route_system != system_id:
			return _plan_expedition_jump(status.route_system)
		if status.route_port >= 0 and status.route_port != docked:
			return _route_to_expedition_sponsor(status.route_port)
		if not status.can_follow:
			return false
		if not ship.autopilot_fitted:
			_announce("autopilot_missing", "Автопилот снят. Наводитесь на отметку экспедиции вручную.")
			return false
		set_autopilot(false)
		_release_speed_hold(false)
		project_course = true
		_announce("expedition_course", "Курс к цели экспедиции.")
		return true
	var result := expedition.act(self)
	if not result.get("ok", false):
		return false
	var region := int(status.system)
	var prefix := "expedition-%d-" % region
	match str(result.event):
		"expedition_accepted": news.record(prefix + "opened", result.event, region, orbit_time, result.message)
		"expedition_report": news.record(prefix + "survey", result.event, region, orbit_time, result.message, prefix + "opened")
		"expedition_complete": news.record(prefix + "commission", result.event, region, orbit_time, result.message, prefix + "survey")
	project_course = false
	credits += int(result.get("credits", 0))
	if result.has("commissioned"):
		factions.commission(result.commissioned, result.owner, orbit_time)
		freight.activate_frontier(result.commissioned, orbit_time)
	if result.has("planned_system"):
		_plan_expedition_jump(result.planned_system)
	_announce(result.event, result.message)
	return true


func project_supply_route() -> bool:
	if _departure_requested or _escape.active or jump_seconds_left > 0.0:
		return false
	var status := frontier_status()
	return status.can_route_supply and _route_to_expedition_sponsor(status.sponsor_port)


func _route_to_expedition_sponsor(port: int) -> bool:
	var destination := Catalog.system_of_site(port)
	if destination != system_id:
		return _plan_expedition_jump(destination)
	if not select_target(port):
		return false
	if docked < 0 and not landed and ship.autopilot_fitted:
		set_autopilot(true)
	var label := "Курс к станции «Иней»." if port == Catalog.LUNAR_OUTPOST_PORT else "Курс к порту заказчика."
	_announce("expedition_course", label)
	return true


func _plan_expedition_jump(destination: int) -> bool:
	var fare := jump_tariff(system_id, destination)
	if fare > 0 and fare <= ship.active_jump_capacity():
		return plan_jump(destination)
	return plan_route(destination)


func combat_equipment_status() -> Dictionary:
	var ordnance := combat.ordnance
	var turrets := _turrets.status(ship.gun_mounts())
	for slot: String in combat.dos_mounts:
		var gun: Dictionary = combat.dos_mounts[slot]
		turrets[slot] = {"compatible": true, "weapon": "dos", "name": DosFit.equipment(gun.id).name, "heat": gun.heat}
	return {
		"weapon": combat.weapon, "name": combat.profile().name, "shield_fitted": combat.shield_fitted,
		"ecm_fitted": combat.ecm_fitted, "focus_owned": combat.focus_owned, "damaged": combat.damaged,
		"failures": combat.failures(),
		"ecm_advanced": combat.ecm_advanced, "launcher_fitted": ordnance.fitted, "decoy_count": ordnance.decoys,
		"missile_type": ordnance.selected, "missile_ammo": ordnance.ammo_counts(),
		"missile_slots": ordnance.slots.duplicate(), "missile_slot": ordnance.selected_slot,
		"missile_loaded": ordnance.loaded_count(),
		"energy_pulse_count": combat.pulse.count,
		"turrets": turrets,
		"station": station_services_available(),
	}


func select_weapon(id: String) -> bool:
	if not station_services_available() or not combat.select_weapon(id):
		return false
	_announce("combat_weapon_selected", "Активный лазер · %s." % combat.profile().name)
	return true


func select_missile(id: String) -> bool:
	if (not station_services_available() and _ordnance_blocked()) or not combat.ordnance.select(id):
		return false
	_announce_missile_selection()
	return true


func select_missile_slot(slot: int) -> bool:
	if (not station_services_available() and _ordnance_blocked()) or not combat.ordnance.select_slot(slot):
		return false
	_announce_missile_selection()
	return true


func next_missile_slot() -> int:
	var ordnance := combat.ordnance
	for offset in range(1, ordnance.slots.size() + 1):
		var slot := (ordnance.selected_slot + offset) % ordnance.slots.size()
		if slot != ordnance.selected_slot and not ordnance.slots[slot].is_empty():
			return slot
	return -1


func _announce_missile_selection() -> void:
	var ordnance := combat.ordnance
	_announce("combat_missile_selected", "Ракета «%s», направляющая %d." % [
		CombatOrdnance.PROFILES[ordnance.selected].name, ordnance.selected_slot + 1])


func missile_status(locked_contact_id := "") -> Dictionary:
	var ordnance := combat.ordnance
	var profile: Dictionary = CombatOrdnance.PROFILES[ordnance.selected]
	var ammo := ordnance.slots.count(ordnance.selected)
	var reason := ""
	if _ordnance_blocked():
		reason = "Ракеты доступны в открытом полёте."
	elif not ordnance.fitted:
		reason = "Установите пусковую раму в порту."
	elif combat.disabled(CombatSystems.LAUNCHER_MODULE):
		reason = "Пусковая рама повреждена."
	elif ammo <= 0:
		reason = "Выбранные ракеты израсходованы."
	elif not ordnance.missile.is_empty():
		reason = "Предыдущая ракета ещё в полёте."
	elif orbit_time + float(profile.life) > SAVE_CLOCK_LIMIT:
		reason = "Достигнут предел игрового календаря."
	elif CombatOrdnance.is_mine(ordnance.selected):
		if not combat_line_clear(position, position - forward() * 12.0):
			reason = "Освободите место за кормой"
	else:
		reason = _missile_target_denial(locked_contact_id, float(profile.range))
	return {"fitted": ordnance.fitted, "selected": ordnance.selected, "name": profile.name, "slot": ordnance.selected_slot,
		"ammo": ammo, "ready": reason.is_empty(), "reason": reason, "next_slot": next_missile_slot(),
		"projectile": ordnance.missile.duplicate()}


func _missile_target_denial(id: String, reach: float) -> String:
	if id.is_empty() or id != combat_lock_id():
		return "Захватите враждебный корабль."
	var contact := combat_contact_for_weapon(id)
	if contact.is_empty():
		return "Боевой контакт потерян."
	var offset: Vector3 = contact.position - position
	if offset.length_squared() > reach * reach:
		return "Сблизьтесь с целью до %d м." % int(reach)
	if offset.length_squared() < 1.0 or forward().dot(offset.normalized()) < 0.0:
		return "Поверните нос в сторону захваченной цели."
	return "" if combat_line_clear(position, contact.position) else "Цель закрыта препятствием."


func launch_missile(locked_contact_id: String) -> bool:
	var status := missile_status(locked_contact_id)
	if not status.ready or not combat.ordnance.launch(position, attitude(), system_id, locked_contact_id, orbit_time):
		return false
	reset_time_scale()
	if CombatOrdnance.is_mine(status.selected):
		_announce("combat_player_missile", "Мина %s выставлена за кормой." % status.name)
	else:
		_announce("combat_player_missile", "Ракета «%s» запущена по захваченной цели." % status.name)
	return true


func decoy_status() -> Dictionary:
	var ordnance := combat.ordnance
	var active := not ordnance.decoy.is_empty()
	var reason := ""
	if _ordnance_blocked():
		reason = "Ловушки доступны в открытом полёте."
	elif active:
		reason = "Предыдущая ловушка ещё работает."
	elif ordnance.decoys <= 0:
		reason = "Ловушек нет. Пополните запас в порту."
	elif orbit_time + CombatOrdnance.DECOY_LIFETIME > SAVE_CLOCK_LIMIT:
		reason = "Достигнут предел игрового календаря."
	return {"count": ordnance.decoys, "ready": reason.is_empty(), "reason": reason, "active": active,
		"position": ordnance.decoy.get("position", Vector3.ZERO), "velocity": ordnance.decoy.get("velocity", Vector3.ZERO)}


func launch_decoy() -> bool:
	if not decoy_status().ready:
		return false
	var incoming := combat.projectile_status()
	var side := attitude().x
	if not incoming.is_empty():
		var approach := position.direction_to(incoming.position)
		if not approach.is_zero_approx():
			side = side.slide(approach)
			if side.length_squared() <= 0.001:
				side = attitude().y.slide(approach)
			side = side.normalized()
	if not combat.ordnance.launch_decoy(position, side, velocity, system_id, orbit_time):
		return false
	reset_time_scale()
	_announce("combat_decoy", "Выпущена ложная цель.")
	return true


func _ordnance_blocked() -> bool:
	return time_paused or not CivilianTraffic.airborne(self)


func _escape_fighter() -> bool:
	return _escape.active and combat.auxiliary_ready(50) and combat.auxiliary_ready(59)


func escape_status() -> Dictionary:
	var active := _escape.active
	var waiting := active and _escape.port >= 0
	var can_eject := not active and not time_paused and docked < 0 and not landed and jump_seconds_left <= 0.0 \
		and ship.hull > 0.0 and ship.hull <= EscapePod.EJECT_HULL_LIMIT
	var reason := "Передайте сигнал бедствия." if active else "Катапультирование доступно при критическом уроне."
	if waiting:
		reason = "Буксир принял сигнал и идёт к капсуле."
	return {"active": active, "model": 16 if _escape_fighter() else -1,
		"can_signal": active and not waiting and not time_paused, "can_eject": can_eject,
		"remaining": maxf(0.0, _escape.pickup_at - orbit_time) if waiting else 0.0,
		"destination": _escape.port, "destination_name": target_name(_escape.port) if waiting else "",
		"wreck_position": _escape.wreck_position, "wreck_visible": active, "position": position,
		"waiting": waiting, "reason": reason}


func eject_escape_pod() -> bool:
	if not escape_status().can_eject:
		return false
	ship.hull = 0.0
	_begin_escape("escape_ejected", "Корабль оставлен. Капсула отделилась. Передайте сигнал бедствия.")
	return true


func request_rescue() -> bool:
	if not escape_status().can_signal or not _escape.request(_rescue_destination(), orbit_time):
		return false
	if _escape.pickup_at <= orbit_time:
		_finish_rescue()
	elif _escape_fighter():
		_announce("rescue_signal", "Пилот перешёл на StowMaster Fighter. Порт «%s» принял аварийный вызов." % target_name(_escape.port))
	else:
		_announce("rescue_signal", "Сигнал принят. Буксир «%s» направлен к капсуле." % target_name(_escape.port))
	return true


func _rescue_destination() -> int:
	var nearest := 0
	var separation := INF
	for site: int in local_ports():
		var distance := position.distance_squared_to(target_position(site))
		if distance < separation:
			nearest = site
			separation = distance
	return nearest


func _damage_player(amount: float) -> float:
	if _escape.active:
		return 0.0
	var damage := ship.apply_damage(amount, true)
	_maintenance.record_impact(orbit_time, damage)
	if damage > 0.0:
		_assignments.damaged(self)
	if damage > 0.0 and ship.hull == 0.0:
		_begin_escape("ship_destroyed", "Корабль разрушен. Капсула отделилась. Передайте сигнал бедствия.")
	return damage


func _begin_escape(event: String, message: String) -> void:
	var drift := velocity
	var wreck := position
	var initial := _clear_escape_position(wreck)
	_escape.eject(wreck, orbit_time)
	position = initial
	velocity = (drift * 0.28 + wreck.direction_to(initial) * EscapePod.EJECTION_SPEED).limit_length(EscapePod.MAX_DRIFT_SPEED)
	reset_time_scale()
	set_autopilot(false)
	_release_speed_hold(false)
	_clear_orbit_maneuver()
	_clear_rendezvous()
	_reset_scoop()
	_stop_convoy_course()
	patrol_course = false
	project_course = false
	_targeting.lock_id = ""
	combat.clear_transients()
	ambient.interrupt()
	_law.clear_patrol()
	docked = -1
	landed_site = -1
	landing_direction = Vector3.ZERO
	_departure_requested = false
	_departure_seconds = -1.0
	_port_account.leave()
	dock_access.clear()
	cancel_dock_sync()
	planned_target = -1
	jump_target = -1
	_jump_route.clear()
	jump_seconds_left = 0.0
	throttle = 0.0
	boost = false
	gear_deployed = false
	gear_extension = 0.0
	star_heat = 0.0
	entry_heat = 0.0
	_entry_site = -1
	_cargo_pods.tracked = -1
	orbital_mining = OrbitalMining.new()
	_assignments.lose_cargo(self)
	underworld.lose_cargo(self)
	_race.advance(self)
	for good: String in Economy.ALL_GOODS:
		var quantity := mining.cargo_amount(good)
		if quantity > 0:
			mining.remove_cargo(good, quantity)
	if contract_stage == 1:
		contract_stage = 0
		contract_origin = -1
		contract_destination = -1
		_contract_issuer = -1
		contract_route_id = ""
		contract_leg = -1
		_contract_started_at = -1.0
		_contract_due_at = INF
	_announce(event, message)
	if _escape_fighter():
		request_rescue()
	elif combat.auxiliary_ready(42) and request_rescue():
		combat.unfit_auxiliary(42)


func _clear_escape_position(origin: Vector3) -> Vector3:
	var basis := attitude()
	var coordinate_limit := Vector3.ONE * EscapePod.WORLD_LIMIT
	for direction: Vector3 in [basis.y, basis.x, -basis.x, -basis.y, -basis.z, basis.z]:
		var candidate := (origin + direction * 24.0).clamp(-coordinate_limit, coordinate_limit)
		if not _blocked(candidate):
			return candidate
	var obstacle := _obstacle_at(origin)
	return target_gate(obstacle) if obstacle >= 0 else origin


func _step_escape(delta: float) -> void:
	var finish := _escape.pickup_at if _escape.port >= 0 else SAVE_CLOCK_LIMIT
	var interval := minf(delta, finish - orbit_time)
	if interval > 0.0:
		_advance_world_calendar(interval)
		var limit := Vector3.ONE * EscapePod.WORLD_LIMIT
		var next := (position + velocity * interval).clamp(-limit, limit)
		if _blocked(next):
			if _blocked(position):
				position = _clear_escape_position(position)
			velocity = Vector3.ZERO
		else:
			position = next
			velocity *= exp(-0.24 * interval)
		_advance_mission_deadlines()
		_apply_convoy_result(convoy_order.step(self, interval))
	if _escape.port >= 0 and orbit_time >= _escape.pickup_at:
		_finish_rescue()


func _finish_rescue() -> void:
	var port := _escape.port if station_operational(_escape.port) else 0
	var fee := 0 if _escape_fighter() else mini(credits, EscapePod.RESCUE_FEE)
	credits -= fee
	var manifest := passengers.status(orbit_time)
	var seats := int(manifest.seats) + _reserved_seats()
	_escape = EscapePod.new()
	ship = ShipSystems.new()
	# The rescue station must have room for a manifest carried over from the old ship.
	ship.passenger_cabin = seats > Passengers.CABIN_CAPACITY
	ship.premium_cabin = bool(manifest.any_premium)
	var recovered_kit := combat.mission_kit.duplicate()
	combat = CombatSystems.new()
	combat.mission_kit.assign(recovered_kit)
	_wing_beam.clear()
	_turrets = TurretBatteries.new()
	_maintenance = ShipMaintenance.new()
	_targeting = CombatTargeting.new()
	_hyperspace.drive_fault = false
	_hyperspace.installed = false
	mining.cargo_capacity = ship.cargo_capacity()
	system_id = Catalog.system_of_site(port)
	freight.activate_planetary(system_id, orbit_time)
	target = port
	frame.reset_on_arrival()
	_dock()
	_refresh_flyby(false)
	var message := "Капсула доставлена в «%s». Выдан дежурный корабль. Сбор %d кр." % [target_name(port), fee]
	if ship.passenger_cabin:
		message += " В корабле есть места для всех пассажиров."
	_announce("rescue_complete", message)


func energy_pulse_status() -> Dictionary:
	var status := combat.pulse.status(orbit_time)
	var reason := ""
	if _ordnance_blocked():
		reason = "Импульс доступен в открытом полёте."
	elif status.active:
		reason = "Предыдущий импульс ещё рассеивается."
	elif combat.disabled(CombatSystems.PULSE_MODULE):
		reason = "Энергетический модуль повреждён."
	elif status.count == 0:
		reason = "Заряд импульса можно купить в порту."
	elif orbit_time + CombatPulse.VISUAL_SECONDS > SAVE_CLOCK_LIMIT:
		reason = "Достигнут предел игрового календаря."
	elif _pulse_contacts().is_empty() and not _pulse_can_intercept():
		reason = "На открытом участке рядом нет враждебных целей."
	status.ready = reason.is_empty()
	status.reason = reason
	return status


func _pulse_contacts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var contacts := CombatTargeting.attackable(self)
	var ids := contacts.keys()
	ids.sort()
	for id: String in ids:
		var contact: Dictionary = contacts[id]
		if _in_pulse_range(contact.position):
			result.append(contact)
	return result


func _pulse_can_intercept() -> bool:
	var incoming := combat.projectile_status()
	return not incoming.is_empty() and _in_pulse_range(incoming.position)


func _in_pulse_range(at: Vector3) -> bool:
	return position.distance_squared_to(at) <= CombatPulse.RADIUS * CombatPulse.RADIUS and combat_line_clear(position, at)


func launch_energy_pulse() -> bool:
	if not energy_pulse_status().ready or not combat.pulse.emit_at(position, system_id, orbit_time):
		return false
	reset_time_scale()
	var contacts := _pulse_contacts()
	var intercepted := _pulse_can_intercept()
	if intercepted:
		combat.clear_projectile()
	for contact: Dictionary in contacts:
		_apply_contact_damage(contact, CombatPulse.DAMAGE)
	var result := "Импульс выпущен. Поражено кораблей: %d." % contacts.size()
	if intercepted:
		result += " Входящая ракета перехвачена."
	_announce("combat_energy_pulse", result)
	return true


func combat_status(weapon_pose: Variant = null, slot_hint := "") -> Dictionary:
	var incoming := combat.projectile_status()
	var active := not incoming.is_empty()
	var parked := docked >= 0 or landed or jump_seconds_left > 0.0
	var local_contact := patrol.in_danger(self) or convoy_order.in_danger(self) or ambient.in_danger(self)
	var reason := combat.ecm_denial(position, orbit_time)
	var missile := missile_status(combat_lock_id())
	var decoy := decoy_status()
	if parked:
		reason = "Помехи доступны в открытом полёте"
	var slot := _gun_slot(weapon_pose, slot_hint)
	var weapon := _gun_weapon(slot)
	var gun: Dictionary = combat.profile() if slot == "nose" and not weapon.is_empty() else CombatSystems.PROFILES.get(weapon, {})
	var heat := combat.heat if slot == "nose" else _turrets.heat_at(slot)
	if slot in combat.dos_mounts:
		gun = CombatSystems.dos_profile(combat.dos_mounts[slot].id)
		heat = combat.dos_mounts[slot].heat
	return {
		"visible": not parked and (local_contact or active or heat > 0.01 or combat.shield_fitted
			or not missile.projectile.is_empty() or decoy.active),
		"heat": heat, "shield": combat.shield,
		"shield_max": CombatSystems.SHIELD_CAPACITY if combat.shield_fitted else 0.0,
		"weapon": weapon, "name": str(gun.get("name", FlightText.text("COMBAT_AFT_EMPTY" if slot_hint == "aft" else "COMBAT_TURRET_EMPTY"))),
		"installed": not gun.is_empty(),
		"shot_heat": float(gun.get("heat", 0.0)), "damaged": combat.damaged if slot == "nose" else (slot if combat.disabled(slot) else ""),
		"projectile": active, "projectile_distance": position.distance_to(incoming.position) if active else -1.0,
		"ecm_fitted": combat.ecm_fitted, "ecm_ok": reason.is_empty(), "ecm_reason": reason,
		"ecm_advanced": combat.ecm_advanced, "incoming_hardened": incoming.get("hardened", false),
		"missile": missile, "decoy": decoy, "pulse": energy_pulse_status(),
		"position": incoming.get("position", Vector3.ZERO), "velocity": incoming.get("velocity", Vector3.ZERO),
		"fire_blocked": _gun_denial(slot, slot_hint),
	}


func use_ecm() -> bool:
	if _ordnance_blocked() or not combat.use_ecm(position, orbit_time):
		return false
	reset_time_scale()
	_announce("combat_ecm", "Радиопомехи сорвали подлёт ракеты.")
	return true


func fire_status(weapon_pose: Variant = null, slot_hint := "") -> Dictionary:
	if _ordnance_blocked() or _escape.active:
		return {"ok": false, "reason": "Огонь доступен в открытом полёте.", "distance": -1.0, "channel": ""}
	var slot := _gun_slot(weapon_pose, slot_hint)
	var weapon := _gun_weapon(slot)
	if weapon.is_empty():
		return {"ok": false, "reason": _gun_denial(slot, slot_hint), "distance": -1.0, "channel": "", "slot": slot}
	var bonus := 0.0
	if slot in combat.dos_mounts:
		bonus = CombatSystems.dos_profile(combat.dos_mounts[slot].id).range_bonus
	else:
		bonus = float(combat.profile().range_bonus if slot == "nose" else CombatSystems.PROFILES[weapon].range_bonus)
	var requested := _targeting.lock_id
	var locked := _targeting.current(self)
	if not requested.is_empty() and locked.is_empty():
		return {"ok": false, "reason": "Боевой контакт потерян", "distance": -1.0, "channel": ""}
	var channel: String = _fire_channel() if locked.is_empty() else locked.channel
	var status := {}
	match channel:
		"convoy": status = convoy_order.fire_status(self, bonus, weapon_pose, true)
		"patrol": status = patrol.fire_status(self, bonus, weapon_pose, true)
		"ambient": status = ambient.fire_status(self, bonus, weapon_pose)
		"operation": status = _operation_fire_status(locked, bonus, weapon_pose)
	status.channel = channel
	status.slot = slot
	status.range_bonus = bonus
	if not locked.is_empty():
		status.id = locked.id
	if status.ok:
		var reason := _gun_denial(slot, slot_hint)
		if not reason.is_empty():
			status.ok = false
			status.reason = reason
	return status


func _gun_slot(weapon_pose: Variant, slot_hint: String) -> String:
	if weapon_pose == null:
		return "nose" if slot_hint.is_empty() else ""
	if not weapon_pose is Transform3D or not weapon_pose.is_finite() \
			or position.distance_squared_to(weapon_pose.origin) > 100.0 \
			or not is_equal_approx(weapon_pose.basis.z.length_squared(), 1.0):
		return ""
	var hull_basis := attitude()
	if slot_hint == "aft":
		if (ship.gun_mounts() & ShipSystems.AFT_MOUNT) == 0:
			return ""
		var muzzle := position + hull_basis * ShipSystems.aft_muzzle_for(ship.hull_id)
		if muzzle.distance_squared_to(weapon_pose.origin) > 0.09 or hull_basis.z.dot(-weapon_pose.basis.z) < 0.99999:
			return ""
		return "aft"
	if not slot_hint.is_empty():
		return ""
	# Resolve the side in the current hull frame, including when a camera pose is stale.
	var height := hull_basis.y.dot(weapon_pose.origin - position)
	if absf(height) <= 0.001:
		return ""
	var slot := "upper" if height > 0.0 else "lower"
	return slot if (ship.turret_mounts() & int(TurretBatteries.SLOTS[slot])) != 0 else ""


func _gun_weapon(slot: String) -> String:
	if slot == "nose" and ship.dos_model >= 0 and DosFit.ship(ship.dos_model).guns < 1:
		return ""
	if slot in combat.dos_mounts:
		return CombatSystems.PULSE
	return combat.weapon if slot == "nose" else _turrets.weapon_at(slot)


func _gun_denial(slot: String, slot_hint: String) -> String:
	if slot == "nose" and ship.dos_model >= 0 and DosFit.ship(ship.dos_model).guns < 1:
		return "В этом корпусе нет курсового орудия."
	if slot.is_empty():
		return FlightText.text("CAMERA_AFT_UNAVAILABLE" if slot_hint == "aft" else "CAMERA_TURRET_UNAVAILABLE")
	if slot in combat.dos_mounts:
		return combat.mounted_denial(slot, orbit_time)
	return combat.fire_denial(orbit_time) if slot == "nose" else _turrets.fire_denial(slot, orbit_time)


func _operation_fire_status(contact: Dictionary, bonus: float, weapon_pose: Variant) -> Dictionary:
	var origin: Vector3 = position if weapon_pose == null else weapon_pose.origin
	var direction: Vector3 = forward() if weapon_pose == null else -weapon_pose.basis.z
	var offset: Vector3 = contact.position - origin
	var distance := offset.length()
	var reason := ""
	if distance < 1.0 or distance > 265.0 + bonus:
		reason = "Сблизьтесь с целью «%s»." % contact.registration
	elif direction.dot(offset.normalized()) < 0.973:
		reason = "Удерживайте цель «%s» в прицеле." % contact.registration
	elif not combat_line_clear(origin, contact.position):
		reason = "Цель «%s» скрыта препятствием." % contact.registration
	return {"ok": reason.is_empty(), "reason": reason, "distance": distance}


func _fire_channel() -> String:
	if convoy_status().fire_visible:
		return "convoy"
	return "patrol" if patrol.in_danger(self) else "ambient"


func patrol_action() -> bool:
	if _departure_requested:
		return false
	var status := patrol_status()
	if not status.available:
		return false
	if docked >= 0:
		if patrol.phase == Patrol.RETURN:
			var payment := patrol.finish(docked)
			if payment <= 0:
				return false
			credits += payment
			career.note_patrol_report(docked)
			_announce("patrol_paid", "Доклад принят. Награда %d кр." % payment)
		else:
			if not patrol.accept(docked):
				return false
			career.note_patrol_accept(factions.owner(system_id), docked)
			_announce("patrol_accepted", "Дозор принят. После старта выберите «К сигналу».")
	elif patrol.phase == Patrol.RETURN:
		select_target(patrol.origin)
		if ship.autopilot_fitted:
			set_autopilot(true)
	else:
		if not ship.autopilot_fitted:
			_announce("autopilot_missing", "Автопилот снят. Наводитесь на сигнал дозора вручную.")
			return false
		var follow := not patrol_course
		set_autopilot(false)
		if follow:
			_release_speed_hold(false)
		patrol_course = follow
		if not follow:
			throttle = 0.0
	return true


func fire_action(weapon_pose: Variant = null, slot_hint := "") -> bool:
	var status := fire_status(weapon_pose, slot_hint)
	if not status.ok:
		return false
	var bonus := float(status.range_bonus)
	var channel: String = status.channel
	var shot := {}
	match channel:
		"convoy": shot = convoy_order.fire(self, bonus, weapon_pose, true)
		"patrol": shot = patrol.fire(self, bonus, weapon_pose, true)
		"ambient": shot = ambient.fire(self, bonus, weapon_pose)
		"operation": shot = _operation_hit(str(status.id), float(Patrol.PLAYER_DAMAGE))
	if shot.get("ok", false):
		if status.slot == "nose":
			combat.record_fire(orbit_time)
		elif status.slot in combat.dos_mounts:
			combat.fire_mounted(status.slot, orbit_time)
		else:
			_turrets.record_fire(status.slot, orbit_time)
		reset_time_scale()
		_record_port_weapons_violation()
	match channel:
		"convoy": _apply_convoy_result(shot)
		"patrol": _apply_patrol_result(shot)
		"ambient": _apply_ambient_result(shot)
		"operation": _apply_service_result(shot)
	_targeting.current(self)
	return shot.get("ok", false)


func _record_port_weapons_violation() -> void:
	for port: int in local_ports():
		if position.distance_squared_to(target_position(port)) < 10000.0:
			_law.record(law_authority(), "weapons", orbit_time)
			return


func _apply_ambient_result(result: Dictionary) -> void:
	var event := str(result.get("event", ""))
	if event.is_empty():
		return
	var message := str(result.get("message", ""))
	if event == "ambient_victory":
		var region := int(result.get("system", system_id))
		var cycle := int(result.get("cycle", CivilianTraffic._cycle(region, orbit_time)))
		var award := career.note_ambient_victory(region, cycle, factions.owner(region), PilotCareer.MAX_BOUNTY_CREDITS - credits)
		if award.is_empty():
			return
		credits += int(award.paid)
		piracy.victory(region)
		var warrant := guild.victory(self, region, cycle)
		if not warrant.is_empty():
			message += " " + warrant
			underworld.enforce(self, region)
		if award.paid > 0:
			message += " Премия за розыск %d кр." % int(award.paid)
		if career.prove_order("intercept", region, orbit_time):
			message += " Перехват подтверждён. Доложите в порту выдачи приказа."
	if event == "ambient_support_victory":
		var had_warrant := guild.hunting()
		guild.advance(self)
		if had_warrant and not guild.hunting():
			message = (message + " " + status_message).strip_edges()
	if event == "ambient_engaged":
		reset_time_scale()
		piracy.hail(self)
		var demand := pirate_demand()
		if not demand.is_empty():
			message = "Пираты требуют %s ×%d · Связь · %d с" % [Economy.good_name(demand.good), demand.quantity, ceili(demand.seconds)]
		if not patrol.in_danger(self) and not convoy_order.in_danger(self):
			combat.reset_salvos()
	if result.has("damage"):
		_apply_hostile_beam(event, result)
	else:
		_announce(event, message)


func _apply_patrol_result(result: Dictionary) -> void:
	if result.is_empty():
		return
	var event: String = result.get("event", "")
	if event.is_empty():
		return
	if event in ["patrol_engaged", "patrol_victory", "patrol_retreat"]:
		reset_time_scale()
		if event == "patrol_engaged":
			combat.reset_salvos()
			_stop_convoy_course()
		elif event == "patrol_victory":
			career.note_patrol_victory()
		if patrol_course:
			patrol_course = false
			throttle = 0.0
	if result.get("damage", 0.0) > 0.0:
		_apply_hostile_beam(event, result)
	else:
		_announce(event, str(result.get("message", "")))


func _apply_convoy_result(result: Dictionary) -> void:
	var event: String = result.get("event", "")
	if event.is_empty():
		return
	if event in ["convoy_order_escorted", "convoy_order_paid", "convoy_order_failed"]:
		_stop_convoy_course()
	if result.has("front_news"):
		_record_front_news(result.front_news, orbit_time)
	if event in ["convoy_order_paid", "convoy_order_failed"]:
		career.note_convoy_result(convoy_order.faction, convoy_order.target_faction, convoy_order.kind, event == "convoy_order_paid")
	var reward := int(result.get("credits", 0))
	var paid := mini(reward, 1000000000 - credits)
	credits += paid
	if result.get("damage", 0.0) > 0.0:
		_apply_hostile_beam(event, result)
	else:
		var message := str(result.get("message", ""))
		if paid < reward:
			message = "Заказ конвоя завершён. Начислено %d кр. Баланс достиг предела." % paid
		_announce(event, message)


func _apply_hostile_beam(event: String, result: Dictionary) -> void:
	if _escape.active:
		return
	var amount := float(result.damage)
	var remainder := combat.absorb_hit(amount, orbit_time)
	if remainder > 0.0:
		_damage_player(remainder)
		if _escape.active:
			return
	var message := str(result.get("message", ""))
	if remainder < amount:
		message = "Щит поглотил %.0f ед. урона." % (amount - remainder)
		if remainder > 0.0:
			message += " Корпус получил %.0f ед." % remainder
	if remainder > 0.0 and event == "ambient_enemy_hit":
		message += piracy.breach(self)
	var source: Variant = result.get("source")
	var hardened := event.begins_with("convoy_") or bool(result.get("hardened", false))
	var launched := ambient.launch(self, result) if result.has("missile_type") else (
		source is Vector3 and combat.incoming_shot(source, position, system_id, orbit_time, hardened))
	if launched:
		reset_time_scale()
		var warning := " Противник выпустил ракету."
		if result.has("missile_type"):
			warning = " Пуск %s!" % CivilianTraffic.Npc.Fit.equipment(result.missile_type).name
		_announce("combat_missile", message + warning)
	else:
		_announce(event, message)


func _advance_combat_projectile(previous_ship: Vector3, delta: float) -> void:
	var decoy_sweep := combat.ordnance.advance_decoy(orbit_time, delta)
	if not decoy_sweep.is_empty() and not combat_line_clear(decoy_sweep.from, decoy_sweep.to):
		combat.ordnance.decoy.clear()
		decoy_sweep.clear()
	if combat.auxiliary_ready(17) and combat.use_ecm(position, orbit_time):
		_announce("dos_computer", "Боевой компьютер подавил ракету с помощью РЭБ.")
		return
	var incoming := combat.projectile_status()
	var aim := position
	if combat.auxiliary_ready(60) and not incoming.get("hardened", false):
		aim = Vector3.INF
	var follows_decoy := not incoming.is_empty() and not decoy_sweep.is_empty() \
		and Vector3(incoming.position).distance_squared_to(decoy_sweep.from) <= pow(CombatOrdnance.DECOY_PULL_RANGE, 2)
	if follows_decoy:
		aim = decoy_sweep.to
	var sweep := combat.advance_projectile(orbit_time, delta, aim)
	if sweep.is_empty():
		return
	if int(sweep.system) != system_id or not combat_line_clear(sweep.from, sweep.to):
		combat.clear_projectile()
		return
	var relative_start: Vector3 = sweep.from - previous_ship.lerp(position, sweep.start)
	var relative_end: Vector3 = sweep.to - previous_ship.lerp(position, sweep.finish)
	var impact := CombatOrdnance.contact_fraction(relative_start, relative_end, MISSILE_HIT_RADIUS)
	if follows_decoy and _decoy_impact(sweep, decoy_sweep) < impact:
		combat.clear_projectile()
		combat.ordnance.decoy.clear()
		_announce("combat_decoy_hit", "Входящая ракета поразила ложную цель.")
		return
	if not is_finite(impact):
		return
	combat.clear_projectile()
	var remainder := combat.absorb_hit(MISSILE_DAMAGE, orbit_time)
	if remainder <= 0.0:
		_announce("combat_missile_hit", "Щит принял удар ракеты.")
		return
	_damage_player(remainder)
	if _escape.active:
		return
	var module := combat.damage_module()
	var message := "Ракета повредила корпус. Прочность %.0f%%." % ship.hull
	if module == "focus":
		message += " Оптика лазера «Нить» отключена."
	elif module == "ecm":
		message += " Блок радиопомех отключён."
	elif module == CombatSystems.LAUNCHER_MODULE:
		message += " Пусковая рама отключена."
	elif module == CombatSystems.PULSE_MODULE:
		message += " Энергетический модуль отключён."
	elif module == CombatSystems.SHIELD_MODULE:
		message += " Генератор щита отключён."
	elif module in CombatSystems.FAULT_NAMES:
		message += " Отказ · %s." % CombatSystems.FAULT_NAMES[module]
	_announce("combat_missile_hit", message)


static func _decoy_impact(projectile: Dictionary, lure: Dictionary) -> float:
	var window_start := maxf(projectile.start, lure.start)
	var window_end := minf(projectile.finish, lure.finish)
	if window_end <= window_start:
		return INF
	var missile_span := float(projectile.finish) - float(projectile.start)
	var decoy_span := float(lure.finish) - float(lure.start)
	var first := (window_start - float(projectile.start)) / missile_span
	var last := (window_end - float(projectile.start)) / missile_span
	var from: Vector3 = projectile.from.lerp(projectile.to, first) - lure.from.lerp(lure.to, (window_start - lure.start) / decoy_span)
	var to: Vector3 = projectile.from.lerp(projectile.to, last) - lure.from.lerp(lure.to, (window_end - lure.start) / decoy_span)
	var impact := CombatOrdnance.contact_fraction(from, to, CombatOrdnance.DECOY_HIT_RADIUS)
	return lerpf(first, last, impact) if is_finite(impact) else INF


func _advance_player_missile(delta: float) -> void:
	var missile := combat.ordnance.missile
	if missile.is_empty():
		return
	if CombatOrdnance.is_mine(missile.type):
		DosEquipment.advance_mine(self, delta)
		return
	var id: String = missile.target
	var contact := combat_contact_for_weapon(id)
	if int(missile.system) != system_id or contact.is_empty():
		missile.clear()
		return
	var profile: Dictionary = CombatOrdnance.PROFILES[missile.type]
	var sweep := combat.ordnance.advance_missile(orbit_time, delta, contact.position)
	if sweep.is_empty():
		return
	if not combat_line_clear(sweep.from, sweep.to):
		combat.ordnance.missile.clear()
		return
	var contact_position: Vector3 = contact.position
	var contact_velocity: Vector3 = contact.velocity
	var from: Vector3 = sweep.from - (contact_position - contact_velocity * delta * (1.0 - float(sweep.start)))
	var to: Vector3 = sweep.to - (contact_position - contact_velocity * delta * (1.0 - float(sweep.finish)))
	if not is_finite(CombatOrdnance.contact_fraction(from, to, CombatOrdnance.HIT_RADIUS)):
		return
	combat.ordnance.missile.clear()
	_apply_contact_damage(contact, float(profile.damage))


func _apply_contact_damage(contact: Dictionary, damage: float) -> void:
	var id: String = contact.id
	match str(contact.channel):
		"patrol": _apply_patrol_result(patrol.missile_hit(self, id, damage))
		"ambient": _apply_ambient_result(ambient.missile_hit(self, id, damage))
		"convoy": _apply_convoy_result(convoy_order.missile_hit(self, id, damage))
		"operation": _apply_service_result(_operation_hit(id, damage))


func combat_line_clear(start: Vector3, finish: Vector3) -> bool:
	var steps := maxi(1, ceili(start.distance_to(finish) / 8.0))
	for step in range(1, steps + 1):
		if _blocked(start.lerp(finish, float(step) / steps)):
			return false
	return true


func local_fragments() -> Array[Dictionary]:
	var fragments: Array[Dictionary] = []
	for site: int in orbital_mining.fragment_sites():
		if Catalog.system_of_site(site) == system_id:
			fragments.append(orbital_mining.fragment_state(site, orbit_time))
	return fragments


func orbital_mining_beam() -> Dictionary:
	if _mining_beam.is_empty() or orbit_time >= float(_mining_beam.until):
		return {}
	return {
		"start": _mining_beam.start, "end": _mining_beam.end,
		"remaining": float(_mining_beam.until) - orbit_time,
	}


func cargo_tractor_beam() -> Dictionary:
	if _tractor_beam.is_empty() or orbit_time >= float(_tractor_beam.until) \
			or docked >= 0 or landed or jump_seconds_left > 0.0 or _escape.active:
		return {}
	return _tractor_beam


func orbital_mining_status() -> Dictionary:
	var valid_site := OrbitalMining.supports_site(target) and Catalog.system_of_site(target) == system_id
	var open_flight := docked < 0 and not landed and jump_seconds_left <= 0.0
	var body := Catalog.site(target)
	var center := target_position(target)
	var ray := center - position
	var radius := float(body.get("radius", 0.0))
	var standoff := maxf(0.0, ray.length() - radius * Terrain.MAX_RADIUS_FACTOR)
	var fragment := orbital_mining.fragment_state(target, orbit_time) if valid_site else {}
	var has_fragment := not fragment.is_empty()
	var distance := position.distance_to(fragment.position) if has_fragment else standoff
	var relative_speed := velocity.distance_to(fragment.velocity) if has_fragment else speed_relative_to(target)
	var ready_in := maxf(0.0, orbital_mining.ready_at - orbit_time)
	var common := ""
	if not open_flight or scooping:
		common = "Добыча доступна в свободном полёте"
	elif not valid_site:
		common = "Выберите астероид"
	elif patrol.in_danger(self) or convoy_order.in_danger(self) or ambient.in_danger(self):
		common = "Выйдите из боевого контакта"
	var fire_reason := common
	if fire_reason.is_empty():
		if not ship.mining_laser:
			fire_reason = "Установите горный лазер в порту"
		elif has_fragment:
			fire_reason = "Сначала подберите отделённый обломок"
		elif mining.reserve_at(target) <= 0:
			fire_reason = "Месторождение истощено"
		elif ship.fuel < MINING_PULSE_FUEL:
			fire_reason = "Нужно %.1f ед. реактивного топлива" % MINING_PULSE_FUEL
		elif ready_in > 0.0:
			fire_reason = "Лазер остывает"
		elif standoff > MINING_PULSE_RANGE:
			fire_reason = "Подойдите к породе на %d м" % int(MINING_PULSE_RANGE)
		elif not _mining_aimed(ray, radius):
			fire_reason = "Наведите нос на астероид"
	var collect_reason := common
	var collect_method := ""
	if collect_reason.is_empty():
		if not has_fragment:
			collect_reason = "Рядом нет отделённого обломка"
		else:
			var pickup := _cargo_pickup_status(fragment.position, distance, relative_speed)
			collect_reason = pickup.reason
			collect_method = pickup.method
	return {
		"visible": open_flight and valid_site and (standoff <= 500.0 or has_fragment),
		"installed": ship.mining_laser, "collector": ship.fragment_collector or ship.cargo_tractor, "site": target,
		"resource": Catalog.resource_name(str(body.get("resource", ""))), "fragment": has_fragment,
		"distance": distance, "relative_speed": relative_speed, "ready_in": ready_in,
		"position": fragment.get("position", Vector3.ZERO),
		"fire_ok": fire_reason.is_empty(), "collect_ok": collect_reason.is_empty(),
		"fire_reason": fire_reason, "collect_reason": collect_reason, "collect_method": collect_method,
	}


func _mining_aimed(relative: Vector3, radius: float) -> bool:
	var aim := forward()
	var reach := relative.dot(aim)
	return reach > 0.0 and (relative - aim * reach).length_squared() <= pow(radius * 0.78, 2)


func _mining_impact(site: int) -> Vector3:
	var center := target_position(site)
	var to_center := center - position
	var axis := forward()
	var reach := to_center.dot(axis)
	var envelope := float(Catalog.site(site).radius) * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
	var miss := (to_center - axis * reach).length_squared()
	var before := maxf(0.0, reach - sqrt(maxf(0.0, envelope * envelope - miss)) - 0.1)
	var high := reach
	if not _inside_hull(position + axis * high, site):
		return Vector3.INF
	for _iteration in range(12):
		var mid := (before + high) * 0.5
		if _inside_hull(position + axis * mid, site):
			high = mid
		else:
			before = mid
	if high > MINING_PULSE_RANGE or not combat_line_clear(position, position + axis * maxf(0.0, before - 0.1)):
		return Vector3.INF
	return position + axis * high


func fire_mining_pulse() -> bool:
	var status := orbital_mining_status()
	if not status.fire_ok:
		_announce("mining_pulse_denied", str(status.fire_reason))
		return false
	var hit := _mining_impact(target)
	if not hit.is_finite():
		_announce("mining_pulse_denied", "Горный луч не достиг открытой породы.")
		return false
	var direction := (hit - target_position(target)).normalized()
	if not orbital_mining.spawn(mining, target, direction, orbit_time):
		return false
	reset_time_scale()
	ship.fuel -= MINING_PULSE_FUEL
	_mining_beam = {"start": position, "end": hit, "until": orbit_time + MINING_BEAM_DURATION}
	_announce("mining_pulse", "Обломок отделён. Снизьте скорость и подберите его." + _mining_notice(target))
	return true


func collect_fragment() -> bool:
	var status := orbital_mining_status()
	if not status.collect_ok:
		_announce("fragment_collect_denied", str(status.collect_reason))
		return false
	if not combat_line_clear(position, status.position):
		_announce("fragment_collect_denied", "Между кораблём и обломком препятствие.")
		return false
	if not orbital_mining.collect(mining, target):
		return false
	reset_time_scale()
	if status.collect_method == "tractor":
		_activate_cargo_tractor(status.position)
		_announce("fragment_collected", "Луч втянул обломок в трюм · %s." % str(status.resource))
	else:
		_announce("fragment_collected", "Обломок в трюме · %s." % str(status.resource))
	return true


func maintenance_status() -> Dictionary:
	return {"wear": _maintenance.wear, "drive_cooldown": maxf(0.0, _maintenance.drive_until - orbit_time),
		"auto_fitted": _maintenance.auto_fitted,
		"auto_wait": maxf(0.0, _maintenance.repair_at - orbit_time) if not combat.damaged.is_empty() else 0.0,
		"station": station_services_available()}


func service_offer(action: String) -> Dictionary:
	var quote := _port_service_offer(action)
	if ship.dos_model >= 0 and quote.allowed and action == "fragment_collector" and not ship.hydrogen_scoop:
		quote.allowed = false
		quote["reason"] = "Сначала установите Fuel Scoop"
	if ship.dos_model >= 0 and quote.allowed and action in DosFit.SERVICES.values() \
			and action not in ["combat_ecm_advanced", "autopilot"] and not (action == "combat_decoy" and combat.ordnance.decoys > 0):
		var id: int = DosFit.SERVICES.find_key(action)
		if int(DosFit.equipment(id).mass) > dos_free_mass(ship.dos_model, ship.dos_drive):
			quote.allowed = false
			quote["reason"] = "Недостаточно места в корпусе"
	return quote


func _port_service_offer(action: String) -> Dictionary:
	if action == "autopilot":
		return {"allowed": station_services_available(), "installed": ship.autopilot_fitted, "cost": 0}
	if action == "bank_withdraw" or StateFinance.DEPOSIT_AMOUNTS.has(action):
		var quote := _state_finance.deposit_quote(action, orbit_time, credits)
		quote.allowed = quote.allowed and _bank_available()
		return quote
	if action == "bank_borrow":
		var quote := _state_finance.loan_quote(BANK_LOAN, orbit_time, credits)
		quote["cost"] = BANK_LOAN
		quote["installed"] = false
		quote["allowed"] = quote.ok and _bank_available()
		return quote
	if action in ["bank_repay", "bank_payoff"]:
		var balance := int(_state_finance.status(orbit_time).remaining)
		var payment := balance if action == "bank_payoff" and credits >= balance else 0
		if action == "bank_repay":
			payment = mini(BANK_PAYMENT, mini(balance, credits))
		return {"allowed": _bank_available() and payment > 0, "installed": false, "cost": payment,
			"reason": "Нет долга" if balance == 0 else ("Недостаточно средств" if payment == 0 else "")}
	if action.begins_with(TurretBatteries.ACTION_PREFIX):
		var quote := _turrets.offer(action, ship.gun_mounts(), credits)
		quote.allowed = quote.allowed and station_services_available()
		if action.trim_prefix(TurretBatteries.ACTION_PREFIX).get_slice("_", 0) in combat.dos_mounts:
			quote.allowed = false
			quote.reason = "Сначала продайте орудие на верфи DOS"
		return quote
	if action == "combat_unload_missile":
		var refund := combat.ordnance.selected_refund()
		return {"cost": refund, "installed": false,
			"allowed": refund > 0 and credits <= 1000000000 - refund and station_services_available()}
	if action in ["combat_maintenance", "combat_auto_repair"]:
		var maintenance_offer := _maintenance.offer(action, credits)
		maintenance_offer.allowed = maintenance_offer.allowed and station_services_available()
		return maintenance_offer
	if action == "buy_rig":
		var room := _rig_fleet.units.size() < RigFleet.LIMIT
		return {"cost": RigFleet.PRICE, "allowed": room and credits >= RigFleet.PRICE and station_services_available(),
			"installed": not room}
	if action == "sell_rig":
		return {"cost": RigFleet.RESALE, "allowed": _rig_fleet.selected > 0 and not remote_rig.active()
			and credits <= 1000000000 - RigFleet.RESALE and station_services_available(), "installed": false}
	if action == "navigation_computer":
		return {"cost": 0, "installed": navigation_computer_fitted, "allowed": station_services_available()}
	if action == "missile_telemetry":
		return {"cost": 0, "installed": missile_telemetry_fitted, "allowed": station_services_available()}
	if action == "surface_processor":
		return {"cost": SurfaceProcessor.PRICE, "installed": _processor.installed,
			"allowed": station_services_available() and not _processor.installed and credits >= SurfaceProcessor.PRICE}
	if action == "hyperspace_analyzer":
		return {"cost": HyperspaceTrails.ANALYZER_COST, "installed": _hyperspace.installed,
			"allowed": station_services_available() and not _hyperspace.installed and credits >= HyperspaceTrails.ANALYZER_COST}
	if action == "jump_repair":
		return {"cost": 0, "installed": not _hyperspace.drive_fault,
			"allowed": station_services_available() and _hyperspace.drive_fault}
	if action == "radar_mapper":
		return {"cost": CombatTargeting.MAPPER_PRICE, "installed": _targeting.mapper_fitted,
			"allowed": station_services_available() and not _targeting.mapper_fitted and credits >= CombatTargeting.MAPPER_PRICE}
	var unit_price := repair_unit_price() if action == "repair" else refuel_unit_price()
	var offer := combat.service_offer(action, credits) if action.begins_with("combat_") else ship.service_offer(action, unit_price, credits)
	offer.allowed = offer.allowed and station_services_available()
	if SPECIALIST_STOCK.has(action):
		offer["stock"] = docked in SPECIALIST_STOCK[action]
		offer.allowed = offer.allowed and offer.stock
	return offer


func service_action(action: String) -> bool:
	if action in ["bank_borrow", "bank_repay", "bank_payoff", "bank_withdraw"] or StateFinance.DEPOSIT_AMOUNTS.has(action):
		var quote := service_offer(action)
		if not quote.allowed:
			return false
		var receipt: Dictionary
		match action:
			"bank_borrow": receipt = _state_finance.issue_loan(BANK_LOAN, orbit_time, credits)
			"bank_repay", "bank_payoff": receipt = _state_finance.repay_loan(int(quote.cost), orbit_time, credits)
			_: receipt = _state_finance.deposit_action(action, orbit_time, credits)
		if not receipt.ok:
			return false
		credits += int(receipt.credit_delta)
		_announce(action, str(receipt.message))
		return true
	if action == "player_transport_cancel":
		var order := _player_transport.status(orbit_time)
		if not shipyard_available() or not order.can_cancel or docked != int(order.origin):
			return false
		var canceled := _player_transport.cancel(market, orbit_time, 1000000000 - credits)
		_apply_transport_result(canceled)
		return bool(canceled.ok)
	if action.begins_with(TurretBatteries.ACTION_PREFIX):
		if not service_offer(action).allowed:
			return false
		var cost := _turrets.fit(action, ship.gun_mounts(), credits)
		if cost < 0:
			return false
		credits -= cost
		if action.ends_with("_remove"):
			_announce("service_turret_stored", "Орудие снято в резерв.")
		else:
			_announce("service_turret_installed", "Орудие установлено. Списано %d кр." % cost if cost > 0
				else "Орудие установлено из резерва.")
		return true
	var module := action.trim_prefix("remove_")
	if action != module and module in ShipSystems.FIT_MODULES:
		if not service_offer(action).allowed or not ship.store_fitting(module):
			return false
		_announce("service_fitting_stored", "%s снят в резерв." % ShipSystems.MOUNT_MODULE_NAMES[module])
		return true
	if action in ShipSystems.FIT_MODULES:
		var quote := service_offer(action)
		if quote.get("stored", false):
			if not quote.allowed or not ship.install_reserved_fitting(action):
				return false
			_announce("service_fitting_installed", "%s установлен из резерва." % ShipSystems.MOUNT_MODULE_NAMES[action])
			return true
	if action == "combat_unload_missile":
		if not service_offer(action).allowed:
			return false
		var refund := combat.ordnance.unload_selected()
		credits += refund
		_announce("service_missile_unloaded", "Ракета сдана. Получено %d кр." % refund)
		return true
	if action in ["combat_maintenance", "combat_auto_repair"]:
		if not service_offer(action).allowed:
			return false
		var payment := _maintenance.buy(action, credits, orbit_time)
		credits -= payment
		if action == "combat_maintenance":
			_announce("service_combat_maintenance", "Привод обслужен. Списано %d кр." % payment)
		else:
			_announce("service_combat_auto_repair", "Автопочинка установлена. Списано %d кр." % payment)
		return true
	if action in ["buy_rig", "sell_rig"]:
		if not service_offer(action).allowed:
			return false
		if action == "buy_rig":
			_rig_fleet.units.append(UnattendedMining.new())
			credits -= RigFleet.PRICE
			_announce("remote_rig_bought", "Запасной бур принят на борт.")
		else:
			_rig_fleet.offload()
			remote_rig = _rig_fleet.current()
			credits += RigFleet.RESALE
			_announce("remote_rig_sold", "Запасной бур продан.")
		return true
	if action == "navigation_computer":
		return _toggle_navigation_computer()
	if action == "missile_telemetry":
		if not station_services_available():
			return false
		missile_telemetry_fitted = not missile_telemetry_fitted
		_announce("missile_telemetry", "Ракетная телеметрия установлена." if missile_telemetry_fitted else "Ракетная телеметрия снята.")
		return true
	if action in ["hyperspace_analyzer", "jump_repair"]:
		if not service_offer(action).allowed:
			return false
		if action == "hyperspace_analyzer":
			credits -= HyperspaceTrails.ANALYZER_COST
			_hyperspace.installed = true
			_announce("hyperspace_analyzer", "Анализатор гиперпространственных следов установлен.")
		else:
			_hyperspace.drive_fault = false
			_announce("jump_repaired", "Привод перезапущен и прошёл проверку. Прыжки доступны.")
		return true
	if action == "autopilot":
		return autopilot_equipment_action()
	if action in ["berth_pay", "berth_defer", "civic_donate"]:
		return _port_account_action(action)
	if not service_offer(action).allowed:
		return false
	if action == "surface_processor":
		credits -= SurfaceProcessor.PRICE
		_processor.installed = true
		_announce("service_surface_processor", "Медлаборатория приобретена. Установите её после посадки с запасом льда и зерна.")
		return true
	if action == "radar_mapper":
		credits -= CombatTargeting.MAPPER_PRICE
		_targeting.mapper_fitted = true
		_announce("service_radar_mapper", "Радар-картограф установлен.")
		return true
	var unit_price := repair_unit_price() if action == "repair" else refuel_unit_price()
	var paid := combat.buy(action, credits) if action.begins_with("combat_") else ship.buy(action, unit_price, credits)
	if paid <= 0:
		return false
	credits -= paid
	match action:
		"refuel":
			_announce("service_refuel", "Реактивный бак заправлен. Списано %d кр." % paid)
		"jump_refuel":
			_announce("service_jump_refuel", "Прыжковый запас пополнен. Списано %d кр." % paid)
		"tank":
			_announce("service_tank", "Ёмкость обоих топливных контуров увеличена до %d ед." % int(ship.capacity()))
		"eco":
			_announce("service_eco", "Экономичный привод установлен.")
		"repair":
			_announce("service_repair", "Корпус отремонтирован. Списано %d кр." % paid)
		"cargo":
			mining.cargo_capacity = ship.cargo_capacity()
			_announce("service_cargo", "Вместимость трюма увеличена до %d ед." % mining.cargo_capacity)
		"heat_shield":
			_announce("service_heat_shield", "Теплозащита установлена. Списано %d кр." % paid)
		"mining_laser":
			_announce("service_mining_laser", "Горный лазер установлен. Списано %d кр." % paid)
		"fragment_collector":
			_announce("service_fragment_collector", "Сборщик обломков установлен. Списано %d кр." % paid)
		"cargo_tractor":
			_announce("service_cargo_tractor", "Тяговый луч установлен. Списано %d кр." % paid)
		"passenger_cabin":
			_announce("service_passenger_cabin", "Расширенная каюта установлена. На борту четыре пассажирских места.")
		"cloud_analyzer":
			_announce("service_cloud_analyzer", "Спектрометр установлен. Показания появятся в досье при сближении с атмосферой.")
		"premium_cabin":
			_announce("service_premium_cabin", "Салон установлен. На пассажирской бирже открылись рейсы премиум-класса.")
		"survey_scanner":
			_announce("service_survey_scanner", "Орбитальный сканер установлен. Дальность замера планет и спутников увеличена.")
		"hydrogen_scoop":
			_announce("service_hydrogen_scoop", "Сборщик водорода установлен. Списано %d кр." % paid)
		"fuel_pump":
			_announce("service_fuel_pump", "Топливный насос установлен. Списано %d кр." % paid)
		"range_drive":
			_announce("service_range_drive", "Дальний привод «Вектор» установлен. Списано %d кр." % paid)
		"military_drive":
			_announce("service_military_drive", "Привод «Арсенал» установлен. Заправьте его отдельно и выберите активным.")
		"military_refuel":
			_announce("service_military_refuel", "Запас военного топлива пополнен. Списано %d кр." % paid)
		"military_waste":
			_announce("service_military_waste", "Герметичные отходы переданы порту на утилизацию. Списано %d кр." % paid)
		"combat_shield":
			_announce("service_combat_shield", "Генератор щита установлен. Списано %d кр." % paid)
		"combat_ecm":
			_announce("service_combat_ecm", "Блок радиопомех установлен. Списано %d кр." % paid)
		"combat_ecm_advanced":
			_announce("service_combat_ecm_advanced", "Усилитель РЭБ установлен. Списано %d кр." % paid)
		"combat_launcher":
			_announce("service_combat_launcher", "Пусковая рама установлена. Мест: %d. Списано %d кр." % [combat.ordnance.slots.size(), paid])
		"combat_missile_dart", "combat_missile_lance":
			_announce("service_" + action, "Ракета размещена на пусковой раме. Списано %d кр." % paid)
		"combat_decoy":
			_announce("service_combat_decoy", "Ложная цель загружена. Списано %d кр." % paid)
		"combat_energy_pulse":
			_announce("service_combat_energy_pulse", "Ячейка импульса установлена. Списано %d кр." % paid)
		"combat_focus":
			_announce("service_combat_focus", "Лазер «Нить» установлен. Списано %d кр." % paid)
		"combat_repair":
			_announce("service_combat_repair", "Выведенный из строя модуль восстановлен. Списано %d кр." % paid)
	return true


func _port_account_action(action: String) -> bool:
	if not station_services_available():
		return false
	match action:
		"berth_pay":
			var payment := _port_account.pay(docked, orbit_time, credits)
			if payment <= 0:
				return false
			credits -= payment
			_announce("berth_payment", "В счёт порта «%s» внесено %d кр." % [target_name(docked), payment])
			return true
		"berth_defer":
			if not _port_account.defer(docked, orbit_time, credits):
				return false
			_announce("berth_permit", "Порт разрешил выход в долг. Счёт остаётся к оплате в этом порту.")
			return true
		"civic_donate":
			if not _civic.donate(docked, orbit_time, credits, deliveries + _race.reputation()):
				return false
			credits -= CivicReputation.COST
			_announce("civic_donation", "Фонд помощи экипажам получил %d кр. Гражданская репутация: %d." % [CivicReputation.COST, _civic.reputation(deliveries + _race.reputation())])
			return true
	return false


func fuel_equipment_status() -> Dictionary:
	var scoop := ship.service_offer("hydrogen_scoop", refuel_unit_price(), credits)
	return {
		"scoop": ship.hydrogen_scoop, "pump": ship.fuel_pump, "mode": ship.pump_mode,
		"scoop_compatible": bool(scoop.compatible), "scoop_stored": bool(scoop.stored),
		"can_sell_scoop": ship.hydrogen_scoop or bool(scoop.stored),
		"station": station_services_available(),
		"can_set_mode": ship.fuel_pump and not _departure_requested and not scooping and jump_seconds_left <= 0.0,
		"scoop_resale": ShipSystems.SCOOP_RESALE, "pump_resale": ShipSystems.FUEL_PUMP_RESALE,
		"canisters": mining.cargo_amount(Economy.HYDROGEN),
	}


func remove_fuel_module(module: String) -> bool:
	if not station_services_available():
		return false
	var status := fuel_equipment_status()
	var expected := ShipSystems.SCOOP_RESALE if module == "hydrogen_scoop" and status.can_sell_scoop else ShipSystems.FUEL_PUMP_RESALE if module == "fuel_pump" and ship.fuel_pump else 0
	if expected <= 0 or credits > 1000000000 - expected:
		return false
	var refund := ship.remove_fuel_module(module)
	if refund <= 0:
		return false
	credits += refund
	var name := "Сборщик водорода" if module == "hydrogen_scoop" else "Топливный насос"
	_announce("fuel_module_removed", "%s снят. Получено %d кр." % [name, refund])
	return true


func set_fuel_pump_mode(mode: String) -> bool:
	if not fuel_equipment_status().can_set_mode or ship.pump_mode == mode or not ship.set_pump_mode(mode):
		return false
	var label := "Реактивный бак" if mode == ShipSystems.PUMP_REACTION else "Прыжковый запас"
	_announce("fuel_pump_mode", "Автоперелив выключен." if mode == ShipSystems.PUMP_OFF else "Автоперелив · %s." % label)
	return true


func _advance_fuel_pump(previous_epoch: float) -> void:
	if not ship.fuel_pump or ship.pump_mode == ShipSystems.PUMP_OFF or scooping or mining.phase != MiningRig.STOWED:
		return
	# The simulated clock is the timer, so loading cannot repeat a passed second.
	if floori(previous_epoch + 0.000001) >= floori(orbit_time + 0.000001):
		return
	var reaction := ship.pump_mode == ShipSystems.PUMP_REACTION
	var capacity := ship.capacity() if reaction else ship.jump_capacity()
	var fuel := ship.fuel if reaction else ship.jump_fuel
	var threshold := capacity * FUEL_PUMP_THRESHOLD
	if not reaction and jump_target >= 0 and ship.drive_kind != ShipSystems.DRIVE_MILITARY:
		threshold = maxf(threshold, jump_tariff(system_id, jump_target))
	var units := ShipSystems.HYDROGEN_UNITS_PER_CANISTER
	if fuel >= threshold or capacity - fuel < units:
		return
	if _transfer_hydrogen(ship.pump_mode, 1, units) > 0.0:
		var tank := "реактивный бак" if reaction else "прыжковый запас"
		_announce("fuel_pump_transfer", "Насос перелил одну канистру в %s." % tank)


func fuel_transfer_offer(destination: String) -> Dictionary:
	if destination not in ["reaction", "jump"]:
		return {"ok": false, "reason": "Выберите контур", "canisters": 0, "added": 0.0}
	if _departure_requested:
		return {"ok": false, "reason": "Дождитесь выхода из дока", "canisters": 0, "added": 0.0}
	if jump_seconds_left > 0.0 or scooping or mining.phase != MiningRig.STOWED:
		var reason := "Остановите сбор" if scooping else "Дождитесь завершения зарядки или верните добывающий модуль"
		return {"ok": false, "reason": reason, "canisters": 0, "added": 0.0}
	var missing := ship.capacity() - ship.fuel if destination == "reaction" else ship.jump_capacity() - ship.jump_fuel
	var available := mining.cargo_amount(Economy.HYDROGEN)
	var units := ShipSystems.HYDROGEN_UNITS_PER_CANISTER
	var canisters := mini(available, ceili(missing / units))
	var reason := ""
	if missing <= 0.0:
		reason = "Запас полон"
	elif available <= 0:
		reason = "В трюме нет водорода"
	return {"ok": canisters > 0, "reason": reason, "canisters": canisters, "added": minf(missing, canisters * units)}


func fuel_transfer(destination: String) -> bool:
	var offer := fuel_transfer_offer(destination)
	if not offer.ok:
		return false
	var amount := _transfer_hydrogen(destination, int(offer.canisters), float(offer.added))
	if amount <= 0.0:
		return false
	var circuit := "Реактивный бак" if destination == "reaction" else "Прыжковый запас"
	_announce("fuel_transfer", "%s пополнен на %.1f ед. из трюма." % [circuit, amount])
	return true


func _transfer_hydrogen(destination: String, canisters: int, units: float) -> float:
	if not mining.remove_cargo(Economy.HYDROGEN, canisters):
		return 0.0
	var added := ship.add_fuel(units) if destination == ShipSystems.PUMP_REACTION else ship.add_jump_fuel(units)
	if added <= 0.0:
		mining.insert_cargo(Economy.HYDROGEN, canisters)
	return added


func fuel_cargo_options() -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if docked >= 0 or landed or scooping or jump_seconds_left > 0.0 or mining.phase != MiningRig.STOWED:
		return options
	for good: String in Economy.ALL_GOODS:
		var quantity := mining.cargo_amount(good)
		if quantity > 0:
			options.append({"good": good, "name": Economy.good_name(good), "quantity": quantity})
	return options


func jettison_status(good: String) -> Dictionary:
	var reason := _cargo_flight_reason()
	var direction := Vector3.ZERO
	if reason.is_empty():
		if mining.cargo_amount(good) <= 0:
			reason = "В трюме нет выбранного товара."
		elif not _cargo_pods.can_eject():
			reason = "Слишком много выброшенных контейнеров. Подберите один из них."
		else:
			direction = _cargo_release_direction()
			if direction.is_zero_approx():
				reason = "Слишком близко к препятствиям для выброса."
	return {"ok": reason.is_empty(), "reason": reason, "direction": direction}


func jettison_cargo(good: String) -> bool:
	var offer := jettison_status(good)
	if not offer.ok:
		_announce("cargo_jettison_denied", offer.reason)
		return false
	var direction: Vector3 = offer.direction
	var origin := position + direction * CargoPods.EJECT_CLEARANCE
	var drift := velocity + direction * CargoPods.EJECT_SPEED
	if not _cargo_pods.eject(mining, system_id, good, origin, drift, orbit_time, MAX_SAVED_SPEED + CargoPods.EJECT_SPEED):
		_announce("cargo_jettison_denied", "Не удалось выпустить контейнер.")
		return false
	reset_time_scale()
	var notice := ""
	for port: int in local_ports():
		var hazardous := good in ["radioactives", "nerve_gas", "rubbish"]
		if position.distance_to(target_position(port)) <= (900.0 if hazardous else 150.0):
			if _law.record(law_authority(), "dumping", orbit_time, hazardous):
				notice = " Нарушение в зоне порта. Штраф 50 кр."
			break
	_announce("cargo_jettisoned", "Контейнер выпущен · %s." % Economy.good_name(good) + notice)
	return true


func local_cargo_pods() -> Array[Dictionary]:
	var pods := _cargo_pods.local(system_id, orbit_time)
	pods.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_distance := position.distance_squared_to(left.position)
		var right_distance := position.distance_squared_to(right.position)
		return int(left.id) < int(right.id) if left_distance == right_distance else left_distance < right_distance)
	return pods


func cargo_pod_status(id := -1) -> Dictionary:
	var pods := local_cargo_pods()
	var preferred := _cargo_pods.tracked if id == -1 else id
	var index := _cargo_pod_index(pods, preferred)
	if index == -1 and id == -1 and not pods.is_empty():
		index = 0
	var pod: Dictionary = {} if index < 0 else pods[index]
	var active := index >= 0
	var contact: Vector3 = pod.get("position", Vector3.ZERO)
	var drift: Vector3 = pod.get("velocity", Vector3.ZERO)
	var distance := position.distance_to(contact) if active else -1.0
	var relative_speed := velocity.distance_to(drift) if active else -1.0
	var flight_reason := _cargo_flight_reason()
	var targetable := active and flight_reason.is_empty()
	var reason := flight_reason
	var method := ""
	if reason.is_empty():
		if not active:
			reason = "В этой системе нет доступного контейнера."
		else:
			var pickup := _cargo_pickup_status(contact, distance, relative_speed)
			reason = pickup.reason
			method = pickup.method
	return {"active": active, "id": int(pod.get("id", -1)), "count": pods.size(), "position": contact, "velocity": drift,
		"good": str(pod.get("good", "")), "name": Economy.good_name(str(pod.good)) if active else "",
		"distance": distance, "relative_speed": relative_speed, "remaining": float(pod.get("remaining", 0.0)),
		"tracking": active and _cargo_pods.tracked == int(pod.id), "targetable": targetable,
		"collectible": reason.is_empty(), "reason": reason, "method": method}


func _cargo_pickup_status(contact: Vector3, distance: float, relative_speed: float) -> Dictionary:
	var reason := ""
	if not ship.fragment_collector and not ship.cargo_tractor:
		reason = "Установите сборщик обломков или тяговый луч в порту."
	elif mining.free_capacity() == 0:
		reason = "Трюм заполнен."
	elif ship.fragment_collector and distance <= FRAGMENT_COLLECT_RANGE and relative_speed <= FRAGMENT_COLLECT_SPEED:
		return {"method": "contact", "reason": ""}
	elif ship.cargo_tractor:
		if distance > CARGO_TRACTOR_RANGE:
			reason = "Подойдите к грузу на %d м." % int(CARGO_TRACTOR_RANGE)
		elif relative_speed > CARGO_TRACTOR_MAX_SPEED:
			reason = "Снизьте относительную скорость до %d м/с." % int(CARGO_TRACTOR_MAX_SPEED)
		elif (contact - position).dot(forward()) <= maxf(0.001, distance * cos(CARGO_TRACTOR_CONE)):
			reason = "Наведите нос корабля на груз."
		elif ship.fuel < CARGO_TRACTOR_FUEL:
			reason = "Для луча нужно %.1f ед. реактивного топлива." % CARGO_TRACTOR_FUEL
		else:
			return {"method": "tractor", "reason": ""}
	elif distance > FRAGMENT_COLLECT_RANGE:
		reason = "Подойдите к грузу на %d м." % int(FRAGMENT_COLLECT_RANGE)
	else:
		reason = "Снизьте относительную скорость до %d м/с." % int(FRAGMENT_COLLECT_SPEED)
	return {"method": "", "reason": reason}


func _activate_cargo_tractor(contact: Vector3) -> void:
	ship.fuel -= CARGO_TRACTOR_FUEL
	_tractor_beam = {"start": position, "end": contact, "until": orbit_time + CARGO_TRACTOR_BEAM_SECONDS}


func target_cargo_pod(id := -1) -> bool:
	var status := cargo_pod_status(id)
	if not status.targetable:
		_announce("cargo_pod_target_denied", _cargo_flight_reason() if status.active else "Контейнер недоступен.")
		return false
	if id == -1 and status.tracking and int(status.count) > 1:
		var pods := local_cargo_pods()
		var index := _cargo_pod_index(pods, int(status.id))
		status = cargo_pod_status(int(pods[(index + 1) % pods.size()].id))
	_cargo_pods.tracked = int(status.id)
	_tracked_hyperspace_id = ""
	_announce("cargo_pod_targeted", "Контейнер отмечен · %s." % str(status.name))
	return true


func collect_cargo_pod(id := -1) -> bool:
	var status := cargo_pod_status(id)
	if not status.collectible:
		_announce("cargo_pod_collect_denied", status.reason)
		return false
	if not combat_line_clear(position, status.position):
		_announce("cargo_pod_collect_denied", "Между кораблём и контейнером препятствие.")
		return false
	if not _cargo_pods.collect(mining, int(status.id)):
		_announce("cargo_pod_collect_denied", "Не удалось принять контейнер в трюм.")
		return false
	reset_time_scale()
	if status.method == "tractor":
		_activate_cargo_tractor(status.position)
		_announce("cargo_pod_collected", "Луч втянул контейнер в трюм · %s." % str(status.name))
	else:
		_announce("cargo_pod_collected", "Контейнер принят · %s." % str(status.name))
	return true


func _cargo_flight_reason() -> String:
	if docked >= 0 or landed or jump_seconds_left > 0.0 or mining.phase != MiningRig.STOWED:
		return "Контейнеры доступны в свободном полёте."
	if scooping:
		return "Сначала остановите сбор водорода."
	return ""


func _cargo_release_direction() -> Vector3:
	var axes := attitude()
	for direction: Vector3 in [axes.x, -axes.x, axes.y, -axes.y, axes.z, -axes.z]:
		if combat_line_clear(position, position + direction * CargoPods.EJECT_CLEARANCE):
			return direction
	return Vector3.ZERO


static func _cargo_pod_index(pods: Array[Dictionary], id: int) -> int:
	for index in range(pods.size()):
		if int(pods[index].id) == id:
			return index
	return -1


func is_scoop_site(site: int) -> bool:
	return Catalog.system_of_site(site) == system_id and (Catalog.is_star(site) or Catalog.is_gas_giant(site))


func scoop_active_at(site: int) -> bool:
	return scooping and _scoop_body == site


func _scoop_site() -> int:
	if scooping:
		return _scoop_body
	if is_scoop_site(target):
		return target
	for giant: int in Catalog.gas_giants_for(system_id):
		var near_radius := float(Catalog.site(giant).radius) + GAS_SCOOP_MAX_ALTITUDE + 120.0
		if position.distance_squared_to(target_position(giant)) <= near_radius * near_radius:
			return giant
	return _nearest_star()


func scoop_status() -> Dictionary:
	var body := _scoop_site()
	var gas := Catalog.is_gas_giant(body)
	var radius := float(Catalog.site(body).radius)
	var distance := position.distance_to(target_position(body))
	var inner := radius + GAS_SCOOP_MIN_ALTITUDE if gas else Catalog.SCOOP_INNER
	var outer := radius + GAS_SCOOP_MAX_ALTITUDE if gas else Catalog.SCOOP_OUTER
	var max_speed := GAS_SCOOP_SPEED if gas else Catalog.SCOOP_SPEED
	var near := distance <= outer + (120.0 if gas else 180.0)
	var flow := Atmosphere.air_drift(body, position - target_position(body), target_velocity(body)) if gas else target_velocity(body)
	var speed := velocity.distance_to(flow)
	# Subtracting a moving body's drift in a float32 Vector3 can put an exact
	# cruise command a few millionths of a metre per second across a boundary.
	if absf(speed - Catalog.SCOOP_MIN_SPEED) < 0.00001:
		speed = Catalog.SCOOP_MIN_SPEED
	elif absf(speed - max_speed) < 0.00001:
		speed = max_speed
	var free := mining.free_capacity()
	var compatible := ShipSystems.mounts_module_for(ship.hull_id, "hydrogen_scoop")
	var reason := ""
	if docked >= 0 or landed:
		reason = "Сбор доступен в полёте у звезды или газового гиганта"
	elif jump_seconds_left > 0.0:
		reason = "Идёт зарядка прыжкового привода"
	elif not compatible:
		reason = "На этом корпусе нет топливозаборного узла для сборщика водорода"
	elif not ship.hydrogen_scoop:
		reason = "Установите сборщик водорода в порту"
	elif distance < inner:
		reason = "Поднимитесь в верхний слой атмосферы" if gas else "Отойдите от звезды до зоны сбора"
	elif distance > outer:
		reason = "Войдите в верхний слой атмосферы" if gas else "Подойдите к отмеченной зоне сбора"
	elif maxf(star_heat, entry_heat) >= HEAT_SCOOP_LIMIT:
		reason = "Корпус перегрет. Выйдите из зоны сбора и охладите корабль"
	elif speed < Catalog.SCOOP_MIN_SPEED or speed > max_speed:
		var reference := "облаков" if gas else "звезды"
		var change := "Ускорьтесь" if speed < Catalog.SCOOP_MIN_SPEED else "Замедлитесь"
		var shown := floorf(speed * 10.0) if speed < Catalog.SCOOP_MIN_SPEED else ceilf(speed * 10.0)
		reason = ("%s · %.1f м/с\nНужно %d–%d м/с относительно %s" % [
			change, shown / 10.0, Catalog.SCOOP_MIN_SPEED, max_speed, reference,
		]).replace(".", ",")
	elif free <= 0:
		reason = "Трюм заполнен. Для сбора нужна свободная ячейка"
	return {
		"ok": reason.is_empty(), "reason": "Можно собирать водород" if reason.is_empty() else reason,
		"near": near, "installed": ship.hydrogen_scoop, "compatible": compatible, "body": body, "kind": "gas" if gas else "star", "distance": distance, "altitude": distance - radius,
		"inner": inner, "outer": outer, "min_speed": Catalog.SCOOP_MIN_SPEED, "max_speed": max_speed, "relative_speed": speed,
		"progress": _scoop_progress, "scooping": scooping, "free": free,
		"cargo_units": mining.cargo_amount(Economy.HYDROGEN),
	}


func thermal_status() -> Dictionary:
	var star := _nearest_star()
	var distance := position.distance_to(target_position(star))
	var in_flight := docked < 0 and not landed
	var level := "normal"
	if star_heat >= HEAT_DAMAGE_LIMIT:
		level = "critical"
	elif star_heat >= 65.0:
		level = "hot"
	elif star_heat >= 35.0:
		level = "warm"
	return {
		"heat": star_heat, "body": star, "distance": distance, "level": level,
		"visible": in_flight and (distance <= Catalog.SCOOP_OUTER or star_heat >= 1.0),
		"danger": in_flight and distance < Catalog.SCOOP_INNER,
		"blocked": star_heat >= HEAT_SCOOP_LIMIT,
		"cooling": star_heat - _heat_target() > 0.1,
	}


func atmosphere_status() -> Dictionary:
	var air := Atmosphere.sample(self, position, velocity)
	var in_flight := docked < 0 and not landed and jump_seconds_left <= 0.0
	var equilibrium := _entry_heat_target(air) if in_flight else 0.0
	var altitude: float = air.altitude
	if air.near and Catalog.is_mine_site(air.site):
		var from_center := position - target_position(air.site)
		if not from_center.is_zero_approx():
			altitude = from_center.length() - Terrain.radius_at(air.site, Terrain.spin_basis(air.site, orbit_time).transposed() * from_center.normalized())
	air.merge({
		"name": target_name(air.site), "heat": entry_heat,
		"visible": in_flight and (air.near or entry_heat >= 1.0),
		"heating": equilibrium > entry_heat + 0.1,
		"cooling": equilibrium < entry_heat - 0.1,
		"shielded": ship.heat_shield,
		"heat_reduction": ShipSystems.HEAT_SHIELD_REDUCTION if ship.heat_shield else 0,
		"level": _entry_heat_level(), "safe_speed": Atmosphere.safe_entry_speed(int(air.site), ship.entry_heat_factor()),
	})
	if air.near or air.inside:
		air.thermal_guidance = Atmosphere.entry_guidance(int(air.site), float(air.relative_speed), float(air.altitude),
			float(air.vertical_speed), entry_heat, ship.entry_heat_factor())
	air.altitude = altitude
	return air


func _entry_heat_level() -> String:
	if entry_heat >= HEAT_DAMAGE_LIMIT:
		return "critical"
	if entry_heat >= 65.0:
		return "hot"
	if entry_heat >= 35.0:
		return "warm"
	return "normal"


func _atmosphere_step(delta: float) -> void:
	var air := Atmosphere.sample(self, position + velocity * delta * 0.5, velocity)
	var current: int = air.site if air.inside else -1
	if _entry_site != current:
		_entry_site = current
		if current >= 0:
			_announce("atmosphere_enter", "Вход в атмосферу планеты «%s»." % target_name(current))
		else:
			_announce("atmosphere_exit", "Корабль вышел из атмосферы.")
	if air.inside:
		velocity = Atmosphere.drag(velocity, air.drift, air.density, delta)
	_update_entry_heat(delta, _entry_heat_target(air), true)


func _entry_heat_target(air: Dictionary) -> float:
	var load_heat := Atmosphere.heat_target(air.relative_speed, air.density, int(air.site))
	if air.inside and scoop_active_at(air.site):
		load_heat += _intake_heat(air.relative_speed, GAS_SCOOP_SPEED)
	return load_heat * ship.entry_heat_factor()


func _update_entry_heat(delta: float, equilibrium := 0.0, airborne := false) -> void:
	if not airborne:
		_entry_site = -1
	if entry_heat == 0.0 and equilibrium == 0.0:
		return
	var previous := entry_heat
	var response := 0.90 if equilibrium > entry_heat else 0.30
	entry_heat = clampf(lerpf(entry_heat, equilibrium, 1.0 - exp(-response * delta)), 0.0, 100.0)
	if entry_heat < 0.05:
		entry_heat = 0.0
	if airborne and entry_heat >= HEAT_DAMAGE_LIMIT:
		var severity := inverse_lerp(HEAT_DAMAGE_LIMIT, 100.0, entry_heat)
		_damage_player(lerpf(0.7, 8.0, severity) * delta)
		if not _escape.active and previous < HEAT_DAMAGE_LIMIT:
			_announce("atmosphere_damage", "Критический нагрев при входе. Корпус повреждается.")


func _nearest_star() -> int:
	var nearest := Catalog.star_for(system_id)
	var distance := INF
	for id: int in Catalog.stars_for(system_id):
		var separation := position.distance_squared_to(target_position(id))
		if separation < distance:
			distance = separation
			nearest = id
	return nearest


static func _intake_heat(speed: float, limit: float) -> float:
	# Pump load plus the energy dissipated when slowing the incoming gas.
	var fraction := clampf(speed / limit, 0.0, 1.0)
	return 12.0 + 34.0 * fraction * fraction


func _heat_target() -> float:
	# Each illuminated star heats the ship. The collector adds heat only while running.
	var total := 0.0
	for id: int in Catalog.stars_for(system_id):
		var distance := position.distance_to(target_position(id))
		var proximity := maxf(0.0, Catalog.SCOOP_OUTER - distance) / (Catalog.SCOOP_OUTER - Catalog.SCOOP_INNER)
		var output: float = Catalog.site(id).get("stellar_heat", Catalog.stellar_heat(system_id))
		total += 82.0 * output * proximity * proximity
		if scoop_active_at(id):
			total += _intake_heat(speed_relative_to(id), Catalog.SCOOP_SPEED)
	return total


func _update_star_heat(delta: float) -> void:
	var exposed := docked < 0 and not landed and jump_seconds_left <= 0.0
	var equilibrium := _heat_target() if exposed else 0.0
	if star_heat == 0.0 and equilibrium == 0.0:
		return
	var previous := star_heat
	var response := 0.17 if equilibrium > star_heat else 0.28
	star_heat = clampf(lerpf(star_heat, equilibrium, 1.0 - exp(-response * delta)), 0.0, 100.0)
	if star_heat < 0.05:
		star_heat = 0.0
	if exposed and star_heat >= HEAT_DAMAGE_LIMIT:
		var severity := inverse_lerp(HEAT_DAMAGE_LIMIT, 100.0, star_heat)
		_damage_player(lerpf(0.7, 6.0, severity) * delta)
		if not _escape.active and previous < HEAT_DAMAGE_LIMIT:
			_announce("thermal_damage", "Критический перегрев. Отойдите от звезды, корпус повреждается.")


func scoop_action() -> bool:
	if scooping:
		_stop_scoop("scoop_stop", "Сбор водорода остановлен.")
		return true
	var status := scoop_status()
	if not status.ok:
		_announce("scoop_denied", status.reason)
		return false
	reset_time_scale()
	_clear_rendezvous()
	_scoop_body = status.body
	_scoop_progress = 0.0
	scooping = true
	_announce("scoop_start", "Идёт сбор водорода в трюм.")
	return true


func _stop_scoop(event: String, message: String) -> void:
	_reset_scoop()
	_announce(event, message)


func _reset_scoop() -> void:
	scooping = false
	_scoop_body = -1
	_scoop_progress = 0.0


func _collect_fuel(delta: float) -> void:
	if not scooping:
		return
	var status := scoop_status()
	if not status.ok:
		_stop_scoop("scoop_stop", status.reason)
		return
	var heat_fraction := clampf(inverse_lerp(HEAT_SCOOP_SLOW, HEAT_SCOOP_LIMIT, maxf(star_heat, entry_heat)), 0.0, 1.0)
	var rate := GAS_SCOOP_RATE if status.kind == "gas" else SCOOP_RATE
	_scoop_progress += rate * lerpf(1.0, 0.45, heat_fraction) * delta / ShipSystems.HYDROGEN_UNITS_PER_CANISTER
	if _scoop_progress < 1.0:
		return
	if not mining.insert_cargo(Economy.HYDROGEN, 1):
		_stop_scoop("scoop_stop", "Не удалось поместить водород в трюм.")
		return
	_scoop_progress -= 1.0
	if mining.free_capacity() <= 0:
		_stop_scoop("scoop_full", "Трюм заполнен. Перелейте водород через меню «Топливо».")
	else:
		_announce("scoop_canister", "В трюме %d канистр водорода." % mining.cargo_amount(Economy.HYDROGEN))


func legacy_galaxy() -> bool:
	return cartography.legacy_layout


func jump_tariff(origin: int, destination: int) -> int:
	if _jump_transit_duration > 0.0 and origin == system_id and destination == jump_target:
		return _jump_paid_fare
	var local := origin == system_id
	var reserve := ship.active_jump_fuel() if local else ship.active_jump_capacity()
	var future_waste := 0 if not local and ship.drive_kind == ShipSystems.DRIVE_MILITARY else -1
	return ship.jump_tariff(Catalog.jump_cost(origin, destination, legacy_galaxy()), mining.ore_hold, reserve, future_waste,
		Catalog.jump_distance(origin, destination, legacy_galaxy()) if ship.dos_model >= 0 else -1.0)


func jump_travel_seconds(origin: int, destination: int) -> float:
	if _jump_transit_duration > 0.0 and origin == system_id and destination == jump_target:
		return _jump_transit_duration
	return ship.jump_duration(Catalog.jump_distance(origin, destination, legacy_galaxy()), mining.ore_hold)


func jump_drive_status() -> Dictionary:
	return {
		"id": ship.drive_kind, "name": ship.drive_name(), "have_range": ship.range_drive,
		"have_military": ship.military_drive, "military_fuel": ship.military_fuel,
		"military_capacity": ship.military_capacity(),
		"military_waste": ship.military_waste, "waste_capacity": ship.waste_capacity(),
		"can_select": station_services_available() and (ship.range_drive or ship.military_drive),
		"load": mining.ore_hold, "capacity": ship.cargo_capacity(),
		"jump_capacity": ship.active_jump_capacity(), "reserve": ship.active_jump_fuel(),
		"mass_t": ship.flight_mass(mining.ore_hold), "dry_mass_t": ship.dry_mass(),
		"range_ly": _generated_jump_range(ship.active_jump_fuel()),
		"max_range_ly": _generated_jump_range(ship.active_jump_capacity(), 0 if ship.drive_kind == ShipSystems.DRIVE_MILITARY else -1),
		"analyzer": _hyperspace.installed, "fault": _hyperspace.drive_fault,
	}


func local_hyperspace_trails() -> Array[Dictionary]:
	if _jump_transit_duration > 0.0:
		return []
	var trails := _hyperspace.local(system_id, orbit_time)
	for echo: Dictionary in freight.hyperspace_windows(system_id, orbit_time):
		if not station_operational(int(echo.port)):
			continue
		echo.position = Traffic.hyperspace_echo_position(self, int(echo.port), int(echo.slot))
		echo.mass = ShipSystems.FREIGHTER_DRY_MASS + float(echo.cargo) * ShipSystems.CARGO_UNIT_MASS
		trails.append(echo)
	trails.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return position.distance_squared_to(left.position) < position.distance_squared_to(right.position))
	return trails


func hyperspace_trail_status(id := "") -> Dictionary:
	var trails := local_hyperspace_trails()
	var preferred := _tracked_hyperspace_id if id.is_empty() else id
	var selected: Dictionary = {}
	for echo: Dictionary in trails:
		if echo.id == preferred:
			selected = echo
			break
	if selected.is_empty() and id.is_empty() and not trails.is_empty():
		selected = trails.front()
	var active := not selected.is_empty()
	var at: Vector3 = selected.get("position", Vector3.ZERO)
	var distance := position.distance_to(at) if active else -1.0
	var reason := ""
	if not active:
		reason = "В этой системе нет активного следа."
	elif not _hyperspace.installed:
		reason = "Установите анализатор следов в порту."
	elif distance > HyperspaceTrails.ANALYZER_RANGE:
		reason = "Подойдите к следу на %d м." % int(HyperspaceTrails.ANALYZER_RANGE)
	var readable := reason.is_empty()
	var targetable := active and docked < 0 and not landed and not autopilot and jump_seconds_left <= 0.0
	return {"active": active, "count": trails.size(), "id": str(selected.get("id", "")),
		"position": at, "distance": distance, "installed": _hyperspace.installed, "reason": reason,
		"tracking": active and selected.id == _tracked_hyperspace_id, "targetable": targetable,
		"readable": readable, "kind": str(selected.kind) if readable else "",
		"name": str(selected.name) if readable else "Гиперпространственный след",
		"origin": int(selected.origin) if readable else -1, "destination": int(selected.destination) if readable else -1,
		"mass": float(selected.mass) if readable else -1.0, "eta": float(selected.eta) if readable else -1.0,
		"remaining": float(selected.get("remaining", 0.0))}


func target_hyperspace_trail(id := "") -> bool:
	var status := hyperspace_trail_status(id)
	if not status.targetable:
		return false
	if id.is_empty() and status.tracking and int(status.count) > 1:
		var candidates := local_hyperspace_trails()
		for index in range(candidates.size()):
			if candidates[index].id == status.id:
				status = hyperspace_trail_status(str(candidates[(index + 1) % candidates.size()].id))
				break
	_tracked_hyperspace_id = str(status.id)
	_cargo_pods.tracked = -1
	_announce("hyperspace_trail_targeted", "Гиперпространственный след отмечен.")
	return true


func analyze_hyperspace_trail(id := "") -> bool:
	var status := hyperspace_trail_status(id)
	if not status.readable:
		_announce("hyperspace_analysis_denied", status.reason)
		return false
	var origin := str(Catalog.system(int(status.origin)).name)
	var destination := str(Catalog.system(int(status.destination)).name)
	_announce("hyperspace_analyzed", "След %s → %s · %.1f т." % [origin, destination, status.mass])
	return true


func _generated_jump_range(reserve: float, waste := -1) -> float:
	var budget := minf(reserve, ship.waste_budget(waste))
	if ship.dos_model >= 0:
		return DosFit.range_ly(ship.dos_model, ship.dos_drive, budget)
	var base := ship.base_jump_budget(budget, mining.ore_hold, reserve, waste)
	return maxf(0.0, (base - Catalog.GENERATED_JUMP_ENTRY) / Catalog.GENERATED_JUMP_PER_LIGHT_YEAR)


func select_jump_drive(id: String) -> bool:
	if not station_services_available() or ship.drive_kind == id or not ship.select_drive(id):
		return false
	var route_adjusted := false
	if not _jump_route.is_empty():
		var path: Array[int] = [system_id]
		path.append_array(_jump_route)
		var known := _known_systems(expedition, cartography)
		if not GalacticRoute.valid_path(path, known, ship.active_jump_capacity(), jump_tariff):
			var replacement := route_preview(_jump_route.back())
			_jump_route.clear()
			if replacement.available:
				_jump_route.assign(replacement.path.slice(1))
			jump_target = -1 if _jump_route.is_empty() else _jump_route.front()
			route_adjusted = true
	var note := " Маршрут обновлён." if route_adjusted and jump_target >= 0 else ""
	if route_adjusted and jump_target < 0:
		note = " Выберите новый межзвёздный курс."
	_announce("jump_drive_selected", "Активный привод · %s.%s" % [ship.drive_name(), note])
	return true


func jump_uses_bridge() -> bool:
	if _jump_transit_duration > 0.0:
		return _jump_paid_pricing == BRIDGE_PRICING
	return not _jump_emergency and Catalog.is_deep_link(system_id, jump_target, legacy_galaxy())


func jump_progress_status() -> Dictionary:
	var active := jump_seconds_left > 0.0
	var transit := _jump_transit_duration > 0.0
	var duration := _jump_transit_duration if transit else jump_travel_seconds(system_id, jump_target)
	var time_left := jump_seconds_left if transit else maxf(0.0, jump_seconds_left - JUMP_TRANSIT_WALL)
	var phase_length := JUMP_TRANSIT_WALL if transit else _jump_charge_total - JUMP_TRANSIT_WALL
	var fare := _jump_paid_fare if transit else jump_tariff(system_id, jump_target)
	var destination := jump_target
	var requested := _jump_requested
	if active and _jump_emergency:
		var diverted := emergency_jump_status()
		destination = int(diverted.destination)
		requested = jump_target
		fare = int(diverted.cost)
		duration = float(diverted.duration)
	return {
		"phase": ("transit" if transit else "charge") if active else "idle", "active": active, "is_transit": transit,
		"remaining": time_left, "duration": duration, "fare": fare, "destination": destination,
		"emergency": requested >= 0, "requested": requested,
		"progress": clampf(1.0 - time_left / phase_length, 0.0, 1.0) if active else 0.0,
		"arrival_epoch": orbit_time + duration + (0.0 if transit else time_left),
	}


func plan_jump(destination: int) -> bool:
	if _escape.active or jump_seconds_left > 0.0 or not system_known(destination) or jump_tariff(system_id, destination) == 0:
		return false
	_jump_route.clear()
	jump_target = destination
	_announce("jump_planned", "Межзвёздный курс. «%s»." % Catalog.system(destination).name)
	return true


func route_preview(goal: int) -> Dictionary:
	var known := _known_systems(expedition, cartography)
	if Catalog.is_astronomical_system(system_id) and Catalog.is_astronomical_system(goal):
		known = known.filter(Catalog.is_astronomical_system)
	var capacity := ship.active_jump_capacity()
	var reserve := ship.active_jump_fuel()
	var reachable_first_leg := _plot_route(goal, known, capacity, reserve, -1)
	if reachable_first_leg.available or (reserve >= capacity and ship.waste_budget() >= capacity):
		return reachable_first_leg
	return _plot_route(goal, known, capacity, capacity, 0 if ship.drive_kind == ShipSystems.DRIVE_MILITARY else -1)


func _plot_route(goal: int, known: Array[int], capacity: float, first_reserve: float, first_waste: int) -> Dictionary:
	var payload: int = mining.ore_hold
	var later_waste := 0 if ship.drive_kind == ShipSystems.DRIVE_MILITARY else -1
	var include_extension: bool = not known.is_empty() and known.back() >= Catalog.SYSTEM_COUNT
	var tariff := func(origin: int, destination: int) -> int:
		var reserve := first_reserve if origin == system_id else capacity
		return ship.jump_tariff(Catalog.jump_cost(origin, destination, legacy_galaxy()), payload, reserve, first_waste if origin == system_id else later_waste,
			Catalog.jump_distance(origin, destination, legacy_galaxy()) if ship.dos_model >= 0 else -1.0)
	var nearby := func(origin: int, budget: float) -> Array[int]:
		var reserve := first_reserve if origin == system_id else capacity
		if ship.dos_model >= 0:
			# Class 4 Military Drive can exceed the local spatial scan radius.
			# Intersect with known systems without materialising a huge sphere.
			return known
		return Catalog.jump_candidates(origin, ship.base_jump_budget(budget, payload, reserve, first_waste if origin == system_id else later_waste), include_extension, legacy_galaxy())
	return GalacticRoute.plan(system_id, goal, known, capacity, minf(first_reserve, ship.waste_budget(first_waste)), tariff, jump_travel_seconds, nearby, legacy_galaxy())


func planned_route() -> Dictionary:
	var path: Array[int] = []
	if jump_target >= 0:
		path.append(system_id)
		if _jump_route.is_empty():
			path.append(jump_target)
		else:
			path.append_array(_jump_route)
	return GalacticRoute.describe(path, jump_tariff, jump_travel_seconds, legacy_galaxy())


func plan_route(goal: int) -> bool:
	if _escape.active or jump_seconds_left > 0.0:
		return false
	var plot := route_preview(goal)
	if not plot.available:
		return false
	_tracked_operation = ""
	_jump_route.assign(plot.path.slice(1))
	jump_target = plot.next
	_announce("jump_planned", "Маршрут до «%s». Ближайший прыжок в «%s»." % [
		Catalog.system(goal).name, Catalog.system(jump_target).name])
	return true


func cancel_route() -> bool:
	if jump_seconds_left > 0.0 or jump_target < 0:
		return false
	_jump_route.clear()
	jump_target = -1
	_announce("route_canceled", "Межзвёздный маршрут снят.")
	return true


static func _known_systems(progress: RefCounted, atlas: RefCounted) -> Array[int]:
	var systems: Array[int] = []
	for id in range(Catalog.AUTHORED_SYSTEM_COUNT):
		if progress.known(id):
			systems.append(id)
	systems.append_array(atlas.discovered_systems())
	return systems


func jump_status(destination: int, emergency := false) -> Dictionary:
	var cost := jump_tariff(system_id, destination) if system_known(destination) else 0
	var reason := ""
	var duration := jump_travel_seconds(system_id, destination)
	if emergency and _jump_transit_duration <= 0.0:
		duration += EMERGENCY_EXTRA_SECONDS
	if _escape.active:
		reason = "У спасательной капсулы нет прыжкового привода."
	elif _jump_transit_duration > 0.0:
		reason = "Корабль в гиперпространстве"
	elif _turner.jammed(self):
		reason = "INRA блокирует привод. Ответьте через «Особые операции» → «Тёрнер»."
	elif cost == 0:
		reason = "Выберите другую звёздную систему"
	elif _hyperspace.drive_fault:
		reason = "Привод заблокирован. Перезапустите его в порту."
	elif orbit_time < _maintenance.drive_until:
		reason = "Перегруженный привод восстанавливается · %d с." % ceili(_maintenance.drive_until - orbit_time)
	elif docked >= 0 or landed:
		reason = "Выйдите в открытый космос"
	elif _law.is_tracking():
		reason = "Сначала ответьте дозору и урегулируйте дело."
	elif autopilot or scooping:
		reason = "Отключите автопилот и сбор топлива"
	elif Atmosphere.sample(self, position, velocity).inside:
		reason = "Выйдите из атмосферы"
	elif not combat.projectile_status().is_empty() or (not emergency and (patrol.in_danger(self) or ambient.in_danger(self))):
		reason = "Выйдите из зоны боя"
	elif not emergency and convoy_order.in_danger(self):
		reason = "Отойдите от конвоя"
	elif speed() > JUMP_SPEED:
		reason = "Снизьте скорость до %d м/с" % int(JUMP_SPEED)
	elif cost > ship.active_jump_capacity():
		reason = "При такой массе топливо на переход не поместится в бак."
	elif cost > ship.waste_budget():
		reason = "Недостаточно места для радиоактивных отходов. Сдайте их в порту."
	elif ship.active_jump_fuel() < cost:
		reason = "Нужно %d ед. военного топлива" % cost if ship.drive_kind == ShipSystems.DRIVE_MILITARY else "Нужно %d ед. в прыжковом запасе" % cost
	elif orbit_time + duration + JUMP_CHARGE > SAVE_CLOCK_LIMIT:
		reason = "Прыжок выходит за пределы календаря"
	else:
		for id: int in local_targets():
			var clearance := Catalog.SCOOP_OUTER if Catalog.is_star(id) else float(Catalog.site(id).radius) + JUMP_CLEARANCE
			if position.distance_squared_to(target_position(id)) <= clearance * clearance:
				reason = "Отойдите от объекта «%s»" % target_name(id)
				break
			if jump_seconds_left <= 0.0 and Catalog.is_star(id) and Orbit.period(id) > 0.0 and not _clear_during_charge(id, clearance):
				reason = "Звезда «%s» приблизится во время зарядки. Отойдите дальше." % target_name(id)
				break
	return {"ok": reason.is_empty(), "reason": "Можно зарядить прыжковый привод" if reason.is_empty() else reason, "cost": cost, "duration": duration}


func emergency_jump_status(destination := -1) -> Dictionary:
	var requested := jump_target if destination < 0 else destination
	var result := {"ok": false, "reason": "", "cost": 0, "duration": 0.0,
		"destination": -1, "requested": requested, "damage_eligible": ship.hull <= EMERGENCY_HULL_LIMIT,
		"fault_risk": ship.hull <= EMERGENCY_FAULT_LIMIT}
	if ship.hull > EMERGENCY_HULL_LIMIT:
		result.reason = "Аварийный режим доступен при корпусе до %d%%." % int(EMERGENCY_HULL_LIMIT)
	elif requested == system_id or not system_known(requested):
		result.reason = "Проложите межзвёздный курс."
	else:
		var refuge := _emergency_refuge(system_id, requested, expedition, ship, mining.ore_hold, ship.active_jump_fuel(), -1, legacy_galaxy())
		if refuge < 0:
			result.reason = "Нет достижимой станции для аварийного выхода."
		else:
			result.destination = refuge
			result.merge(jump_status(refuge, true), true)
	return result


static func _emergency_refuge(origin: int, requested: int, progress: RefCounted, fitted: RefCounted,
		payload: int, reserve: float, waste := -1, legacy := false) -> int:
	var refuge := -1
	var price := INF
	var budget := minf(reserve, fitted.waste_budget(waste))
	for candidate in range(Catalog.AUTHORED_SYSTEM_COUNT):
		if candidate in [origin, requested] or not progress.known(candidate):
			continue
		if candidate >= Catalog.CORE_SYSTEM_COUNT and not progress.commissioned(candidate):
			continue
		var fare: int = fitted.jump_tariff(Catalog.jump_cost(origin, candidate, legacy), payload, reserve, waste,
			Catalog.jump_distance(origin, candidate, legacy) if fitted.dos_model >= 0 else -1.0)
		if fare > 0 and fare <= budget and fare < price:
			refuge = candidate
			price = fare
	return refuge


func _clear_during_charge(star: int, clearance: float) -> bool:
	var duration := NAVIGATOR_JUMP_CHARGE if crew.active_role("navigator") else JUMP_CHARGE
	var stop := speed() / JUMP_BRAKE
	# The continuous estimate allows for the discrete braking step in flight.
	var limit := clearance + 0.5 * speed() * MAX_FLIGHT_STEP + 0.02
	var previous := position - target_position(star)
	for part in range(1, 7):
		var moment := duration * part / 6.0
		var braking_time := minf(moment, stop)
		var displacement := velocity * (braking_time * (1.0 - 0.5 * braking_time / stop)) if stop > 0.0 else Vector3.ZERO
		var moving_center: Vector3 = Orbit.sample(star, orbit_time + moment).position
		var offset := position + displacement - moving_center
		var closest := Geometry3D.get_closest_point_to_segment(Vector3.ZERO, previous, offset)
		if closest.length_squared() <= limit * limit:
			return false
		previous = offset
	return true


func start_jump(emergency := false) -> bool:
	if jump_seconds_left > 0.0:
		return false
	var status := emergency_jump_status() if emergency else jump_status(jump_target)
	if not status.ok:
		_announce("emergency_jump_denied" if emergency else "jump_denied", status.reason)
		return false
	reset_time_scale()
	ambient.interrupt()
	_cargo_pods.tracked = -1
	_tracked_hyperspace_id = ""
	_targeting.lock_id = ""
	combat.clear_transients()
	_release_speed_hold(false)
	cancel_dock_sync()
	dock_access.clear()
	patrol_course = false
	project_course = false
	_stop_convoy_course()
	_clear_orbit_maneuver()
	_clear_rendezvous()
	throttle = 0.0
	boost = false
	_command_gear(false)
	_jump_charge_total = NAVIGATOR_JUMP_CHARGE if crew.active_role("navigator") else JUMP_CHARGE
	jump_seconds_left = _jump_charge_total
	_jump_emergency = emergency
	var message := "Аварийный заряд · выход в систему «%s»." % Catalog.system(int(status.destination)).name if emergency else "Прыжковый привод заряжается."
	_announce("emergency_jump_charging" if emergency else "jump_charging", message)
	return true


func cancel_jump() -> bool:
	if jump_seconds_left <= 0.0 or _jump_transit_duration > 0.0:
		return false
	jump_seconds_left = 0.0
	_jump_emergency = false
	_announce("jump_canceled", "Прыжок отменён. Топливо сохранено.")
	return true


func _charge_jump(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, JUMP_BRAKE * delta)
	var next := position + velocity * delta
	if _blocked(next):
		velocity = Vector3.ZERO
		cancel_jump()
		return
	position = next
	var status := emergency_jump_status() if _jump_emergency else jump_status(jump_target)
	if not status.ok:
		cancel_jump()
		return
	jump_seconds_left -= delta
	if jump_seconds_left > JUMP_TRANSIT_WALL + 0.000001:
		return
	var fare := int(status.cost)
	var mass := ship.flight_mass(mining.ore_hold)
	if not ship.pay_jump(fare):
		cancel_jump()
		return
	jump_seconds_left = minf(jump_seconds_left, JUMP_TRANSIT_WALL)
	_jump_transit_duration = float(status.duration)
	_jump_paid_fare = fare
	_jump_paid_pricing = BRIDGE_PRICING if not _jump_emergency and Catalog.is_deep_link(system_id, jump_target, legacy_galaxy()) else MASS_JUMP_PRICING
	if _jump_emergency:
		_jump_requested = jump_target
		jump_target = int(status.destination)
		_jump_route.clear()
	_jump_emergency = false
	_hyperspace.record(HyperspaceTrails.DEPARTURE, system_id, jump_target, position,
		mass, orbit_time, orbit_time + _jump_transit_duration)
	velocity = Vector3.ZERO
	_announce("jump_committed", "Переход в гиперпространство · %d ед. топлива." % _jump_paid_fare)


func _advance_jump_transit(delta: float) -> void:
	var remaining := jump_seconds_left - delta
	if remaining > 0.000001:
		jump_seconds_left = remaining
		return
	var mass := ship.flight_mass(mining.ore_hold, ship.active_jump_fuel() + _jump_paid_fare,
		ship.military_waste - ship.waste_for_jump(_jump_paid_fare))
	var requested := _jump_requested
	_advance_world_calendar(_jump_transit_duration, true)
	_maintenance.record_jump(orbit_time, requested >= 0)
	jump_seconds_left = 0.0
	_jump_transit_duration = 0.0
	_jump_paid_fare = 0
	_jump_paid_pricing = MASS_JUMP_PRICING
	_jump_requested = -1
	_finish_jump_arrival(mass, requested)


func _finish_jump_arrival(mass: float, requested: int) -> void:
	var origin := system_id
	dock_access.clear()
	system_id = jump_target
	freight.activate_planetary(system_id, orbit_time)
	_mining_beam.clear()
	_tractor_beam.clear()
	frame.reset_on_arrival()
	if not _jump_route.is_empty() and _jump_route.front() == system_id:
		_jump_route.pop_front()
	else:
		_jump_route.clear()
	jump_target = -1 if _jump_route.is_empty() else _jump_route[0]
	var destination := Catalog.system(system_id)
	var arrival := int(destination.get("arrival_target", destination.arrival_port))
	var colony := int(destination.get("strategy_port", -1))
	if colony >= 0 and station_operational(colony):
		arrival = colony
	if not Catalog.is_generated_system(system_id) and not station_operational(arrival):
		arrival = int(destination.survey_sites[0])
	target = arrival
	if contract_stage == 1 and Catalog.system_of_site(contract_destination) == system_id and _site_available(contract_destination, expedition) and (not contract_route_id.is_empty() or contract_origin >= Catalog.PRE_EXPANSION_DESTINATION_COUNT):
		target = contract_destination
	position = target_gate(arrival) + Vector3.BACK * ARRIVAL_OFFSET
	velocity = Vector3.ZERO
	_refresh_flyby(false)
	yaw = 0.0
	pitch = 0.0
	roll = 0.0
	_hyperspace.record(HyperspaceTrails.RESIDUAL, origin, system_id, position, mass, orbit_time, orbit_time)
	if requested >= 0:
		_hyperspace.drive_fault = ship.hull <= EMERGENCY_FAULT_LIMIT
		var emergency := "Аварийный выход · «%s» вместо «%s»." % [destination.name, Catalog.system(requested).name]
		if _hyperspace.drive_fault:
			emergency += " Привод заблокирован. Перезапустите его в порту."
		_announce("emergency_jump_arrival", emergency)
		return
	var message := "Прыжок завершён. Система «%s»." % Catalog.system(system_id).name
	if jump_target >= 0:
		message += " Далее «%s»." % Catalog.system(jump_target).name
	_announce("jump_complete", message)


func _arrive(direction := Vector3.BACK) -> void:
	if not Catalog.is_port(target):
		_law.clear_patrol()
	_targeting.lock_id = ""
	combat.clear_transients()
	ambient.interrupt()
	_release_speed_hold(false)
	if Catalog.is_mine_site(target):
		mining.select_site(target)
		landed_site = target
		landing_direction = direction.normalized()
		set_autopilot(false)
		_hold_landed_pose()
		var location := "Вне площадки" if landed_offpad() else "Площадка"
		_announce("land", "Посадка завершена. %s на «%s»." % [location, target_name(landed_site)])
	else:
		_dock()


func _hold_landed_pose() -> void:
	var rotation := Terrain.spin_basis(landed_site, orbit_time)
	position = target_position(landed_site) + rotation * Terrain.contact(landed_site, landing_direction)
	velocity = surface_velocity(landed_site, position) if Terrain.spin_rate(landed_site) > 0.0 else Vector3.ZERO
	yaw = 0.0
	pitch = 0.0
	roll = 0.0
	throttle = 0.0
	boost = false
	_reset_scoop()


func _lift() -> void:
	var origin := landed_site
	var ground_basis := landed_basis()
	var away := ground_basis.z
	var inherited_velocity := surface_velocity(origin, position)
	var offpad := landed_offpad()
	var rotates := Terrain.spin_rate(origin) > 0.0
	var was_paused := time_paused
	reset_time_scale()
	time_paused = false
	landed_site = -1
	landing_direction = Vector3.ZERO
	_command_gear(false)
	if rotates:
		_set_orientation((ground_basis * Basis(Vector3.UP, PI)).get_rotation_quaternion())
	else:
		yaw = atan2(-away.x, -away.z) if offpad else PI
		pitch = clampf(asin(clampf(away.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
	if offpad or rotates:
		position += away * 0.35
	velocity = inherited_velocity + away * 9.0
	target = _departure_target(_default_port(origin))
	var message := "Взлёт с поверхности. «%s»." % target_name(origin)
	if was_paused:
		message += " Ход времени возобновлён."
	_announce("lift", message)


func _launch() -> void:
	var origin := docked
	_port_account.leave()
	reset_time_scale()
	position = docking_position(origin) + station_axis(origin) * DEPARTURE_DISTANCE
	if Ground.is_port(origin):
		var outside := Ground.basis(origin, orbit_time) * Basis(Vector3.UP, PI)
		_set_orientation(outside.get_rotation_quaternion())
		_command_gear(false)
	else:
		yaw = PI
		pitch = 0.0
		if _departure_requested:
			roll = station_angle(origin)
	throttle = 0.0
	velocity = surface_velocity(origin, position) + station_axis(origin) * DEPARTURE_SPEED
	target = _departure_target(_default_port(origin))
	docked = -1
	_departure_requested = false
	_departure_seconds = -1.0
	_announce("launch", "Старт со станции «%s»." % target_name(origin))


func _departure_target(default_target: int) -> int:
	var requested := planned_target
	planned_target = -1
	if requested >= 0:
		return requested
	if contract_stage == 1 and contract_destination != docked and Catalog.system_of_site(contract_destination) == system_id:
		return contract_destination
	return default_target


func _dock() -> void:
	docked = target
	_targeting.lock_id = ""
	ambient.interrupt()
	_release_speed_hold(false)
	dock_access.settle(orbit_time)
	gear_deployed = Ground.is_port(docked)
	gear_extension = 1.0 if gear_deployed else 0.0
	set_autopilot(false)
	throttle = 0.0
	boost = false
	_reset_scoop()
	_hold_docked_pose()
	var arrival := "Посадка завершена. Порт" if Ground.is_port(docked) else "Швартовка завершена. Станция"
	var message := "%s «%s»." % [arrival, target_name(docked)]
	var paid := _port_account.arrive(docked, orbit_time, credits)
	if PortAccount.TARIFFS.has(docked):
		credits -= paid
		message += " Сбор %d кр., списано %d кр." % [PortAccount.TARIFFS[docked].x, paid]
	_announce("dock", message)
	if _dos_commander.has("roster"):
		var settled := CommanderRecord.World.settle(_dos_commander, system_id, orbit_time, credits)
		if int(settled.count) > 0:
			credits += int(settled.reward)
			_announce("dos_return", "Закрыто контрактов DOS · %d. Начислено %d кр." % [settled.count, settled.reward])
	_inspect_docked_cargo()
	underworld.inspect(self)
	_apply_service_result(_law.arrive(law_authority(), docked, orbit_time))
	_race.advance(self)


func _hold_docked_pose() -> void:
	position = docking_position(docked)
	velocity = target_velocity(docked) if Ground.is_port(docked) or Catalog.is_procedural_port(docked) else Vector3.ZERO
	if Ground.is_port(docked):
		_set_orientation(Ground.basis(docked, orbit_time).get_rotation_quaternion())
	else:
		roll = station_angle(docked)
		yaw = 0.0
		pitch = 0.0


func update(delta: float, steer: Vector2, bank: float, boost_requested: bool, brake: bool, translation := Vector3.ZERO) -> void:
	if time_paused or not is_finite(delta) or delta <= 0.0:
		return
	var traverse := translation.limit_length() if translation.is_finite() else Vector3.ZERO
	var manual_input := steer.length_squared() > 0.04 or absf(bank) > 0.12 or boost_requested or brake or not traverse.is_zero_approx()
	if manual_input or (time_scale > 1 and not time_status().allowed):
		reset_time_scale()
	if (docked >= 0 and not _departure_requested) or landed:
		if time_scale > TIME_SCALES[-1]:
			_advance_fast_wait(delta)
		else:
			_step(delta * time_scale, steer, bank, boost_requested, brake, manual_input, traverse)
		return
	if time_scale > TIME_SCALES[-1]:
		_advance_fast_coast(delta)
		return
	var steps := maxi(1, ceili(delta * time_scale / MAX_FLIGHT_STEP - 0.000001))
	var interval := delta / steps
	for step in range(steps):
		if time_scale > 1 and not time_status().allowed:
			reset_time_scale()
		_step(interval * time_scale, steer, bank, boost_requested, brake, manual_input, traverse)
	_targeting.current(self)


func _advance_fast_coast(real_delta: float) -> void:
	var remaining := real_delta * time_scale
	var maximum_step := Dynamics.LOCAL_COAST_STEP if local_gravity else COAST_TIME_STEP
	while remaining > 0.000001:
		var availability := time_status()
		if int(availability.get("max_rate", 1)) < time_scale:
			reset_time_scale()
			_announce("time_normal", "Время ×1. Запас для безопасного дрейфа закончился.")
			return
		var limit := Dynamics.coast_step_limit(system_id, position, velocity, orbit_time, maximum_step)
		var stop_epoch := _fast_wait_stop_epoch()
		var step := minf(minf(remaining, limit), stop_epoch - orbit_time)
		if step <= 0.0:
			reset_time_scale()
			return
		_step(step, Vector2.ZERO, 0.0, false, false, false, Vector3.ZERO)
		if time_scale <= TIME_SCALES[-1]:
			return
		if orbit_time >= stop_epoch:
			reset_time_scale()
			return
		remaining -= step


func _fast_wait_stop_epoch() -> float:
	var deadline := minf(career.next_event_time(), _missing_person.next_deadline())
	deadline = minf(deadline, _reconnaissance.deadline())
	deadline = minf(deadline, _operations.deadline())
	deadline = minf(deadline, _race.deadline())
	deadline = minf(deadline, guild.deadline())
	deadline = minf(deadline, _assignments.deadline())
	deadline = minf(deadline, _pilot_power_tender.next_event_time())
	if contract_stage == 1:
		deadline = minf(deadline, _contract_due_at)
	deadline = minf(deadline, passengers.next_deadline())
	var safe_end := minf(SAVE_CLOCK_LIMIT, deadline - FAST_WAIT_DEADLINE_MARGIN)
	return minf(safe_end, _calendar_wait_until) if _calendar_wait_until >= 0.0 else safe_end


func _advance_fast_wait(real_delta: float) -> void:
	var requested_end := orbit_time + real_delta * time_scale
	var stop_epoch := _fast_wait_stop_epoch()
	var end_epoch := minf(requested_end, stop_epoch)
	while orbit_time < end_epoch:
		var step := minf(end_epoch - orbit_time, FAST_WAIT_STEP)
		_step(step, Vector2.ZERO, 0.0, false, false, false, Vector3.ZERO)
		if time_scale <= TIME_SCALES[-1]:
			return
		var availability := time_status()
		if not availability.allowed:
			time_scale = 1
			_calendar_wait_until = -1.0
			_announce("time_normal", "Время возвращено к ×1. %s." % availability.reason)
			return
		stop_epoch = _fast_wait_stop_epoch()
		end_epoch = minf(requested_end, stop_epoch)
	if orbit_time >= stop_epoch:
		time_scale = 1
		var on_date := stop_epoch == _calendar_wait_until
		_calendar_wait_until = -1.0
		if on_date:
			_announce("calendar_wait_finished", "Наступило %s. Время ×1." % calendar_stamp(orbit_time))
		elif stop_epoch == SAVE_CLOCK_LIMIT:
			_announce("time_normal", "Достигнут предел игрового календаря.")
		else:
			_announce("time_normal", "Время возвращено к ×1 перед сроком задания.")


func _advance_background_clock(delta: float) -> void:
	# A shipment draws real stock after the local supply step. Separate all
	# boundaries, even during one large wait, to keep arrival rolls identical.
	var end := orbit_time + delta
	while orbit_time < end:
		var next := (floorf(orbit_time / Thargoids.SHIFT) + 1.0) * Thargoids.SHIFT
		_background_interval(minf(end, next) - orbit_time)


func _background_interval(delta: float) -> void:
	var previous := orbit_time
	orbit_time += delta
	if floori(previous / Thargoids.SHIFT) != floori(orbit_time / Thargoids.SHIFT):
		thargoids.advance(self, orbit_time)
	if _state_finance.deposit_matured(previous, orbit_time):
		_announce("bank_matured", "Срок вклада истёк. Заберите сумму с процентами в банке.")
	if _processor.advance(orbit_time):
		_announce("processor_ready", "Медлаборатория завершила переработку. Партия готова к выгрузке.")
	_hyperspace.advance(orbit_time)
	if docked >= 0:
		var paid := _port_account.advance(docked, orbit_time, credits)
		if paid >= 0:
			credits -= paid
			_announce("berth_bill", "Выставлен счёт за стоянку. Списано %d кр." % paid)
	_cargo_pods.advance(orbit_time)
	elapsed += delta
	DosEquipment.advance_hold(self, previous)
	combat.advance_energy(previous, orbit_time)
	_turrets.cool(orbit_time - previous)
	if not _escape.active and not combat.damaged.is_empty() and _maintenance.repair_ready(orbit_time):
		var repaired := combat.repair_next()
		_maintenance.repair_at = minf(ShipMaintenance.MAX_EPOCH, orbit_time + ShipMaintenance.REPAIR_DELAY)
		_announce("combat_auto_repaired", "Автоматический ремонт · %s. Осталось %d." % [
			CombatSystems.FAULT_NAMES[repaired], combat.failures().size()])
	for unit: RefCounted in _rig_fleet.units:
		unit.advance(mining, orbit_time)
	_advance_market_clock(previous)
	roster.advance(self, previous)
	if floori(previous / Economy.SUPPLY_INTERVAL) != floori(orbit_time / Economy.SUPPLY_INTERVAL):
		underworld.advance(self, floori(orbit_time / Economy.SUPPLY_INTERVAL))
	if floori(previous / Thargoids.SHIFT) != floori(orbit_time / Thargoids.SHIFT):
		diplomacy.advance(self, orbit_time)
		var tick := floori(orbit_time / Economy.SUPPLY_INTERVAL)
		territory.advance(self, tick)
		piracy.cartels.advance(self, tick)
		company.advance(self, tick)
		hive_council.advance(self, tick)


func _advance_market_clock(previous: float) -> void:
	var regional := supply_network.active() or Catalog.has_dos_system(system_id) or not piracy.guards.is_empty()
	if regional or freight.has_planetary_routes() or freight.frontier_active(Catalog.LUNAR_OUTPOST_SYSTEM):
		# Run departures and deliveries before each supply tick at the same epoch.
		var tick := (floorf(previous / Economy.SUPPLY_INTERVAL) + 1.0) * Economy.SUPPLY_INTERVAL
		while tick < orbit_time:
			freight.advance(market, previous, tick)
			market.advance(previous, tick, self)
			if regional:
				supply_network.advance(self, tick)
			previous = tick
			tick += Economy.SUPPLY_INTERVAL
	freight.advance(market, previous, orbit_time)
	market.advance(previous, orbit_time, self)
	if regional and floori(orbit_time / Economy.SUPPLY_INTERVAL) > floori(previous / Economy.SUPPLY_INTERVAL):
		supply_network.advance(self, floorf(orbit_time / Economy.SUPPLY_INTERVAL) * Economy.SUPPLY_INTERVAL)


func _advance_mission_deadlines() -> void:
	_apply_service_result(passengers.advance(orbit_time))
	_apply_service_result(crew.advance(orbit_time, credits))
	var military := career.order_status(orbit_time)
	if military.active:
		_apply_service_result(career.cancel_lost_jurisdiction(factions.owner(Catalog.system_of_site(int(military.origin)))))
	_apply_service_result(career.advance(orbit_time))
	_apply_service_result(_missing_person.advance(orbit_time))
	_apply_service_result(_reconnaissance.advance(orbit_time))
	for expiry: Dictionary in _operations.expire(orbit_time):
		_apply_service_result(expiry)
	_expire_contract_if_due()


func _advance_world_calendar(duration: float, in_hyperspace := false) -> void:
	var arrival_epoch := orbit_time + duration
	# A station's market changes after each front event. Process the preceding
	# deliveries and supply ticks before switching its risk or jurisdiction.
	while true:
		var front_due := factions.next_event_time()
		var strategy_due := _faction_strategy.next_event_time()
		var transport_due := _player_transport.next_event_time()
		var industry_due := _interstate_industry.next_event_time()
		var carrier_due := _interstate_procurement.next_event_time()
		var tender_due := _pilot_power_tender.next_event_time()
		var export_due := _industrial_exports.next_event_time()
		var power_due := _industrial_power.next_event_time()
		var trade_due := minf(export_due, power_due)
		var stock_due := _next_industry_stock_event()
		var power_stock_due := _next_power_stock_event()
		var market_due := minf(stock_due, power_stock_due)
		var regular_due := minf(minf(front_due, strategy_due), minf(transport_due, industry_due))
		var shift_due := IndustrialDevelopment.next_event_time(orbit_time)
		var due := minf(shift_due, minf(tender_due, minf(regular_due, minf(minf(carrier_due, trade_due), market_due))))
		if due > arrival_epoch:
			break
		var advance := maxf(0.0, due - orbit_time)
		if advance > 0.0:
			_advance_background_clock(advance)
		# Older saves can retain an overdue frontier deadline. Reschedule that
		# round at the saved clock instead of replaying elapsed campaigns.
		var event_time := maxf(due, orbit_time)
		# Shift decisions run once on the hour after the market supply tick,
		# before departures or unloading scheduled for that same timestamp.
		if shift_due == due:
			_advance_development(event_time)
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			continue
		if tender_due == due:
			if not _pilot_power_tender.expire(event_time):
				break
			_announce("power_tender_expired", "Срок поставки энергоячеек истёк. Резерв покупателя освобождён.")
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			continue
		if market_due == due:
			if stock_due == due:
				_wake_industry_carrier_for_stock()
			if power_stock_due == due:
				_wake_industrial_power()
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			continue
		if trade_due < minf(regular_due, carrier_due):
			if export_due <= power_due:
				_advance_industrial_exports(event_time)
			else:
				_advance_industrial_power(event_time)
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			var next_check := _industrial_exports.next_event_time() if export_due <= power_due else _industrial_power.next_event_time()
			if next_check <= trade_due:
				break
			continue
		if carrier_due < regular_due:
			_advance_industry_carrier(event_time)
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			continue
		if industry_due < minf(front_due, minf(strategy_due, transport_due)):
			var batch := _interstate_industry.advance(market, event_time)
			if batch.get("produced", 0) > 0:
				_wake_industrial_exports()
				_wake_industrial_power()
				if _interstate_procurement.phase() in ["waiting_capacity", "holding"]:
					_interstate_procurement.wake(event_time)
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			if _interstate_industry.next_event_time() <= industry_due:
				break
			continue
		if transport_due <= minf(front_due, strategy_due):
			_apply_transport_result(_player_transport.advance(market, event_time, 1000000000 - credits))
			_wake_industry_carrier_for_stock()
			_wake_industrial_exports()
			_wake_industrial_power()
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			if _player_transport.next_event_time() <= transport_due:
				break
			continue
		if strategy_due <= front_due:
			for event in _faction_strategy.advance(market, event_time, _authorize_strategic_station):
				_record_strategy_event(event)
			if in_hyperspace:
				_advance_mission_deadlines()
				_apply_convoy_result(convoy_order.step(self, advance))
			if _faction_strategy.next_event_time() <= strategy_due:
				break
			continue
		var result := factions.advance(event_time)
		if result.is_empty():
			break
		_record_front_news(result, event_time)
		_announce(result.event, result.message)
		if in_hyperspace:
			_advance_mission_deadlines()
			_apply_convoy_result(convoy_order.step(self, advance))
		else:
			# Resolve payment before a following round discards the old convoy.
			# Physical escort and defence still advance in the flight step.
			_apply_convoy_result(convoy_order.settle_front(self))
	var remainder := maxf(0.0, arrival_epoch - orbit_time)
	if remainder > 0.0:
		_advance_background_clock(remainder)
	_race.advance(self)
	_assignments.advance(self)
	guild.advance(self)
	if _player_transport.pending_credit() > 0 and credits < 1000000000:
		_apply_transport_result(_player_transport.collect_receipt(1000000000 - credits, orbit_time))
	if in_hyperspace:
		_advance_mission_deadlines()
		_apply_convoy_result(convoy_order.step(self, remainder))
	else:
		_refresh_flyby()


func _authorize_strategic_station(system: int, port: int, faction: int, _epoch: float) -> bool:
	return Catalog.is_strategy_port(port) and Catalog.system_of_site(port) == system \
		and faction >= 0 and faction < FactionFronts.FACTIONS.size() \
		and _faction_strategy.is_public(system) and factions.owner(system) < 0


func _record_strategy_event(event: Dictionary) -> void:
	var region := int(event.system)
	var epoch := float(event.at)
	var authority := FactionFronts.faction_name(int(event.faction))
	var prefix := "strategy-%d-%d-" % [int(event.faction), region]
	match event.kind:
		"scouted":
			cartography.mark_discovered(region, epoch)
			news.record(prefix + "survey", "faction_scouted", region, epoch,
				"Разведчики фракции «%s» обследовали систему «%s»." % [authority, Catalog.system(region).name])
		"shipment_delivered":
			news.record(prefix + "supply-%d" % roundi(epoch), "faction_supply_arrival", region, epoch,
				"Фракция «%s» доставила строительные материалы к станции «%s»." % [authority, target_name(int(event.port))], prefix + "survey")
		"commissioned":
			var report := "Станция «%s» принимает корабли. Систему «%s» контролирует фракция «%s»." % [
				target_name(int(event.port)), Catalog.system(region).name, authority]
			news.record(prefix + "commission", "faction_commissioned", region, epoch, report, prefix + "survey")
			if system_id == region:
				_announce("faction_commissioned", report)


func _step(delta: float, steer: Vector2, bank: float, boost_requested: bool, brake: bool, manual_input: bool, translation: Vector3) -> void:
	if _escape.active:
		_step_escape(delta)
		return
	if _jump_transit_duration > 0.0:
		_advance_jump_transit(delta)
		return
	var previous_orbit_time := orbit_time
	_advance_world_calendar(delta)
	_turner.advance_flight(self, previous_orbit_time)
	if _escape.active:
		return
	if docked < 0 and not landed and dock_access.port == target:
		var before := dock_access.status(target, previous_orbit_time)
		var access := dock_access.status(target, orbit_time)
		if access.ready and not before.ready:
			_announce("dock_ready", "Створ открыт. Допуск «%s» получен." % target_name(target))
		elif before.ready and not access.ready:
			_announce("dock_expired", "Окно швартовки закрыто. Запросите новый допуск.")
	_advance_mission_deadlines()
	if docked >= 0:
		if _departure_requested:
			_advance_departure(delta)
		else:
			_hold_docked_pose()
		_update_star_heat(delta)
		_update_entry_heat(delta)
		_apply_patrol_result(patrol.step(self, delta))
		_apply_convoy_result(convoy_order.step(self, delta))
		return
	if landed:
		_hold_landed_pose()
		_update_star_heat(delta)
		_update_entry_heat(delta)
		_apply_patrol_result(patrol.step(self, delta))
		var mining_event := mining.update(delta)
		match mining_event:
			"case_ready":
				_announce("mining_ready", "Контейнер найден. Заберите модуль.")
			"case_loaded":
				_turner.loaded(self)
			"mining_ready":
				_announce(mining_event, "Добыто %d ед. сырья. Заберите модуль." % mining.pending_ore)
			"mining_loaded":
				_announce(mining_event, "Модуль на борту. Сырьё в трюме. Можно взлетать.")
		_apply_convoy_result(convoy_order.step(self, delta))
		return

	_advance_gear(delta)
	if jump_seconds_left > 0.0:
		if manual_input:
			cancel_jump()
		else:
			_charge_jump(delta)
			if _jump_transit_duration > 0.0:
				return
		_update_star_heat(delta)
		_update_entry_heat(delta)
		_apply_convoy_result(convoy_order.step(self, delta))
		return
	if manual_input:
		if autopilot or patrol_course or project_course or convoy_course or orbit_maneuver or rendezvous_active:
			set_autopilot(false)
			_announce("manual_override", "Ручное управление")

	var had_fuel := ship.fuel > 0.0
	var manual_load := 0.0
	var gravity_coast := false
	if autopilot:
		_autopilot_step(delta)
	elif orbit_maneuver:
		_orbit_maneuver_step(delta)
	elif rendezvous_active:
		_rendezvous_step(delta)
	elif convoy_course:
		_convoy_course_step(delta)
	elif project_course:
		_project_course_step(delta)
	elif patrol_course:
		_patrol_course_step(delta)
	else:
		manual_load = _manual_step(delta, steer, bank, boost_requested, brake, translation)
		gravity_coast = not flight_assist and not brake

	ship.burn(delta, maxf(throttle, manual_load), boost)
	if had_fuel and ship.fuel <= 0.0:
		_announce("fuel_empty", "Бак пуст. Включён резервный ход до 42 м/с.")

	if docked >= 0 or landed:
		_update_entry_heat(delta)
		_apply_convoy_result(convoy_order.step(self, delta))
		return
	if _law.interdicting():
		var authority_frame := reference_site()
		var authority_drift := _reference_velocity(authority_frame) if authority_frame >= 0 else Vector3.ZERO
		velocity = (authority_drift + (velocity - authority_drift).limit_length(34.0)).limit_length(MAX_SAVED_SPEED - 1.0)
	var native_drift := false
	if gravity_coast and dos_coast != null:
		var field := _flight_field(position, previous_orbit_time)
		native_drift = dos_coast.advance(field.body, field.force, position, velocity, previous_orbit_time, delta)
		if native_drift:
			velocity = dos_coast.velocity.limit_length(MAX_SAVED_SPEED - 1.0)
		else:
			velocity += field.acceleration * (delta * 0.5)
	elif gravity_coast:
		velocity += Dynamics.acceleration_at_epoch(system_id, position, previous_orbit_time, local_gravity) * (delta * 0.5)
	_atmosphere_step(delta)
	if _escape.active:
		return
	var previous_ship := position
	# A physical impulse (drag or speed limiter) invalidates the raw drift.
	var next := dos_coast.position if native_drift and velocity == dos_coast.velocity else position + velocity * delta
	if gravity_coast and not native_drift:
		velocity = (velocity + gravity_at(next) * (delta * 0.5)).limit_length(MAX_SAVED_SPEED - 1.0)
	var shutter := _hatch_obstacle_between(position, next, previous_orbit_time)
	var obstacle := shutter if shutter >= 0 else _obstacle_at(next)
	if obstacle < 0:
		position = next
	else:
		reset_time_scale()
		var rotates := Terrain.spin_rate(_surface_body(obstacle)) > 0.0
		var impact_speed := velocity.distance_to(surface_velocity(obstacle, next)) if rotates else speed_relative_to(obstacle)
		var closed_hatch: bool = shutter >= 0 and not dock_access.status(shutter, orbit_time).ready
		if closed_hatch and not autopilot and impact_speed >= 20.0:
			_law.record(law_authority(), "traffic", orbit_time)
		elif closed_hatch and not autopilot and impact_speed > 0.1 and dock_access.status(shutter, orbit_time).phase == "closed":
			_law.record(law_authority(), "permit", orbit_time)
		var damage := _damage_player(clampf((impact_speed - IMPACT_DAMAGE_SPEED) * 0.32, 0.0, 45.0))
		if _escape.active:
			return
		if damage > 0.0:
			_announce("hull_damage", "Корпус повреждён. Прочность %.0f%%." % ship.hull)
		elif closed_hatch:
			_announce("dock_denied", "Створ закрыт. Запросите допуск перед входом.")
		elif shutter >= 0:
			_announce("dock_denied", "Касание обода. Отойдите и выровняйте корабль по оси.")
		elif velocity.length_squared() > 0.05:
			_announce("clearance", "Защитное торможение у препятствия")
		var caught_by_motion := _inside_hull(position, obstacle)
		if rotates:
			if caught_by_motion:
				var previous_center: Vector3 = Orbit.sample(obstacle, previous_orbit_time).position
				var previous_frame := _surface_basis(obstacle, previous_orbit_time)
				var local := previous_frame.transposed() * (position - previous_center)
				position = target_position(obstacle) + _surface_basis(obstacle, orbit_time) * local
				if _inside_hull(position, obstacle):
					position = _outside_rotating_surface(position, obstacle, orbit_time)
			velocity = surface_velocity(obstacle, position)
		else:
			if caught_by_motion or shutter >= 0:
				var previous_center: Vector3 = Orbit.sample(obstacle, previous_orbit_time).position
				position += target_position(obstacle) - previous_center
			velocity = target_velocity(obstacle) if caught_by_motion or shutter >= 0 else Vector3.ZERO
		throttle = 0.0
		_release_speed_hold(false)
		set_autopilot(false)
	_update_star_heat(delta)
	if _escape.active:
		return
	_advance_fuel_pump(previous_orbit_time)
	_collect_fuel(delta)
	_advance_combat_projectile(previous_ship, delta)
	if _escape.active:
		return
	_apply_patrol_result(patrol.step(self, delta))
	if _escape.active:
		return
	_apply_convoy_result(convoy_order.step(self, delta))
	if _escape.active:
		return
	_apply_ambient_result(ambient.step(self, delta))
	if _escape.active:
		return
	var operation_shot := _operations.counterfire(self, delta)
	if operation_shot.is_empty():
		operation_shot = _assignments.counterfire(self, delta)
	if not operation_shot.is_empty():
		_apply_hostile_beam("operation_hostile_beam", operation_shot)
	if not _escape.active:
		_advance_player_missile(delta)
		DosEquipment.auto_lock(self)
		DosEquipment.advance_wing(self, delta)
		_update_law_patrol(delta)


func _update_law_patrol(delta: float) -> void:
	var enforcement := _law.approach(self, delta)
	if enforcement.is_empty():
		return
	if enforcement.event == "law_interdiction":
		set_autopilot(false)
		_release_speed_hold(false)
		throttle = 0.0
	reset_time_scale()
	_apply_service_result(enforcement)


func _rendezvous_step(delta: float) -> void:
	var site := _rendezvous_site
	var reason := _rendezvous_block_reason(site, _rendezvous_gap)
	if not reason.is_empty():
		_clear_rendezvous()
		_announce("rendezvous_abort", "Сближение прервано. %s." % reason)
		return
	boost = false
	var plan := Rendezvous.plan(self, site, _rendezvous_offset)
	var aim_point: Vector3 = plan.point
	var drift: Vector3 = plan.velocity
	var waypoint := Rendezvous.route_waypoint(self, plan)
	var detouring := not (waypoint.is_equal_approx(aim_point) or waypoint.is_equal_approx(plan.predicted))
	var offset := waypoint - position
	var aim := target_position(site) - position if _rendezvous_holding else offset
	if aim.length_squared() > 0.001:
		_turn_nose_toward(aim.normalized(), delta)
	var cruise := _cruise_limit(Rendezvous.CRUISE_SPEED)
	if detouring:
		cruise = minf(cruise, 58.0)
	var distance := offset.length()
	var requested := minf(cruise, minf(sqrt(30.0 * distance), 0.8 * distance))
	var desired := offset.normalized() * requested
	if not detouring:
		desired += drift
	if ship.fuel <= 0.0:
		desired = desired.limit_length(RESERVE_SPEED)
	velocity = velocity.move_toward(desired, _acceleration_limit(40.0) * delta)
	throttle = requested / MAX_SPEED if distance >= 0.25 else 0.0
	if not _rendezvous_holding and not detouring and position.distance_to(aim_point) <= RENDEZVOUS_HOLD_DISTANCE and velocity.distance_to(drift) <= RENDEZVOUS_HOLD_SPEED:
		_rendezvous_holding = true
		_announce("rendezvous_hold", "Скорость выровнена. Удерживаем дистанцию %d м от объекта «%s»." % [_rendezvous_gap, target_name(site)])


func _orbit_maneuver_step(delta: float) -> void:
	var focus := orbit_maneuver_focus
	var center := target_position(focus)
	var radial := position - center
	var drift := target_velocity(focus)
	velocity += gravity_at(position) * delta
	throttle = 0.0
	_orbit_seconds += delta
	var stop_reason := _orbit_block_reason(focus, radial.length(), velocity.distance_to(drift), _orbit_band(focus, center), false)
	if stop_reason.is_empty() and _orbit_seconds >= ORBIT_TIMEOUT:
		stop_reason = "Не удалось выровнять скорость"
	if not stop_reason.is_empty():
		_clear_orbit_maneuver()
		_announce("orbit_abort", "Манёвр прерван. %s." % stop_reason)
		return
	var circular := Navigation.circular_velocity(radial, _orbit_normal, Dynamics.gravity_parameter(focus))
	var desired := drift + circular
	var correction := desired - velocity
	var remaining := correction.length()
	if remaining <= _orbit_speed_tolerance(focus, circular.length()):
		_clear_orbit_maneuver()
		_announce("orbit_complete", "Импульс завершён. Корабль движется по инерции.")
		return
	var aim := correction / remaining
	_turn_nose_toward(aim, delta)
	_orbit_phase = "turn"
	if forward().dot(aim) >= ORBIT_ALIGNMENT:
		_orbit_phase = "burn"
		var impulse := minf(remaining, _acceleration_limit(ORBIT_BURN_ACCELERATION) * delta)
		velocity += forward() * impulse
		throttle = impulse / (34.0 * delta)


func _turn_nose_toward(direction: Vector3, delta: float) -> void:
	var nose := forward()
	var axis := nose.cross(direction)
	var cosine := clampf(nose.dot(direction), -1.0, 1.0)
	if axis.length_squared() < 0.00000001:
		if cosine > 0.0:
			return
		axis = attitude().y
	var angle := acos(cosine)
	_set_orientation(Quaternion(axis.normalized(), minf(angle, MAX_STEER * delta)) * _flight_orientation())


func _manual_step(delta: float, steer: Vector2, bank: float, boost_requested: bool, brake: bool, translation: Vector3) -> float:
	if absf(bank) > 0.12 and cancel_dock_sync():
		_announce("dock_sync_manual", "Ручное управление креном.")
	var reference := reference_site()
	var body_fixed := frame.rotating and frame.choice == reference
	if flight_assist and body_fixed and dock_roll_sync < 0:
		var now := _reference_basis(reference, orbit_time)
		var prior := _reference_basis(reference, orbit_time - delta)
		_set_orientation((now * prior.transposed()).get_rotation_quaternion() * _flight_orientation())
	_rotate_manual(steer, bank, delta)
	if dock_roll_sync >= 0:
		if dock_roll_sync != target or not docking_guidance().sync_available:
			cancel_dock_sync()
		else:
			_match_target_roll(delta)
	var had_fuel := ship.fuel > 0.0
	boost = boost_requested and not brake and had_fuel
	var drift := _reference_velocity(reference) if reference >= 0 else Vector3.ZERO
	if body_fixed:
		drift = drift.limit_length(MAX_SAVED_SPEED - 1.0)
	if boost_requested or brake or not is_zero_approx(translation.z):
		_release_speed_hold()
	var basis := attitude()
	if brake:
		throttle = 0.0
		var drive_power := 1.0 if had_fuel else ShipSystems.RESERVE_THRUST_FRACTION
		var emergency_duration := delta * JUMP_BRAKE / (34.0 * drive_power)
		velocity += basis * _bounded_manual_impulse(basis.transposed() * (drift - velocity), emergency_duration)
		return 0.0
	if speed_hold.enabled:
		return _speed_hold_step(delta, drift, translation, basis)
	var thrust := 1.55 if boost else throttle
	var limit := 1.55 if boost else 1.0
	var requested := Vector3(translation.x, translation.y, -translation.z - thrust)
	var local := requested.limit_length(limit)
	var drive_speed := _cruise_limit(MAX_SPEED)
	if flight_assist:
		var desired := drift + basis * local * drive_speed
		if not had_fuel:
			desired = desired.limit_length(RESERVE_SPEED)
		elif body_fixed:
			desired = desired.limit_length(MAX_SAVED_SPEED - 1.0)
		velocity += basis * _bounded_manual_impulse(basis.transposed() * (desired - velocity), delta * limit)
	else:
		# The flight frame changes instruments and velocity assistance. Free coast is inertial.
		var powered_limit := maxf(velocity.length(), drive_speed * limit)
		var impulse := local * ship.thrust_acceleration(local, mining.ore_hold) * delta
		velocity = (velocity + basis * impulse).limit_length(powered_limit)
	return requested.length()


func _bounded_manual_impulse(requested: Vector3, duration: float) -> Vector3:
	if duration <= 0.0:
		return Vector3.ZERO
	var limits := ship.thrust_acceleration(requested, mining.ore_hold) * duration
	return (requested / limits).limit_length() * limits


func _speed_hold_step(delta: float, drift: Vector3, translation: Vector3, basis: Basis) -> float:
	var facing := -basis.z
	var lateral := Vector2(translation.x, translation.y).limit_length()
	var speed_limit := _cruise_limit(MAX_SPEED)
	if not lateral.is_zero_approx():
		var command := Vector3(lateral.x, lateral.y, 0.0)
		if flight_assist:
			var actual := basis.transposed() * (velocity - drift)
			var change := command * speed_limit - Vector3(actual.x, actual.y, 0.0)
			velocity += basis * _bounded_manual_impulse(change, lateral.length() * delta)
		else:
			velocity += basis * (command * ship.thrust_acceleration(command, mining.ore_hold) * delta)
	var reachable := minf(SpeedHold.LIMIT, speed_limit)
	var wanted := clampf(speed_hold.setpoint, -reachable, reachable)
	var projected := SpeedHold.projected_speed(velocity, drift, facing)
	var direction := Vector3.FORWARD if wanted >= projected else Vector3.BACK
	var acceleration := ship.thrust_acceleration(direction, mining.ore_hold).z
	var authority := acceleration * sqrt(maxf(0.0, 1.0 - lateral.length_squared()))
	var correction := speed_hold.speed_delta(velocity, drift, facing, authority, delta, speed_limit)
	# A sub-precision correction (e.g. 6.1 m/s stored in Vector3) cannot
	# change speed but would otherwise trigger minimum fuel burn every tick.
	if absf(wanted - projected) < 0.00001:
		correction = 0.0
	velocity = (velocity + facing * correction).limit_length(MAX_SAVED_SPEED - 1.0)
	return Vector2(lateral.length(), absf(correction) / (acceleration * delta)).length()


func _cruise_limit(speed_with_fuel: float) -> float:
	return speed_with_fuel * ship.speed_factor() if ship.fuel > 0.0 else minf(speed_with_fuel, RESERVE_SPEED)


func _acceleration_limit(acceleration: float) -> float:
	return acceleration * ship.thrust_acceleration(Vector3.FORWARD, mining.ore_hold).z / 34.0


func _blocked(point: Vector3, sector_id := -1, epoch := -1.0, progress: RefCounted = null, atlas: RefCounted = null) -> bool:
	return _obstacle_at(point, sector_id, epoch, progress, atlas) >= 0


func _obstacle_at(point: Vector3, sector_id := -1, epoch := -1.0, progress: RefCounted = null, atlas: RefCounted = null) -> int:
	var history := expedition if progress == null else progress
	for index: int in Catalog.targets_for(system_id if sector_id < 0 else sector_id):
		if _site_available(index, history, atlas) and _inside_hull(point, index, epoch):
			return index
	if sector_id < 0 and _flyby_site >= 0 and _inside_hull(point, _flyby_site, epoch):
		return _flyby_site
	return -1


func _inside_hull(point: Vector3, index: int, epoch := -1.0, fixed_surface := false) -> bool:
	var center: Vector3 = target_position(index) if epoch < 0.0 else Orbit.sample(index, epoch).position
	var relative := point - center
	if Ground.is_port(index):
		var geometry_epoch := orbit_time if epoch < 0.0 else epoch
		var orientation := Ground.basis(index, 0.0 if fixed_surface else geometry_epoch)
		if fixed_surface:
			var host: Vector3 = Orbit.sample(Ground.body(index), geometry_epoch).position
			relative = point - (host + Ground.anchor_offset(index, 0.0))
		return Ground.local_hull(index, orientation.transposed() * relative)
	if Catalog.is_star(index):
		var clearance := Catalog.stellar_clearance(index)
		return relative.length_squared() < clearance * clearance
	if Catalog.is_gas_giant(index):
		var pressure_radius := float(Catalog.site(index).radius)
		return relative.length_squared() < pressure_radius * pressure_radius
	if Catalog.is_mine_site(index):
		var outer := float(Catalog.site(index).radius) * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
		var distance_squared := relative.length_squared()
		if distance_squared >= outer * outer:
			return false
		if distance_squared < 0.0001:
			return true
		var direction := relative.normalized()
		if not fixed_surface:
			direction = Terrain.spin_basis(index, orbit_time if epoch < 0.0 else epoch).transposed() * direction
		var radius := Terrain.radius_at(index, direction) + Terrain.CONTACT_CLEARANCE - 0.025
		return distance_squared < radius * radius
	var angle := station_angle(index)
	if epoch >= 0.0:
		angle += (epoch - orbit_time) * float(Catalog.site(index).spin)
	return StationHull.contains(index, relative.rotated(Vector3.BACK, -angle))


func _hatch_obstacle_between(from: Vector3, to: Vector3, previous_epoch: float) -> int:
	for port: int in local_ports():
		var ground := Ground.is_port(port)
		if ground and not Ground.is_hangar(port):
			continue
		var destination := docking_position(port)
		if to.distance_squared_to(destination) > 400.0:
			continue
		var frame_now := Ground.basis(port, orbit_time) if ground else Basis.IDENTITY
		var hatch := Vector3.BACK * DockAccess.HATCH_AXIS_OFFSET
		var end := frame_now.transposed() * (to - destination) - hatch
		if end.z > StationHull.MAX_HULL_REACH:
			continue
		var earlier: Dictionary = Orbit.sample(port, previous_epoch)
		var frame_before := Ground.basis(port, previous_epoch) if ground else Basis.IDENTITY
		var earlier_center: Vector3 = earlier.position + frame_before.z * float(Catalog.site(port).pad_offset)
		var start := frame_before.transposed() * (from - earlier_center) - hatch
		if start.z < -StationHull.MAX_HULL_REACH or start.z < end.z:
			continue
		var shape := StationHull.half_extents(ship.hull_id, gear_extension)
		if StationHull.hatch_blocked(start, end, frame_now.transposed() * attitude(), shape, dock_access.status(port, orbit_time).ready):
			return port
	return -1



func _outside_rotating_surface(point: Vector3, site: int, epoch: float) -> Vector3:
	var center: Vector3 = Orbit.sample(site, epoch).position
	if Ground.is_port(site):
		var platform := Ground.basis(site, epoch)
		var local := platform.transposed() * (point - center)
		var ceiling := Ground.HANGAR_TOP if Ground.is_hangar(site) else Ground.DECK_HEIGHT
		local.z = maxf(local.z, ceiling + 0.5)
		var repaired := center + platform * local
		return center + platform.z * 12.0 if _inside_hull(repaired, Ground.body(site), epoch) else repaired
	var outward := (point - center).normalized()
	if outward.is_zero_approx():
		outward = _surface_axis(site, epoch)
	var direction := Terrain.spin_basis(site, epoch).transposed() * outward
	var radius := Terrain.radius_at(site, direction) + Terrain.CONTACT_CLEARANCE + 0.5
	return center + outward * radius

func _autopilot_step(delta: float) -> void:
	boost = false
	var star_run := Catalog.is_star(target)
	var gas_run := Catalog.is_gas_giant(target)
	var scoop_run := star_run or gas_run
	# A calibration reading requires <= 5 m/s relative to the giant itself.
	# Restore the normal tangent approach as soon as the measurement is recorded.
	var calibration := gas_run and _operations.needs_giant_calibration(target)
	var fuel_pass := scoop_run and ship.hydrogen_scoop and not calibration
	var mining_site := Catalog.is_mine_site(target)
	var port_run := Catalog.is_port(target)
	var ground := Ground.is_port(target)
	var needs_clearance := port_run and (not ground or Ground.is_hangar(target))
	var target_radius := Catalog.stellar_clearance(target) if star_run else float(Catalog.site(target).radius)
	var atmosphere := Atmosphere.profile(target)
	var bypass_radius := target_radius + float(atmosphere.height) if gas_run else target_radius
	var center := target_position(target)
	var gate := target_gate(target)
	var surface_frame := Ground.basis(target, orbit_time) if ground else Terrain.spin_basis(target, orbit_time)
	var installation := _installation_direction(target)
	var remote_landing := installation != Vector3.ZERO
	var landing_normal := surface_frame.z
	if remote_landing:
		var outward := surface_frame * installation
		landing_normal = surface_frame * Terrain.normal(target, installation)
		var guide_up := Vector3.RIGHT if absf(outward.y) > 0.95 else Vector3.UP
		surface_frame = Basis.looking_at(-outward, guide_up)
	var rotates := Terrain.spin_rate(_surface_body(target)) > 0.0
	var drift := surface_velocity(target, gate)
	var relative := position - center
	var approach_offset := surface_frame.transposed() * relative
	var waypoint := gate
	var max_speed := 118.0
	var aim := -landing_normal
	var waiting_for_port := false
	var retreating := false
	if needs_clearance and _approach_committed and not dock_access.status(target, orbit_time).ready:
		_approach_committed = false
		retreating = true
	elif needs_clearance and not _approach_committed:
		var corridor := surface_frame.transposed() * (position - docking_position(target))
		var hatch_limit := DockAccess.HATCH_AXIS_OFFSET if ground else HULL_Z
		retreating = corridor.z >= -0.8 and corridor.z < hatch_limit and Vector2(corridor.x, corridor.y).length_squared() <= DockAccess.HATCH_RADIUS * DockAccess.HATCH_RADIUS

	if _departure_leg == 0 and not _approach_committed and position.distance_to(gate) < 3.4 and velocity.distance_to(drift) < 7.0:
		if needs_clearance and not dock_access.status(target, orbit_time).ready:
			dock_clearance_action()
			waiting_for_port = true
		else:
			_approach_committed = true

	if retreating:
		autopilot_phase = "Отход от закрытого створа"
		max_speed = 24.0
	elif waiting_for_port:
		autopilot_phase = "Ожидание допуска"
		_match_target_roll(delta)
	elif _approach_committed:
		if scoop_run:
			waypoint = target_contact(target)
			max_speed = 30.0 if gas_run else 32.0
			autopilot_phase = "К месту замера" if calibration else "Вход в зону сбора"
		else:
			waypoint = target_contact(target) + landing_normal * 1.8
			drift = surface_velocity(target, waypoint)
			max_speed = 13.0 if mining_site or ground else 19.0
			if mining_site or ground:
				_command_gear(true)
				autopilot_phase = "Посадка" if _gear_locked() else "Выпуск шасси"
			else:
				_command_gear(false)
				autopilot_phase = "Стыковка"
		_match_target_roll(delta)
	else:
		autopilot_phase = "К зоне сбора" if scoop_run else "К створу"
		# Approach a station from the front. The side waypoint keeps a return
		# journey from crossing the station hull from behind.
		var front_clearance := bypass_radius + 22.0 if mining_site or gas_run else 34.0
		var side_clearance := maxf(84.0, bypass_radius + 42.0)
		if ground and approach_offset.z < 34.0:
			waypoint = center + landing_normal * 50.0
			drift = surface_velocity(target, waypoint)
			autopilot_phase = "Над посадочной площадкой"
		elif not ground and approach_offset.z < front_clearance and absf(approach_offset.x) < side_clearance - 7.0:
			var side := 1.0 if approach_offset.x >= 0.0 else -1.0
			waypoint = center + surface_frame * Vector3(side * side_clearance, approach_offset.y, minf(approach_offset.z, front_clearance))
			drift = surface_velocity(target, waypoint)
			autopilot_phase = "Обход объекта"
		elif not ground and approach_offset.z < front_clearance + 6.0:
			var side := 1.0 if approach_offset.x >= 0.0 else -1.0
			waypoint = center + surface_frame * Vector3(side * side_clearance, 0.0, front_clearance + 21.0)
			drift = surface_velocity(target, waypoint)
			autopilot_phase = "Обход объекта"
		if _departure_leg > 0:
			var departure := target_position(_departure_site)
			drift = target_velocity(_departure_site)
			var departure_radius := float(Catalog.site(_departure_site).radius)
			if _departure_axis == Vector3.ZERO:
				var forward_clearance := departure_radius + 30.0 if not Catalog.is_port(_departure_site) else 53.0
				var exit_point := departure + Vector3.BACK * forward_clearance
				var side := 1.0 if center.x >= departure.x else -1.0
				waypoint = exit_point if _departure_leg == 1 else exit_point + Vector3(side * maxf(83, departure_radius + 42.0), 0, 0)
			elif Ground.is_port(_departure_site):
				waypoint = departure + station_axis(_departure_site) * (departure_radius + 48.0)
				drift = surface_velocity(_departure_site, waypoint)
			else:
				waypoint = departure + _departure_axis * (departure_radius * Terrain.MAX_RADIUS_FACTOR + 48.0)
			autopilot_phase = "Выход из зоны объекта"
			max_speed = 36.0
			if position.distance_to(waypoint) < 4.0 and speed_relative_to(_departure_site) < 8.0:
				_departure_leg = 2 if _departure_leg == 1 and _departure_axis == Vector3.ZERO else 0
		else:
			var detour := _star_detour(waypoint, target if star_run else -1)
			if detour != waypoint:
				waypoint = detour
				drift = Vector3.ZERO
				autopilot_phase = "Обход звезды"
				max_speed = 64.0
	var displacement := waypoint - position
	var direction := displacement
	if waypoint == gate and not star_run and _departure_leg == 0 and displacement.length_squared() > 62500.0:
		var meeting_epoch := orbit_time + intercept_time(target)
		var forecast: Vector3 = Orbit.sample(target, meeting_epoch).position
		direction += forecast - center
		if rotates:
			direction += (_approach_axis(target, meeting_epoch) - surface_frame.z) * float(Catalog.site(target).gate_offset)
		drift = Vector3.ZERO
		autopilot_phase = "Перехват движущейся цели"
	if not _approach_committed and _departure_leg == 0:
		var obstacle := _transit_obstacle(direction, max_speed)
		if obstacle >= 0:
			displacement = _transit_waypoint(obstacle, direction) - position
			direction = displacement
			drift = target_velocity(obstacle)
			max_speed = minf(max_speed, 58.0)
			autopilot_phase = "Обход препятствия"
	if not _approach_committed and direction.length_squared() > 0.25:
		aim = direction.normalized()

	var in_gas_layer := gas_run and relative.length_squared() <= bypass_radius * bypass_radius
	if not atmosphere.is_empty() and _departure_leg == 0 and (relative.dot(direction) < 0.0 or in_gas_layer):
		var clearance := maxf(0.0, relative.length() - target_radius - float(atmosphere.height))
		var safe_speed := Atmosphere.safe_entry_speed(target, ship.entry_heat_factor())
		var entry_limit := sqrt(safe_speed * safe_speed + 64.0 * clearance)
		if entry_limit < max_speed:
			max_speed = entry_limit
			autopilot_phase = "Торможение перед входом" if clearance > 0.0 else "Снижение в атмосфере"
	# Finish a collector approach on a tangent. Hold the signed cruise speed
	# with the regular pilot control so braking and manual thrust can override it.
	var passing := _approach_committed and fuel_pass \
		and absf(relative.length() - waypoint.distance_to(center)) < 2.0
	if passing:
		aim = -surface_frame.x
		autopilot_phase = "На курс сбора"
	_point_towards(aim, delta)
	max_speed = _cruise_limit(max_speed)
	var desired_speed := minf(max_speed, minf(sqrt(42.0 * displacement.length()), displacement.length() * 1.6))
	var desired := drift + direction.normalized() * desired_speed
	if passing:
		desired_speed = SCOOP_PASS_SPEED
		desired = target_velocity(target) + aim * desired_speed
	if ship.fuel <= 0.0:
		desired = desired.limit_length(RESERVE_SPEED)
	velocity = velocity.move_toward(desired, _acceleration_limit(42.0) * delta)
	throttle = clampf(desired_speed / (MAX_SPEED * ship.speed_factor()), 0.0, 1.0)
	var pass_ready := passing and forward().dot(aim) > 0.99999 and velocity.distance_to(desired) < 0.05
	var park_ready := not fuel_pass and displacement.length() < 2.0 and speed_relative_to(target) < 3.0
	if _approach_committed and scoop_run and (pass_ready or park_ready):
		set_autopilot(false)
		throttle = 0.0
		if pass_ready:
			speed_hold.set_speed(SCOOP_PASS_SPEED)
			speed_hold.set_enabled(true)
		if calibration:
			_announce("gas_arrival", "Янтарь. Скорость выровнена. В задании нажмите «Записать контрольный проход».")
			return
		var next_step := "Ход %d м/с. Включите сбор H₂." % SCOOP_PASS_SPEED if pass_ready else "Сборщик водорода не установлен."
		_announce("gas_arrival" if gas_run else "star_arrival", "Корабль в зоне сбора «%s». %s" % [target_name(target), next_step])
	elif _approach_committed and not scoop_run:
		var status := selected_dock_status()
		if status.ok and (mining_site or (status.range <= DOCK_AUTO_DISTANCE and status.relative_speed <= DOCK_AUTO_SPEED)):
			if not remote_landing or position.distance_to(target_contact(target)) <= REMOTE_RIG_ACCESS_DISTANCE:
				_arrive(status.direction if remote_landing else Vector3.BACK)


func _patrol_course_step(delta: float) -> void:
	boost = false
	var distance := 0.0
	var waypoint: Vector3 = patrol.status(self).point
	if patrol.phase == Patrol.OUTBOUND:
		waypoint = _star_detour(waypoint)
		var obstacle := _transit_obstacle(waypoint - position, PATROL_CRUISE_SPEED, false)
		if obstacle >= 0:
			waypoint = _transit_waypoint(obstacle, waypoint - position)
		distance = position.distance_to(waypoint)
	var direction := position.direction_to(waypoint)
	if not direction.is_zero_approx():
		_point_towards(direction, delta)
	var cruise := _cruise_limit(PATROL_CRUISE_SPEED)
	var speed_limit := minf(cruise, distance * 0.30)
	velocity = velocity.move_toward(direction * speed_limit, _acceleration_limit(42.0) * delta)
	throttle = speed_limit / MAX_SPEED


func _project_course_step(delta: float) -> void:
	boost = false
	var status := project_navigation_status()
	if not status.has_point or (not status.can_follow and not status.ready):
		project_course = false
		throttle = 0.0
		return
	var point: Vector3 = status.point
	var distance := position.distance_to(point)
	var waypoint := _star_detour(point)
	var obstacle := _transit_obstacle(waypoint - position, PATROL_CRUISE_SPEED, false)
	if obstacle >= 0:
		waypoint = _transit_waypoint(obstacle, waypoint - position)
	var direction := position.direction_to(waypoint)
	if not direction.is_zero_approx():
		_point_towards(direction, delta)
	var cruise := _cruise_limit(PATROL_CRUISE_SPEED)
	var speed_limit := minf(cruise, position.distance_to(waypoint) * 0.34)
	var drift := target_velocity(status.site) if waypoint == point else Vector3.ZERO
	velocity = velocity.move_toward((direction * speed_limit + drift).limit_length(cruise), _acceleration_limit(42.0) * delta)
	throttle = speed_limit / MAX_SPEED
	if status.ready and distance <= 24.0 and velocity.distance_to(drift) < 9.0:
		project_course = false
		throttle = 0.0


func _convoy_course_step(delta: float) -> void:
	boost = false
	var order := convoy_status()
	if not order.can_route or not order.has_point or not order.local:
		_stop_convoy_course()
		return
	var contact: Vector3 = order.point
	var drift: Vector3 = order.point_velocity
	var radial := contact.direction_to(position)
	var escort: bool = order.kind == "escort"
	if escort and drift.length_squared() > 0.25:
		radial = -drift.normalized()
	if radial.is_zero_approx():
		radial = Vector3.BACK
	var spacing := CONVOY_ESCORT_SPACING if escort else CONVOY_AIM_SPACING
	var slot := contact + radial * spacing
	var waypoint := _star_detour(slot)
	var obstacle := _transit_obstacle(waypoint - position, CONVOY_CRUISE_SPEED, false)
	if obstacle >= 0:
		waypoint = _transit_waypoint(obstacle, waypoint - position)
	var detouring := waypoint != slot
	var course := position.direction_to(waypoint)
	var aim := position.direction_to(contact) if not detouring and order.distance <= 350.0 else course
	if not aim.is_zero_approx():
		_point_towards(aim, delta)
	var cruise := _cruise_limit(CONVOY_CRUISE_SPEED)
	var speed_limit := minf(cruise, position.distance_to(waypoint) * 0.56)
	var desired := course * speed_limit
	if not detouring:
		desired += drift
	velocity = velocity.move_toward(desired.limit_length(cruise), _acceleration_limit(42.0) * delta)
	throttle = speed_limit / MAX_SPEED


func _transit_obstacle(course: Vector3, cruise: float, skip_target := true) -> int:
	var speed_limit := _cruise_limit(cruise)
	var duration := course.length() / speed_limit
	var earliest := INF
	var obstacle := -1
	for id: int in local_targets():
		if (skip_target and id == target) or Catalog.is_star(id):
			continue
		var radial := position - target_position(id)
		var relative_course := course - target_velocity(id) * duration
		var travel_squared := relative_course.length_squared()
		if travel_squared < 0.001:
			continue
		var fraction := minf(1.0, -radial.dot(relative_course) / travel_squared)
		if fraction <= 0.0 or fraction >= earliest:
			continue
		var closest := radial + relative_course * fraction
		var clearance := _transit_radius(id) + 30.0
		if closest.length_squared() < clearance * clearance:
			earliest = fraction
			obstacle = id
	return obstacle


func _transit_waypoint(id: int, course: Vector3) -> Vector3:
	var center := target_position(id)
	var radius := _transit_radius(id)
	var outward := (position - center).normalized()
	var side := course.slide(outward)
	if side.length_squared() < 0.001:
		side = Vector3.UP.slide(outward)
		if side.length_squared() < 0.001:
			side = Vector3.RIGHT.slide(outward)
	return center + outward * (radius + 55.0) + side.normalized() * (radius + 58.0)


func _transit_radius(id: int) -> float:
	var radius := float(Catalog.site(id).radius)
	return radius + float(Atmosphere.profile(id).height) if Catalog.is_gas_giant(id) else radius


func _star_detour(waypoint: Vector3, excluded := -1) -> Vector3:
	var course := waypoint - position
	var length_squared := course.length_squared()
	var margin_squared := Catalog.SCOOP_INNER * Catalog.SCOOP_INNER
	var obstacle := -1
	var earliest := INF
	for id: int in Catalog.stars_for(system_id):
		if id == excluded:
			continue
		var center := target_position(id)
		var radial := position - center
		var clearance := maxf(Catalog.SCOOP_INNER + 1.0, Catalog.stellar_clearance(id) + 60.0)
		if radial.length_squared() < margin_squared:
			var exit_axis := Vector3.BACK if radial.is_zero_approx() else radial.normalized()
			return center + exit_axis * clearance
		if length_squared < 0.001:
			continue
		var fraction := clampf(-radial.dot(course) / length_squared, 0.0, 1.0)
		var closest := radial + course * fraction
		if fraction < earliest and closest.length_squared() < margin_squared:
			obstacle = id
			earliest = fraction
	if obstacle < 0:
		return waypoint
	var center := target_position(obstacle)
	var outward := (position - center).normalized()
	var sideways := course.slide(outward)
	if sideways.length_squared() < 0.001:
		sideways = Vector3.RIGHT.slide(outward)
		if sideways.length_squared() < 0.001:
			sideways = Vector3.UP.slide(outward)
	var clearance := maxf(Catalog.SCOOP_INNER + 1.0, Catalog.stellar_clearance(obstacle) + 60.0)
	return center + outward * clearance + sideways.normalized() * 210.0


func _point_towards(direction: Vector3, delta: float) -> void:
	var goal_yaw := atan2(-direction.x, -direction.z)
	var goal_pitch := clampf(asin(clampf(direction.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
	yaw = wrapf(yaw + clampf(angle_difference(yaw, goal_yaw), -MAX_STEER * delta, MAX_STEER * delta), -PI, PI)
	pitch = move_toward(pitch, goal_pitch, MAX_STEER * delta)


func _announce(event: String, message: String) -> void:
	status_event = event
	status_message = message


func _interruptions_at_save() -> Array[String]:
	var interrupted: Array[String] = []
	if autopilot:
		interrupted.append("rig_approach" if _rig_approach else "autopilot")
	if orbit_maneuver:
		interrupted.append("orbit_maneuver")
	if rendezvous_active:
		interrupted.append("rendezvous")
	if patrol_course:
		interrupted.append("patrol_course")
	if project_course:
		interrupted.append("project_course")
	if convoy_course:
		interrupted.append("convoy_course")
	if dock_roll_sync >= 0:
		interrupted.append("dock_roll_sync")
	if jump_seconds_left > 0.0 and _jump_transit_duration <= 0.0:
		interrupted.append("unpaid_jump_charge")
	if scooping:
		interrupted.append("scoop")
	if time_scale > 1:
		interrupted.append("time_scale")
	return interrupted


func interrupt_for_background() -> void:
	var interrupted := _interruptions_at_save()
	boost = false
	if interrupted.is_empty():
		return
	if _has_powered_assist(interrupted):
		throttle = 0.0
	set_autopilot(false)
	cancel_jump()
	_reset_scoop()
	reset_time_scale()
	_announce("flight_background_interruptions", "После возврата остановлены временные режимы (%s). Их можно включить снова." % _interruption_names(interrupted))


static func _has_powered_assist(interrupted: Array[String]) -> bool:
	return interrupted.any(func(mode: String) -> bool: return mode in POWERED_ASSISTS)


static func _interruption_names(interrupted: Array[String]) -> String:
	var names := PackedStringArray()
	for mode: String in interrupted:
		names.append(str(INTERRUPTED_LABELS[mode]))
	return ", ".join(names)


func snapshot() -> Dictionary:
	_refresh_flyby(false)
	var facing := _flight_orientation()
	frame.reference_site(self)
	var interrupted := _interruptions_at_save()
	var powered := _has_powered_assist(interrupted)
	var transit := {}
	if _jump_transit_duration > 0.0:
		transit = {"remaining": jump_seconds_left, "duration": _jump_transit_duration,
			"fare": _jump_paid_fare, "pricing": _jump_paid_pricing}
		if _jump_requested >= 0:
			transit["requested"] = _jump_requested
	# Pilot markets contain only discovered stations. Until first contact
	# the automated exchange owns the remote warehouse delta separately.
	var ports := market.snapshot()
	var exchange := {}
	var hive_key := str(Diplomacy.HUB)
	if ports.has(hive_key) and not cartography.discovered(Catalog.THARGOID_SYSTEMS[0]):
		exchange = ports[hive_key]
		ports.erase(hive_key)
	var state := {
		"schema": SAVE_SCHEMA,
		"position": [position.x, position.y, position.z],
		"velocity": [velocity.x, velocity.y, velocity.z],
		"yaw": yaw, "pitch": pitch, "roll": roll, "elapsed": elapsed,
		"orientation": [facing.x, facing.y, facing.z, facing.w], "flight_assist": flight_assist,
		"orbit_time": orbit_time, "time_paused": time_paused,
		"throttle": 0.0 if powered else throttle, "docked": docked, "target": target,
		"dock_access": dock_access.snapshot(),
		"departure_requested": _departure_requested, "departure_seconds": _departure_seconds,
		"credits": credits, "deliveries": deliveries,
		"contract_stage": contract_stage, "contract_origin": contract_origin,
		"contract_issuer": _contract_issuer,
		"contract_destination": contract_destination,
		"contract_route_id": contract_route_id, "contract_leg": contract_leg,
		"landed_site": landed_site, "planned_target": planned_target, "flyby_site": _flyby_site, "mining": mining.snapshot(thargoids.mined),
		"landing_direction": [landing_direction.x, landing_direction.y, landing_direction.z],
		"surface_eva": _eva.snapshot(),
		"surface_outpost": _outpost.snapshot(),
		"gear_extension": gear_extension, "gear_deployed": gear_deployed,
		"ship": ship.snapshot(), "ship_hangar": _ship_hangar.snapshot(), "military_drive": ship.military_snapshot(),
		"player_transport": _player_transport.snapshot(),
		"market": ports, "hive_exchange": exchange, "freight": freight.snapshot(), "supply_network": supply_network.snapshot(),
		"piracy": piracy.snapshot(), "thargoids": thargoids.snapshot(),
		"diplomacy": diplomacy.snapshot(), "first_contact": first_contact.snapshot(),
		"market_contacts": market.hidden_snapshot(),
		"system_id": system_id, "jump_target": jump_target, "jump_route": _jump_route.duplicate(),
		"jump_transit": transit,
		"patrol": patrol.snapshot(), "star_heat": star_heat, "entry_heat": entry_heat,
		"expedition": expedition.snapshot(), "factions": factions.snapshot(),
		"faction_strategy": _faction_strategy.snapshot(),
		"interstate_industry": _interstate_industry.snapshot(),
		"industry_order": {"id": _industry_order_id, "settled": _industry_order_settled, "source": _industry_order_source},
		"interstate_procurement": _interstate_procurement.snapshot(),
		"industrial_development": _development.snapshot(),
		"industrial_exports": _industrial_exports.snapshot(),
		"industrial_power_supply": _industrial_power.snapshot(),
		"pilot_power_tender": _pilot_power_tender.snapshot(), "trade_ledger": _trade_ledger.snapshot(),
		"state_finance": _state_finance.snapshot(),
		"convoy_order": convoy_order.snapshot(),
		"passengers": passengers.snapshot(),
		"crew": crew.snapshot(),
		"galaxy_layout": 1 if legacy_galaxy() else 2,
		"cartography": cartography.snapshot(), "frame": frame.snapshot(), "customs": customs.snapshot(),
		"port_account": _port_account.snapshot(), "civic": _civic.snapshot(),
		"missing_person": _missing_person.snapshot(),
		"reconnaissance": _reconnaissance.snapshot(),
		"operations": _operations.snapshot(),
		"remote_rig": _rig_fleet.units[0].snapshot(), "rig_fleet": _rig_fleet.snapshot(),
		"orbital_mining": orbital_mining.snapshot(),
		"surface_processor": _processor.snapshot(),
		"cargo_pods": _cargo_pods.snapshot(),
		"hyperspace": _hyperspace.snapshot(),
		"combat": combat.snapshot(),
		"turret_batteries": _turrets.snapshot(),
		"escape": _escape.snapshot(system_id),
		"maintenance": _maintenance.snapshot(),
		"targeting": _targeting.snapshot(self),
		"law": _law.snapshot(),
		"navigation_computer": navigation_computer_fitted,
		"missile_telemetry": missile_telemetry_fitted,
		"ambient": ambient.snapshot(), "career": career.snapshot(),
		"story": story.snapshot(), "story_finale": story.finale_snapshot(), "news": news.snapshot(), "periodicals": _periodicals.snapshot(),
		"speed_hold": speed_hold.snapshot(),
		"resume": {"interrupted": interrupted, "patrol_clock": patrol.combat_clock(), "convoy_clock": convoy_order.combat_clock()},
	}
	if _contract_started_at >= 0.0:
		state["contract_started_at"] = _contract_started_at
	if local_gravity:
		state["local_gravity"] = true
		if dos_coast != null:
			state["dos_coast"] = dos_coast.snapshot(position, velocity, orbit_time)
	if watch_calendar:
		state["watch_calendar"] = true
	if Catalog.system(system_id).has("dos_frames"):
		state["dos_frames"] = 1
	if ship.dos_model >= 0:
		state["dos_excess"] = maxi(0, -dos_free_mass(ship.dos_model, ship.dos_drive))
	if not _dos_commander.is_empty():
		state["dos_commander"] = commander_record()
	var turner := _turner.snapshot()
	if not turner.is_empty():
		state["turner"] = turner
	var orders := _assignments.snapshot()
	if not orders.is_empty():
		state["dos_assignments"] = orders
	var race := _race.snapshot()
	if not race.is_empty():
		state["wiccan_ware"] = race
	for entry in [["pilot_roster", roster], ["guild", guild], ["trade_director", director], ["underworld", underworld],
			["territory", territory], ["cartels", piracy.cartels], ["company", company], ["hive_council", hive_council]]:
		var payload: Dictionary = entry[1].snapshot()
		if not payload.is_empty():
			state[entry[0]] = payload
	var lunar := expedition.lunar.snapshot()
	if not lunar.is_empty():
		state["lunar_outpost"] = lunar
	return state


# Only newly introduced geometry may displace a valid old flight. Test the
# approach point against its parent, neighbouring bodies and any active flyby.
func _dos_clearance(obstacle: int, system: int, epoch: float, visitor: int, progress: RefCounted, atlas: RefCounted) -> Dictionary:
	var sample := Orbit.sample(obstacle, epoch)
	var distance := float(Catalog.site(obstacle).gate_offset)
	var axis := Ground.basis(obstacle, epoch).z if Ground.is_port(obstacle) else _surface_axis(obstacle, epoch)
	if Catalog.is_star(obstacle):
		distance = maxf(distance, Catalog.SCOOP_OUTER + 12.0)
	for direction: Vector3 in [axis, -axis, Vector3.UP, Vector3.DOWN, Vector3.RIGHT, Vector3.LEFT]:
		var point: Vector3 = sample.position + direction * distance
		if _blocked(point, system, epoch, progress, atlas) or (visitor >= 0 and _inside_hull(point, visitor, epoch)):
			continue
		return {"position": point, "velocity": sample.velocity}
	return {}


func restore(state: Dictionary) -> bool:
	if not _integer(state.get("schema"), 1, SAVE_SCHEMA):
		return false
	var schema := int(state.schema)
	var restored_commander := {}
	if state.has("dos_commander"):
		if schema < 75:
			return false
		restored_commander = CommanderRecord.normalize(state.dos_commander)
		if restored_commander.is_empty():
			return false
	for setting: String in ["local_gravity", "watch_calendar"]:
		if state.has(setting) and (schema < 74 or not state[setting] is bool):
			return false
	var pre_dos_sites := schema < 89
	var pre_settlements := schema < 74
	var pre_recursive_moon := schema < 73
	var pre_red_family := schema < 72
	var pre_rocky_moon := schema < 71
	var pre_lunar_freight := schema < 69
	var pre_lunar_outpost := schema < 68
	var pre_streamed_gas_moon := schema < 66
	var pre_streamed_gas := schema < 65
	var pre_timed_courier := schema < 64
	var pre_planetary_freight := schema < 63
	var pre_streamed_surface_ports := schema < 62
	var pre_flyby := schema < 61
	var pre_streamed_ports := schema < 60
	var pre_streamed_companions := schema < 59
	var pre_streamed_moons := schema < 58
	var pre_extended := schema < 56
	var pre_reach := schema < 51
	if schema >= 51 and not state.get("navigation_computer") is bool:
		return false
	var restored_navigation_computer := true if schema < 51 else bool(state.navigation_computer)
	if schema >= 53 and not state.get("missile_telemetry") is bool:
		return false
	var restored_missile_telemetry := restored_navigation_computer if schema < 53 else bool(state.missile_telemetry)
	var pre_assortment := schema < 49
	var pre_rich_systems := schema < 48
	var pre_atlas := schema < 47
	var pre_expanded_galaxy := schema < 46
	var pre_lazur_spin := schema < 45
	var pre_resume := schema < 44
	var pre_news := schema < 43
	var pre_story := schema < 42
	var pre_career := schema < 41
	var pre_ambient_traffic := schema < 40
	var pre_speed_hold := schema < 39
	var pre_ground_ports := schema < 38
	var pre_combat := schema < 37
	var pre_jump_drive := schema < 36
	var pre_calendar := schema < 35
	var pre_fuel_equipment := schema < 34
	var pre_orbital_mining := schema < 33
	var pre_remote_rig := schema < 32
	var pre_customs := schema < 31
	var pre_frames := schema < 30
	var pre_rotation := schema < 29
	var pre_binary := schema < 28
	var pre_procedural := schema < 27
	var pre_cartography := schema < 26
	var pre_shipyard := schema < 25
	var pre_crew := schema < 24
	var pre_passengers := schema < 23
	var pre_departure := schema < 22
	var pre_dock_access := schema < 21
	var pre_dual_fuel := schema < 20
	var pre_gear := schema < 19
	var pre_frontier_freight := schema < 18
	var pre_jump_route := schema < 17
	var pre_freight := schema < 16
	var pre_heat_shield := schema < 15
	var pre_entry := schema < 14
	var pre_navigation := schema < 13
	var pre_convoy_orders := schema < 12
	var pre_thermal := schema < 11
	var pre_expansion := schema < 10
	var pre_traffic := schema < 9
	var pre_economy := schema < 8
	var pre_surface := schema < 7
	var pre_galaxy := schema < 5
	var pre_fuel := schema < 4
	var pre_sector := schema < 3
	if not pre_thermal and not _number(state.get("star_heat"), 0.0, 100.0):
		return false
	if not pre_entry and not _number(state.get("entry_heat"), 0.0, 100.0):
		return false
	if not pre_navigation and not state.get("flight_assist") is bool:
		return false
	if not pre_calendar and not state.get("time_paused") is bool:
		return false
	var restored_epoch := 0.0
	if schema >= 6:
		if not _number(state.get("orbit_time"), 0.0, 3155760000.0):
			return false
		restored_epoch = float(state.orbit_time)
	var restored_development := IndustrialDevelopment.new()
	if schema >= 88 and not restored_development.restore(state.get("industrial_development"), restored_epoch):
		return false
	var restored_finance := StateFinance.new()
	var restored_industry := InterstateIndustry.new()
	var restored_procurement := InterstateProcurement.new()
	var restored_exports := IndustrialExports.new()
	var restored_power := IndustrialPowerSupply.new()
	var restored_tender := PilotPowerTender.new()
	var restored_ledger := TradeLedger.new()
	var restored_order_id := 0
	var restored_order_settled := false
	var restored_order_source := -1
	if schema >= 83:
		var carrier: Variant = state.get("interstate_procurement")
		if not carrier is Dictionary or carrier.is_empty() or not restored_procurement.restore(carrier, restored_epoch):
			return false
	else:
		restored_procurement.activate(restored_epoch)
	if schema >= 84 and not restored_exports.restore(state.get("industrial_exports"), restored_epoch, schema < 85, restored_development.consumed):
		return false
	if schema >= 85 and not restored_power.restore(state.get("industrial_power_supply"), restored_epoch):
		return false
	if schema >= 86 and (not restored_tender.restore(state.get("pilot_power_tender"), restored_epoch) \
			or not restored_ledger.restore(state.get("trade_ledger"), restored_epoch)):
		return false
	if schema >= 82:
		var order: Variant = state.get("industry_order")
		if not order is Dictionary or order.size() != (3 if schema >= 83 else 2) or not _integer(order.get("id"), 0, 10000000) \
				or not order.get("settled") is bool or (int(order.id) == 0 and order.settled):
			return false
		if not restored_finance.restore(state.get("state_finance"), restored_epoch, restored_exports.duties_paid(),
				restored_power.duties_paid() + restored_tender.duties_paid(), schema >= 87,
				restored_development.mine_net(restored_procurement.status(restored_epoch)),
				restored_development.factory_net(restored_exports.snapshot())) \
				or not restored_industry.restore(state.get("interstate_industry"), restored_epoch):
			return false
		restored_order_id = int(order.id)
		restored_order_settled = bool(order.settled)
		if schema >= 83:
			if not _integer(order.get("source"), -1, Catalog.FRINGE_SECOND_PORT) \
					or (int(order.source) not in INDUSTRY_SOURCES if restored_order_id > 0 else int(order.source) != -1):
				return false
			restored_order_source = int(order.source)
		elif restored_order_id > 0:
			restored_order_source = INDUSTRY_SOURCE
		var player_completed := restored_order_id if restored_order_settled else maxi(0, restored_order_id - 1)
		var carrier_completed := restored_procurement.completed()
		var carrier_loaded := restored_procurement.loaded()
		var completed := player_completed + carrier_completed
		var authority: Dictionary = restored_finance.status(restored_epoch).treasuries[INDUSTRY_AUTHORITY]
		var expected := _industry_reference(completed) if completed > 0 else ""
		if restored_industry.active() != (restored_order_id > 0 or carrier_completed > 0 or carrier_loaded > 0) \
				or int(restored_procurement.status(restored_epoch).received) != carrier_completed * (INDUSTRY_GROSS - INDUSTRY_DUTY) \
				or authority.last_reference != expected \
				or int(authority.payouts) != completed * INDUSTRY_GROSS or int(authority.tariffs) != completed * INDUSTRY_DUTY \
				or int(restored_industry.snapshot().get("ore_received", 0)) != completed * INDUSTRY_LOT:
			return false
		var pending_lots := int(restored_order_id > player_completed) + int(carrier_loaded > 0)
		if pending_lots > 0:
			var factory := restored_industry.status(null, restored_epoch)
			if int(factory.ore) + pending_lots * INDUSTRY_LOT > int(factory.ore_capacity) \
					or int(authority.balance) < INDUSTRY_GROSS * pending_lots - INDUSTRY_DUTY * (pending_lots - 1):
				return false
	if restored_exports.dispatched() + restored_development.local_sales > restored_industry.produced_units() \
			or (restored_development.rounds == 0 and restored_power.reinvested_units() > 0) \
			or restored_power.reinvested_units() * InterstateIndustry.OUTPUT_PER_BATCH > restored_exports.completed() * IndustrialExports.LOT + restored_development.local_sales \
			or (not restored_industry.active() and (restored_power.loaded() > 0 or restored_power.completed() > 0
				or restored_tender.pending() or restored_tender.completed() > 0)):
		return false
	if schema >= 86:
		var ore_player := restored_order_id if restored_order_settled else maxi(0, restored_order_id - 1)
		var ore_npc := restored_procurement.completed()
		var circuits := restored_exports.status(null, restored_epoch, restored_industry.produced_units())
		var power := restored_power.status(null, restored_epoch, false)
		var tender := restored_tender.status(restored_epoch)
		if not restored_ledger.fits_history({
			"ore_player": _trade_history_limit(ore_player, ore_player, ore_player * INDUSTRY_GROSS, ore_player * INDUSTRY_DUTY),
			"ore_npc": _trade_history_limit(ore_npc, ore_npc, ore_npc * INDUSTRY_GROSS, ore_npc * INDUSTRY_DUTY),
			"circuits_npc": _trade_history_limit(circuits.completed, circuits.completed, circuits.paid, circuits.duties_paid),
			"power_npc": _trade_history_limit(power.completed, power.completed, power.paid, power.duties_paid),
			"power_player": _trade_history_limit(tender.id, tender.completed, int(tender.completed) * PilotPowerTender.GROSS, tender.duties_paid),
		}):
			return false
		var paid_tenders := {}
		for receipt: Dictionary in restored_tender.snapshot().receipts:
			paid_tenders[int(receipt.id)] = float(receipt.at)
		for row: Dictionary in restored_ledger.status("power_player").rows:
			if absf(float(paid_tenders.get(int(row.sequence), -1.0)) - float(row.epoch)) > InterstateIndustry.CLOCK_TOLERANCE:
				return false
	if schema < 84 and restored_industry.produced_units() >= IndustrialExports.LOT:
		restored_exports.wake(restored_epoch)
	var restored_system := Catalog.HOME_SYSTEM
	var restored_jump := -1
	var systems := Catalog.PRE_REACH_SYSTEM_COUNT if pre_reach else Catalog.SYSTEM_COUNT
	if pre_atlas:
		systems = Catalog.PRE_ATLAS_SYSTEM_COUNT
	if pre_expanded_galaxy:
		systems = Catalog.PRE_EXPANDED_SYSTEM_COUNT
	if not pre_galaxy:
		if pre_binary:
			systems = Catalog.PRE_BINARY_SYSTEM_COUNT
		if pre_procedural:
			systems = Catalog.AUTHORED_SYSTEM_COUNT
		if pre_expansion:
			systems = Catalog.PRE_TRAFFIC_SYSTEM_COUNT if pre_traffic else Catalog.CORE_SYSTEM_COUNT
		var system_limit := systems if pre_extended else Catalog.SYSTEM_ID_LIMIT
		if not _integer(state.get("system_id"), 0, system_limit - 1) or not _integer(state.get("jump_target"), -1, system_limit - 1):
			return false
		restored_system = int(state.system_id)
		restored_jump = int(state.jump_target)
		if restored_jump >= 0 and restored_system == restored_jump:
			return false
	for key in ["position", "velocity"]:
		if not state.get(key) is Array or state[key].size() != 3:
			return false
		var limit := 10000000.0 if key == "position" else MAX_SAVED_SPEED
		for item in state[key]:
			if not _number(item, -limit, limit):
				return false
	var pitch_limit := LEGACY_MAX_PITCH if pre_navigation else MAX_PITCH
	if not _number(state.get("yaw"), -PI, PI) or not _number(state.get("pitch"), -pitch_limit, pitch_limit):
		return false
	if not _number(state.get("roll"), -PI, PI) or not _number(state.get("elapsed"), 0.0, 3155760000.0):
		return false
	var restored_angles := Vector3(state.pitch, state.yaw, state.roll)
	var restored_orientation := Quaternion.from_euler(restored_angles)
	if not pre_navigation:
		var encoded: Variant = state.get("orientation")
		if not encoded is Array or encoded.size() != 4:
			return false
		for component in encoded:
			if not _number(component, -1.0, 1.0):
				return false
		var saved := Quaternion(encoded[0], encoded[1], encoded[2], encoded[3])
		if absf(saved.length_squared() - 1.0) > 0.0001:
			return false
		if absf(saved.dot(restored_orientation)) < 0.9999:
			return false
		restored_orientation = saved
	if not _number(state.get("throttle"), 0.0, 1.0):
		return false
	var site_count := Catalog.PRE_REACH_DESTINATION_COUNT if pre_reach else Catalog.DESTINATION_COUNT
	if pre_atlas:
		site_count = Catalog.PRE_ATLAS_DESTINATION_COUNT
	if pre_rich_systems and not pre_atlas:
		site_count = Catalog.PRE_RICH_SYSTEMS_DESTINATION_COUNT
	if pre_expanded_galaxy:
		site_count = Catalog.PRE_EXPANDED_DESTINATION_COUNT
	if pre_ground_ports:
		site_count = Catalog.PRE_GROUND_DESTINATION_COUNT
	if pre_expansion:
		site_count = Catalog.PRE_EXPANSION_DESTINATION_COUNT
	if pre_binary and not pre_expansion:
		site_count = Catalog.PRE_BINARY_DESTINATION_COUNT
	if pre_procedural and not pre_expansion:
		site_count = Catalog.AUTHORED_DESTINATION_COUNT
	if pre_dual_fuel and not pre_expansion:
		site_count = Catalog.PRE_GAS_DESTINATION_COUNT
	if pre_traffic:
		site_count = Catalog.PRE_TRAFFIC_DESTINATION_COUNT
	if pre_surface:
		site_count = Catalog.PRE_SURFACE_DESTINATION_COUNT
	if pre_galaxy:
		site_count = schema + 1 if pre_sector else (Catalog.SITE_COUNT if pre_fuel else Catalog.TARGET_COUNT)
	var site_limit := site_count
	if not pre_extended:
		if pre_streamed_moons:
			site_limit = Catalog.FIRST_STREAMED_MOON_SITE
		elif pre_streamed_companions:
			site_limit = Catalog.FIRST_STREAMED_COMPANION_SITE
		elif pre_streamed_ports:
			site_limit = Catalog.FIRST_STREAMED_PORT_SITE
		elif pre_flyby:
			site_limit = Catalog.FIRST_FLYBY_SITE
		elif pre_streamed_surface_ports:
			site_limit = Catalog.FIRST_STREAMED_SURFACE_PORT_SITE
		elif pre_streamed_gas:
			site_limit = Catalog.FIRST_STREAMED_GAS_GIANT_SITE
		elif pre_streamed_gas_moon:
			site_limit = Catalog.FIRST_STREAMED_GAS_MOON_SITE
		elif pre_lunar_outpost:
			site_limit = Catalog.LUNAR_OUTPOST_PORT
		elif pre_rocky_moon:
			site_limit = Catalog.LUNAR_OUTPOST_PORT + 1
		elif pre_red_family:
			site_limit = Catalog.FIRST_STREAMED_RED_FAMILY_SITE
		elif pre_recursive_moon:
			site_limit = Catalog.FIRST_RECURSIVE_MOON_SITE
		elif pre_settlements:
			site_limit = Catalog.FIRST_SETTLEMENT_SITE
		elif schema < 80:
			site_limit = Catalog.FIRST_STRATEGY_PORT_SITE
		elif pre_dos_sites:
			site_limit = Catalog.FIRST_DOS_SITE
		elif schema < 92:
			site_limit = Catalog.FIRST_THARGOID_SITE
		elif schema < 94:
			site_limit = Catalog.FIRST_STORY_SITE
		elif schema < 96:
			site_limit = Catalog.FIRST_TERRITORY_SITE
		else:
			site_limit = Catalog.SITE_ID_LIMIT
	if not _integer(state.get("docked"), -1, site_limit - 1) or (int(state.docked) >= 0 and not Catalog.is_port(int(state.docked))):
		return false
	var contract_limit := site_count if pre_timed_courier else site_limit
	for field in ["contract_origin", "contract_destination"]:
		if not _integer(state.get(field), -1, contract_limit - 1):
			return false
		if int(state[field]) >= 0 and not Catalog.is_port(int(state[field])):
			return false
	if not _integer(state.get("target"), 0, site_limit - 1) or not _integer(state.get("contract_stage"), 0, 2 if pre_timed_courier else CONTRACT_EXPIRED):
		return false
	var restored_expedition := Expedition.new()
	var restored_factions := FactionFronts.new()
	var restored_strategy := FactionStrategy.new()
	if schema < 80:
		if not restored_strategy.configure(Catalog.strategy_colonies(), restored_epoch):
			return false
	elif not restored_strategy.restore(state.get("faction_strategy"), Catalog.strategy_colonies(), restored_epoch):
		return false
	if not restored_development.valid_commissions(restored_strategy):
		return false
	var restored_thargoids := Thargoids.new()
	if schema < 92:
		restored_thargoids.begin(restored_epoch)
	elif not restored_thargoids.restore(state.get("thargoids"), restored_epoch):
		return false
	restored_expedition.civilization = restored_thargoids
	var restored_territory := Territory.new()
	if schema >= 96 and not restored_territory.restore(state.get("territory", {}), restored_epoch, null, []):
		return false
	restored_factions.territory = restored_territory
	restored_expedition.territory = restored_territory
	restored_factions.civilization = restored_thargoids
	restored_expedition.bind_strategy(restored_strategy)
	restored_factions.bind_strategy(restored_strategy)
	var restored_convoy_order := ConvoyOrders.new()
	var restored_passengers := Passengers.new()
	var restored_crew := Crew.new()
	var restored_cartography := Cartography.new()
	var restored_frame := FlightFrame.new()
	var restored_customs := Customs.new()
	if not pre_customs and not restored_customs.restore(state.get("customs"), restored_epoch, pre_assortment, schema < 52):
		return false
	if not pre_expansion:
		if not restored_expedition.restore(state.get("expedition")) \
			or not restored_factions.restore(state.get("factions"), pre_thermal, pre_convoy_orders, not pre_lunar_outpost, restored_epoch):
			return false
		if state.has("lunar_outpost"):
			if pre_lunar_outpost or not restored_expedition.lunar.restore(state.lunar_outpost, restored_epoch):
				return false
		for system in FactionFronts.FRONTIER_SYSTEMS:
			if restored_expedition.commissioned(system) != (restored_factions.owner(system) >= 0):
				return false
		if restored_expedition.lunar.commissioned() \
			and not restored_expedition.lunar.calendar_matches(restored_factions.system_state(Catalog.LUNAR_OUTPOST_SYSTEM)):
			return false
	if not pre_convoy_orders and not restored_convoy_order.restore(state.get("convoy_order"), restored_factions, restored_expedition):
		return false
	if not pre_cartography:
		if not restored_cartography.restore(state.get("cartography"), restored_epoch, pre_procedural, systems, site_count, not pre_extended):
			return false
		for colony: Dictionary in Catalog.strategy_colonies():
			if restored_strategy.is_public(int(colony.system)) and not restored_cartography.discovered(int(colony.system)):
				return false
		for site: int in restored_cartography.surveyed_sites():
			if site >= site_limit or not _site_available(site, restored_expedition, restored_cartography):
				return false
	var known := _known_systems(restored_expedition, restored_cartography)
	if not restored_territory.compatible(known):
		return false
	# Geometry belongs to this flight, never to the process-wide catalog.
	# Pre-index saves may move to the new field only if every known address
	# is stable. This includes the endpoints of any prepaid jump.
	if state.has("galaxy_layout"):
		if not _integer(state.galaxy_layout, 1, 2):
			return false
		restored_cartography.legacy_layout = int(state.galaxy_layout) == 1
	else:
		for id: int in known:
			if Catalog.is_extended_system(id) and not Catalog.Density.LOCAL.has_point(Catalog.sector_coordinates(id, true)):
				restored_cartography.legacy_layout = true
				break
	var legacy_layout := restored_cartography.legacy_layout
	restored_passengers.legacy_layout = legacy_layout
	if restored_system not in known or (restored_jump >= 0 and restored_jump not in known):
		return false
	if not pre_flyby and not _integer(state.get("flyby_site"), -1, site_limit - 1):
		return false
	var saved_flyby := -1 if pre_flyby else int(state.flyby_site)
	var saved_landing := -1
	if not pre_flyby:
		if not _integer(state.get("landed_site"), -1, site_limit - 1):
			return false
		saved_landing = int(state.landed_site)
		if Catalog.is_flyby(saved_landing) and saved_landing != saved_flyby:
			return false
	var saved_position := Vector3(state.position[0], state.position[1], state.position[2])
	if state.has("dos_frames") and not _integer(state.dos_frames, 1, 1):
		return false
	var legacy_frames := not state.has("dos_frames") and Catalog.system(restored_system).has("dos_frames")
	# Preserve the relative state of a ship tracking a moving asteroid.
	# An ordinary free flight retains its original inertial coordinates.
	var flyby_drift := Vector3.ZERO
	if legacy_frames and saved_landing < 0 and int(state.docked) < 0 and Catalog.is_flyby(saved_flyby):
		var old_flyby := Orbit.legacy_sample(saved_flyby, restored_epoch)
		if saved_position.distance_to(old_flyby.position) <= FLYBY_TRACK_RANGE:
			var current := Orbit.sample(saved_flyby, restored_epoch)
			saved_position = current.position + (saved_position - old_flyby.position)
			flyby_drift = current.velocity - old_flyby.velocity
	var restored_flyby := _encounter_site(restored_system, restored_epoch, saved_position, saved_flyby, saved_landing)
	if saved_flyby >= 0 and saved_flyby != restored_flyby:
		return false
	if Catalog.is_flyby(int(state.target)) and int(state.target) != restored_flyby:
		return false
	var available_port := func(id: int) -> bool:
		return id < site_limit and Catalog.is_port(id) and _site_available(id, restored_expedition, restored_cartography)
	var customs_notice: Dictionary = restored_customs.status(-1).notice
	if not customs_notice.is_empty():
		var issuing_port := int(customs_notice.port)
		if not available_port.call(issuing_port):
			return false
		var issued_at := float(customs_notice.epoch) + Customs.CLOCK_PRECISION
		if Catalog.is_strategy_port(issuing_port):
			var colony_system := Catalog.system_of_site(issuing_port)
			if int(customs_notice.authority) != restored_strategy.owner(colony_system) \
					or issued_at < restored_strategy.commissioned_at(colony_system):
				return false
		elif Catalog.is_territory_port(issuing_port) and not restored_territory.valid_notice(
				issuing_port, int(customs_notice.authority), issued_at):
			return false
		# A frontier can change hands after an inspection. The original authority keeps its claim.
		elif issuing_port == Catalog.LUNAR_OUTPOST_PORT and issued_at < restored_expedition.lunar.commissioned_at():
			return false
	if not pre_passengers:
		if not restored_passengers.restore(state.get("passengers"), restored_epoch, site_limit, schema >= 74, schema >= 87):
			return false
		var manifest := restored_passengers.status(restored_epoch)
		for group: Dictionary in manifest.groups:
			if not available_port.call(group.origin) or not available_port.call(group.destination):
				return false
	if not pre_crew:
		if not restored_crew.restore(state.get("crew"), restored_epoch, site_limit):
			return false
		for member: Dictionary in restored_crew.status(restored_epoch).members:
			if not available_port.call(member.origin):
				return false
	var restored_hyperspace := HyperspaceTrails.new()
	if schema >= 50 and not restored_hyperspace.restore(state.get("hyperspace"), restored_epoch, known):
		return false
	var restored_cargo_pods := CargoPods.new()
	if schema >= 48 and not restored_cargo_pods.restore(state.get("cargo_pods"), restored_epoch, restored_system, known, MAX_SAVED_SPEED + CargoPods.EJECT_SPEED):
		return false
	if not pre_frames:
		var frame_sites := Catalog.targets_for(restored_system).filter(
			func(id: int) -> bool: return id < site_limit and _site_available(id, restored_expedition, restored_cartography))
		if not pre_flyby and restored_flyby >= 0:
			frame_sites.append(restored_flyby)
		if not restored_frame.restore(state.get("frame"), frame_sites):
			return false
	if not _site_available(int(state.target), restored_expedition, restored_cartography):
		return false
	for field in ["docked", "contract_origin", "contract_destination"]:
		if int(state[field]) >= 0 and not available_port.call(int(state[field])):
			return false
	if Catalog.system_of_site(int(state.target)) != restored_system or (int(state.docked) >= 0 and Catalog.system_of_site(int(state.docked)) != restored_system):
		return false
	if not _integer(state.get("credits"), 0, 1000000000) or not _integer(state.get("deliveries"), 0, 10000000):
		return false
	var stage := int(state.contract_stage)
	var origin := int(state.contract_origin)
	var destination := int(state.contract_destination)
	var route_id := ""
	var leg := -1
	var course_duration := 0.0
	if not pre_economy:
		if not state.get("contract_route_id") is String or not _integer(state.get("contract_leg"), -1, 2):
			return false
		route_id = state.contract_route_id
		leg = int(state.contract_leg)
	var lunar_courier := route_id == Economy.LUNAR_COURIER_ID
	if lunar_courier and (schema < 70 or not restored_expedition.lunar.commissioned()):
		return false
	if stage == 0 and (origin != -1 or destination != -1):
		return false
	if route_id.is_empty():
		if leg != -1 or (stage != 0 and Catalog.contract(origin, destination).is_empty()):
			return false
	else:
		var route := Economy.courier(route_id)
		if stage == 0 or route.is_empty() or route.origin != origin or leg < 0 or leg >= route.stops.size():
			return false
		if route.stops[leg] != destination or (stage == 2 and leg != route.stops.size() - 1):
			return false
		course_duration = float(route.get("duration", 0.0))
	var restored_contract_start := -1.0
	var restored_contract_due := INF
	if course_duration > 0.0:
		if pre_timed_courier or not _number(state.get("contract_started_at"), 0.0, restored_epoch):
			return false
		restored_contract_start = float(state.contract_started_at)
		if ":" in route_id and Economy.DosTrade.day(restored_contract_start) != int(route_id.get_slice(":", 1)):
			return false
		restored_contract_due = restored_contract_start + course_duration
		if restored_contract_due > SAVE_CLOCK_LIMIT:
			return false
		if (stage == 1 and restored_epoch > restored_contract_due + Passengers.CLOCK_PRECISION) \
				or (stage == CONTRACT_EXPIRED and restored_epoch < restored_contract_due - Passengers.CLOCK_PRECISION):
			return false
	elif state.has("contract_started_at") or stage == CONTRACT_EXPIRED:
		return false
	var restored_story := BranchingStory.new()
	if not pre_story:
		var story_state: Variant = state.get("story")
		var finale: Variant = state.get("story_finale") if schema >= 55 else BranchingStory.EMPTY_FINALE
		if not restored_story.restore(story_state, restored_epoch, finale):
			return false
		if story_state.entry == "freight" and int(state.deliveries) <= 0:
			return false
		if story_state.entry == "survey":
			var observed := restored_cartography.observation_time(BranchingStory.ENTRY_SCAN)
			if observed < 0.0 or observed > float(story_state.briefed_at):
				return false
		if story_state.branch == BranchingStory.REGISTRY and float(story_state.settled_at) >= 0.0:
			var observed := restored_cartography.observation_time(BranchingStory.AUDIT_BODY)
			if observed < 0.0 or observed > float(story_state.settled_at):
				return false
		var verified := float(finale.verified_at)
		if verified >= 0.0:
			var site := int(BranchingStory.BRANCHES[story_state.branch].verification_site)
			var observed := restored_cartography.observation_time(site)
			if observed < 0.0 or observed > verified:
				return false
	var restored_news := SectorNews.new()
	if pre_news:
		_record_story_news(restored_news, restored_story, BranchingStory.BRIEF)
		_record_story_news(restored_news, restored_story, str(restored_story.snapshot().branch))
		_record_story_news(restored_news, restored_story, BranchingStory.SUBMIT)
	elif not restored_news.restore(state.get("news"), restored_epoch, schema >= 71, schema >= 72):
		return false
	var restored_turner := Turner.new()
	if state.has("turner") and (schema < 93 or not restored_turner.restore(state.turner, restored_epoch, restored_cartography)):
		return false
	var restored_assignments := Assignments.new()
	if state.has("dos_assignments") and (schema < 94 or not restored_assignments.restore(state.dos_assignments, restored_epoch)):
		return false
	var restored_race := Race.new()
	if state.has("wiccan_ware") and (schema < 94 or not restored_race.restore(state.wiccan_ware, restored_epoch)):
		return false
	var restored_periodicals := Periodicals.new()
	if schema >= 51 and not restored_periodicals.restore(state.get("periodicals"), restored_epoch, schema >= 71, schema >= 72, schema >= 93):
		return false
	var restored_position := saved_position
	var restored_velocity := Vector3(state.velocity[0], state.velocity[1], state.velocity[2])
	if not flyby_drift.is_zero_approx() and not restored_velocity.is_zero_approx():
		restored_velocity += flyby_drift
	var restored_dock := int(state.docked)
	var restored_port_account := PortAccount.new()
	var restored_civic := CivicReputation.new()
	var restored_operations := OperationPrograms.new()
	if schema >= 51 and (not restored_operations.restore(state.get("operations"), restored_epoch, schema >= 72, schema >= 74)
			or not restored_operations.lunar_evidence_valid(restored_expedition.lunar.commissioned_at(), restored_cartography.observation_time)
			or not restored_operations.accord_evidence_valid(float(restored_story.finale_snapshot().finished_at), restored_cartography.observation_time)):
		return false
	var restored_reconnaissance := Reconnaissance.new()
	if schema >= 50:
		if not restored_reconnaissance.restore(state.get("reconnaissance"), restored_epoch, schema < 67):
			return false
		var recon_system := Catalog.system_of_site(restored_reconnaissance.course())
		if Catalog.is_generated_system(recon_system) and not restored_cartography.discovered(recon_system):
			return false
		var evidence := restored_reconnaissance.surface_evidence()
		if not evidence.is_empty():
			var observed := restored_cartography.observation_time(int(evidence.target))
			if observed < 0.0 or observed > float(evidence.epoch):
				return false
	if state.has("lunar_outpost") and (pre_lunar_outpost or not restored_reconnaissance.lunar_complete()
			or not restored_cartography.discovered(Catalog.LUNAR_OUTPOST_SYSTEM)):
		return false
	var restored_missing := MissingPerson.new()
	if schema >= 50:
		if not restored_missing.restore(state.get("missing_person"), restored_epoch, int(state.deliveries) >= 1):
			return false
	if schema >= 49:
		if not restored_port_account.restore(state.get("port_account"), restored_epoch, restored_dock, available_port) \
				or not restored_civic.restore(state.get("civic"), restored_epoch, available_port):
			return false
	else:
		restored_port_account.anchor(restored_dock, restored_epoch)
	var restored_access := DockAccess.new()
	var restored_mining := MiningRig.new()
	var restored_hangar := ShipHangar.new()
	if schema >= 52 and not restored_hangar.restore(state.get("ship_hangar"),
		func(port: int) -> bool: return _is_shipyard_port(port) and available_port.call(port)):
		return false
	var restored_transport := PlayerTransport.new()
	if schema >= 81 and not restored_transport.restore(state.get("player_transport"), restored_epoch,
			func(slot: String, hull: String, port: int) -> bool:
				var record := restored_hangar.find(slot)
				return not record.is_empty() and record.hull == hull and record.port == port,
			func(port: int) -> bool: return available_port.call(port) and not Ground.is_port(port)):
		return false
	var restored_ship := ShipSystems.new()
	var restored_escape := EscapePod.new()
	var restored_maintenance := ShipMaintenance.new()
	if schema >= 51:
		if not restored_escape.restore(state.get("escape"), restored_epoch, restored_system, available_port, site_limit):
			return false
		if not restored_maintenance.restore(state.get("maintenance"), restored_epoch):
			return false
	var restored_military: Variant = state.get("military_drive") if schema >= 51 else null
	if schema >= 51 and not restored_military is Dictionary:
		return false
	var restored_market := Economy.new()
	var restored_freight := NpcFreight.new()
	var restored_patrol := Patrol.new()
	var restored_landing := -1
	var restored_plan := -1
	if not pre_fuel and not restored_ship.restore(state.get("ship"), pre_economy, pre_heat_shield, pre_dual_fuel,
			pre_shipyard, pre_orbital_mining, pre_fuel_equipment, pre_jump_drive, pre_speed_hold, restored_military,
			schema >= 51, schema >= 73, schema >= 74, schema >= 78, schema >= 79):
		return false
	var restored_manifest := restored_passengers.status(restored_epoch)
	if restored_manifest.any_premium and not restored_ship.premium_cabin:
		return false
	if int(restored_manifest.seats) + restored_missing.occupied_seats() + restored_turner.occupied_seats() + restored_assignments.occupied_seats() > int(restored_manifest.capacity) + restored_ship.extra_passenger_seats():
		return false
	if schema < 57 and restored_ship.cargo_tractor:
		return false
	if schema < 52 and restored_ship.hull_id in [ShipSystems.INTERCEPTOR_HULL, ShipSystems.HAULER_HULL]:
		return false
	if schema < 71 and (restored_ship.hull_id == ShipSystems.SCOUT_HULL or restored_hangar.rows().any(
			func(row: Dictionary) -> bool: return row.hull == ShipSystems.SCOUT_HULL)):
		return false
	if schema < 72 and (restored_ship.hull_id == ShipSystems.TENDER_HULL or restored_hangar.rows().any(
			func(row: Dictionary) -> bool: return row.hull == ShipSystems.TENDER_HULL)):
		return false
	if schema < 77 and (not ShipSystems.CORE_HULLS.has(restored_ship.hull_id) or restored_hangar.rows().any(
			func(row: Dictionary) -> bool: return not ShipSystems.CORE_HULLS.has(row.hull))):
		return false
	if (restored_ship.hull == 0.0) != restored_escape.active:
		return false
	var restored_route: Array[int] = []
	var system_limit := systems if pre_extended else Catalog.SYSTEM_ID_LIMIT
	if not pre_jump_route:
		var remaining: Variant = state.get("jump_route")
		if not remaining is Array or remaining.size() >= known.size():
			return false
		for system: Variant in remaining:
			if not _integer(system, 0, system_limit - 1):
				return false
			restored_route.append(int(system))
		if not restored_route.is_empty():
			var path: Array[int] = [restored_system]
			path.append_array(restored_route)
			var tariff := func(a: int, b: int) -> int: return restored_ship.legacy_jump_tariff(Catalog.jump_cost(a, b, legacy_layout))
			var capacity := restored_ship.jump_capacity()
			if schema >= 49:
				# A plan may have survived a swap from the lightest hull.
				var lightest := ShipSystems.SCOUT_HULL if schema >= 71 else ShipSystems.STARTER_HULL
				tariff = func(a: int, b: int) -> int: return ShipSystems.minimum_jump_tariff(Catalog.jump_cost(a, b, legacy_layout), lightest)
				capacity = ShipSystems.BASE_CAPACITY + ShipSystems.EXTRA_CAPACITY
			if restored_ship.dos_model >= 0:
				tariff = func(a: int, b: int) -> int:
					return restored_ship.jump_tariff(Catalog.jump_cost(a, b, legacy_layout), 0, -1.0, -1, Catalog.jump_distance(a, b, legacy_layout))
				capacity = minf(restored_ship.active_jump_capacity(), restored_ship.waste_budget(0))
			if not GalacticRoute.valid_path(path, known, capacity, tariff):
				return false
			if restored_route[0] != restored_jump:
				var last_stop := origin if leg <= 0 else int(Economy.courier(route_id).stops[leg - 1])
				# Older courier stages set the next jump without replacing an existing route.
				if schema >= 55 or stage != 1 or int(state.docked) != last_stop \
						or restored_jump != Catalog.system_of_site(destination) or restored_jump == restored_system:
					return false
				restored_route.clear()
	var restored_diplomacy := Diplomacy.new()
	var restored_contact := FirstContact.new()
	if schema < 93:
		restored_diplomacy.begin(restored_epoch, restored_thargoids)
	elif not restored_diplomacy.restore(state.get("diplomacy"), restored_epoch, restored_thargoids) \
			or not restored_contact.restore(state.get("first_contact"), restored_thargoids, restored_diplomacy, restored_cartography):
		return false
	var restored_goods: Variant = state.get("market")
	var exchange: Variant = state.get("hive_exchange") if schema >= 93 else {}
	if not exchange is Dictionary:
		return false
	if not exchange.is_empty():
		var hive_key := str(Diplomacy.HUB)
		if not restored_goods is Dictionary or restored_goods.has(hive_key) or restored_thargoids.level(Diplomacy.HUB) < 2 \
				or restored_cartography.discovered(Catalog.THARGOID_SYSTEMS[0]) or not restored_diplomacy.valid_exchange(exchange):
			return false
		restored_goods = restored_goods.duplicate()
		restored_goods[hive_key] = exchange
	var allowed_streamed_port := func(id: int) -> bool:
		if id == Diplomacy.HUB and not exchange.is_empty():
			return true
		return not pre_streamed_ports and available_port.call(id)
	if not pre_economy and not restored_market.restore(restored_goods, pre_traffic, pre_expansion, pre_dual_fuel,
			pre_ground_ports, pre_assortment, state.get("market_contacts"), allowed_streamed_port):
		return false
	var restored_network := SupplyNetwork.new()
	if schema >= 90 and not restored_network.restore(state.get("supply_network"), restored_epoch, available_port):
		return false
	if not restored_territory.valid_network(restored_network):
		return false
	var restored_hive_council := HiveCouncil.new()
	if schema >= 96 and (not restored_hive_council.restore(state.get("hive_council", {}), restored_epoch, restored_network, known) \
			or not restored_hive_council.compatible(restored_thargoids, restored_diplomacy)):
		return false
	var restored_company := Company.new()
	if schema >= 96 and not restored_company.restore(state.get("company", {}), restored_epoch, restored_network, known, legacy_layout):
		return false
	var restored_underworld := Underworld.new()
	if state.has("underworld") and (schema < 95 or not restored_underworld.restore(state.underworld, restored_epoch, restored_network, legacy_layout)):
		return false
	var restored_piracy := Piracy.new()
	if schema >= 91 and not restored_piracy.restore(state.get("piracy"), restored_epoch, restored_network, legacy_layout):
		return false
	if schema >= 96 and not restored_piracy.cartels.restore(state.get("cartels", {}), restored_epoch):
		return false
	if pre_freight:
		restored_freight.reset(restored_epoch)
	elif not restored_freight.restore(state.get("freight"), restored_epoch, pre_frontier_freight,
			pre_planetary_freight, func(system: int) -> bool:
				return restored_cartography.discovered(system) and (not pre_settlements or system != Catalog.RESEARCH_SETTLEMENT_SYSTEM),
			not pre_lunar_freight):
		return false
	if pre_planetary_freight or (pre_settlements and restored_system == Catalog.RESEARCH_SETTLEMENT_SYSTEM):
		restored_freight.activate_planetary(restored_system, restored_epoch)
	for frontier: int in Expedition.FRONTIER_SYSTEMS:
		var commissioned := restored_expedition.commissioned(frontier)
		if pre_frontier_freight:
			if commissioned and not restored_freight.activate_frontier(frontier, restored_epoch):
				return false
		elif restored_freight.frontier_active(frontier) != commissioned:
			return false
	var lunar_commissioned := restored_expedition.lunar.commissioned()
	if pre_lunar_freight and lunar_commissioned:
		# Start with the saved market, so loading an old outpost cannot move past cargo.
		if not restored_freight.activate_frontier(Catalog.LUNAR_OUTPOST_SYSTEM, restored_epoch):
			return false
	var supply_epoch := restored_freight.frontier_epoch(Catalog.LUNAR_OUTPOST_SYSTEM)
	if (supply_epoch >= 0.0) != lunar_commissioned \
		or (lunar_commissioned and supply_epoch < restored_expedition.lunar.commissioned_at()):
		return false
	if not pre_traffic and not restored_patrol.restore(state.get("patrol"), schema < 51, schema >= 71, schema >= 73):
		return false
	if restored_patrol.origin >= 0 and not _site_available(restored_patrol.origin, restored_expedition):
		return false
	var restored_career := PilotCareer.new()
	var active_patrol := restored_patrol.phase in [Patrol.OUTBOUND, Patrol.ENGAGED, Patrol.RETURN]
	var report_only := restored_patrol.phase == Patrol.RETURN
	var restored_contract_issuer := -1
	if pre_career:
		if active_patrol:
			var sponsor := restored_factions.owner(Catalog.system_of_site(restored_patrol.origin))
			restored_career.note_patrol_accept(sponsor, restored_patrol.origin, report_only)
		if stage == 1:
			restored_contract_issuer = restored_factions.owner(Catalog.system_of_site(origin))
	else:
		var career_state: Variant = state.get("career")
		if not restored_career.restore(career_state, restored_epoch, schema < 50):
			return false
		if not _integer(state.get("contract_issuer"), -1, FactionFronts.FACTIONS.size() - 1):
			return false
		restored_contract_issuer = int(state.contract_issuer)
		if (stage != 1 or (course_duration > 0.0 and not lunar_courier)) and restored_contract_issuer != -1:
			return false
		if stage == 1 and lunar_courier and restored_contract_issuer < 0:
			return false
		var has_patrol_record: bool = not career_state.patrol.is_empty()
		if active_patrol != has_patrol_record:
			return false
		if active_patrol and (int(career_state.patrol.origin) != restored_patrol.origin or career_state.patrol.victory != report_only):
			return false
		var dispatch := restored_career.dispatch_status(restored_epoch)
		if dispatch.active and (not _site_available(int(dispatch.origin), restored_expedition) or not _site_available(int(dispatch.destination), restored_expedition)):
			return false
		var military := restored_career.order_status(restored_epoch)
		if military.active and (not _site_available(int(military.origin), restored_expedition)
				or (military.kind in ["recon", "strike"] and not _site_available(int(military.site), restored_expedition))):
			return false
	var mining_count := Catalog.SITE_COUNT if pre_galaxy else site_count
	if schema >= 2 and not restored_mining.restore(state.get("mining"), schema == 2, mining_count,
			restored_ship.cargo_capacity(), not pre_economy, pre_dual_fuel, pre_assortment, not pre_extended, restored_thargoids.mined,
			restored_turner.case_site(state.get("landing_direction")), restored_assignments.tonnes(), restored_underworld.tonnes()):
		return false
	if not pre_extended:
		if restored_mining.site_id >= site_limit or (restored_mining.site_id >= Catalog.DESTINATION_COUNT
				and not _site_available(restored_mining.site_id, restored_expedition, restored_cartography)):
			return false
		if Catalog.is_flyby(restored_mining.site_id) and restored_epoch < Catalog.flyby_open_time(restored_mining.site_id):
			return false
		for address: String in state.mining.get("sector_reserves", {}):
			var site := int(address)
			if site >= site_limit or not _site_available(site, restored_expedition, restored_cartography):
				return false
			if Catalog.is_flyby(site) and restored_epoch < Catalog.flyby_open_time(site):
				return false
	var restored_processor := SurfaceProcessor.new()
	if schema >= 51:
		if not restored_processor.restore(state.get("surface_processor"), restored_epoch, site_limit):
			return false
		if restored_processor.active() and (Catalog.is_flyby(restored_processor.site)
				or not _site_available(restored_processor.site, restored_expedition, restored_cartography)):
			return false
	var restored_remote_rig := UnattendedMining.new()
	if not pre_remote_rig:
		if not restored_remote_rig.restore(state.get("remote_rig"), restored_epoch, restored_mining):
			return false
		if restored_remote_rig.active():
			var rig_site := restored_remote_rig.site_id
			if rig_site >= site_limit or Catalog.is_flyby(rig_site) or not _site_available(rig_site, restored_expedition, restored_cartography):
				return false
	var restored_rig_fleet := RigFleet.new()
	var rig_fleet_data: Variant = state.get("rig_fleet") if schema >= 51 else {"selected": 0, "extra": []}
	if not restored_rig_fleet.restore(rig_fleet_data, restored_remote_rig, restored_epoch, restored_mining,
		func(site: int) -> bool: return site < site_limit and not Catalog.is_flyby(site) and _site_available(site, restored_expedition, restored_cartography)):
		return false
	# A local batch occupies the selected drill. Earlier saves never ran it alongside a remote unit.
	if restored_mining.phase != MiningRig.STOWED and (restored_rig_fleet.current().active()
			or (schema < 87 and restored_rig_fleet.active_at(-1))):
		return false
	var restored_orbital_mining := OrbitalMining.new()
	if not pre_orbital_mining:
		if not restored_orbital_mining.restore(state.get("orbital_mining"), restored_epoch, restored_mining,
				RigFleet.stored_by_site(restored_rig_fleet.units)):
			return false
		for site: int in restored_orbital_mining.fragment_sites():
			if site >= site_limit or not restored_ship.owns_fitting("mining_laser") or not _site_available(site, restored_expedition, restored_cartography):
				return false
			if Catalog.is_flyby(site) and site != restored_flyby:
				return false
	if schema == 2:
		if not state.get("landed") is bool:
			return false
		if state.landed:
			restored_landing = ASTEROID_TARGET
	elif not pre_sector:
		if not _integer(state.get("landed_site"), -1, site_limit - 1) or not _integer(state.get("planned_target"), -1, site_limit - 1):
			return false
		restored_landing = int(state.landed_site)
		restored_plan = int(state.planned_target)
		if Catalog.is_flyby(restored_plan) and restored_plan != restored_flyby:
			return false
	var restored_direction := Vector3.ZERO
	if not pre_surface:
		if not state.get("landing_direction") is Array or state.landing_direction.size() != 3:
			return false
		for component in state.landing_direction:
			if not _number(component, -1.0, 1.0):
				return false
		restored_direction = Vector3(state.landing_direction[0], state.landing_direction[1], state.landing_direction[2])
	elif restored_landing >= 0:
		restored_direction = Vector3.BACK
	if restored_landing >= 0:
		if not Catalog.is_mine_site(restored_landing) or restored_dock >= 0 or int(state.target) != restored_landing or restored_mining.site_id != restored_landing:
			return false
		if not restored_direction.is_normalized() or not Terrain.landable(restored_landing, restored_direction):
			return false
		var orbit := Orbit.sample(restored_landing, restored_epoch, legacy_frames)
		var local_contact := Terrain.contact(restored_landing, restored_direction)
		var offset := Terrain.spin_basis(restored_landing, restored_epoch) * local_contact
		var contact: Vector3 = orbit.position + offset
		var ground_velocity := Vector3.ZERO
		if Terrain.spin_rate(restored_landing) > 0.0:
			ground_velocity = orbit.velocity + Terrain.spin_velocity(restored_landing, offset)
		if pre_rotation or (pre_lazur_spin and restored_landing == Catalog.GROUND_BODY):
			var old_contact: Vector3 = orbit.position + local_contact
			if not restored_position.is_equal_approx(old_contact) or not restored_velocity.is_zero_approx():
				return false
			restored_position = contact
			restored_velocity = ground_velocity
		elif not restored_position.is_equal_approx(contact):
			return false
		elif not restored_velocity.is_equal_approx(ground_velocity):
			# _hold_landed_pose computes spin from the stored world position.
			# At distant planets, adding the orbital position and subtracting it
			# again can round the local offset. Check that exact second convention.
			if Terrain.spin_rate(restored_landing) <= 0.0:
				return false
			var world_velocity: Vector3 = orbit.velocity + Terrain.spin_velocity(restored_landing, contact - orbit.position)
			if not restored_velocity.is_equal_approx(world_velocity):
				return false
		if legacy_frames:
			var migrated := Orbit.sample(restored_landing, restored_epoch)
			restored_position = migrated.position + offset
			if Terrain.spin_rate(restored_landing) > 0.0:
				restored_velocity = migrated.velocity + Terrain.spin_velocity(restored_landing, offset)
	elif restored_mining.phase != MiningRig.STOWED or restored_direction != Vector3.ZERO:
		return false
	var restored_departure := false
	var restored_departure_seconds := -1.0
	if not pre_departure:
		if not state.get("departure_requested") is bool or not _number(state.get("departure_seconds"), -1.0, DEPARTURE_SECONDS):
			return false
		restored_departure = state.departure_requested
		restored_departure_seconds = float(state.departure_seconds)
		if (restored_departure_seconds < 0.0 and restored_departure_seconds != -1.0) or (not restored_departure and restored_departure_seconds != -1.0) or restored_departure_seconds == DEPARTURE_SECONDS:
			return false
		if restored_departure and (restored_dock < 0 or restored_landing >= 0 or (Ground.is_port(restored_dock) and not Ground.is_hangar(restored_dock))):
			return false
		if restored_departure and restored_crew.status(restored_epoch).count < restored_ship.crew_required():
			return false
	if Catalog.is_procedural_port(restored_dock) and restored_departure_seconds < 0.0:
		var berth := Orbit.sample(restored_dock, restored_epoch, legacy_frames)
		var contact: Vector3 = berth.position + Vector3.BACK * float(Catalog.site(restored_dock).pad_offset)
		if not restored_position.is_equal_approx(contact) or not restored_velocity.is_equal_approx(berth.velocity):
			return false
		if legacy_frames:
			var migrated := Orbit.sample(restored_dock, restored_epoch)
			restored_position = migrated.position + Vector3.BACK * float(Catalog.site(restored_dock).pad_offset)
			restored_velocity = migrated.velocity
	if not pre_dock_access:
		if not restored_access.restore(state.get("dock_access"), restored_epoch, site_limit):
			return false
		if restored_access.port >= 0:
			if Ground.is_port(restored_access.port) and not Ground.is_hangar(restored_access.port):
				return false
			if Catalog.system_of_site(restored_access.port) != restored_system or not available_port.call(restored_access.port):
				return false
			var access := restored_access.status(restored_access.port, restored_epoch)
			var access_port := restored_dock if restored_departure else int(state.target)
			if access.phase in ["queued", "opening", "open"] and (restored_access.port != access_port
					or (restored_dock >= 0 and not restored_departure) or restored_landing >= 0):
				return false
	if restored_departure and restored_access.port != restored_dock:
		return false
	if restored_departure and restored_departure_seconds >= 0.0:
		var permit := restored_access.status(restored_dock, restored_epoch)
		if not permit.ready or permit.remaining + DockAccess.CLOCK_PRECISION < DEPARTURE_SECONDS - restored_departure_seconds:
			return false
	var restored_transit: Variant = {} if pre_jump_drive else state.get("jump_transit")
	var restored_pricing := MASS_JUMP_PRICING
	var restored_requested := -1
	if not restored_transit is Dictionary:
		return false
	if not restored_transit.is_empty():
		var receipt_fields := ["remaining", "duration", "fare"]
		if schema >= 49:
			receipt_fields.append("pricing")
		if schema >= 50 and restored_transit.has("requested"):
			receipt_fields.append("requested")
			if not _integer(restored_transit.requested, 0, system_limit - 1):
				return false
			restored_requested = int(restored_transit.requested)
			if restored_requested in [restored_system, restored_jump] or restored_requested not in known or not restored_route.is_empty():
				return false
		if not restored_transit.has_all(receipt_fields) or restored_transit.size() != receipt_fields.size():
			return false
		if not _integer(restored_transit.get("pricing", LEGACY_JUMP_PRICING), LEGACY_JUMP_PRICING, BRIDGE_PRICING):
			return false
		restored_pricing = int(restored_transit.get("pricing", LEGACY_JUMP_PRICING))
		if not _integer(restored_transit.fare, 1, int(restored_ship.active_jump_capacity())):
			return false
		if restored_ship.drive_kind == ShipSystems.DRIVE_MILITARY and restored_pricing == LEGACY_JUMP_PRICING:
			return false
		if restored_pricing == BRIDGE_PRICING and (state.get("galaxy_layout") != 2 or restored_requested >= 0
				or not Catalog.is_deep_link(restored_system, restored_jump, legacy_layout)):
			return false
		var reserve_before_charge := restored_ship.active_jump_fuel() + float(restored_transit.fare)
		var waste_before_charge := restored_ship.military_waste - restored_ship.waste_for_jump(int(restored_transit.fare))
		if waste_before_charge < 0 or float(restored_transit.fare) > restored_ship.waste_budget(waste_before_charge):
			return false
		# A pre-bridge payment between these same stars must keep its original price.
		var base_fare := Catalog.jump_cost(restored_system, restored_jump, legacy_layout, restored_pricing == BRIDGE_PRICING)
		var fare := restored_ship.legacy_jump_tariff(base_fare) if restored_pricing == LEGACY_JUMP_PRICING \
			else restored_ship.jump_tariff(base_fare, restored_mining.ore_hold, reserve_before_charge, waste_before_charge,
				Catalog.jump_distance(restored_system, restored_jump, legacy_layout))
		var duration := restored_ship.jump_duration(Catalog.jump_distance(restored_system, restored_jump, legacy_layout), restored_mining.ore_hold)
		if restored_dock >= 0 or restored_landing >= 0 or restored_departure or restored_hyperspace.drive_fault or fare <= 0 or duration <= 0.0:
			return false
		if restored_requested >= 0:
			if restored_pricing != MASS_JUMP_PRICING or restored_ship.hull > EMERGENCY_HULL_LIMIT:
				return false
			if _emergency_refuge(restored_system, restored_requested, restored_expedition, restored_ship,
				restored_mining.ore_hold, reserve_before_charge, waste_before_charge, legacy_layout) != restored_jump:
				return false
			duration += EMERGENCY_EXTRA_SECONDS
		if not _number(restored_transit.remaining, 0.000001, JUMP_TRANSIT_WALL) or not _integer(restored_transit.fare, fare, fare):
			return false
		if not _number(restored_transit.duration, duration, duration) or restored_epoch + duration > SAVE_CLOCK_LIMIT:
			return false
		if reserve_before_charge > restored_ship.active_jump_capacity() or not restored_velocity.is_zero_approx() or float(state.throttle) != 0.0:
			return false
	var interrupted: Array[String] = []
	if not pre_resume:
		var resume: Variant = state.get("resume")
		if not resume is Dictionary or resume.size() != 3 or not resume.get("interrupted") is Array:
			return false
		if not restored_patrol.restore_combat_clock(resume.get("patrol_clock")) or not restored_convoy_order.restore_combat_clock(resume.get("convoy_clock")):
			return false
		if resume.interrupted.size() > INTERRUPTED_LABELS.size():
			return false
		for mode: Variant in resume.interrupted:
			if not mode is String or not INTERRUPTED_LABELS.has(mode) or mode in interrupted:
				return false
			if mode in POWERED_ASSISTS and float(state.throttle) != 0.0:
				return false
			interrupted.append(mode)
		if "unpaid_jump_charge" in interrupted and (restored_jump < 0 or not restored_transit.is_empty()):
			return false
	var restored_combat := CombatSystems.new()
	var restored_targeting := CombatTargeting.new()
	if schema >= 50 and not restored_targeting.restore(state.get("targeting")):
		return false
	var restored_law := LawNetwork.new()
	if schema >= 51 and not restored_law.restore(state.get("law"), restored_epoch, restored_system, restored_dock, restored_landing >= 0):
		return false
	if restored_departure and not restored_law.can_depart():
		return false
	var restored_ambient := CivilianTraffic.new()
	if not pre_ambient_traffic:
		var ambient_state: Variant = state.get("ambient")
		if not restored_ambient.restore(ambient_state, restored_epoch, schema >= 72, schema >= 74):
			return false
		for region: String in ambient_state.get("sorties", {}):
			if int(region) not in known:
				return false
		for region: String in ambient_state.raider_damage:
			if Catalog.has_dos_system(int(region)) and int(region) not in known:
				return false
		var engaged := int(ambient_state.engaged_system)
		if engaged != -1 and (engaged != restored_system or restored_dock >= 0 or restored_landing >= 0 or not restored_transit.is_empty()):
			return false
	var restored_roster := PilotRoster.new()
	var restored_guild := HuntersGuild.new()
	var restored_director := TradeDirector.new()
	if schema < 95 and state.has("guild"):
		return false
	if schema >= 95:
		if state.has("pilot_roster") and not restored_roster.restore(state.pilot_roster, restored_epoch, known):
			return false
		if state.has("guild") and (not restored_guild.restore(state.guild, restored_epoch) or not restored_guild.compatible(
				restored_career, restored_ambient, restored_roster)):
			return false
		if not restored_director.restore(state.get("trade_director", {}), restored_epoch, restored_network):
			return false
	var restored_speed := SpeedHold.new()
	if not pre_speed_hold and not restored_speed.restore(state.get("speed_hold")):
		return false
	if restored_speed.enabled and (restored_dock >= 0 or restored_landing >= 0 or not restored_transit.is_empty() or float(state.throttle) != 0.0):
		return false
	var rack_capacity := restored_ship.missile_rails()
	if pre_combat:
		if not restored_combat.ordnance.resize_rack(rack_capacity):
			return false
	elif not restored_combat.restore(state.get("combat"), restored_epoch, restored_system, schema < 50, schema < 51,
			rack_capacity, schema < 54):
		return false
	if not restored_combat.dos_denial(restored_ship.dos_model).is_empty() or \
			(restored_combat.dos_gun >= 0 and DosFit.ship(restored_ship.dos_model).guns < 1):
		return false
	if restored_turner.requires_mycoid() and 8 not in restored_combat.mission_kit:
		return false
	if restored_turner.hive_quarantined() and restored_dock == Turner.HIVE:
		return false
	if not restored_turner.permits_ship(restored_ship.dos_model):
		return false
	if restored_ship.dos_model >= 0:
		if schema < 93 or restored_crew.status(restored_epoch).count > restored_ship.crew_required():
			return false
		var loaded := _dos_fitted_mass(restored_ship.hull_id, restored_ship, restored_combat,
			restored_rig_fleet, restored_targeting, restored_maintenance, restored_hyperspace)
		var excess := maxi(0, loaded - DosFit.available_mass(restored_ship.dos_model, restored_ship.dos_drive))
		if not _integer(state.get("dos_excess", excess), excess, excess) or not DosEquipment.valid_legacy_payload(restored_combat, excess):
			return false
	elif state.has("dos_excess"):
		return false
	var restored_turrets := TurretBatteries.new(restored_ship.turret_mounts() if schema < 79 else 0)
	if schema >= 79 and not restored_turrets.restore(state.get("turret_batteries"), restored_ship.gun_mounts(), restored_epoch, schema < 80):
		# A 0.159 ship can have a campaign turret where DOS has an aft gun.
		# Keep that hardware in reserve on a successful legacy restore.
		if restored_ship.dos_model < 0 or not restored_combat.dos_mounts.is_empty() or not restored_turrets.restore(
				state.get("turret_batteries"), ShipSystems.dos_mounts_for(restored_ship.dos_model, true), restored_epoch):
			return false
		restored_turrets.adapt_to(restored_ship.gun_mounts())
	for slot: String in restored_combat.dos_mounts:
		if (restored_ship.gun_mounts() & int(TurretBatteries.SLOTS[slot])) == 0 or not restored_turrets.weapon_at(slot).is_empty():
			return false
	if restored_combat.has_active_ordnance() and (restored_escape.active or restored_dock >= 0 or restored_landing >= 0 or not restored_transit.is_empty()):
		return false
	if restored_escape.active:
		if restored_dock >= 0 or restored_landing >= 0 or restored_departure or not restored_transit.is_empty():
			return false
		if restored_mining.ore_hold != 0 or float(state.throttle) != 0.0 or not interrupted.is_empty() \
				or restored_jump != -1 or restored_speed.enabled or not restored_targeting.lock_id.is_empty():
			return false
		if restored_velocity.length() > EscapePod.MAX_DRIFT_SPEED + 0.001:
			return false
	var restored_gear_command := restored_landing >= 0 or Ground.is_port(restored_dock)
	var restored_gear := 1.0 if restored_gear_command else 0.0
	if not pre_gear:
		if not _number(state.get("gear_extension"), 0.0, 1.0) or not state.get("gear_deployed") is bool:
			return false
		if restored_dock >= 0 or restored_landing >= 0:
			if float(state.gear_extension) != restored_gear or state.gear_deployed != restored_gear_command:
				return false
		restored_gear = float(state.gear_extension)
		restored_gear_command = state.gear_deployed
	if restored_plan >= 0:
		if Catalog.system_of_site(restored_plan) != restored_system or not _site_available(restored_plan, restored_expedition, restored_cartography) or restored_plan == restored_dock or restored_plan == restored_landing or (restored_dock < 0 and restored_landing < 0):
			return false
	# Earlier saves may occupy coordinates where a new hull was added.
	if pre_fuel and restored_dock < 0 and restored_landing < 0:
		for index in range(site_count, Catalog.TARGET_COUNT):
			if _inside_hull(restored_position, index, restored_epoch):
				var center: Vector3 = Orbit.sample(index, restored_epoch).position
				restored_position = center + Vector3.BACK * float(Catalog.site(index).gate_offset)
				restored_velocity = Vector3.ZERO
				break
	# A legacy ship can be clear of the old sphere yet overlap the new terrain.
	if pre_surface and restored_dock < 0 and restored_landing < 0:
		var obstacle := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition)
		if Catalog.is_mine_site(obstacle):
			var center: Vector3 = Orbit.sample(obstacle, restored_epoch).position
			var relative := restored_position - center
			if obstacle >= site_count:
				restored_position = center + Vector3.BACK * float(Catalog.site(obstacle).gate_offset)
				restored_velocity = Vector3.ZERO
			elif relative.length() >= float(Catalog.site(obstacle).radius) - 0.01:
				var direction := relative.normalized()
				restored_position = center + Terrain.contact(obstacle, direction) + direction * 3.0
				restored_velocity = Vector3.ZERO
	# The new gas giant can overlap a valid position from a pre-giant flight.
	if pre_dual_fuel and restored_system == Catalog.HOME_SYSTEM and restored_dock < 0 and restored_landing < 0:
		var giant := Catalog.GAS_GIANT_ID
		if _inside_hull(restored_position, giant, restored_epoch):
			var center: Vector3 = Orbit.sample(giant, restored_epoch).position
			restored_position = center + Vector3.BACK * float(Catalog.site(giant).gate_offset)
			restored_velocity = Vector3.ZERO
	if pre_rich_systems and restored_system >= Catalog.PRE_ATLAS_SYSTEM_COUNT and restored_dock < 0 and restored_landing < 0:
		var obstacle := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition, restored_cartography)
		if obstacle >= Catalog.PRE_RICH_SYSTEMS_DESTINATION_COUNT:
			var body := Orbit.sample(obstacle, restored_epoch)
			restored_position = body.position + Vector3.BACK * float(Catalog.site(obstacle).gate_offset)
			restored_velocity = body.velocity
	if pre_rotation and not pre_procedural and restored_dock < 0 and restored_landing < 0:
		var obstacle := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition, restored_cartography)
		if Terrain.spin_rate(obstacle) > 0.0 and not _inside_hull(restored_position, obstacle, restored_epoch, true):
			restored_position = _outside_rotating_surface(restored_position, obstacle, restored_epoch)
			restored_velocity = Vector3.ZERO
	# Keep a clear old position. Resolve only overlaps introduced by the new
	# hardware or by the terrain and berths rotating into an existing flight.
	if pre_lazur_spin and restored_system == Catalog.VELAR_SYSTEM and restored_dock < 0 and restored_landing < 0:
		var overlap := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition, restored_cartography)
		if overlap == Catalog.GROUND_BODY or Ground.is_port(overlap):
			if (Ground.is_port(overlap) and pre_ground_ports) or not _inside_hull(restored_position, overlap, restored_epoch, true):
				restored_position = _outside_rotating_surface(restored_position, overlap, restored_epoch)
				var remaining := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition, restored_cartography)
				if Ground.is_port(remaining):
					restored_position = _outside_rotating_surface(restored_position, remaining, restored_epoch)
				restored_velocity = Vector3.ZERO
	# A saved cruise position can now lie inside a body that did not exist in that version.
	if pre_streamed_ports and Catalog.is_extended_system(restored_system) and restored_dock < 0 and restored_landing < 0:
		var overlap := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition, restored_cartography)
		if pre_streamed_moons and Catalog.is_streamed_moon(overlap):
			restored_position = _outside_rotating_surface(restored_position, overlap, restored_epoch)
			restored_velocity = Vector3.ZERO
		elif pre_streamed_companions and Catalog.is_streamed_companion(overlap):
			var center: Vector3 = Orbit.sample(overlap, restored_epoch).position
			var outward := center.direction_to(restored_position)
			if outward.is_zero_approx():
				outward = Vector3.BACK
			restored_position = center + outward * (Catalog.SCOOP_OUTER + 12.0)
			restored_velocity = Vector3.ZERO
		elif Catalog.is_streamed_port(overlap):
			var gate: Vector3 = Orbit.sample(overlap, restored_epoch).position
			restored_position = gate + Vector3.BACK * float(Catalog.site(overlap).gate_offset)
			restored_velocity = Vector3.ZERO
	var restored_in_flight := restored_dock < 0 and restored_landing < 0
	if pre_red_family and restored_in_flight and Catalog.is_extended_system(restored_system):
		var family := Catalog.system(restored_system)
		var secondary := int(family.get("red_companion", -1))
		var planet := int(family.get("companion_planet", -1))
		if secondary >= 0 and _inside_hull(restored_position, secondary, restored_epoch):
			var stellar := Orbit.sample(secondary, restored_epoch)
			var outward: Vector3 = stellar.position.direction_to(restored_position)
			if outward.is_zero_approx():
				outward = Vector3.BACK
			restored_position = stellar.position + outward * (Catalog.SCOOP_OUTER + 12.0)
			restored_velocity = stellar.velocity
		if planet >= 0 and _inside_hull(restored_position, planet, restored_epoch):
			var body := Orbit.sample(planet, restored_epoch)
			var offset := _approach_axis(planet, restored_epoch) * float(Catalog.site(planet).gate_offset)
			restored_position = body.position + offset
			restored_velocity = body.velocity + Terrain.spin_velocity(planet, offset)
	if pre_recursive_moon and restored_in_flight and Catalog.is_extended_system(restored_system):
		var hierarchy := Catalog.system(restored_system)
		var moon := int(hierarchy.get("recursive_moon", -1))
		if moon >= 0 and _inside_hull(restored_position, moon, restored_epoch):
			var body := Orbit.sample(moon, restored_epoch)
			var offset := _surface_axis(moon, restored_epoch) * float(Catalog.site(moon).gate_offset)
			restored_position = body.position + offset
			restored_velocity = body.velocity + Terrain.spin_velocity(moon, offset)
		var port := int(hierarchy.get("settlement_port", -1))
		if port >= 0 and _inside_hull(restored_position, port, restored_epoch):
			var berth := Orbit.sample(port, restored_epoch)
			restored_position = berth.position + Ground.basis(port, restored_epoch).z * float(Catalog.site(port).gate_offset)
			restored_velocity = berth.velocity
	if pre_settlements:
		for port: int in Catalog.ports_for(restored_system):
			if not Catalog.is_settlement_port(port):
				continue
			if Ground.is_port(port):
				var host := Ground.body(port)
				if restored_landing == host:
					restored_direction = Ground.clear_landing_direction(port, restored_direction)
			if restored_in_flight and _inside_hull(restored_position, port, restored_epoch):
				var berth := Orbit.sample(port, restored_epoch)
				restored_position = berth.position + _approach_axis(port, restored_epoch) * float(Catalog.site(port).gate_offset)
				restored_velocity = berth.velocity
		if restored_processor.active() and Catalog.system_of_site(restored_processor.site) == Catalog.RESEARCH_SETTLEMENT_SYSTEM:
			restored_processor.direction = Ground.clear_legacy_location(restored_processor.site, restored_processor.direction)
		for unit: RefCounted in restored_rig_fleet.units:
			if unit.active() and Catalog.system_of_site(unit.site_id) == Catalog.RESEARCH_SETTLEMENT_SYSTEM:
				unit.direction = Ground.clear_legacy_location(unit.site_id, unit.direction)
	if pre_streamed_gas and restored_in_flight and Catalog.is_extended_system(restored_system):
		var giant := Catalog.gas_giant_for(restored_system)
		if Catalog.is_streamed_gas_giant(giant) and _inside_hull(restored_position, giant, restored_epoch):
			var body := Orbit.sample(giant, restored_epoch)
			restored_position = body.position + Vector3.BACK * float(Catalog.site(giant).gate_offset)
			restored_velocity = body.velocity
	if pre_rocky_moon and restored_in_flight and Catalog.is_extended_system(restored_system):
		var local_system := Catalog.system(restored_system)
		var ice := int(local_system.get("gas_moon", -1)) if pre_streamed_gas_moon else -1
		var rock := int(local_system.get("rocky_gas_moon", -1))
		for moon: int in [ice, rock]:
			if moon >= 0 and _inside_hull(restored_position, moon, restored_epoch):
				var body := Orbit.sample(moon, restored_epoch)
				var offset := _approach_axis(moon, restored_epoch) * float(Catalog.site(moon).gate_offset)
				restored_position = body.position + offset
				restored_velocity = body.velocity + Terrain.spin_velocity(moon, offset)
	if pre_streamed_surface_ports:
		for port: int in Catalog.ports_for(restored_system):
			if not Catalog.is_streamed_surface_port(port):
				continue
			var host := Ground.body(port)
			if restored_landing == host:
				restored_direction = Ground.clear_landing_direction(port, restored_direction)
			if restored_in_flight and _site_available(port, restored_expedition, restored_cartography):
				var berth := Orbit.sample(port, restored_epoch)
				var platform := Ground.basis(port, restored_epoch)
				if Ground.covers(port, platform.transposed() * (restored_position - berth.position)):
					restored_position = berth.position + platform.z * float(Catalog.site(port).gate_offset)
					restored_velocity = Orbit.sample(host, restored_epoch).velocity
		if restored_processor.active():
			restored_processor.direction = Ground.clear_legacy_location(restored_processor.site, restored_processor.direction)
		for unit: RefCounted in restored_rig_fleet.units:
			if unit.active():
				unit.direction = Ground.clear_legacy_location(unit.site_id, unit.direction)
	if restored_in_flight and restored_flyby >= 0 and _inside_hull(restored_position, restored_flyby, restored_epoch):
		if not pre_flyby:
			return false
		var flyby_center: Vector3 = Orbit.sample(restored_flyby, restored_epoch).position
		restored_position = flyby_center + Vector3.BACK * float(Catalog.site(restored_flyby).gate_offset)
		restored_velocity = Vector3.ZERO
	var velocity_limit := MAX_SAVED_SPEED if schema >= 6 else MAX_SPEED * 1.56
	if restored_velocity.length() > velocity_limit:
		return false
	if restored_in_flight:
		var obstacle := _obstacle_at(restored_position, restored_system, restored_epoch, restored_expedition, restored_cartography)
		if obstacle >= 0:
			var added_site := (pre_dos_sites and Catalog.is_dos_site(obstacle)) or (schema < 94 and obstacle >= Catalog.FIRST_STORY_SITE)
			if not added_site:
				if not legacy_frames:
					return false
				# Only resolve intersections introduced by the frame migration.
				# Verify every old hull using its original centre at this epoch.
				for key: int in Catalog.targets_for(restored_system):
					if not _site_available(key, restored_expedition, restored_cartography):
						continue
					var old := Orbit.legacy_sample(key, restored_epoch)
					var test: Vector3 = Orbit.sample(key, restored_epoch).position + (saved_position - old.position)
					if _inside_hull(test, key, restored_epoch):
						return false
			var safe := _dos_clearance(obstacle, restored_system, restored_epoch, restored_flyby, restored_expedition, restored_cartography)
			if safe.is_empty():
				return false
			restored_position = safe.position
			# A charged jump must remain at rest through any subsequent load.
			restored_velocity = Vector3.ZERO if restored_escape.active or not restored_transit.is_empty() else safe.velocity
	var restored_eva := SurfaceEva.new()
	# Validate the old tether against its actual landing point before moving
	# the ship. A pilot displaced by a new platform returns safely aboard.
	if schema >= 81 and (not restored_eva.restore(state.get("surface_eva"), restored_landing, restored_direction)
			or (restored_eva.active() and (restored_escape.active or Catalog.is_flyby(restored_landing)))):
		return false
	if pre_dos_sites:
		if restored_landing >= 0 and Catalog.has_dos_system(restored_system):
			var patch := Ground.clear_legacy_location(restored_landing, restored_direction)
			if restored_eva.active() and (patch != restored_direction or Ground.clear_legacy_location(
					restored_landing, restored_eva.direction) != restored_eva.direction):
				restored_eva.clear()
			restored_direction = patch
		if restored_processor.active() and Catalog.has_dos_system(Catalog.system_of_site(restored_processor.site)):
			restored_processor.direction = Ground.clear_legacy_location(restored_processor.site, restored_processor.direction)
		for unit: RefCounted in restored_rig_fleet.units:
			if unit.active() and Catalog.has_dos_system(Catalog.system_of_site(unit.site_id)):
				unit.direction = Ground.clear_legacy_location(unit.site_id, unit.direction)
	var restored_outpost := SurfaceOutpost.new()
	if schema >= 81 and not restored_outpost.restore(state.get("surface_outpost"), site_limit,
			func(site: int) -> bool: return _site_available(site, restored_expedition, restored_cartography),
			func(site: int, point: Vector3) -> bool:
				if site == restored_landing and point.distance_to(Terrain.point(site, restored_direction)) < 11.0:
					return false
				if site == restored_processor.site and point.distance_to(Terrain.point(site, restored_processor.direction)) < 8.0:
					return false
				for unit: RefCounted in restored_rig_fleet.units:
					if unit.site_id == site and point.distance_to(Terrain.point(site, unit.direction)) < 8.0:
						return false
				return true):
		return false
	var restored_coast: Dynamics.DosCoast
	if state.has("dos_coast"):
		if schema < 93 or not state.get("local_gravity", false):
			return false
		restored_coast = Dynamics.DosCoast.new()
		if not restored_coast.restore(state.dos_coast, Dynamics._sources_for(restored_system),
				restored_position, restored_velocity, restored_epoch):
			return false
	set_autopilot(false)
	position = restored_position
	velocity = restored_velocity
	yaw = float(state.yaw)
	pitch = float(state.pitch)
	roll = float(state.roll)
	_orientation_angles = restored_angles
	_orientation = restored_orientation
	flight_assist = true if pre_navigation else state.flight_assist
	local_gravity = bool(state.get("local_gravity", false))
	dos_coast = restored_coast
	watch_calendar = bool(state.get("watch_calendar", false))
	throttle = float(state.throttle)
	elapsed = float(state.elapsed)
	orbit_time = restored_epoch
	time_scale = 1
	_calendar_wait_until = -1.0
	time_paused = false if pre_calendar else state.time_paused
	docked = restored_dock
	dock_access = restored_access
	_departure_requested = restored_departure
	_departure_seconds = restored_departure_seconds
	landed_site = restored_landing
	_flyby_site = restored_flyby
	landing_direction = restored_direction
	_eva = restored_eva
	_outpost = restored_outpost
	gear_extension = restored_gear
	gear_deployed = restored_gear_command
	mining = restored_mining
	ship = restored_ship
	_ship_hangar = restored_hangar
	_player_transport = restored_transport
	market = restored_market
	supply_network = restored_network
	piracy = restored_piracy
	roster = restored_roster
	guild = restored_guild
	director = restored_director
	territory = restored_territory
	hive_council = restored_hive_council
	company = restored_company
	underworld = restored_underworld
	thargoids = restored_thargoids
	diplomacy = restored_diplomacy
	first_contact = restored_contact
	_development = restored_development
	_state_finance = restored_finance
	_interstate_industry = restored_industry
	_interstate_procurement = restored_procurement
	_industrial_exports = restored_exports
	_industrial_power = restored_power
	_pilot_power_tender = restored_tender
	_trade_ledger = restored_ledger
	if schema < 85 and restored_industry.has_feedstock() \
			and restored_market.stock(IndustrialPowerSupply.DESTINATION, IndustrialPowerSupply.GOOD) <= IndustrialPowerSupply.DEMAND_STOCK_LIMIT:
		_industrial_power.wake(restored_epoch)
	_industry_order_id = restored_order_id
	_industry_order_settled = restored_order_settled
	_industry_order_source = restored_order_source
	freight = restored_freight
	patrol = restored_patrol
	expedition = restored_expedition
	factions = restored_factions
	_faction_strategy = restored_strategy
	convoy_order = restored_convoy_order
	passengers = restored_passengers
	crew = restored_crew
	cartography = restored_cartography
	frame = restored_frame
	customs = restored_customs
	_port_account = restored_port_account
	_civic = restored_civic
	_missing_person = restored_missing
	_reconnaissance = restored_reconnaissance
	_operations = restored_operations
	_tracked_operation = ""
	_rig_fleet = restored_rig_fleet
	remote_rig = _rig_fleet.current()
	orbital_mining = restored_orbital_mining
	_processor = restored_processor
	_cargo_pods = restored_cargo_pods
	combat = restored_combat
	_turrets = restored_turrets
	_escape = restored_escape
	_maintenance = restored_maintenance
	_targeting = restored_targeting
	_law = restored_law
	_comms_receipt = ""
	navigation_computer_fitted = restored_navigation_computer
	missile_telemetry_fitted = restored_missile_telemetry
	ambient = restored_ambient
	career = restored_career
	story = restored_story
	news = restored_news
	_turner = restored_turner
	_assignments = restored_assignments
	_race = restored_race
	_periodicals = restored_periodicals
	speed_hold = restored_speed
	_mining_beam.clear()
	_tractor_beam.clear()
	star_heat = 0.0 if pre_thermal else float(state.star_heat)
	entry_heat = 0.0 if pre_entry else float(state.entry_heat)
	_entry_site = -1
	_reset_scoop()
	system_id = restored_system
	jump_target = restored_jump
	_jump_route = restored_route
	jump_seconds_left = float(restored_transit.get("remaining", 0.0))
	_jump_transit_duration = float(restored_transit.get("duration", 0.0))
	_jump_paid_fare = int(restored_transit.get("fare", 0))
	_jump_paid_pricing = restored_pricing
	_jump_requested = restored_requested
	_jump_emergency = false
	_hyperspace = restored_hyperspace
	_tracked_hyperspace_id = ""
	target = int(state.target)
	planned_target = restored_plan
	credits = int(state.credits)
	_wing_beam.clear()
	_dos_commander = restored_commander
	deliveries = int(state.deliveries)
	contract_stage = stage
	contract_origin = origin
	_contract_issuer = restored_contract_issuer
	contract_destination = destination
	contract_route_id = route_id
	contract_leg = leg
	_contract_started_at = restored_contract_start
	_contract_due_at = restored_contract_due
	boost = false
	if docked >= 0:
		if _departure_seconds >= 0.0:
			_hold_departure_pose()
		else:
			_hold_docked_pose()
	elif landed:
		_hold_landed_pose()
	_targeting.current(self)
	status_event = ""
	status_message = ""
	if not _expire_contract_if_due() and not interrupted.is_empty():
		_announce("flight_restore_interruptions", "Временные режимы остановлены при загрузке (%s). Их можно включить снова." % _interruption_names(interrupted))
	return true


func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= minimum and value <= maximum


func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return _number(value, minimum, maximum) and float(value) == floorf(float(value))
