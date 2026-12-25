extends RefCounted
## Physical equipment and consumables in the DOS yard. No state lives in
## UI nodes. CombatSystems owns the fittings, faults and mission kit.
const Combat := preload("res://scripts/combat_systems.gd")
const Ordnance := preload("res://scripts/combat_ordnance.gd")
const Fit := preload("res://scripts/dos_outfitting.gd")
const Targeting := preload("res://scripts/combat_targeting.gd")
const LIFE_INTERVAL := 3600.0
const WING_PERIOD := 2.0
const WING_RANGE := 360.0
const WING_DAMAGE := 14.0
const DESCRIPTION := {
	0:"Учебная мина · регистрирует цель без взрыва",
	1:"Мина · взвод через 1 с, срабатывает в 35 м",
	4:"Быстрая манёвренная ракета · 610 м",
	5:"Тяжёлая штурмовая ракета · 740 м",
	6:"Дальний штурмовой удар · 850 м",
	7:"Ракета таргоидов · 950 м",
	8:"Спецбоеприпас для задания с микоидом",
	9:"Боеприпас для удара по объекту задания",
	11:"Автозахват противника под прицелом",
	13:"Резервная запись таблицы DOS",
	17:"Автоматически включает исправную РЭБ",
	19:"Защищает живой груз в полёте",
	20:"Дальность обзора и захвата до 2 100 м",
	42:"Автовызов спасателей при катапультировании",
	50:"Ангар для одного Stowmaster",
	59:"Поддержка огнём и эвакуация пилота",
	60:"Срывает наведение обычных ракет",
	61:"Военная фотосъёмка по заданию",
	62:"Перевод сигналов таргоидов",
	63:"Маяк для слежения за целью задания",
	64:"Добыча вакцины в ходе экспедиции",
	65:"Курсовой лазер таргоидов",
}


# In 0.159 occupied rails and the decoy dispenser were outside the
# capacity budget. Only these two old items may explain a legacy excess.
static func valid_legacy_payload(defense: Combat, excess: int) -> bool:
	if excess == 0:
		return true
	if not defense.auxiliary.is_empty() or not defense.dos_mounts.is_empty() or defense.dos_gun == Combat.ALIEN_LASER:
		return false
	var rack := defense.ordnance
	var normal := rack.slots.count(Ordnance.DART) + rack.slots.count(Ordnance.LANCE)
	return rack.loaded_count() == normal and excess <= normal + int(rack.decoys > 0)


static func round_offer(sim: RefCounted, id: int) -> Dictionary:
	var rack: Ordnance = sim.combat.ordnance
	var kind: String = Ordnance.DOS_ROUNDS[id]
	var cost := int(Ordnance.PROFILES[kind].cost)
	var reason := ""
	if id == 7 and sim.ship.dos_model not in [46, 52]:
		reason = "Только для кораблей экспедиции"
	elif rack.slots.is_empty():
		reason = "Нет ракетных направляющих"
	elif not rack.fitted:
		reason = "Установите пусковую в «Боезапасе»"
	elif sim.combat.disabled(Combat.LAUNCHER_MODULE):
		reason = "Пусковой раме нужен ремонт"
	elif rack.free_slot() < 0:
		reason = "Все направляющие заняты"
	elif sim.dos_free_mass(sim.ship.dos_model, sim.ship.dos_drive) < Fit.equipment(id).mass:
		reason = "Недостаточно места в корпусе"
	else:
		reason = sim._dos_payment_denial(cost)
	return {"allowed": reason.is_empty(), "cost": cost, "reason": reason, "rail": rack.free_slot()}


static func module_offer(sim: RefCounted, id: int) -> Dictionary:
	var item := Fit.equipment(id)
	var defense: Combat = sim.combat
	var sale := id in defense.auxiliary
	# Raw entry 60 has sell_raw = 9000 vs buy_raw = 1000.
	var cost := -10 * mini(item.sell_raw, item.buy_raw) if sale else 10 * int(item.buy_raw)
	var reason := ""
	if sale and defense.disabled(Combat.AUXILIARY[id]):
		reason = "Сначала отремонтируйте прибор"
	elif sale and id == 50 and 59 in defense.auxiliary:
		reason = "Сначала сдайте истребитель"
	elif not sale and id in [50, 59] and sim.ship.dos_model not in [46, 68]:
		reason = "Нужен Griffin Carrier или Turner Class"
	elif not sale and id == 59 and not defense.auxiliary_ready(50):
		reason = "Установите исправный ангар"
	elif not sale and id == 60 and sim.market_contact().is_empty() and sim.ship.dos_model != 46:
		reason = "Требуется порт с теневым рынком"
	elif not sale and int(item.mass) > sim.dos_free_mass(sim.ship.dos_model, sim.ship.dos_drive):
		reason = "Недостаточно места в корпусе"
	else:
		reason = sim._dos_payment_denial(cost)
	return {"allowed": reason.is_empty(), "cost": cost, "reason": reason, "sale": sale}


# FFE FUNC_001034 applies both conversions independently per update.
# One local in-game hour is used here. Process crossed boundaries, not frames.
static func advance_hold(sim: RefCounted, previous: float) -> void:
	if sim.ship.dos_model < 0 or sim.docked >= 0 or sim.landed or sim.combat.auxiliary_ready(19):
		return
	var ticks := floori(sim.orbit_time / LIFE_INTERVAL) - floori(previous / LIFE_INTERVAL)
	if ticks <= 0:
		return
	var spoiled := 0
	for good: String in ["livestock", "slaves"]:
		var quantity := mini(ticks, sim.mining.cargo_amount(good))
		if quantity > 0 and sim.mining.remove_cargo(good, quantity):
			sim.mining.insert_cargo("meat" if good == "livestock" else "fertilizer", quantity)
			spoiled += quantity
	if spoiled:
		sim._announce("dos_hold", "Нет жизнеобеспечения. Потеря живого груза · %d т." % spoiled)


static func auto_lock(sim: RefCounted) -> void:
	if not sim.combat.auxiliary_ready(11) or not sim.combat_lock_id().is_empty() or not Targeting.airborne(sim):
		return
	var best := 0.97
	var id := ""
	for candidate: Dictionary in sim.combat_targetable_contacts().values():
		var alignment: float = sim.forward().dot(sim.position.direction_to(candidate.position))
		if alignment > best and Targeting.can_lock(sim, candidate):
			id = candidate.id
			best = alignment
	if not id.is_empty():
		sim.select_combat_contact(id)


# The fighter stays in formation and returns automatically on loss of lock.
# Its position and shot cadence follow the same clock across saves.
static func wing_contact(sim: RefCounted) -> Dictionary:
	if not sim.combat.auxiliary_ready(59) or not sim.combat.auxiliary_ready(50) or not Targeting.airborne(sim):
		return {}
	var target: Dictionary = sim.combat_lock_contact()
	if target.is_empty():
		return {}
	var frame: Basis = sim.attitude()
	var angle := fposmod(sim.orbit_time, TAU)
	var offset := frame * Vector3(23.0, 6.0 * sin(angle), -18.0 + 5.0 * cos(angle))
	var drift := frame * Vector3(0.0, 6.0 * cos(angle), -5.0 * sin(angle))
	var point: Vector3 = sim.position + offset
	if not sim.combat_line_clear(sim.position, point):
		return {}
	return {"id": "stowmaster", "name": "Stowmaster", "role": "escort", "position": point,
		"velocity": sim.velocity + drift, "hull": 100.0}


static func advance_wing(sim: RefCounted, delta: float) -> void:
	if not sim.combat.auxiliary_ready(59) or floori((sim.orbit_time - delta) / WING_PERIOD) == floori(sim.orbit_time / WING_PERIOD):
		return
	var fighter := wing_contact(sim)
	if fighter.is_empty():
		return
	var contact: Dictionary = sim.combat_lock_contact()
	if contact.is_empty() or fighter.position.distance_squared_to(contact.position) > WING_RANGE * WING_RANGE:
		return
	if sim.combat_line_clear(fighter.position, contact.position):
		sim._wing_beam = {"from": fighter.position, "to": contact.position, "until": sim.orbit_time + 0.14,
			"system": sim.system_id, "hostile": false}
		sim._apply_contact_damage(contact, WING_DAMAGE)


static func advance_mine(sim: RefCounted, delta: float) -> void:
	var mine: Dictionary = sim.combat.ordnance.missile
	var profile: Dictionary = Ordnance.PROFILES[mine.type]
	var start := maxf(sim.orbit_time - delta, mine.expires - profile.life + Ordnance.ARM_TIME)
	var finish := minf(sim.orbit_time, mine.expires)
	if mine.system == sim.system_id and start < finish:
		var first := INF
		var victim := {}
		for row: Dictionary in sim.combat_targetable_contacts().values():
			var from: Vector3 = row.position - row.velocity * (sim.orbit_time - start)
			var to: Vector3 = row.position - row.velocity * (sim.orbit_time - finish)
			var fraction := Ordnance.contact_fraction(from - mine.position, to - mine.position, Ordnance.MINE_RADIUS)
			if fraction < first and sim.combat_line_clear(mine.position, from.lerp(to, fraction)):
				first = fraction
				victim = row
		if not victim.is_empty():
			mine.clear()
			if profile.damage > 0.0:
				sim._apply_contact_damage(victim, profile.damage)
			else:
				sim._announce("dos_practice", "Учебная мина отметила цель «%s»." % victim.name)
			return
	if mine.system != sim.system_id or sim.orbit_time >= mine.expires:
		mine.clear()
