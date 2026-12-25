extends SceneTree
# Traverse the actual journal controls with the compiled APK resources.
const Flight := preload("res://scripts/flight_sim.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Journal := preload("res://scripts/news_journal.gd")
var failures := []
var sizes := []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for screen in [Vector2i(854, 480), Vector2i(1544, 720)]:
		var sim := Flight.new()
		sim.credits = 50000
		var view := SubViewport.new()
		view.size = screen
		root.add_child(view)
		var paper := Journal.new()
		view.add_child(paper)
		paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		paper.refresh(sim)
		var ids := {}
		var lengths := {}
		# Compare with the pre-subscription context. Spending must not alter race prizes.
		var context := Press._context(sim)
		var records := Press._load_data()
		var views := 0
		for feed: String in ["frontier", "dispatch", "navigation", "cargo", "science", "story"]:
			if feed != "story":
				if not sim.subscribe_news(feed):
					failures.append("subscribe " + feed)
					continue
				paper._feed_buttons[feed].pressed.emit()
			paper._archive_toggle.pressed.emit()
			var rows: Array = records.archive if feed == "story" else records.feeds[Press.COLUMNS[feed]]
			lengths[feed] = rows.size()
			for i in range(rows.size()):
				var id := int(rows[i])
				ids[id] = int(ids.get(id, 0)) + 1
				var group := floori(float(i) / Press.PAGE)
				if i % Press.PAGE == 0:
					var slot := group % paper._visible_slots()
					if group > 0 and slot == 0:
						_click(paper._older, id)
					_click(paper._issue_buttons[slot], id)
				else:
					_click(paper._next_article, id)
				for ru in [true, false]:
					await process_frame
					await process_frame
					var row := Press.article(id, ru)
					if not paper._article_source.text.ends_with("№ %d" % id) or paper._article_title.text != Press.render(row[1], id, context) or paper._article_text.text != Press.render(row[2], id, context):
						failures.append("wrong article %s %d %s" % [feed, id, ru])
					if paper.size.x > screen.x or paper.size.y > screen.y or paper._article_number.get_line_count() > 1 or paper._article_scroll.size.y < 84.0:
						failures.append("layout %s %d %s" % [screen, id, ru])
					views += 1
					_click(paper._language, id)
		if ids.size() != records.articles.size() or views != 1314 or int(ids.get(92, 0)) != 2:
			failures.append("source coverage")
		sizes.append({"viewport":str(screen), "sections":lengths, "unique":ids.size(), "bilingual_views":views, "occurrences_of_92":ids.get(92, 0)})
		view.queue_free()
		await process_frame
	var report := {"apk_sha256":FileAccess.get_sha256(OS.get_cmdline_user_args()[1]), "runtime":Engine.get_version_info().string, "scope":"Journal controls in Godot subviewports, no physical touchscreen or Android keyboard", "screens":sizes, "errors":failures.size(), "first_errors":failures.slice(0, 5)}
	print(JSON.stringify(report))
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string(JSON.stringify(report, "  ") + "\n")
	out.close()
	quit(int(not failures.is_empty()))

func _click(button: Button, id: int) -> void:
	if not button.is_visible_in_tree() or button.disabled:
		failures.append("control %s %d" % [button.text, id])
	button.pressed.emit()
