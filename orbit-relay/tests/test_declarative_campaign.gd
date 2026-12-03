extends "res://tests/test_late_campaign_accord.gd"

const ObjectiveEngine := preload("res://scripts/objective_program.gd")
const PREVIOUS_CHECKPOINT := "user://accord-0.134-active.json"


func _run() -> void:
	if "--resume-previous-checkpoint" in OS.get_cmdline_user_args():
		_resume_previous_checkpoint()
	else:
		_test_live_manifests()
		_test_meridian()
		_test_accord()
		_test_expiry()
	print("Declarative campaign programs: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(int(not _failures.is_empty()))


func _manifest(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _test_live_manifests() -> void:
	_expect(Ops.PROGRAMS.size() == 5, "All five operation board entries are still present")
	for id: String in ["signal", "relay", "courier", "meridian", "accord"]:
		var info := Ops.declarative_status(id)
		_expect(info.ready and info.id == id and int(info.schema) == 1, "The board uses an installed JSON definition for " + id)


func _test_meridian() -> void:
	var engine := ObjectiveEngine.new()
	var raw := _manifest(Ops.MERIDIAN_MANIFEST)
	if not _expect(engine.install(raw), "Install the lunar calibration manifest"):
		return
	var program := engine.presentation()
	_expect(program.issuer == Catalog.LUNAR_OUTPOST_PORT and program.limit == 1550.0
		and program.nodes.orbit.site == Catalog.gas_giant_for(Catalog.LUNAR_OUTPOST_SYSTEM)
		and program.nodes.surface.site == Ops.MERIDIAN_MOON,
		"The authored giant, moon and commissioned issuer match the live procedural address allocation")
	_expect(engine.plan("offer", "accept", {"issue": true}, 0).is_empty()
		and engine.plan("offer", "accept", {"issue_commissioned": true}, 0).next == "orbit",
		"The lower standard issuing condition cannot bypass commissioning")
	_expect(engine.plan("orbit", "survey", {"survey": true}, 0).is_empty()
		and engine.plan("orbit", "survey", {"orbit_survey": true}, 0).checkpoint == "survey_at"
		and engine.plan("surface", "proof", {"free": true}, 0).is_empty()
		and engine.plan("surface", "proof", {"surface_proof": true}, 0).checkpoint == "proof_at",
		"Each physical scan authorizes its own compatible evidence field")
	_expect(engine.award_at("public") == {"credits": 780, "trust": {0: 3, 1: 1}}
		and engine.award_at("licensed") == {"credits": 940, "trust": {0: -1, 1: 4}},
		"The two signed reward splits match the shipped campaign")
	_expect(engine.plan("licensed", "report", {"at_site": true}, 999999060).credits == 940
		and engine.plan("licensed", "report", {"at_site": true}, 999999061).is_empty()
		and engine.plan("done_licensed", "report", {"at_site": true}, 0).is_empty(),
		"The bounded award admits the last legal credit and prevents terminal replay")
	var invalid := _manifest(Ops.MERIDIAN_MANIFEST)
	invalid.nodes.surface.actions[0].checkpoint = "survey_at"
	_expect(not engine.install(invalid) and engine.definition() == raw, "Swapped evidence fields cannot overwrite an accepted program")
	invalid = _manifest(Ops.MERIDIAN_MANIFEST)
	invalid.nodes.orbit.actions[0].effects = []
	_expect(not engine.install(invalid) and engine.definition() == raw, "A scan objective cannot omit its actual evidence effect")


func _test_accord() -> void:
	var engine := ObjectiveEngine.new()
	var raw := _manifest(Ops.ACCORD_MANIFEST)
	if not _expect(engine.install(raw), "Install the logistics and shared repair manifest"):
		return
	var program := engine.presentation()
	_expect(program.limit == 2700.0 and program.nodes.orbit.site == Catalog.GAS_GIANT_ID
		and program.nodes.surface.site == Catalog.GROUND_BODY,
		"The same campaign keeps its field objective pair and flight deadline")
	_expect(engine.plan("choice", "supply", {"accord_cooperate": true}, 0).is_empty()
		and engine.plan("choice", "cooperate", {"accord_cooperate": true}, 0).checkpoint == "chosen_at"
		and engine.plan("choice", "supply", {"accord_supply": true}, 0).next == "procure",
		"The two standing facts select distinct branches")
	var requirements := engine.requirements("procure", "load")
	var both := {"at_site": true, "cargo": true}
	var load := engine.plan("procure", "load", both, 0)
	var handover := engine.plan("delivery", "deliver", both, 0)
	_expect(requirements.cargo == {"id": "circuits", "units": 4}
		and engine.plan("procure", "load", {"cargo": true}, 0).is_empty()
		and engine.plan("delivery", "deliver", {"at_site": true}, 0).is_empty()
		and load.checkpoint == "loaded_at" and load.effects.is_empty()
		and handover.checkpoint == "delivered_at" and handover.effects == ["consume_cargo"],
		"Loading records possession while the different physical handover consumes cargo")
	requirements.cargo.units = 0
	_expect(engine.requirements("procure", "load").cargo.units == 4,
		"Readers cannot change installed cargo requirements")
	_expect(engine.award_at("public_report") == {"credits": 1100, "trust": {0: 3, 1: 2}}
		and engine.award_at("countersign") == {"credits": 1240, "trust": {0: -1, 1: 4}}
		and program.nodes.done_cooperate.terms.sites == [0, 3] and program.nodes.done_cooperate.terms.service == "repair"
		and program.nodes.done_supply.terms.sites == [10, 11] and program.nodes.done_supply.terms.service == "fuel",
		"Both handovers read their own exact payouts, standing and tariff scope")
	for bad_units: Variant in [0, -4, 4.5, 101, "4", NAN]:
		var invalid := _manifest(Ops.ACCORD_MANIFEST)
		invalid.nodes.delivery.actions[0].cargo.units = bad_units
		_expect(not engine.install(invalid) and engine.definition() == raw,
			"Out-of-range or ill-typed cargo quantities reject the whole candidate")
	for invalid_terms: Dictionary in [
		{"sites": [10, 10]}, {"sites": [7]}, {"sites": []}, {"service": "unbounded"}, {"discount": 0}, {"discount": 11},
	]:
		var invalid := _manifest(Ops.ACCORD_MANIFEST)
		invalid.nodes.done_supply.terms.merge(invalid_terms, true)
		_expect(not engine.install(invalid) and engine.definition() == raw,
			"Terminal service terms require distinct real ports, a valid tariff and a bounded discount")
	var invalid := _manifest(Ops.ACCORD_MANIFEST)
	invalid.nodes.delivery.actions[0].cargo.id = "unsupported"
	_expect(not engine.install(invalid), "An unknown product cannot enter an accepted delivery")
	invalid = _manifest(Ops.ACCORD_MANIFEST)
	invalid.nodes.procure.actions[0].effects = ["consume_cargo"]
	_expect(not engine.install(invalid), "Signing cargo aboard cannot take it prematurely")
	invalid = _manifest(Ops.ACCORD_MANIFEST)
	invalid.nodes.delivery.actions[0].when = ["cargo"]
	_expect(not engine.install(invalid), "Positive cargo cannot substitute for being docked in the intended service port")
	invalid = _manifest(Ops.ACCORD_MANIFEST)
	invalid.nodes.delivery.actions[0].next = "done_supply"
	_expect(not engine.install(invalid), "Permanent port tariffs cannot bypass the actual report and countersignature")


func _test_expiry() -> void:
	var f := _prerequisite(MIRROR_PREREQ)
	if f == null or not _expect(_travel(f, 0) and f.operation_action("accord", "accept")
		and f.operation_action("accord", "supply") and f.operation_status("accord").time == 2700.0,
		"The historical campaign's real issuing port starts the authored freight path and full deadline"):
		return
	f._advance_background_clock(2699.0)
	var cold := Flight.new()
	if not _expect(cold.restore(_encoded(f)) and cold.operation_status("accord").stage == "procure"
		and cold.operation_status("accord").time == 1.0, "The chosen contract cold-restores with one second remaining"):
		return
	cold._advance_background_clock(1.0)
	cold._advance_mission_deadlines()
	var funds := cold.credits
	_expect(cold.operation_status("accord").stage == "expired" and not cold.operation_action("accord", "load")
		and not cold.operation_action("accord", "report") and cold.credits == funds,
		"Expiry at the exact declared deadline cannot consume freight or award credits")
	_expect(cold.operation_action("accord", "renew") and cold.operation_action("accord", "accept")
		and cold.operation_status("accord").stage == "choice" and cold.operation_status("accord").time == 2700.0,
		"A real poll of the issuing service renews the expired undertaking into a clean choice")


func _encoded(f: Flight) -> Dictionary:
	return JSON.parse_string(JSON.stringify(f.snapshot(), "", true, true))


func _resume_previous_checkpoint() -> void:
	var old := Session.load_state(PREVIOUS_CHECKPOINT)
	var f := Flight.new()
	if not _expect(f.restore(old) and f.operation_status("accord").stage == "delivery"
		and f.snapshot().operations.records.accord == old.operations.records.accord,
		"Resume the byte-compatible accepted freight operation generated by the published 0.134 APK"):
		return
	if not _expect(_travel(f, 10), "Fly the old in-progress contract into the expected port"):
		return
	var cargo := f.mining.cargo_amount("circuits")
	if not _expect(f.operation_action("accord", "deliver") and f.mining.cargo_amount("circuits") == cargo - 4
		and not f.operation_action("accord", "deliver") and _visit(f, 11),
		"The old active cargo is now consumed exactly once by the declarative handover"):
		return
	var price := f.refuel_unit_price()
	var funds := f.credits
	_expect(f.operation_action("accord", "report") and f.credits == funds + 1240
		and f.refuel_unit_price() == price - 1 and not f.operation_action("accord", "report"),
		"The old contract completes with its original payment and permanent local fuel terms")
