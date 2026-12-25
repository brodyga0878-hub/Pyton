extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Journal := preload("res://scripts/news_journal.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _markers(line: String) -> Array:
	var result := []
	for field in Press._patterns().search_all(line.replace("[PlSyL3(A)", "[SyL3(A)")):
		var key := field.get_string()
		if field.get_string(1) == "Sl":
			key = key.get_slice("(", 0) + str(field.get_string(4).count('"'))
		result.append(key)
	result.sort()
	return result

func _run() -> void:
	var sim := Flight.new()
	var cyrillic := RegEx.new()
	cyrillic.compile("[А-Яа-яёЁ]")
	var original: Dictionary = Press._load_data().articles
	var context := Press._context(sim)
	for key: String in original:
		var en := Press.article(int(key), false)
		var ru := Press.article(int(key))
		_check(en == original[key] and ru[0] == en[0], "Source and author " + key)
		for index in [1, 2]:
			var text := Press.render(ru[index], int(key), context)
			_check(not text.contains("[") and not text.contains("8530") and cyrillic.search(text) != null, "Title or article " + key)
			_check(_markers(ru[index]) == _markers(en[index]), "Substitutions " + key)
	_check(Press._articles_ru.size() == 656, "All translated articles")
	for i in range(468):
		var rendered := Press.voice_ru(sim, i)
		var en := Press.voice(sim, i)
		_check(not rendered.is_empty() and not rendered.contains("[") and not en.is_empty(), "Message %d" % i)
		_check(_markers(Press._voices_ru[str(i)]) == _markers(Press._voices[str(i)]), "Message references %d" % i)
	_check(Press._voices_ru.size() == 468, "Complete set of messages")
	_check(Press.voice_ru(sim, 242, {19: "Cobra Mk III", 18: "J14"}).contains("Cobra Mk III с номером J14"), "Two named ship parameters")
	_check(Press.voice_ru(sim, 214, {"Vn1": 47}) == "Купить один выпуск за 47 кр.", "Number in Russian")
	sim.credits = 762891
	var prize := Press._race_prize(String(context.pilot).hash())
	_check(Press._race_prize(0) == 1000 and Press._race_prize(999 << 16) == 1999 and Press._race_prize(1) == 1536 and Press._race_prize(0xffffffff) == 1295, "F1476 word order and unsigned remainder")
	for language in [true, false]:
		for id in [251, 252]:
			var source := Press.article(id, language)
			var state := Press._context(sim)
			var blank := Press.render(source[2], id, state)
			_check(not blank.contains("762891") and not blank.contains(state.pilot) and blank.contains("?") and blank.contains(str(prize)), "Unresolved race has no invented winner or wallet")
			state.vars = {61: "Meredith Argent", 62: "Cobra Mk III", 63: 1430, 64: "XG42"}
			var filled := Press.render(source[2], id, state)
			_check(filled.contains("1430") and filled.contains("Meredith Argent") and filled.contains("Cobra Mk III")
				and (id != 251 or filled.contains("XG42")), "Use the supplied race result")
	_check(Press.voice_ru(sim, 461, {63: 502}).contains("502") and Press.voice(sim, 462, {65: 75}).contains("75"), "Different prizes for winning and placing")
	_check(Press.voice_ru(sim, 461).contains(str(prize)) and Press.voice(sim, 462).contains(str(floori(prize / 100.0))), "Prize shared by both messages")
	_check(Press.render("[MiR(start small cash)", 462, {"vars":{63: 1799}, "pilot":"P"}) == "17", "Small prize uses the actual first prize")
	_check(Press.voice_ru(sim, 290, {"finn cash": 725}).contains("725") and not Press.voice(sim, 290).contains("762891"), "Named mission cash and its unknown fallback")
	var announcement := Press.voice_ru(sim, 461)
	sim.credits = 0
	_check(Press.voice_ru(sim, 461) == announcement, "Subscriptions and expenses cannot change race prizes")
	_check(Press.index(sim, "science", true, "Turner").is_empty(), "No search through a closed archive")
	sim.credits = 200
	_check(sim.subscribe_news("science"), "Subscribe")
	var view := SubViewport.new()
	view.size = Vector2i(854, 480)
	root.add_child(view)
	var paper := Journal.new()
	view.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.refresh(sim)
	paper._select_feed("science")
	paper._cycle_archive()
	paper._cycle_archive()
	await process_frame
	await process_frame
	var tap := InputEventScreenTouch.new()
	tap.index = 4
	tap.pressed = true
	tap.position = paper._search.get_global_rect().get_center()
	_check(paper.scroll_touch(tap) and paper._search.has_focus(), "Touch search field")
	for q: String in ["мик тернер погиб", "MIC TURNER DEAD", "№391", "#391"]:
		paper._search.text = q
		paper._filter(q)
		_check(paper._edition.get("articles", []).any(func(article: Dictionary) -> bool: return article.id == "ffe-391"), "Bilingual search " + q)
	paper._search.text = "№391"
	paper._filter("№391")
	_check(paper._article_title.text.contains("Мик Тёрнер погиб") and paper._language.visible, "Single-result language toggle")
	await process_frame
	await process_frame
	_check(paper._article_number.get_line_count() == 1 and paper._article_nav.size.y <= 60.0
		and not paper._next_article.visible and not paper._previous_article.visible, "Single article does not allocate empty paging buttons")
	paper._language.pressed.emit()
	_check(paper._article_title.text.contains("MIC TURNER DEAD"), "Read original")
	paper._language.pressed.emit()
	_check(paper._article_title.text.contains("Мик Тёрнер погиб"), "Back to translation")
	paper._search.text = "#99999"
	paper._filter("#99999")
	_check(paper._edition.is_empty() and paper._article_title.text.contains("нет"), "Zero hits clear the old article")
	paper._clear_query.pressed.emit()
	await process_frame
	await process_frame
	_check(paper._article_number.get_line_count() == 1 and paper._article_nav.size.y <= 60.0
		and paper._next_article.visible, "Horizontal article count on narrow screens")
	_check(paper._archive.size() > 1 and paper.size.x <= 854 and paper.size.y <= 480, "Phone layout and unfiltered list " + str(paper.size))
	sim.orbit_time += 10.0 * 86400.0
	paper.refresh(sim)
	_check(not paper._search_row.visible and Press.issue(sim, "science", true, 0, true, "№391").is_empty(), "Search cache respects expired subscription")
	view.queue_free()
	await process_frame
	print("Bilingual DOS records: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
