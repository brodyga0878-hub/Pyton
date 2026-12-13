extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Fleet := preload("res://scripts/fleet_catalog.gd")
const Mounts := preload("res://scripts/hull_outfitting.gd")
const Service := preload("res://scripts/special_fleet.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var ids := {}
var rows := PackedStringArray()
var stock := {}

func _initialize() -> void:
	var model := Flight.new()
	var registry := model.shipyard_catalog_entries()
	printerr("Elite ", ProjectSettings.get_setting("application/config/version"), " selectable ", registry.size())
	assert(registry.size() == 45 and Service.VESSELS.size() == 12)
	_add(["Корабль", "ID", "Роль", "Доступность", "База, кр.", "Заказ вне наличия, кр.", "Сухая масса, т", "Трюм, ед.", "Расширенный трюм, ед.", "Экипаж с пилотом", "Ракетные места", "Турели", "Кормовое крепление", "Горный лазер", "Сборщик обломков", "Тяговый луч", "Сборщик водорода"])
	for port: int in Flight.SHIPYARD_PORTS:
		var yard := _at_port(port)
		for index in range(17):
			yard.orbit_time = index * Flight.SHIPYARD_STOCK_SECONDS
			for item: Dictionary in yard.shipyard_offers():
				stock[item.id] = true
	for item: Dictionary in registry:
		var id: String = item.id
		assert(not ids.has(id) and Mounts.MOUNTS.has(id) and Mounts.SCOOPS.has(id))
		ids[id] = true
		var supplier: int = model.shipyard_catalog_offer(id).supplier
		var flight := _at_port(supplier)
		var base := Ships.profile(id)
		if id == Ships.STARTER_HULL:
			assert(flight.shipyard_swap(Ships.FREIGHTER_HULL))
		var quote := flight.shipyard_catalog_offer(id)
		assert(quote.purchase_ok and flight.shipyard_action("catalog_purchase", id) and flight.ship.hull_id == id)
		assert(flight.ship.cargo_capacity() == base.cargo and flight.ship.crew_required() == base.crew_required)
		var order := "—"
		var yard := _at_port(supplier)
		for index in range(17):
			yard.orbit_time = index * Flight.SHIPYARD_STOCK_SECONDS
			var sample := yard.shipyard_catalog_offer(id)
			if not sample.stocked:
				assert(sample.purchase_ok and sample.purchase_cost == int(base.price) + ceili(float(base.price) * 0.1))
				order = str(sample.purchase_cost)
				break
		var turrets := {0: "Нет", Mounts.UPPER: "Верхняя", Mounts.LOWER: "Нижняя", Mounts.BOTH: "Обе"}
		var row := [item.name, id, Fleet.ROLE_LABELS[item.role], "Заказ · " + str(Catalog.site(supplier).name), str(base.price), order, str(float(base.dry_mass)).replace(".", ","), str(base.cargo), str(base.expanded_cargo), str(int(base.crew_required) + 1), str(Ships.missile_rails_for(id)), turrets[flight.ship.turret_mounts()], _yes((flight.ship.gun_mounts() & Mounts.AFT) != 0)]
		for key: String in ["mining_laser", "fragment_collector", "cargo_tractor", "hydrogen_scoop"]:
			row.append(_yes(Ships.mounts_module_for(id, key)))
		_add(row)
	for system: int in Service.GROUP_BY_SYSTEM:
		var port: int = Catalog.system(system).arrival_port
		for watch in range(Service.SHIFTS_PER_PORT):
			var flight := _at_port(port)
			var epoch := watch * Service.SHIFT_SECONDS
			if epoch > 0.0:
				assert(flight.wait_on_calendar(epoch))
				for step in range(40):
					if flight.orbit_time >= epoch:
						break
					flight.update(1.0, Vector2.ZERO, 0.0, false, false)
			assert(Fixture.depart(flight))
			var shift := Service.shift(flight)
			var ship := Service.profile(shift.id)
			assert(shift.index == watch and not ids.has(shift.id))
			ids[shift.id] = true
			var contacts := flight.traffic_contacts().filter(func(contact: Dictionary) -> bool: return contact.has("fleet_id"))
			assert(contacts.size() == 1 and contacts[0].fleet_id == ship.id)
			var row := [ship.name, ship.id, ship.job, "Встреча · %s · вахта %d" % [Catalog.site(port).name, watch + 1]]
			while row.size() < 17:
				row.append("—")
			_add(row)
	assert(ids.size() == 57 and rows.size() == 58)
	print("\n".join(rows))
	printerr("Verified purchases and contacts ", ids.size(), " · regular stock ", stock.size())
	quit()

func _at_port(port: int) -> Flight:
	var pilot := Flight.new()
	pilot.credits = 200000
	var state := pilot.snapshot()
	var berth := pilot.docking_position(port)
	state.merge({"docked": port, "target": port, "system_id": Catalog.system_of_site(port),
		"position": [berth.x, berth.y, berth.z]}, true)
	assert(pilot.restore(state) and pilot.shipyard_available())
	return pilot

func _yes(flag: bool) -> String:
	return "Да" if flag else "Нет"

func _add(row: Array) -> void:
	assert(row.size() == 17)
	rows.append("\t".join(row))
