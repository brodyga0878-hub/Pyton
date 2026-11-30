extends "res://tests/test_branching_story.gd"

const ObjectiveEngine := preload("res://scripts/objective_program.gd")
const Ops := preload("res://scripts/operation_programs.gd")
const OperationsBoard := preload("res://scripts/operations_panel.gd")
# Actual first delivery, physical Slate landing/survey and science branch from
# published 0.131.0 (a3b8242). No values were edited in this schema74 checkpoint.
const OLD_SIGNAL := "res://tests/fixtures/signal-research-v74.json"

func _run() -> void:
	_test_validation_and_plans()
	await _test_live_authored_mission()
	_test_original_active_checkpoint()
	print("Declarative objective interpreter: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures: printerr(failure)
	quit(int(not _failures.is_empty()))

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Ops.SIGNAL_MANIFEST))

func _test_validation_and_plans() -> void:
	var engine := ObjectiveEngine.new()
	var raw := _manifest()
	_expect(engine.install(raw) and Ops.declarative_status().ready and Ops.declarative_status().schema == 1
		and engine.presentation().reward == 510 and engine.presentation().limit == 1500.0,
		"The normal operation actually loads the validated original JSON definition with unchanged legacy terms")
	var installed := engine.definition()
	raw.nodes.scan.actions[0].effects.append("execute")
	_expect(engine.definition() == installed, "Caller-owned source data cannot modify an installed program")
	var view := engine.presentation()
	view.nodes.scan.actions.clear()
	_expect(engine.definition() == installed, "A presentation returned to the board cannot mutate executable objectives")
	var invalid: Array = []
	for bad: Variant in [2, "1", -1, NAN]:
		var item := _manifest()
		item.schema = bad
		invalid.append(item)
	var item := _manifest()
	item["script"] = "res://arbitrary.gd"
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0]["call"] = "OS.execute"
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].effects = ["spawn_npc"]
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].when = ["eval(1)"]
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].id = "teleport"
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].when = ["survey", "survey"]
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].effects = ["record_observation"]
	item.nodes.scan.actions[0].when = ["free"]
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.erase("site")
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].next = "missing"
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0].next = "offer"
	invalid.append(item)
	item = _manifest()
	item.nodes["done_unused"] = {"terminal":true,"text":"Unreachable"}
	invalid.append(item)
	item = _manifest()
	item.nodes.done_research = 7
	invalid.append(item)
	item = _manifest()
	item.nodes.done_research["actions"] = []
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions.append(item.nodes.scan.actions[0].duplicate(true))
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.text = "x".repeat(2049)
	invalid.append(item)
	item = _manifest()
	item.issuer = 7
	invalid.append(item)
	item = _manifest()
	item.limit = INF
	invalid.append(item)
	for bad: Variant in [-1, 100001, 1.5, "510", NAN]:
		item = _manifest()
		item.nodes.research.actions[0].credits = bad
		invalid.append(item)
	item = _manifest()
	item.nodes.research.actions[0]["trust"] = {"2":1}
	invalid.append(item)
	item = _manifest()
	item.nodes.research.actions[0]["trust"] = {"0":11}
	invalid.append(item)
	item = _manifest()
	item.nodes.scan.actions[0]["credits"] = 1
	invalid.append(item)
	item = _manifest()
	item.nodes.research.actions[0].when = ["free"]
	invalid.append(item)
	for definition: Dictionary in invalid:
		_expect(not engine.install(definition) and not engine.error_message().is_empty() and engine.definition() == installed,
			"Unsupported schema, graph, condition, effect, award or executable field is rejected before replacing valid data")
	var facts := {"at_site":true}
	var paid := engine.plan("research", "report", facts, 999999490)
	_expect(paid.credits == 510 and paid.next == "done_research"
		and engine.plan("research", "report", facts, 999999491).is_empty(),
		"Declared credit rewards admit the exact balance boundary and reject overflow")
	_expect(engine.plan("research", "report", {"at_site":1}, 0).is_empty()
		and engine.plan("research", "report", {"at_site":true,"execute":true}, 0).is_empty()
		and engine.plan("research", "report", {}, 0).is_empty()
		and engine.plan("done_research", "report", facts, 0).is_empty(),
		"Runtime facts are typed and supported; missing facts and terminal replay cannot authorize a transition")
	item = _manifest()
	item.nodes.research.actions[0]["trust"] = {"0":2,"1":-1}
	_expect(engine.install(item) and engine.plan("research", "report", facts, 0).trust == {0:2,1:-1},
		"The bounded reward vocabulary normalizes explicit faction awards without evaluating expressions")
	item.nodes.scan.actions[0].when = ["survey", "free"]
	_expect(engine.install(item) and engine.plan("scan", "survey", {"survey":true}, 0).is_empty()
		and not engine.plan("scan", "survey", {"survey":true,"free":true}, 0).is_empty(),
		"A declared objective can require multiple supported facts simultaneously")

func _test_live_authored_mission() -> void:
	var f := Flight.new()
	_expect(not f.operation_action("signal", "accept") and f.snapshot().operations.records.is_empty(),
		"The interpreted issuer condition rejects an ineligible new pilot")
	if not _expect(f.contract_action() and _visit(f, 1) and f.contract_action() and _visit(f, 0),
		"Physically deliver the ordinary first shipment and return to earn the data-defined offer"): return
	var cargo_before: Dictionary = f.mining.snapshot().cargo.duplicate(true)
	await _accept_by_touch(f)
	var started: Dictionary = f.snapshot().operations.records.signal
	if not _expect(started.stage == "scan" and started.size() == 4
		and is_equal_approx(f._operations.deadline(), float(started.started) + 1500.0)
		and not f.operation_action("signal", "survey"), "Touch acceptance uses the old ledger shape and numeric deadline while denying remote fieldwork"): return
	if not _expect(f.operation_action("signal", "follow") and _visit(f, 7)
		and f.operation_action("signal", "survey") and f.body_dossier(7).known,
		"The declared observation effect requires a physical route and records a genuine atlas measurement"): return
	if not _expect(f.operation_action("signal", "safety") and not f.operation_action("signal", "research"),
		"The interpreted branch transition remains irreversible"): return
	var cold := Flight.new()
	if not _expect(cold.restore(JSON.parse_string(JSON.stringify(f.snapshot(), "", true, true)))
		and cold.operation_status("signal").stage == "safety" and _visit(cold, 0),
		"Cold continuation retains the chosen data-defined objective and reaches the actual report berth"): return
	var funds := cold.credits
	var trust := _trust(cold)
	cold.credits = 999999491
	var blocked := cold.snapshot()
	_expect(not bool(cold.operation_status("signal").actions[0].enabled) and not cold.operation_action("signal", "report")
		and cold.snapshot() == blocked, "A disallowed declarative reward mutates no ledger, credit or world state")
	cold.credits = funds
	if not _expect(cold.operation_action("signal", "report") and cold.credits == funds + 510
		and _trust(cold) == trust and cold.operation_status("signal").stage == "done_safety",
		"The JSON-declared reward pays exactly the original 510 credits at the physical destination"): return
	_expect(cold.mining.snapshot().cargo == cargo_before, "The declared sensor and credit effects leave physical cargo occupancy unchanged")
	var reopened := Flight.new()
	_expect(reopened.restore(JSON.parse_string(JSON.stringify(cold.snapshot(), "", true, true)))
		and not reopened.operation_action("signal", "report") and reopened.credits == cold.credits,
		"A saved interpreted terminal state cannot repeat its payment")

func _test_original_active_checkpoint() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OLD_SIGNAL))
	var f := Flight.new()
	if not _expect(int(raw.schema) == 74 and f.restore(raw) and f.operation_status("signal").stage == "research"
		and f.snapshot().operations.records.signal == raw.operations.records.signal,
		"An actual active 0.131 record retains its original stage, start time and unchanged four-field ledger"): return
	if not _expect(_visit(f, 0), "The old science branch can physically leave its recorded survey surface and reach a refuelling port"): return
	for action: String in ["refuel", "jump_refuel"]:
		if f.service_offer(action).allowed: f.service_action(action)
	if not _expect(f.operation_action("signal", "follow") and _jump_on_course(f) and _visit(f, 10),
		"The old objective follows its original paid interstellar route to the original science berth"): return
	var funds := f.credits
	_expect(f.operation_action("signal", "report") and f.credits == funds + 510
		and not f.operation_action("signal", "report") and f.operation_status("signal").stage == "done_research",
		"Migrating the real old objective to the interpreter preserves its destination, award and one-time completion")

func _accept_by_touch(f: Flight) -> void:
	var viewport := SubViewport.new(); viewport.size = Vector2i(1544,720); root.add_child(viewport)
	var board := OperationsBoard.new(); viewport.add_child(board); board.build()
	board.operation_requested.connect(func(id: String, action: String) -> void:
		f.operation_action(id, action)
		board.refresh())
	board.open(f)
	await process_frame
	var button: Button = board._buttons.accept
	_expect(button.is_visible_in_tree() and not button.disabled, "The normal Operations board exposes the interpreted accept action")
	for pressed: bool in [true,false]:
		var touch := InputEventScreenTouch.new(); touch.index = 20; touch.position = button.get_global_rect().get_center(); touch.pressed = pressed
		viewport.push_input(touch,true)
	await process_frame
	viewport.queue_free()
	await process_frame
