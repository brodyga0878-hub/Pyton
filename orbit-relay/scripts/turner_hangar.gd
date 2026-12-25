extends RefCounted
## Scripted handovers are separate from regular yard pools and trade-in.
const DOS := preload("res://scripts/dos_outfitting.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Combat := preload("res://scripts/combat_systems.gd")
const Rig := preload("res://scripts/mining_rig.gd")


static func _loadout(model: int) -> Combat:
	var combat := Combat.new()
	combat.dos_gun = 65 if model == DOS.WARSHIP else 55
	combat.shield_fitted = true
	combat.shield = Combat.SHIELD_CAPACITY
	combat.ecm_fitted = true
	combat.ecm_advanced = true
	combat.ordnance.fitted = true
	combat.ordnance.resize_rack(int(DOS.ship(model).missiles))
	if model == DOS.QUEST:
		combat.auxiliary.append(50)
		combat.auxiliary.append(59)
	else:
		_arm(combat)
	return combat


static func _arm(combat: Combat) -> void:
	combat.weapon = Combat.PULSE
	combat.dos_gun = 65
	combat.ordnance.fitted = true
	while combat.ordnance.load_round("thargoid"):
		pass


static func upgrade(sim: RefCounted) -> void:
	if sim.ship.dos_model == DOS.QUEST:
		_arm(sim.combat)
		# The outward and return legs must fit without services on Hotice.
		sim.ship.military_fuel = sim.ship.military_capacity()
		sim.ship.military_waste = 0


static func denial(sim: RefCounted, model: int) -> String:
	if sim.crew.status(sim.orbit_time).count > 0:
		return "Корпус одноместный. Сначала рассчитайтесь с экипажем."
	if sim.mining.phase != Rig.STOWED or sim.combat.has_active_ordnance():
		return "Верните модуль и дождитесь завершения стрельбы."
	var shell := DOS.shell_id(model)
	var extra := int(model == DOS.WARSHIP)
	if sim.mining.ore_hold + extra > sim.ship.cargo_capacity_for(shell):
		return "Освободите трюм для смены корабля и подарков."
	var mass := int(sim._dos_fitted_mass(shell, sim.ship, _loadout(model), sim._rig_fleet,
		sim._targeting, sim._maintenance, sim._hyperspace))
	if not sim.ship.cargo_tractor:
		mass += int(DOS.equipment(35).mass)
	if mass > DOS.available_mass(model, 13):
		return "Освободите %d т под оснащение нового корпуса." % (mass - DOS.available_mass(model, 13))
	return ""


static func handover(sim: RefCounted, model: int) -> void:
	# Called only from an enabled story choice. The complete new loadout,
	# payload, crew and rig were validated before touching the old vessel.
	var shell := DOS.shell_id(model)
	if sim.ship.hull_id != shell:
		sim.ship.swap_hull(shell)
	sim.ship.fit_dos_model(model, 13)
	sim.ship.hull = Ship.MAX_HULL
	sim.ship.fuel = sim.ship.capacity()
	sim.ship.military_fuel = sim.ship.military_capacity()
	sim.ship.military_waste = 0
	sim.ship.install_reserved_fitting("cargo_tractor")
	sim.ship.cargo_tractor = true
	sim.combat = _loadout(model)
	sim._turrets.adapt_to(sim.ship.gun_mounts())
	sim.mining.cargo_capacity = sim.ship.cargo_capacity()
	sim._clear_dos_route()
	if model == DOS.QUEST:
		sim.set_story_equipment(61, true)
		sim.set_story_equipment(62, true)
	else:
		sim.mining.insert_cargo("alien_artefacts", 1)
