extends SceneTree

const Game := preload("res://main.tscn")
const Fixture := preload("res://tests/flight_fixture.gd")
const Story := preload("res://scripts/branching_story.gd")
const Text := preload("res://scripts/flight_text.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := Game.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	await _briefing(viewport, game)
	_test_localized_endings()
	viewport.queue_free()
	await process_frame
	print("Campaign scenes and localization: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _briefing(viewport: SubViewport, game: Node) -> void:
	var journal: CanvasLayer = game._journal
	var hud: CanvasLayer = game._hud
	_tap(viewport, hud._actions["journal"])
	await process_frame
	_tap(viewport, journal._story_tab)
	await process_frame
	if not _expect(journal.is_open() and journal._story_page.visible
		and not journal._story_sidebar.visible and not journal._story_choices.visible
		and "Сдайте груз" in journal._story_objective.text,
		"The compact HUD opens the locked Russian campaign without showing the incident early"):
		return
	_tap(viewport, journal._close_button)
	var flight: RefCounted = game.flight
	if not _expect(flight.contract_action() and _visit(flight, 1) and flight.contract_action()
		and _visit(flight, Story.AUDIT_PORT) and flight.story_status().stage == "offer",
		"One paid delivery and arrival at the real port enable the campaign briefing"):
		return
	game._update_display(0.0)
	await process_frame
	_tap(viewport, hud._actions["journal"])
	await process_frame
	if not _expect(journal.is_open() and journal._story_sidebar.is_visible_in_tree()
		and journal._story_scene.stage == "offer" and journal._story_scene_caption.text == "Ошибка маячной трассы"
		and journal._story_options[0].button.text == "Выслушать диспетчера",
		"The real incident animates and exposes the Russian briefing action"):
		return
	var scene: Control = journal._story_scene
	var clock: float = flight.orbit_time
	var animation: float = scene.elapsed
	game._physics_process(2.0)
	scene._process(0.125)
	_expect(scene.is_processing() and scene.elapsed > animation and flight.orbit_time == clock,
		"Animation advances while normal journal policy pauses flight simulation")
	_tap(viewport, journal._story_options[0].button)
	await process_frame
	var screen := Rect2(Vector2.ZERO, Vector2(viewport.size))
	var scroll: Rect2 = journal._story_scroll.get_global_rect()
	var registry: Button = journal._story_options[0].button
	var mirror: Button = journal._story_options[1].button
	if not _expect(flight.story_status().stage == "choice" and scene.stage == "choice"
		and screen.encloses(scene.get_global_rect()) and screen.encloses(registry.get_global_rect())
		and screen.encloses(mirror.get_global_rect()) and screen.encloses(journal._close_button.get_global_rect())
		and scroll.encloses(registry.get_global_rect()) and scroll.encloses(mirror.get_global_rect())
		and _label_fits(registry) and _label_fits(mirror)
		and registry.text == "Официальная проверка" and mirror.text == "Независимый ретранслятор",
		"The real decision diagram and both choices fit at 854 by 480"):
		return
	var point := mirror.get_global_rect().get_center()
	_drag(viewport, point, point - Vector2(0, 120))
	await process_frame
	_expect(flight.story_status().stage == "choice" and flight.story.snapshot().branch.is_empty(),
		"Dragging from a campaign button cannot commit a branch")
	journal._story_scroll.scroll_vertical = 0
	game.presentation.change("language", 1)
	game._apply_presentation()
	journal.refresh()
	await process_frame
	_expect(journal._story_tab.text == "Campaign" and journal._story_title.text == "Blind Correction"
		and journal._story_scene_caption.text == "Two ways to send the warning"
		and journal._story_date.text.begins_with("Briefing received")
		and registry.text == "Official audit" and mirror.text == "Independent relay"
		and journal._story_options[1].detail.text.begins_with("Collect the key"),
		"The localized campaign includes directions, decisions, artwork captions and dates")
	_tap(viewport, registry)
	await process_frame
	_expect(flight.story_status().stage == "observe" and flight.story_status().branch == "registry"
		and scene.branch == "registry" and journal._story_branch.text == "Official audit"
		and journal._follow_buttons["story"].text == "Course to object"
		and journal._story_objective.text.begins_with("Approach") and not mirror.is_visible_in_tree(),
		"The real decision advances only its branch and offers the actual objective")
	_tap(viewport, journal._follow_buttons["story"])
	_expect(not journal.is_open() and flight.planned_target == Story.AUDIT_BODY and hud._input_enabled,
		"The localized follow button returns control with the correct survey target")
	game.presentation.change("language", 0)
	game._apply_presentation()
	await process_frame


func _test_localized_endings() -> void:
	for locale in [0, 1]:
		Text.set_language(locale)
		for path: String in [Story.REGISTRY, Story.MIRROR]:
			var campaign := Story.new()
			var samples := [Story.AUDIT_BODY]
			var route: Dictionary = Story.BRANCHES[path]
			var body := int(route.verification_site)
			var port := int(route.final_port)
			campaign.perform(Story.BRIEF, Story.AUDIT_PORT, 1, samples, 1.0)
			campaign.perform(path, Story.AUDIT_PORT, 1, samples, 2.0)
			if path == Story.MIRROR:
				campaign.perform(Story.COLLECT_KEY, Story.KEY_PORT, 1, samples, 3.0)
			var receipt := campaign.perform(Story.SUBMIT, Story.MIRROR_PORT if path == Story.MIRROR else Story.AUDIT_PORT,
				1, samples, 4.0)
			samples.append(body)
			var verification := campaign.status(-1, 1, samples, body)
			campaign.perform(Story.VERIFY, -1, 1, samples, 5.0, body)
			var finale := campaign.status(port, 1, samples)
			var payment := campaign.perform(Story.FINALE, port, 1, samples, 6.0)
			var completed := campaign.status(port, 1, samples)
			var suffix := "_en" if locale == 1 else ""
			_expect(verification.stage == "verify" and verification.objective == route["verification_objective" + suffix]
				and verification.actions[0].name == ("Verify observation" if locale == 1 else "Сверить замер")
				and finale.stage == "finale" and finale.objective == route["handover_objective" + suffix]
				and int(receipt.get("credits", 0)) == int(route.credits)
				and int(payment.get("credits", 0)) == int(route.final_credits)
				and completed.objective == route["conclusion" + suffix]
				and str(payment.get("message", "")).begins_with(completed.objective)
				and campaign.perform(Story.FINALE, port, 1, samples, 7.0).is_empty(),
				"The %s ending uses complete localized copy and a single real payment in locale %d" % [path, locale])
	Text.set_language(0)


func _visit(flight: RefCounted, site: int) -> bool:
	if not flight.select_target(site) or not Fixture.depart(flight):
		return false
	flight.set_autopilot(true)
	for _step in range(3600):
		if flight.docked == site:
			return true
		flight.update(0.05, Vector2.ZERO, 0.0, false, false)
	return false


func _tap(viewport: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(viewport, point, true)
	_touch(viewport, point, false)


func _drag(viewport: SubViewport, from: Vector2, to: Vector2) -> void:
	_touch(viewport, from, true)
	var event := InputEventScreenDrag.new()
	event.index = 9
	event.position = to
	viewport.push_input(event, true)
	_touch(viewport, to, false)


func _label_fits(button: Button) -> bool:
	var font := button.get_theme_font("font")
	var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		button.get_theme_font_size("font_size")).x
	return width + button.get_theme_stylebox("normal").get_minimum_size().x <= button.size.x


func _touch(viewport: SubViewport, point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = pressed
	viewport.push_input(event, true)


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition
