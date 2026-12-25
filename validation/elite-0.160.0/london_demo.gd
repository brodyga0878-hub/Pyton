extends SceneTree
# Run with the extracted APK pack and isolated XDG directories. The exported
# pilot is untouched by the acceptance, purchase and departure checks below.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Trade := preload("res://scripts/dos_trade.gd")
const Fit := preload("res://scripts/dos_outfitting.gd")
var archive := ""
const BUDGET := 5000000


func _initialize() -> void:
	archive = OS.get_cmdline_user_args()[0].path_join("Elite-0.160.0-London.zip")
	quit(0 if _demo() else 1)


func _demo() -> bool:
	var original := Flight.new()
	original.start_solar_voyage()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	original.target = london
	original._dock()
	if not original.apply_dos_ship(38):
		return false
	original.credits = BUDGET
	var result := Session.new().export_report(original.snapshot(), archive)
	print("Live ZIP ", result.get("flight_state_source"))
	if not result.ok or result.flight_state_source != "live":
		return false
	var pilot := Flight.new()
	if Import.load_report(archive, pilot.restore) != OK or pilot.docked != london or pilot.credits != BUDGET:
		return false
	var location: Dictionary = Session._galaxy_summary(pilot).current
	if location.dos_docked.name != "London" or pilot.ship.dos_model != 38 or pilot.snapshot().has("turner"):
		return false
	print("London, ", pilot.ship.active_name(), ", ", pilot.ship.drive_name(), ", ", pilot.credits, " cr")
	if pilot.ship.fuel != pilot.ship.capacity() or pilot.ship.jump_fuel != pilot.ship.jump_capacity():
		return false
	var available := 1
	for id: int in Fit.SHELLS:
		if id != 38 and pilot.dos_yard_offer(id).allowed:
			available += 1
	var listed := 0
	var purchasable := 0
	for good: String in Trade.ITEMS:
		var offer := pilot.market_quote(good, "buy", 1)
		listed += int(offer.listed)
		purchasable += int(offer.ok)
	print("Hull choices incl. current ", available, ", market listed ", listed, ", available ", purchasable)
	if available != 45 or purchasable == 0 or not pilot.operation_action("turner", "accept"):
		return false
	if pilot.operation_status("turner").stage != "letter" or not pilot.dock_action():
		return false
	for i in range(900):
		if pilot.docked < 0:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	if pilot.docked >= 0 or pilot.landed or Session.save_state(pilot.snapshot()) != OK:
		return false
	var airborne := Flight.new()
	if not airborne.restore(Session.load_state()) or airborne.docked >= 0 or airborne.operation_status("turner").stage != "letter":
		return false
	print("Re-import, Turner acceptance, London takeoff, save and reload OK")
	return true
