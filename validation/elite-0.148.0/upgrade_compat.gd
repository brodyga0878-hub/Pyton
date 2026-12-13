extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Library := preload("res://scripts/voyage_library.gd")
const Session := preload("res://scripts/session_io.gd")
const MERCURY := Catalog.STREAMED_SITE_LIMIT + 1
const SOLAR_SAVE := "user://old-solar.json"
const REPORT := "user://old-solar-diagnostics.zip"
const NEW_REPORT := "user://new-tender-diagnostics.zip"
const OLD_TENDER := "user://old-active-player-tender.json"
const OLD_TENDER_REPORT := "user://old-active-player-tender.zip"
const OLD_COMMANDER := "user://old-commander.json"
const OLD_PASSENGERS := "user://old-passengers.json"
const OLD_DEPOSIT := "user://old-deposit.json"
const OLD_IDLE := "user://old-idle.json"
const OLD_QUEUE := "user://old-queue.json"
const OLD_STELLAR := "user://old-stellar-scoop.json"
const OLD_GIANT := "user://old-giant.json"
const OLD_COLONY := "user://old-colony.json"
const COMMANDER_NAME := "TALVEX"
const ShipSystems := preload("res://scripts/ship_systems.gd")
const LEGACY_EXPORT := "user://old-circuit-freight.json"
const LEGACY_POWER := "user://old-power-freight.json"
const LEGACY_PAID := "user://old-paid-trades.json"
const SLOT := "Рейс с посадкой на Меркурии"
const STEP := 1.0 / 60.0
const CIRCUITS := "circuits"
const FACTORY_PORT := 10
const BUYER_PORT := 3
const LOT := 6
const POWER := "power_cells"
const POWER_SOURCE := 0
const POWER_LOT := 4

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	var flags := Array(OS.get_cmdline_user_args())
	var version := str(ProjectSettings.get_setting("application/config/version"))
	if _expect(flags.size() == 2 and int(flags[1]) == Flight.SAVE_SCHEMA, "The release has the actual expected save schema"):
		if flags[0] == "--old" and _expect(version == "0.147.0" and Flight.SAVE_SCHEMA == 87, "Open the actual published 0.147.0 package"):
			_prepare_solar()
			_prepare_campaign()
			_prepare_power_trade()
			_prepare_pilot_tender()
			_prepare_commander()
			_prepare_passengers()
			_prepare_finance_and_industry()
			_prepare_flight_records()
		elif flags[0] == "--new" and _expect(version == "0.148.0" and Flight.SAVE_SCHEMA == 88, "Open the candidate 0.148.0 package"):
			_resume_solar()
			_resume_campaign()
			_resume_booked_trade(LEGACY_EXPORT, "industrial_export_status", "circuits_npc", BUYER_PORT, CIRCUITS, LOT, 0)
			_resume_booked_trade(LEGACY_POWER, "industrial_power_status", "power_npc", FACTORY_PORT, POWER, POWER_LOT, 1)
			_resume_paid_trades()
			_resume_pilot_tender()
			_resume_commander()
			_resume_passengers()
			_resume_finance_and_industry()
			_resume_flight_records()
		elif flags[0] not in ["--old", "--new"]:
			_expect(false, "Select exactly one checkpoint phase")
	for failure: String in _failures:
		printerr(failure)
	print("Save compatibility %s: %d checks, %d failures" % [version, _checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _prepare_solar() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	if not _expect(pilot.target == Catalog.SOLAR_EARTH and pilot.select_target(MERCURY),
			"Start above Earth and select Mercury at its published numeric site ID"):
		return
	pilot.set_autopilot(true)
	for _frame in range(ceili(170.0 / STEP)):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.landed and pilot.landed_site == MERCURY and pilot.ship.hull == 100.0
			and pilot.survey_action(MERCURY) and pilot.body_dossier(MERCURY).known,
			"An ordinary approach lands safely on Mercury and records a survey"):
		return
	var solar := pilot.snapshot()
	if not _expect(Session.save_state(solar, SOLAR_SAVE) == OK and Library.create_slot(SLOT, solar).get("ok", false),
			"Save the landed survey both as JSON and as a separate named voyage"):
		return
	var journal := Session.new()
	journal.trace("compat_solar_landed", {"site": MERCURY, "epoch": pilot.orbit_time})
	var report := journal.export_report(solar, REPORT)
	_expect(report.ok and report.includes_flight_state and FileAccess.file_exists(REPORT),
		"A real diagnostics archive carries the exact playable state and event journal")


func _prepare_campaign() -> void:
	var pilot := Flight.new()
	pilot.credits = 1200
	var offers := pilot.crew_candidates()
	if not _expect(not offers.is_empty() and pilot.crew_hire(int(offers[0].id)),
			"Hire an actual crew member under the prior version"):
		return
	if not _expect(pilot.service_action("bank_borrow") and pilot.interstate_industry_action("accept")
			and pilot.market_trade("ore", "buy", Flight.INDUSTRY_LOT),
			"Use the normal bank, procurement and market operations"):
		return
	var first_dispatch := float(pilot.interstate_industry_status().npc.next_at)
	pilot.update(first_dispatch + 0.125 - pilot.orbit_time, Vector2.ZERO, 0.0, false, false)
	var cargo: Dictionary = pilot.interstate_industry_status().npc
	if _expect(cargo.phase == "in_transit" and cargo.loaded == Flight.INDUSTRY_LOT and int(cargo.completed) == 0,
			"The saved carrier is hauling a real unpaid ore shipment"):
		_expect(Session.save_state(pilot.snapshot()) == OK, "Write the occupied campaign autosave using schema 87")
	var chips := int(pilot.market.stock(FACTORY_PORT, CIRCUITS))
	var receiver_stock := int(pilot.market.stock(BUYER_PORT, CIRCUITS))
	_advance_game_to(pilot, 425.125)
	var factory := pilot.interstate_industry_status()
	var carrier: Dictionary = pilot.call("industrial_export_status")
	var moving := pilot.snapshot()
	if _expect(factory.produced == LOT and factory.npc.completed == 1 and carrier.loaded == LOT
			and carrier.dispatched == LOT and carrier.reserved > carrier.spent and carrier.paid == 0
			and pilot.market.stock(FACTORY_PORT, CIRCUITS) == chips and pilot.market.stock(BUYER_PORT, CIRCUITS) == receiver_stock
			and moving.industrial_exports.version == 2 and carrier.reserved_duty > 0 and moving.has("trade_ledger"),
			"The published build puts six newly manufactured chips into one real taxed unpaid cargo flight"):
		_expect(Session.save_state(moving, LEGACY_EXPORT) == OK, "Write the loaded old commercial shipment as a separate save")


func _resume_solar() -> void:
	var pilot := Flight.new()
	var saved := Session.load_single_state(SOLAR_SAVE)
	if not _expect(pilot.restore(saved) and pilot.system_id == Catalog.SOLAR_SYSTEM and pilot.landed_site == MERCURY
			and pilot.target == MERCURY and pilot.body_dossier(MERCURY).known and pilot.ship.hull == 100.0,
			"The saved landed target and its personal survey resolve to the same body ID"):
		return
	var site := Catalog.site(MERCURY)
	_expect(pilot.body_dossier(MERCURY).name == "Меркурий" and site.get("identity", {}).get("official_name", "") == "Mercury",
		"The old Solar body keeps the official catalog identity and its Russian name")
	var report := Flight.new()
	_expect(Import.load_file(REPORT, report.restore).error == OK and report.snapshot() == pilot.snapshot(),
		"The old diagnostics ZIP restores precisely the same landed flight and observations")
	var slots := Library.list_slots()
	var named := Flight.new()
	_expect(slots.size() == 1 and slots[0].name == SLOT and Library.load_slot(str(slots[0].id), named.restore)
		and named.snapshot() == pilot.snapshot(), "The prior named voyage reloads with its independent label and state")
	_expect(pilot.dock_action() and not pilot.landed and pilot.system_id == Catalog.SOLAR_SYSTEM,
		"The recovered voyage can lift off normally from Mercury")


func _resume_campaign() -> void:
	var pilot := Flight.new()
	if not _expect(Session.load_valid_state(Session.SAVE_PATH, pilot.restore) == Session.LoadResult.PRIMARY,
			"Load the real prior campaign autosave through the normal validator"):
		return
	var saved := Session.load_single_state(Session.SAVE_PATH)
	var snapshot := pilot.snapshot()
	for field: String in ["market", "crew", "industry_order", "interstate_industry", "interstate_procurement", "trade_ledger"]:
		_expect(JSON.parse_string(JSON.stringify(snapshot.get(field), "", true, true)) == saved.get(field),
			"Campaign record round-trips through JSON: " + field)
	var cargo: Dictionary = pilot.interstate_industry_status().npc
	var wallet := pilot.credits
	var before: Dictionary = pilot.state_finance_status().treasuries[Flight.INDUSTRY_AUTHORITY]
	if not _expect(cargo.phase == "in_transit" and cargo.loaded == Flight.INDUSTRY_LOT and cargo.completed == 0
			and pilot.crew_status().count == 1 and pilot.state_finance_status().remaining == 330
			and pilot.mining.cargo_amount("ore") == Flight.INDUSTRY_LOT and wallet == int(saved.credits),
			"The restored flight holds its own ore, active crew, prior loan and unpaid NPC cargo"):
		return
	pilot._advance_world_calendar(float(cargo.next_at) + 0.125 - pilot.orbit_time)
	var delivered := pilot.interstate_industry_status()
	var after: Dictionary = pilot.state_finance_status().treasuries[Flight.INDUSTRY_AUTHORITY]
	_expect(delivered.npc.completed == 1 and delivered.npc.loaded == 0 and delivered.ore == Flight.INDUSTRY_LOT
		and after.payouts == before.payouts + Flight.INDUSTRY_GROSS and after.tariffs == before.tariffs + Flight.INDUSTRY_DUTY
		and pilot.credits == wallet, "The old carrier reaches its destination and the state records one payment and duty")
	pilot._advance_world_calendar(float(delivered.next_at) + 0.125 - pilot.orbit_time)
	_expect(pilot.interstate_industry_status().produced == 2 and pilot.interstate_industry_status().npc.completed == 1
		and pilot.state_finance_status().treasuries[Flight.INDUSTRY_AUTHORITY] == after,
		"Production resumes after the recovered delivery without repeating the settlement")


func _prepare_power_trade() -> void:
	var pilot := Flight.new()
	if not _expect(pilot.service_action("bank_borrow") and pilot.interstate_industry_action("accept")
			and pilot.market.change_stock(FACTORY_PORT, POWER, -pilot.market.stock(FACTORY_PORT, POWER)),
			"Prepare the factory's genuine uncovered power demand in an independently financed older voyage"):
		return
	_advance_game_to(pilot, 290.125)
	var carrier: Dictionary = pilot.call("industrial_power_status")
	var cutoff := 530.0
	while carrier.loaded == 0 and pilot.orbit_time < cutoff:
		_advance_game_to(pilot, minf(cutoff, pilot.orbit_time + 1.0))
		carrier = pilot.call("industrial_power_status")
	var state := pilot.snapshot()
	if not _expect(carrier.loaded == POWER_LOT and carrier.reserved > carrier.spent and carrier.reserved_duty > 0
			and carrier.completed == 0 and state.has("industrial_power_supply") and state.has("trade_ledger")
			and pilot.interstate_industry_status().ore >= 2 and pilot.market.stock(FACTORY_PORT, POWER) == 0,
			"The published build has four real power cells on board before payment and historical ore receipts"):
		return
	_expect(Session.save_state(state, LEGACY_POWER) == OK, "Write the loaded old energy carrier as a separate save")
	_advance_game_to(pilot, 810.125)
	var power: Dictionary = pilot.call("industrial_power_status")
	var chips: Dictionary = pilot.call("industrial_export_status")
	var treasuries := pilot.state_finance_status().treasuries as Array
	if _expect(power.completed > 0 and chips.completed > 0 and power.duties_paid > 0 and chips.duties_paid > 0
			and treasuries[0].customs_income == chips.duties_paid and treasuries[1].customs_income == power.duties_paid,
			"The exact old build physically unloads both commodities and credits their separate state treasuries"):
		_expect(Session.save_state(pilot.snapshot(), LEGACY_PAID) == OK, "Write both paid ledgers and markets as a distinct pre-upgrade save")


func _resume_booked_trade(path: String, method: String, kind: String, receiving_port: int, good: String, lot: int, treasury: int) -> void:
	var pilot := Flight.new()
	var previous := Session.load_single_state(path)
	if not _expect(previous.get("schema", -1) == 87 and pilot.restore(previous), "Restore the actual loaded 0.147 shipment: " + kind):
		return
	var shipment: Dictionary = pilot.call(method)
	var ledger: Dictionary = pilot.call("industrial_ledger_status", kind)
	var gross := int(shipment.reserved)
	var duty := int(shipment.reserved_duty)
	var before: Dictionary = pilot.state_finance_status().treasuries[treasury]
	var before_stock := pilot.market.stock(receiving_port, good)
	if not _expect(shipment.loaded == lot and shipment.completed == 0 and shipment.paid == 0 and gross > 0 and duty > 0
			and int(ledger.count) == 0 and int(before.customs_income) == 0,
			"Retain the frozen booked invoice without creating historic revenue or a register entry: " + kind):
		return
	_advance_game_to(pilot, float(shipment.next_at) + 0.125)
	var after: Dictionary = pilot.state_finance_status().treasuries[treasury]
	var done: Dictionary = pilot.call(method)
	var rows: Array = pilot.call("industrial_ledger_status", kind).get("rows", [])
	if not _expect(done.completed == 1 and done.loaded == 0 and done.paid == gross and done.last_duty == duty
			and after.customs_income == int(before.customs_income) + duty and pilot.market.stock(receiving_port, good) == before_stock + lot
			and rows.size() == 1 and rows[0].gross == gross and rows[0].duty == duty and rows[0].net == gross - duty,
			"One real unloading registers and credits the locked old receipt exactly once: " + kind):
		return
	var cold := Flight.new()
	if _expect(cold.restore(_json(pilot.snapshot())), "Cold restore the paid record: " + kind):
		_advance_game_to(cold, cold.orbit_time + 0.125)
		_expect(cold.call("industrial_ledger_status", kind).get("rows", []) == rows
			and cold.state_finance_status().treasuries[treasury] == after,
			"Cold reload neither pays nor registers the delivered cargo again: " + kind)


func _resume_paid_trades() -> void:
	var old := Session.load_single_state(LEGACY_PAID)
	var pilot := Flight.new()
	if not _expect(old.get("schema", -1) == 87 and pilot.restore(old), "Reload both previously paid factory shipments"):
		return
	var state: Dictionary = _json(pilot.snapshot())
	var power: Dictionary = pilot.call("industrial_power_status")
	var chips: Dictionary = pilot.call("industrial_export_status")
	var treasuries := pilot.state_finance_status().treasuries as Array
	var register: Dictionary = pilot.call("industrial_ledger_status")
	var tender: Dictionary = pilot.call("pilot_power_tender_status")
	_expect(state.schema == Flight.SAVE_SCHEMA and state.market == old.market
		and state.industrial_exports == old.industrial_exports and state.industrial_power_supply == old.industrial_power_supply
		and pilot.credits == int(old.credits) and treasuries[0].customs_income == chips.duties_paid
		and treasuries[1].customs_income == power.duties_paid and chips.duties_paid > 0 and power.duties_paid > 0,
		"Legacy carrier ledgers, dated market stocks, account balances and both government deposits remain genuine")
	_expect(register.count > 0 and state.trade_ledger == old.trade_ledger and tender.completed == 0 and tender.reserved == 0 and tender.duties_paid == 0,
		"The existing register retains historical settlements and an unbooked tender remains clear")


func _jump_to_factory(pilot: Flight) -> bool:
	if not pilot.dock_action():
		return false
	for _frame in range(900):
		if pilot.docked < 0:
			break
		_tick(pilot)
	if pilot.docked >= 0:
		return false
	pilot.change_throttle(0.18)
	for _frame in range(1800):
		if pilot.jump_status(Catalog.VELAR_SYSTEM).ok:
			break
		_tick(pilot)
	if not pilot.start_jump():
		return false
	for _frame in range(360):
		_tick(pilot)
		if pilot.jump_seconds_left <= 0.0:
			break
	if pilot.system_id != Catalog.VELAR_SYSTEM or not pilot.select_target(FACTORY_PORT):
		return false
	pilot.set_autopilot(true)
	for _frame in range(9600):
		_tick(pilot)
		if not pilot.autopilot:
			return pilot.docked == FACTORY_PORT
	return false


func _tick(pilot: Flight) -> void:
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)


func _advance_game_to(pilot: Flight, epoch: float) -> void:
	pilot.update(maxf(0.0, epoch - pilot.orbit_time), Vector2.ZERO, 0.0, false, false)


func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition


func _commander_fixture(malformed: bool, balance := 43129, pilot := "TALVEX", control_tag := 3,
		player_slot := 17, slot_echo := 17) -> PackedByteArray:
	var core := PackedByteArray([17, 0, 0, 0])
	for block: int in [0x984a, 0x556a, 0x51]:
		var expanded := PackedByteArray()
		expanded.resize(block)
		if block == 0x984a:
			var object_start := 0x74 + 17 * 0x152
			expanded.encode_u32(object_start + 0x82, 43)
			expanded[object_start + 0x86] = slot_echo
			expanded[object_start + 0x87] = control_tag
			expanded[object_start + 0xd0] = 4
			expanded.encode_u32(object_start + 0x11e, 0x30000000)
		if block == 0x556a:
			expanded.encode_u32(0, 0x80000000)
			expanded.encode_u32(4, 0x00121cf7)
			expanded.encode_s32(0x00c0, player_slot)
			expanded[0xe8] = 0x2a
			expanded.encode_u32(0x010a, 0x02a49718)
			expanded.encode_s32(0x0114, balance)
			expanded.encode_s32(0x0118, 48)
			expanded.encode_s32(0x0120, 31)
			expanded.encode_u16(0x015a, 29)
			expanded.encode_s32(0x019c, -12)
			expanded.encode_u32(0x01a0, 0x80000035)
			expanded.encode_u32(0x01a4, 1250)
			expanded.encode_s32(0x4ef0, 2)
			var encoded := pilot.to_utf8_buffer()
			for i in range(encoded.size()):
				expanded[0x5552 + i] = encoded[i]
		if malformed and block == 0x51:
			core.append_array(PackedByteArray([0, 255]))
		else:
			var cursor := 0
			while cursor < expanded.size():
				var value := expanded[cursor]
				core.append(value)
				cursor += 1
				if value == 0:
					var following := 0
					while following < 255 and cursor < expanded.size() and expanded[cursor] == 0:
						following += 1
						cursor += 1
					core.append(following)
		if block == 0x984a:
			var fixed := PackedByteArray()
			fixed.resize(320)
			fixed[9] = 238
			core.append_array(fixed)
	if core.size() % 2 != 0:
		core.append(0)
	var seal := 0x12354582
	for index in range(0, core.size(), 2):
		var original := core.decode_s16(index)
		core.encode_u16(index, (original ^ seal) & 0xffff)
		seal = (2 * (seal + original)) & 0xffffffff
	var wrapped := PackedByteArray()
	wrapped.resize(20)
	wrapped.append_array(core)
	wrapped.resize(wrapped.size() + 4)
	wrapped.encode_u32(wrapped.size() - 4, seal)
	return wrapped



func _prepare_pilot_tender() -> void:
	var pilot := Flight.new()
	if not _expect(pilot.restore(Session.load_single_state(LEGACY_POWER)) and pilot.station_services_available() and pilot.docked == POWER_SOURCE,
			"Start the prior player voyage at the supplier while a valid plant shortage persists"):
		return
	if not _expect(pilot.pilot_power_tender_action("accept") and pilot.market_trade(POWER, "buy", POWER_LOT)
			and pilot.pilot_power_tender_action("route") and _jump_to_factory(pilot),
			"Purchase the tender cargo with the old bank loan and fly the prior version's actual delivery"):
		return
	var before := pilot.credits
	if not _expect(pilot.pilot_power_tender_action("deliver") and not pilot.pilot_power_tender_action("deliver")
			and pilot.credits == before + 323 and pilot.industrial_ledger_status("power_player").count == 1,
			"The published build itself settles the first physical shipment and records one player's receipt"):
		return
	if not _expect(pilot.market_trade(POWER, "buy", POWER_LOT) and pilot.mining.cargo_amount(POWER) == POWER_LOT,
			"Purchase a second four-unit lot with earned credits after the old shipment"):
		return
	var cutoff := pilot.orbit_time + 600.0
	while not pilot.pilot_power_tender_status().can_accept and pilot.orbit_time < cutoff:
		_advance_game_to(pilot, minf(cutoff, pilot.orbit_time + 1.0))
	if not _expect(pilot.pilot_power_tender_action("accept") and pilot.pilot_power_tender_status().can_deliver,
			"The next real need accepts another four-cell order with the purchased physical cargo aboard"):
		return
	var active := pilot.pilot_power_tender_status()
	var state := pilot.snapshot()
	if not _expect(active.phase == "in_transit" and active.id == 2 and active.reserved == 340 and active.completed == 1
			and pilot.industrial_ledger_status("power_player").rows[0].gross == 340 and pilot.state_finance_status().remaining == 330,
			"The old checkpoint has separate settled and reserved invoices, a live loan and the exact cargo"):
		return
	_expect(Session.save_state(state, OLD_TENDER) == OK, "Write the true old pilot invoice and active order under schema 87")
	var report := Session.new().export_report(state, OLD_TENDER_REPORT)
	_expect(report.ok and report.includes_flight_state and FileAccess.file_exists(OLD_TENDER_REPORT),
		"Write the published diagnostics ZIP with the real old pilot invoice and reserved order")


func _resume_pilot_tender() -> void:
	var pilot := Flight.new()
	var prior := Session.load_single_state(OLD_TENDER)
	if not _expect(prior.get("schema", -1) == 87 and pilot.restore(prior), "Reload the true schema 87 pilot tender"):
		return
	var active := pilot.pilot_power_tender_status()
	var state: Dictionary = _json(pilot.snapshot())
	var receipt := pilot.industrial_ledger_status("power_player")
	var old_tender: Dictionary = prior.pilot_power_tender
	if not _expect(active.phase == "in_transit" and active.id == 2 and active.reserved == 340 and active.completed == 1
			and state.pilot_power_tender == old_tender and state.trade_ledger == prior.trade_ledger
			and receipt.count == 1 and receipt.rows[0].gross == 340 and receipt.rows[0].duty == 17 and receipt.rows[0].net == 323
			and pilot.mining.cargo_amount(POWER) == POWER_LOT and pilot.credits == int(prior.credits)
			and pilot.state_finance_status().remaining == 330 and not pilot.state_finance_status().get("deposit", {}).get("active", true),
			"Keep the old pilot register, reserved invoice, cargo, cash and loan without creating a savings deposit"):
		return
	var report := Flight.new()
	_expect(Import.load_file(OLD_TENDER_REPORT, report.restore).error == OK and report.snapshot() == pilot.snapshot(),
		"The old active tender and confirmed receipt both survive their ZIP import")
	var market_before := pilot.market.stock(FACTORY_PORT, POWER)
	var treasury_before: Dictionary = pilot.state_finance_status().treasuries[1]
	var cash_before := pilot.credits
	if not _expect(pilot.pilot_power_tender_action("deliver") and not pilot.pilot_power_tender_action("deliver")
			and pilot.credits == cash_before + 323 and pilot.market.stock(FACTORY_PORT, POWER) == market_before + POWER_LOT
			and pilot.mining.cargo_amount(POWER) == 0 and pilot.state_finance_status().treasuries[1].customs_income == int(treasury_before.customs_income) + 17,
			"The old new shipment unloads and pays only once after the update"):
		return
	var register := pilot.industrial_ledger_status("power_player")
	var settled := Flight.new()
	_expect(register.count == 2 and register.rows[0].sequence == 2 and register.rows[1].sequence == 1
		and settled.restore(_json(pilot.snapshot())) and not settled.pilot_power_tender_action("deliver")
		and settled.industrial_ledger_status("power_player") == register,
		"Cold reload retains the prior invoice plus precisely one additional settlement in order")


func _prepare_commander() -> void:
	var record := Import.portable_commander(Import.inspect_commander(_commander_fixture(false)))
	var flight := Flight.new()
	if _expect(record.get("pilot", "") == COMMANDER_NAME and flight.start_commander_voyage(record, ShipSystems.INTERCEPTOR_HULL)
			and flight.commander_record() == record and flight.credits == 4312 and flight.mining.cargo_amount("hydrogen") == 12,
			"The prior APK imports a synthetic Commander fixture through its real importer and preserves the playable selection"):
		_expect(Session.save_state(flight.snapshot(), OLD_COMMANDER) == OK, "Write the real old imported Commander voyage")


func _resume_commander() -> void:
	var old := Session.load_single_state(OLD_COMMANDER)
	var flight := Flight.new()
	_expect(old.get("schema", -1) == 87 and flight.restore(old) and _json(flight.commander_record()) == old.dos_commander
		and flight.commander_record().pilot == COMMANDER_NAME and flight.credits == 4312 and flight.ship.hull_id == ShipSystems.INTERCEPTOR_HULL
		and flight.mining.cargo_amount("hydrogen") == 12 and flight.system_id == Catalog.SOLAR_SYSTEM,
		"The external Commander identity, numeric cargo, chosen hull and starting wealth survive schema migration")


func _prepare_passengers() -> void:
	var flight := Flight.new()
	if _expect(flight.service_action("bank_borrow") and flight.passenger_accept(FACTORY_PORT)
			and flight.passenger_status().active and flight.passenger_follow(),
			"Use the prior bank and public passenger board to hold a real passenger group aboard"):
		_expect(Session.save_state(flight.snapshot(), OLD_PASSENGERS) == OK, "Write the exact old passengers and already credited advance")


func _resume_passengers() -> void:
	var old := Session.load_single_state(OLD_PASSENGERS)
	var flight := Flight.new()
	if not _expect(old.get("schema", -1) == 87 and flight.restore(old), "Reload the real pre-update passenger group"):
		return
	var status := flight.passenger_status()
	var finance := flight.state_finance_status()
	_expect(status.active and status.origin == POWER_SOURCE and status.destination == FACTORY_PORT and status.advance_percent == 25
		and flight.credits == int(old.credits) and status.advance == floori(float(status.fare) * 0.25)
		and finance.remaining == 330 and finance.deposit.active == false and flight.jump_target == Catalog.VELAR_SYSTEM,
		"Passengers keep the locked 25 percent advance, a real debt and destination while a new deposit remains empty")
	var reopened := Flight.new()
	_expect(reopened.restore(_json(flight.snapshot())) and reopened.passenger_status() == status
		and reopened.state_finance_status().deposit.active == false and reopened.credits == flight.credits,
		"Cold reload cannot issue the passenger advance twice or open a bank deposit")


func _prepare_finance_and_industry() -> void:
	var bank := Flight.new()
	bank.credits = 550
	if _expect(bank.service_action("bank_deposit_large") and bank.credits == 50,
			"The prior game opens a funded deposit"):
		bank._advance_world_calendar(1199.5)
		_expect(bank.service_offer("bank_withdraw").cost == 500 and Session.save_state(bank.snapshot(), OLD_DEPOSIT) == OK,
			"Save the deposit half a second before it matures")
	var idle := Flight.new()
	idle._advance_world_calendar(86400.0)
	var ledger := idle.interstate_industry_status()
	_expect(ledger.produced == 64 and ledger.factory_phase == "waiting_ore"
		and idle.industrial_ledger_status().recorded_count == 16 and _built_ports(idle).size() == 2
		and Session.save_state(idle.snapshot(), OLD_IDLE) == OK,
		"The day-old 0.147 industrial save is genuinely idle at 64 circuits and two new stations")
	var colony := Flight.new()
	for i in range(250):
		colony._advance_world_calendar(10.0)
		if _active_colony(colony).size() > 0:
			break
	_expect(not _active_colony(colony).is_empty() and Session.save_state(colony.snapshot(), OLD_COLONY) == OK,
		"Save the old economy during a paid faction construction shipment")


func _built_ports(flight: Flight) -> Array:
	var result := []
	for faction: Dictionary in flight.faction_strategy_status():
		result.append_array(faction.completed_ports)
	result.sort()
	return result


func _active_colony(flight: Flight) -> Dictionary:
	for row: Dictionary in flight.faction_strategy_status():
		if not row.shipment.is_empty():
			return row
	return {}


func _prepare_flight_records() -> void:
	var queue := Flight.new()
	queue._launch()
	queue.select_target(POWER_SOURCE)
	queue.set_flight_assist(false)
	queue.position = queue.docking_position(POWER_SOURCE) + queue.station_axis(POWER_SOURCE) * 32.0
	queue.velocity = queue.target_velocity(POWER_SOURCE)
	queue.yaw = 0.0
	queue.pitch = 0.0
	queue.roll = queue.station_angle(POWER_SOURCE)
	_expect(queue.dock_clearance_action() and queue.dock_access_status(POWER_SOURCE).phase == "queued"
		and Session.save_state(queue.snapshot(), OLD_QUEUE) == OK, "Save an already reserved, in-range incoming docking request")
	var scoop := Flight.new()
	scoop._launch()
	scoop.select_target(Catalog.STAR_ID)
	scoop.position = scoop.target_position(Catalog.STAR_ID) + Vector3.BACK * 310.0
	scoop.velocity = Vector3.ZERO
	if _expect(scoop.scoop_action() and scoop.scooping, "The old version permits a stationary intake in the collection band"):
		for i in range(15):
			_tick(scoop)
		_expect(scoop.scooping and scoop.scoop_status().relative_speed == 0.0 and scoop.scoop_status().progress > 0.0
			and scoop.mining.cargo_amount("hydrogen") == 0 and Session.save_state(scoop.snapshot(), OLD_STELLAR) == OK,
			"Save an actual partly filled canister before the stationary-intake rule changed")
	var giant := Flight.new()
	giant._launch()
	giant.set_flight_assist(false)
	var body := Catalog.GAS_GIANT_ID
	giant.select_target(body)
	giant.position = giant.target_position(body) + Vector3.UP * float(Catalog.site(body).radius) * 2.55
	giant.velocity = giant.target_velocity(body) + Vector3(1.75, -0.15, 0.0)
	_expect(giant.set_local_gravity(true) and giant.local_gravity and Session.save_state(giant.snapshot(), OLD_GIANT) == OK,
		"Save the orbital state of a pilot using local gravity in the prior game")


func _resume_finance_and_industry() -> void:
	var bank := Flight.new()
	if _expect(bank.restore(Session.load_single_state(OLD_DEPOSIT)) and bank.credits == 50
			and bank.state_finance_status().deposit.active and not bank.state_finance_status().deposit.mature
			and bank.service_offer("bank_withdraw").cost == 500, "Credit the prior principal without a premature interest payout"):
		bank._advance_world_calendar(0.5)
		_expect(bank.state_finance_status().deposit.mature and bank.service_offer("bank_withdraw").cost == 520
			and bank.service_action("bank_withdraw") and bank.credits == 570 and not bank.service_action("bank_withdraw"),
			"The old deposit matures at its original time and pays 520 exactly once")
		var closed := Flight.new()
		_expect(closed.restore(_json(bank.snapshot())) and closed.credits == 570 and not closed.service_action("bank_withdraw"),
			"Cold loading the collected term cannot create new income")
	var idle := Flight.new()
	var day := Session.load_single_state(OLD_IDLE)
	if _expect(day.get("schema", -1) == 87 and idle.restore(day) and idle.orbit_time == 86400.0 and idle.docked == 0
			and idle.interstate_industry_status().produced == 64 and idle.industrial_ledger_status().recorded_count == 16
			and _built_ports(idle).size() == 2 and idle.credits == int(day.credits),
			"The idle factory, market and commissioned colonies migrate without inventing retrospective payments"):
		var built := _built_ports(idle)
		var resumed := Flight.new()
		_expect(resumed.restore(_json(idle.snapshot())) and _built_ports(resumed) == built
			and resumed.interstate_industry_status().produced == 64, "Cold load of the upgraded idle economy preserves its origin")
		_resume_idle_production(resumed)
	var colony := Flight.new()
	var old := Session.load_single_state(OLD_COLONY)
	if _expect(colony.restore(old) and not _active_colony(colony).is_empty() and _built_ports(colony).is_empty(),
			"Old construction is still in transit before its due date"):
		var active := _active_colony(colony)
		var port := int(active.goal_port)
		var faction := int(active.id)
		_expect(not colony.station_operational(port) and colony.system_known(active.goal_system),
			"The destination is known but unfinished")
		for i in range(60):
			colony._advance_world_calendar(120.0)
			if colony.station_operational(port):
				break
		_expect(colony.station_operational(port) and colony.factions.owner(Catalog.system_of_site(port)) == faction
			and _built_ports(colony).count(port) == 1 and Flight.new().restore(_json(colony.snapshot())),
			"After migration the original sponsor finishes the station exactly once")


func _resume_idle_production(idle: Flight) -> void:
	var start: Dictionary = idle.call("industrial_development_status")
	if not _expect(start.rounds == 0 and start.mined == 0 and start.consumed == 0 and start.local_sales == 0,
			"The new industrial cycle starts now, not a day earlier"):
		return
	var before := idle.interstate_industry_status()
	var npc := int(before.npc.completed)
	var wallet := idle.credits
	idle._advance_world_calendar(7500.0)
	var development: Dictionary = idle.call("industrial_development_status")
	var now := idle.interstate_industry_status()
	var ledger := idle.industrial_ledger_status()
	_expect(development.mined > 0 and development.rounds >= 2 and int(now.npc.completed) > npc
		and now.produced > before.produced and ledger.recorded_count > 16 and idle.credits == wallet,
		"The upgraded stalled economy resumes real NPC deliveries and production within 7500 s without player spending")
	print("Idle industry upgrade ", JSON.stringify({"elapsed": 7500, "before": int(before.produced), "after": int(now.produced),
		"old_ore_lots": npc, "new_ore_lots": now.npc.completed, "ledger": ledger.recorded_count,
		"rounds": development.rounds, "mined": development.mined, "consumed": development.consumed, "local_sales": development.local_sales}))
	var cold := Flight.new()
	_expect(cold.restore(_json(idle.snapshot())) and cold.call("industrial_development_status") == development
		and cold.industrial_ledger_status() == ledger and cold.interstate_industry_status().produced == now.produced,
		"Cold reload of the resumed economy cannot process a freight or development cycle twice")


func _resume_flight_records() -> void:
	var queue := Flight.new()
	var old := Session.load_single_state(OLD_QUEUE)
	if _expect(queue.restore(old) and queue.docked < 0 and queue.dock_access_status(POWER_SOURCE).phase == "queued"
			and _json(queue.snapshot().dock_access) == old.dock_access, "The inbound slot keeps its original timing"):
		queue.set_autopilot(true)
		for frame in range(2400):
			_tick(queue)
			if not queue.autopilot:
				break
		_expect(queue.docked == POWER_SOURCE and queue.ship.hull == 100.0 and not queue.autopilot
			and Flight.new().restore(_json(queue.snapshot())), "The restored ship clears the opening on autopilot without contact")
	var scoop := Flight.new()
	if _expect(scoop.restore(Session.load_single_state(OLD_STELLAR)) and not scoop.scooping and scoop.target == Catalog.STAR_ID
			and scoop.mining.cargo_amount("hydrogen") == 0, "A partial canister is interrupted safely and has not paid fuel"):
		_expect(not scoop.scoop_status().ok and not scoop.scoop_action(), "A stationary restart is refused under the new rule")
		for frame in range(120):
			_tick(scoop)
		_expect(scoop.mining.cargo_amount("hydrogen") == 0 and not scoop.scooping,
			"Two further stationary seconds still produce no hydrogen")
	var giant := Flight.new()
	var prior := Session.load_single_state(OLD_GIANT)
	if _expect(giant.restore(prior) and giant.local_gravity and not giant.flight_assist and giant.target == Catalog.GAS_GIANT_ID
			and _json(giant.snapshot().position) == prior.position and _json(giant.snapshot().velocity) == prior.velocity,
			"Local mode, position and velocity migrate without teleporting the orbit"):
		var initial := giant.position
		for i in range(60):
			_tick(giant)
		_expect(giant.position.is_finite() and giant.position.distance_to(initial) > 0.1 and giant.local_gravity
			and Flight.new().restore(_json(giant.snapshot())), "Orbit continues in local mode and remains saveable")
