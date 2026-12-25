extends SceneTree
## Controlled arrivals isolate story gates from the interstellar route tests.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Turner := preload("res://scripts/ffe_investigation.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Journal := preload("res://scripts/news_journal.gd")
const OperationsPanel := preload("res://scripts/operations_panel.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const REPORT := "user://turner-story-test.zip"

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_archive()
	_subscriptions()
	_course()
	_investigation()
	await _display()
	for failure: String in failures:
		printerr(failure)
	print("Turner investigation and FFE archive: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		failures.append(label)
	return value


func _archive() -> void:
	var sim := Flight.new()
	sim.credits = 200
	_check(Press.index(sim, "science", false).is_empty() and Press.issue(sim, "science", true, 0).is_empty(), "Locked FFE archive")
	var ids := {}
	for name: String in Press.COLUMNS:
		_check(sim.subscribe_news(name), "Subscribe to " + name)
		for extra: bool in [true, false]:
			if extra and name != "science":
				continue
			var groups := Press.index(sim, name, extra)
			_check(not groups.is_empty(), "FFE publication groups " + name)
			for group: Dictionary in groups:
				var issue := Press.issue(sim, name, extra, group.published_at)
				_check(not issue.is_empty() and issue.articles.size() <= Press.PAGE, group.caption)
				for article: Dictionary in issue.articles:
					_check(not article.title.is_empty() and not article.text.is_empty() and not article.text.contains("[")
						and not article.title.contains("["), "Unresolved archive template " + article.id)
					ids[article.id] = true
	_check(ids.size() == 656, "All records with title and content are readable")
	_check(Press.issue(sim, "science", false, -20).is_empty() and Press.issue(sim, "science", true, 1).is_empty()
		and Press.issue(sim, "unknown", true, 0).is_empty(), "Reject invalid archive offsets and subscriptions")
	_check(Press._load_data().mi_modules.size() == 68 and Press.voice(sim, 242, {19: "Cobra Mk III", 18: "J14"}).contains("Cobra Mk III number J14"), "DOS named module references")
	for i in range(468):
		var message := Press.voice(sim, i)
		_check(not message.is_empty() and not message.contains("["), "DOS variable processing %d" % i)
	_check(Press.voice(sim, 214, {"Vn1": 47}) == "Buy 1 issue for $47.", "Original numeric argument")
	_check(Press.voice(sim, 263, {"Vs67": "Jameson", "Vs76": "Medusa"}) == "Jameson the accountant for Medusa Corp.", "Two DOS field references")
	for chapter: Dictionary in Turner.CHAPTERS.values():
		var text := Press.voice(sim, chapter.voice)
		_check(not text.is_empty() and not text.contains("["), "Readable FFE message %d" % int(chapter.voice))
	sim.orbit_time = float(sim.news_publications()[0].until)
	_check(Press.index(sim, "science", false).is_empty() and Press.issue(sim, "science", true, 0).is_empty(), "Archive pays attention to expiry")


func _subscriptions() -> void:
	var sim := Flight.new()
	sim.credits = 100000
	sim._advance_world_calendar(300.0)
	var ids := ["navigation", "science", "dispatch", "frontier"]
	var terms := ["issue", "year", "two", "ten"]
	for i in range(terms.size()):
		var cost := sim.credits
		var offer := sim.news_subscription_offer(ids[i], terms[i])
		_check(sim.subscribe_news(ids[i], terms[i]) and cost - int(offer.price) == sim.credits
			and not sim.subscribe_news(ids[i], terms[i]), "One charge for " + terms[i])
	_check(not sim.subscribe_news("cargo", "invalid"), "Bad subscription duration denied")
	var now := sim.news_publication_archive("navigation")
	_check(now.size() == 1 and not sim.news_publication_issue("navigation", now[0].published_at).is_empty()
		and sim.news_publication_issue("navigation", 0.0).is_empty() and Press.index(sim, "navigation", false).is_empty(), "A single issue does not buy archive access")
	var pilot := _copy(sim, "subscriptions")
	_check(sim.snapshot().periodicals == pilot.snapshot().periodicals and sim.news_publications() == pilot.news_publications(), "Term expiry reconstructed from start")
	var before := pilot.snapshot()
	var bad := before.duplicate(true)
	bad.periodicals.science["start"] += 1.0
	_check(not pilot.restore(bad) and pilot.snapshot() == before, "Reject future subscription")
	pilot.orbit_time = pilot.news_publications()[0].until
	_check(pilot.news_publication_archive("navigation").is_empty() and not Press.index(pilot, "science", false).is_empty(), "Single issue expires separately")


func _course() -> void:
	# Chart only. Refuelling, combat, and passage of time are separate tests.
	var sim := Flight.new()
	_check(sim.apply_dos_ship(38, 13), "Prepare long-range Cobra Mk III")
	sim.ship.military_fuel = sim.ship.MILITARY_CAPACITY
	var jumps := 0
	for site: int in [Turner.AAAI, Turner.WRECK, Turner.AAAI, Turner.SHUTTLE, Turner.HIVE, Turner.BUNKER, Turner.HIVE]:
		var goal := Catalog.system_of_site(site)
		sim.cartography.mark_discovered(goal, sim.orbit_time)
		var visited := {}
		while sim.system_id != goal:
			if not _check(jumps < 20 and not visited.has(sim.system_id) and sim._turner._follow(sim, site), "Plot mission leg " + str(site)):
				return
			visited[sim.system_id] = true
			var fare := sim.jump_tariff(sim.system_id, sim.jump_target)
			_check(fare > 0 and fare <= minf(sim.ship.active_jump_fuel(), sim.ship.waste_budget()), "Feasible individual jump")
			sim.system_id = sim.jump_target
			sim.cancel_route()
			jumps += 1
	_check(jumps == 9, "Seven interstellar legs on the DOS long-range drive")


func _stage(sim: Flight) -> String:
	return sim.operation_status("turner").stage


func _dock(sim: Flight, site: int) -> void:
	if sim.landed:
		sim._lift()
	sim.cancel_route()
	sim.system_id = Catalog.system_of_site(site)
	sim.frame.reset_on_arrival()
	sim.target = site
	sim.planned_target = -1
	sim._dock()
	_check(sim.station_services_available(), "Available dock %d" % site)


func _approach(sim: Flight, site: int) -> void:
	if sim.docked >= 0:
		sim._launch()
	sim.system_id = Catalog.system_of_site(site)
	sim.frame.reset_on_arrival()
	sim.target = site
	var axis := sim._surface_axis(site, sim.orbit_time) if site == Turner.BUNKER else Vector3.BACK
	sim.position = sim.target_position(site) + axis * (float(Catalog.site(site).radius) + 60.0)
	sim.velocity = sim.target_velocity(site)


func _copy(sim: Flight, label: String) -> Flight:
	var pilot := Flight.new()
	var result := Session.new().export_report(sim.snapshot(), REPORT)
	_check(result.ok and result.flight_state_source == "live" and Import.load_report(REPORT, pilot.restore) == OK
		and _stage(pilot) == _stage(sim) and pilot.credits == sim.credits and pilot.mining.phase == sim.mining.phase,
		"ZIP restore " + label)
	return pilot


func _act(sim: Flight, action: String, stage: String) -> bool:
	var before := _stage(sim)
	return _check(sim.operation_action("turner", action) and _stage(sim) == stage, "%s -> %s -> %s" % [before, action, stage])


func _investigation() -> void:
	var sim := Flight.new()
	sim.credits = 2000
	_check(not sim.snapshot().has("turner") and not sim.operation_action("turner", "report"), "Legacy saves start before the letter")
	sim._advance_world_calendar(600.0)
	_check(sim.subscribe_news("navigation"), "Select newspaper")
	if not _act(sim, "accept", "letter"):
		return
	_check(not sim.operation_action("turner", "deliver"), "Letter must travel")
	_check(sim.operation_action("turner", "follow") and sim.jump_target >= 0
		and sim.jump_tariff(sim.system_id, sim.jump_target) <= sim.ship.active_jump_fuel(), "Playable first leg to Alioth")
	_dock(sim, Turner.AAAI)
	_act(sim, "deliver", "requiem")
	var latest := sim.news_publication_issue("navigation", sim.news_publication_archive("navigation")[0].published_at)
	_check(latest.articles[0].id != "turner-requiem", "No news in the past")
	var next := float(sim.news_publications()[0].next)
	sim._advance_world_calendar(next - sim.orbit_time)
	latest = sim.news_publication_issue("navigation", next)
	_check(latest.articles[0].id == "turner-requiem" and latest.articles[0].text.contains("Мик Тёрнер погиб"), "Dated report and DOS material")
	_dock(sim, Turner.CULLODEN)
	var money := sim.credits
	sim.credits = 99
	_check(not sim.operation_action("turner", "buy") and sim.credits == 99, "Insufficient memorial ticket funds")
	sim.credits = money
	_act(sim, "buy", "briefing")
	_check(sim.credits == money - Turner.TICKET and not sim.operation_action("turner", "buy"), "One ticket only")
	_dock(sim, Turner.AAAI)
	var refusal := _copy(sim, "requiem")
	_act(refusal, "decline", "done_declined")
	_act(sim, "accept", "wreck")
	_check(not sim.operation_action("turner", "survey"), "No remote recording")
	_approach(sim, Turner.WRECK)
	sim.velocity += Vector3.RIGHT * 45.0
	_check(not sim.operation_action("turner", "survey"), "No recording while moving too fast")
	sim.velocity = sim.target_velocity(Turner.WRECK)
	_act(sim, "survey", "recorder")
	_check(sim.cartography.observation_time(Turner.WRECK) >= 0, "Recorder scan uses physical survey and atlas")
	_dock(sim, Turner.AAAI)
	_act(sim, "report", "polaris")
	_dock(sim, Turner.SHUTTLE)
	_act(sim, "proof", "inra")
	var inra := _copy(sim, "Polaris")
	money = inra.credits
	_act(inra, "inra", "done_inra")
	_check(inra.credits == money + Turner.BOUNTY and not inra.operation_action("turner", "inra")
		and not inra.operation_action("turner", "cooperate"), "INRA branch is final and paid once")
	_act(sim, "cooperate", "clones")
	_dock(sim, Turner.HIVE)
	_act(sim, "contact", "offer_aid")
	refusal = _copy(sim, "Miackce")
	_act(refusal, "decline", "done_refused")
	_act(sim, "accept", "breach")
	_check(not sim.operation_action("turner", "breach"), "Bunker cannot open from the hive")
	_approach(sim, Turner.BUNKER)
	_act(sim, "breach", "missile")
	for frame in range(240):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if _stage(sim) == "excavate":
			break
	_check(_stage(sim) == "excavate", "Missile reaches the rotating bunker")
	_check(not sim.operation_action("turner", "breach") and not sim.operation_action("turner", "drill"), "No second missile or deployment in flight")
	sim.gear_deployed = true
	sim.gear_extension = 1.0
	sim._arrive()
	_check(sim.landed_site == Turner.BUNKER and sim.mining.site_id == Turner.BUNKER, "Hotice 1 solid landing")
	var ice := sim.mining.reserve
	var load := sim.mining.ore_hold
	_act(sim, "drill", "excavate")
	_check(not sim.operation_action("turner", "_loaded") and not sim.operation_action("turner", "recover"), "No early return or internal action")
	_copy(sim, "rig deploying")
	for frame in range(1200):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if sim.mining.phase == sim.mining.READY:
			break
	_check(sim.mining.phase == sim.mining.READY and sim.mining.pending_ore == 0, "Ready with a sealed case")
	_copy(sim, "rig ready")
	_act(sim, "recover", "excavate")
	var home := _copy(sim, "rig returning")
	if _stage(home) == "excavate":
		sim = home
	for frame in range(180):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if sim.mining.phase == sim.mining.STOWED:
			break
	_check(_stage(sim) == "return" and sim.mining.reserve == ice and sim.mining.ore_hold == load, "Recover case without creating or depleting ice")
	_copy(sim, "case")
	_dock(sim, Turner.HIVE)
	_act(sim, "deliver", "reward")
	var service := _copy(sim, "reward")
	_act(sim, "cargo", "done_trade")
	_check(sim.mining.cargo_amount("alien_artefacts") == 1 and not sim.operation_action("turner", "cargo"), "One tradeable artefact")
	_copy(sim, "artefact")
	service.ship.hull = 71.0
	money = service.credits
	_act(service, "service", "service")
	_check(not service.operation_action("turner", "report"), "Service takes time")
	service._advance_world_calendar(Turner.SERVICE_DELAY)
	service._hold_docked_pose()
	_act(service, "report", "done_service")
	_check(service.credits == money + Turner.BOUNTY and service.ship.hull == 100.0 and not service.operation_action("turner", "report"), "One paid repair")
	_copy(service, "repair")
	var before := sim.snapshot()
	var impossible := before.duplicate(true)
	var previous := 0.0
	for entry: Dictionary in impossible.turner:
		if entry.action == "_loaded":
			entry["at"] = previous
		previous = float(entry.at)
	_check(not sim.restore(impossible) and sim.snapshot() == before, "Reject instant case recovery")
	for corrupt: Variant in [[], true, [{"action": "_loaded", "at": 0.0}], [{"action": "accept", "at": -1}],
			[{"action": "accept", "at": sim.orbit_time + 1.0}], [{"action": "accept", "at": 2.0}, {"action": "deliver", "at": 1.0}]]:
		var bad := before.duplicate(true)
		bad.turner = corrupt
		_check(not sim.restore(bad) and sim.snapshot() == before, "Reject corrupt campaign log atomically")


func _tap(viewport: SubViewport, button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 4
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		viewport.push_input(event, true)


func _display() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var panel := OperationsPanel.new()
	viewport.add_child(panel)
	panel.build()
	var sim := Flight.new()
	panel.open(sim)
	await process_frame
	await process_frame
	_tap(viewport, panel._buttons.tab_turner)
	await process_frame
	await process_frame
	_check(panel._transmission.visible and panel._detail.text.contains("Джо") and panel._buttons.accept.visible, "Russian offer")
	_tap(viewport, panel._buttons.original)
	_check(panel._detail.text.contains("Джо Мерион"), "Full Russian message before English")
	_tap(viewport, panel._buttons.original)
	_check(panel._detail.text.contains("JO MERION"), "Source message available in the operations panel")
	_tap(viewport, panel._buttons.original)
	_check(panel._detail.text.contains("Джо"), "Touch returns to Russian")
	for stage: String in Turner.CHAPTERS:
		sim._turner._stage = stage
		sim._turner._log = [{"action": "accept", "at": 0.0}]
		panel.refresh(Turner.CHAPTERS[stage].title)
		await process_frame
		await process_frame
		_check(panel._layout.size.x <= 854 and panel._layout.size.y <= 480, "Phone layout " + stage + " " + str(panel._layout.size))
	panel.close()
	var paper := Journal.new()
	viewport.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sim = Flight.new()
	sim.credits = 100
	sim.subscribe_news("science")
	paper.refresh(sim)
	paper._select_feed("science")
	paper._cycle_archive()
	_check(paper._archive_title.text == "Universal Scientist" and paper._article_number.text.begins_with("1 из"), "Archive page")
	paper._cycle_archive()
	paper._change_archive_page(1)
	paper._select_archive_slot(0)
	await process_frame
	_check(paper._archive_title.text == "Сюжетные материалы" and paper._published_at == 40, "Additional materials and paging")
	sim.orbit_time = float(sim.news_publications()[3].until)
	paper.refresh(sim)
	_check(not paper._archive_toggle.visible and paper._dos_mode == 0 and paper._article_text.text.contains("Подписка"), "Expiry closes paid text")
	viewport.queue_free()
	await process_frame
