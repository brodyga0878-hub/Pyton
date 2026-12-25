extends HBoxContainer
## A journal page for dated issues from the pilot's current system.

signal story_requested()
signal subscription_requested(id: String, term: String)
signal calendar_wait_requested(epoch: float)

const Sector := preload("res://scripts/sector_catalog.gd")
const Periodicals := preload("res://scripts/periodicals.gd")
const Press := preload("res://scripts/ffe_press.gd")
const ARCHIVE_LIMIT := 12
const PAGE_SIZE := 3
const INK := Color("edf7f9")
const MUTED := Color("adc0c9")
const MINT := Color("a4e9d6")
const BORDER := Color("355360")

var _sim: RefCounted
var _archive_system := -1
var _archive: Array[Dictionary] = []
var _archive_start := 0
var _edition_system := -1
var _published_at := -1.0
var _edition: Dictionary = {}
var _article_index := 0
var _feed := ""
var _feed_status: Dictionary = {}
var _wait_until := -1.0
var _feed_buttons: Dictionary[String, Button] = {}
var _article_touch := -1

var _dos_mode := 0
var _archive_toggle: Button
var _search_row: HBoxContainer
var _search: LineEdit
var _clear_query: Button
var _language: Button
var _russian := true
var _archive_title: Label
var _issue_buttons: Array[Button] = []
var _archive_nav: HBoxContainer
var _newer: Button
var _older: Button
var _issue_stamp: Label
var _article_scroll: ScrollContainer
var _article_title: Label
var _article_source: Label
var _article_text: Label
var _article_nav: HBoxContainer
var _previous_article: Button
var _next_article: Button
var _article_number: Label
var _related: Button
var _story: Button
var _article_actions: HBoxContainer
var _term := "week"
var _term_button: Button
var _subscription: Button
var _wait: Button
var _calendar: Label
var _buttons: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override("separation", 16)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var archive := _column(340.0, 0.68)
	var feeds := GridContainer.new()
	feeds.columns = 3
	feeds.add_theme_constant_override("h_separation", 5)
	feeds.add_theme_constant_override("v_separation", 5)
	archive.add_child(feeds)
	_feed_button(feeds, "", "Местные")
	for id: String in Periodicals.FEEDS:
		_feed_button(feeds, id, Periodicals.FEEDS[id].label)
	_archive_title = _label(archive, 23, INK)
	_search_row = _row(archive)
	_search_row.hide()
	_search = LineEdit.new()
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.max_length = 64
	_search.add_theme_font_size_override("font_size", 17)
	_search_row.add_child(_search)
	_search.text_changed.connect(_filter)
	_search.text_submitted.connect(func(_value: String) -> void: _release_search())
	_clear_query = _button(_search_row, "Сброс")
	_clear_query.custom_minimum_size = Vector2(84.0, 44.0)
	_clear_query.size_flags_horizontal = Control.SIZE_SHRINK_END
	_clear_query.pressed.connect(func() -> void:
		_search.text = ""
		_filter("")
		_release_search())
	for slot in range(PAGE_SIZE):
		var button := _button(archive, "")
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 60.0
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.toggle_mode = true
		button.pressed.connect(_select_archive_slot.bind(slot))
		_issue_buttons.append(button)
	_archive_nav = _row(archive)
	_newer = _button(_archive_nav, "Новее")
	_newer.custom_minimum_size.y = 44.0
	_newer.pressed.connect(_change_archive_page.bind(-1))
	_older = _button(_archive_nav, "Старее")
	_older.custom_minimum_size.y = 44.0
	_older.pressed.connect(_change_archive_page.bind(1))

	var article := _column(430.0, 1.32)
	_article_scroll = ScrollContainer.new()
	_article_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_article_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_article_scroll.custom_minimum_size.y = 84.0
	article.add_child(_article_scroll)
	var reader := VBoxContainer.new()
	reader.add_theme_constant_override("separation", 6)
	reader.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_article_scroll.add_child(reader)
	_issue_stamp = _label(reader, 17, MINT)
	_article_title = _label(reader, 24, INK)
	_article_source = _label(reader, 17, MUTED)
	_article_text = _label(reader, 18, INK)
	_article_nav = _row(article)
	_previous_article = _button(_article_nav, "Назад")
	_previous_article.pressed.connect(_move_article.bind(-1))
	_article_number = _label(_article_nav, 16, MUTED)
	_article_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_article_number.autowrap_mode = TextServer.AUTOWRAP_OFF
	_article_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next_article = _button(_article_nav, "Вперёд")
	_next_article.pressed.connect(_move_article.bind(1))
	_language = _button(_article_nav, "EN")
	_language.size_flags_horizontal = Control.SIZE_SHRINK_END
	_language.custom_minimum_size.x = 78.0
	_language.pressed.connect(_switch_language)
	_article_actions = _row(article)
	_related = _button(_article_actions, "Связанная заметка")
	_related.pressed.connect(_show_related)
	_story = _button(_article_actions, "К сюжету")
	_story.pressed.connect(func() -> void: story_requested.emit())
	_calendar = _label(article, 16, MUTED)
	var calendar_actions := _row(article)
	_term_button = _button(calendar_actions, "7 суток")
	_term_button.pressed.connect(_cycle_term)
	_subscription = _button(calendar_actions, "Подписаться")
	_subscription.pressed.connect(func() -> void: subscription_requested.emit(_feed, _term))
	_archive_toggle = _button(calendar_actions, "Архив DOS")
	_archive_toggle.pressed.connect(_cycle_archive)
	_wait = _button(calendar_actions, "До полуночи")
	_wait.pressed.connect(func() -> void: calendar_wait_requested.emit(_wait_until))
	get_viewport().size_changed.connect(_viewport_changed)


func _feed_button(parent: Container, id: String, caption: String) -> void:
	var button := _button(parent, caption)
	button.custom_minimum_size.y = 42.0
	button.add_theme_font_size_override("font_size", 14)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := button.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		style.content_margin_left = 6.0
		style.content_margin_right = 6.0
		button.add_theme_stylebox_override(state, style)
	button.toggle_mode = true
	button.pressed.connect(_select_feed.bind(id))
	_feed_buttons[id] = button


func reset() -> void:
	_clear_selection()
	_russian = true
	_sim = null
	_archive_system = -1
	_archive_start = 0
	_edition_system = -1
	_published_at = -1.0
	_edition.clear()
	_article_index = 0
	_feed = ""
	_term = "week"
	_feed_status.clear()
	_wait_until = -1.0
	_article_touch = -1


func refresh(sim: RefCounted) -> void:
	var system: int = sim.system_id
	if _sim != sim:
		reset()
	elif _archive_system != system and _feed.is_empty():
		_clear_selection()
	_sim = sim
	_archive_system = system
	_feed_status.clear()
	for status: Dictionary in _sim.news_publications():
		if status.id == _feed:
			_feed_status = _sim.news_subscription_offer(_feed, _term)
			break
	if _dos_mode > 0 and not _feed_status.get("archive_access", false):
		_clear_selection()
	if _dos_mode > 0:
		_archive.assign(Press.index(_sim, _feed, _dos_mode == 2, _search.text))
		_archive_title.text = "Сюжетные материалы" if _dos_mode == 2 else Press.PAPERS[Press.COLUMNS[_feed]]
	elif _feed_status.is_empty():
		_archive.assign(_sim.news_archive(system, ARCHIVE_LIMIT))
		_archive_title.text = "Архив системы «%s»" % Sector.system(system).name
	else:
		_archive.assign(_sim.news_publication_archive(_feed, ARCHIVE_LIMIT))
		_archive_title.text = str(_feed_status.name)
	for id: String in _feed_buttons:
		_feed_buttons[id].set_pressed_no_signal(id == _feed)
	var visible_slots := _visible_slots()
	var last_page := floori(float(maxi(0, _archive.size() - 1)) / visible_slots) * visible_slots
	_archive_start = mini(_archive_start, last_page)
	if _published_at >= 0.0:
		_edition = _issue(_edition_system, _published_at)
	if _edition.is_empty() and not _archive.is_empty():
		_archive_start = 0
		_open_edition(system, float(_archive[0].published_at))
	_render_archive()
	_render_edition()
	_render_calendar()


func _select_feed(id: String) -> void:
	if _sim == null:
		return
	if _feed != id:
		_feed = id
		_term = "week"
		_clear_selection()
	refresh(_sim)


func _cycle_term() -> void:
	if _sim != null and not _feed_status.is_empty() and not _feed_status.active:
		var options := Periodicals.TERMS.keys()
		_term = options[(options.find(_term) + 1) % options.size()]
		refresh(_sim)


func _cycle_archive() -> void:
	if _sim == null or not _feed_status.get("archive_access", false):
		return
	var next := (_dos_mode + 1) % 3
	_clear_selection()
	_dos_mode = next
	refresh(_sim)


func _filter(_value: String) -> void:
	if _dos_mode == 0:
		return
	_archive_start = 0
	_article_index = 0
	_published_at = -1.0
	_edition.clear()
	_article_scroll.scroll_vertical = 0
	refresh(_sim)


func _release_search() -> void:
	if is_instance_valid(_search) and _search.has_focus():
		_search.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()


func _clear_selection() -> void:
	_release_search()
	if is_instance_valid(_search):
		_search.text = ""
	_dos_mode = 0
	_archive_start = 0
	_edition_system = -1
	_published_at = -1.0
	_edition.clear()
	_article_index = 0
	_article_scroll.scroll_vertical = 0
	_article_touch = -1


func _visible_slots() -> int:
	return 2 if get_viewport().get_visible_rect().size.y < 560.0 else PAGE_SIZE


func _viewport_changed() -> void:
	if _sim != null and is_visible_in_tree():
		_archive_start = 0
		_render_archive()


func scroll_touch(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled and _search.is_visible_in_tree() and _search.get_global_rect().has_point(event.position):
			_search.grab_focus()
			_search.caret_column = _search.text.length()
			if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
				DisplayServer.virtual_keyboard_show(_search.text, _search.get_global_rect(),
					DisplayServer.KEYBOARD_TYPE_DEFAULT, _search.max_length, _search.caret_column)
			return true
		if event.pressed:
			_release_search()
		if event.pressed and _article_touch < 0 and _article_scroll.get_global_rect().has_point(event.position):
			_article_touch = event.index
			return true
		if not event.pressed and event.index == _article_touch:
			_article_touch = -1
			return true
	elif event is InputEventScreenDrag and event.index == _article_touch:
		_article_scroll.scroll_vertical -= roundi(event.relative.y)
		return true
	return false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED] or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_release_search()
		_article_touch = -1


func button_at(point: Vector2) -> Button:
	for button: Button in _buttons:
		if button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point):
			return button
	return null


func _render_archive() -> void:
	_search_row.visible = _dos_mode > 0
	_archive_title.visible = _dos_mode == 0
	_search.placeholder_text = "Поиск · " + ("сюжет" if _dos_mode == 2 else _archive_title.text)
	_clear_query.disabled = _search.text.is_empty()
	_newer.text = "Новее" if _dos_mode == 0 else "Ранее"
	_older.text = "Старее" if _dos_mode == 0 else "Далее"
	var visible_slots := _visible_slots()
	for slot in range(PAGE_SIZE):
		var button := _issue_buttons[slot]
		var index := _archive_start + slot
		button.visible = slot < visible_slots and index < _archive.size()
		if not button.visible:
			continue
		var issue := _archive[index]
		button.text = issue.caption if _dos_mode > 0 else "%s\n%s" % [_sim.calendar_stamp(float(issue.published_at)), issue.headline]
		button.set_pressed_no_signal(_edition_system == _archive_system and float(issue.published_at) == _published_at)
	_archive_nav.visible = _archive.size() > visible_slots
	_newer.disabled = _archive_start == 0
	_older.disabled = _archive_start + visible_slots >= _archive.size()


func _render_edition() -> void:
	var articles: Array = _edition.get("articles", [])
	var has_article := not articles.is_empty()
	_issue_stamp.visible = has_article
	_article_source.visible = has_article
	_language.visible = _dos_mode > 0 and has_article
	_language.text = "EN" if _russian else "РУС"
	_previous_article.visible = articles.size() > 1
	_next_article.visible = articles.size() > 1
	_article_number.size_flags_horizontal = Control.SIZE_EXPAND_FILL if articles.size() == 1 else Control.SIZE_SHRINK_CENTER
	_article_nav.visible = articles.size() > 1 or _language.visible
	_article_actions.hide()
	_related.hide()
	_story.hide()
	if not has_article:
		if _dos_mode > 0:
			_article_title.text = "Совпадений нет"
			_article_text.text = "Введите фрагмент на русском или английском языке либо номер со знаком №. Поиск идёт в выбранном архиве."
			return
		_article_title.text = "Архив по подписке" if not _feed_status.is_empty() else "В этой системе ещё нет выпусков"
		_article_text.text = "Выберите срок кнопкой рядом с ценой. Разовый выпуск доступен до следующего номера. Подписка также открывает архив DOS." \
			if not _feed_status.is_empty() else ""
		if not _feed_status.is_empty() and _term != "week":
			var offer := 213 + Periodicals.TERMS.keys().find(_term)
			_article_text.text += "\n\n" + Press.voice_ru(_sim, offer, {"Vn1": _feed_status.price})
		return
	_article_index = clampi(_article_index, 0, articles.size() - 1)
	var article: Dictionary = articles[_article_index]
	_issue_stamp.text = ("Архив DOS · перевод" if _russian else "Архив DOS · оригинал") if _dos_mode > 0 else _sim.calendar_stamp(float(_edition.published_at))
	_article_title.text = article.title
	_article_source.text = article.source
	_article_text.text = article.text
	_article_number.text = "%d из %d" % [_article_index + 1, articles.size()]
	if _dos_mode > 0 and articles.size() == 1:
		_article_number.text = "Показать оригинал" if _russian else "Показать перевод"
	_previous_article.disabled = _article_index == 0
	_next_article.disabled = _article_index == articles.size() - 1
	_related.visible = bool(article.related_available)
	_story.visible = article.action == "story"
	_article_actions.visible = _related.visible or _story.visible


func _render_calendar() -> void:
	var local := _feed_status.is_empty()
	var clock: Dictionary = _sim.clock_status()
	_wait_until = float(clock.next_midnight) if local else float(_feed_status.next)
	_wait.text = "До полуночи" if local else "До выпуска"
	var availability: Dictionary = _sim.calendar_wait_status(_wait_until)
	_wait.disabled = not bool(availability.allowed)
	_wait.tooltip_text = str(availability.reason)
	_archive_toggle.visible = _feed_status.get("archive_access", false)
	_archive_toggle.text = ["Архив DOS", "Сюжет · спойлеры", "К выпускам"][_dos_mode]
	_subscription.visible = not local and not bool(_feed_status.get("active", false))
	_term_button.visible = _subscription.visible
	if _subscription.visible:
		_term_button.text = Periodicals.TERMS[_term] + " ›"
		_subscription.text = "Купить · %d кр." % int(_feed_status.price)
		_subscription.disabled = not bool(_feed_status.can_subscribe)
		_subscription.tooltip_text = str(_feed_status.reason)
	var next_label := "Следующие сутки" if local else "Следующий выпуск"
	var clock_suffix := " · вахтовое время" if _sim.watch_calendar else " UTC"
	_calendar.text = "%s · %s%s" % [next_label, _sim.calendar_stamp(_wait_until), clock_suffix] if _wait_until >= 0.0 else "Достигнут предел календаря."
	if not local and bool(_feed_status.active):
		var availability_label := "Подписка до" if _feed_status.archive_access else "Номер доступен до"
		_calendar.text += "\n%s %s%s" % [availability_label, _sim.calendar_stamp(float(_feed_status.until)), clock_suffix]


func _select_archive_slot(slot: int) -> void:
	var index := _archive_start + slot
	if index >= _archive.size():
		return
	if _open_edition(_archive_system, float(_archive[index].published_at)):
		_render_archive()
		_render_edition()


func _change_archive_page(delta: int) -> void:
	var start := _archive_start + delta * _visible_slots()
	if start >= 0 and start < _archive.size():
		_archive_start = start
		_render_archive()


func _open_edition(system: int, published_at: float, article_id := "") -> bool:
	var edition := _issue(system, published_at)
	if edition.is_empty():
		return false
	_edition_system = system
	_published_at = published_at
	_edition = edition
	_article_index = 0
	_article_scroll.scroll_vertical = 0
	if not article_id.is_empty():
		var articles: Array = edition.articles
		for index in range(articles.size()):
			if articles[index].id == article_id:
				_article_index = index
				break
	return true


func _issue(system: int, published_at: float) -> Dictionary:
	if _dos_mode > 0:
		return Press.issue(_sim, _feed, _dos_mode == 2, int(published_at), _russian, _search.text)
	return _sim.news_edition(system, published_at) if _feed.is_empty() else _sim.news_publication_issue(_feed, published_at)


func _switch_language() -> void:
	if _dos_mode == 0:
		return
	_russian = not _russian
	_edition = _issue(_edition_system, _published_at)
	_article_scroll.scroll_vertical = 0
	if _edition.is_empty():
		refresh(_sim)
	else:
		_render_edition()


func _move_article(step: int) -> void:
	_article_index += step
	_article_scroll.scroll_vertical = 0
	_render_edition()


func _show_related() -> void:
	var articles: Array = _edition.get("articles", [])
	if _sim == null or articles.is_empty():
		return
	var article: Dictionary = _sim.news_article(articles[_article_index].related)
	if article.is_empty():
		_related.hide()
		return
	var system := int(article.system)
	if not _feed.is_empty():
		_select_feed("")
	if _open_edition(system if system >= 0 else _archive_system, float(article.published_at), str(article.id)):
		_render_archive()
		_render_edition()


func _column(min_width: float, stretch: float) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = min_width
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = stretch
	panel.add_theme_stylebox_override("panel", _style(Color("101f2a"), BORDER, 14, 18))
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	panel.add_child(column)
	return column


static func _row(parent: Container) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	return row


static func _label(parent: Container, points: int, tint: Color) -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


func _button(parent: Container, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = 52.0
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_stylebox_override("normal", _style(Color("173a41"), Color("457783"), 8, 12))
	button.add_theme_stylebox_override("hover", _style(Color("205459"), MINT, 8, 12))
	button.add_theme_stylebox_override("pressed", _style(Color("224650"), MINT, 8, 12))
	button.add_theme_stylebox_override("disabled", _style(Color("15242e"), BORDER, 8, 12))
	parent.add_child(button)
	_buttons.append(button)
	return button


static func _style(fill: Color, border: Color, radius: int, padding: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = padding * 0.8
	box.content_margin_bottom = padding * 0.8
	return box
