extends RefCounted
## Bilingual archive of the supplied DOS edition. F78 records are unpacked by
## tools/extract_ffe_story.py, substitutions happen here on the pilot's device.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const COLUMNS := {"frontier": 0, "dispatch": 1, "navigation": 2, "cargo": 3, "science": 4}
const PAPERS := ["Frontier News", "Federal Times", "Imperial Herald", "RIG", "Universal Scientist"]
const DOS_DATA := "res://data/ffe_story/press.json"
const VOICES := "res://data/ffe_story/voices.json"
const PAGE := 20
const PRESS_RU := "res://data/ffe_story/press_ru.json"
const VOICES_RU := "res://data/ffe_story/voices_ru.json"
static var _articles_ru: Dictionary
static var _voices_ru: Dictionary
# Source names. The local game does not have the original interpreter's full
# pool of NPCs or corporations. Sample a bounded set without minting new names.
const PLACES := {
	"A": ["Alioth", "Argent's Claim", "New Rossyth"],
	"I": ["Achenar", "Capitol", "Imperial City"],
	"F": ["Sol", "Earth", "London"],
	"C": ["Alioth", "Wicca's World", "Ghandi"],
}
const MASCULINE := ["Mic Turner", "Hengist Duval"]
const FEMININE := ["Jo Merion", "Meredith Argent"]
static var _data: Dictionary
static var _voices: Dictionary
static var _matchers: RegEx


static func _load_data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DOS_DATA))
	return _data


static func _pilot(sim: RefCounted) -> String:
	var name := str(sim.commander_record().get("pilot", ""))
	return name if not name.is_empty() else "Jameson"


static func _race_prize(word: int) -> int:
	# Mission module 6, register 56. F1476 emits the swapped halves
	# of the old 32-bit word. Archive previews must not advance any RNG.
	var draw := ((word & 0xffff) << 16) | ((word >> 16) & 0xffff)
	return 1000 + draw % 1000


static func _context(sim: RefCounted) -> Dictionary:
	var hull: Dictionary = Ships.profile(sim.ship.hull_id)
	return {"pilot": _pilot(sim), "system": str(Catalog.system(sim.system_id).name),
		"ship": sim.ship.active_name(), "registration": str(hull.id),
		"epoch": float(sim.orbit_time), "requiem": sim._turner.requiem_at(sim.orbit_time), "watch": bool(sim.watch_calendar),
		"city": sim.target_name(sim.docked) if sim.docked >= 0 else "—",
		"system_id": str(sim.system_id), "planet": sim.target_name(sim.target), "vars": sim._race.press_vars()}


static func _replace(token: RegExMatch, seed: int, state: Dictionary) -> String:
	var kind := token.get_string(1)
	var scope := token.get_string(2)
	var slot := int(token.get_string(3))
	var param := token.get_string(4)
	# Repeated local slots agree inside the story. Global slots also
	# agree between issues (e.g. the parties to the corporate lawsuit).
	var pick := (0 if scope == "G" else seed) + slot
	if scope == "R":
		pick += int(state.get("ordinal", 0))
	var words := param.split(",")
	match kind:
		"Pn": return state.pilot
		"Cs": return state.system
		"Sc": return state.city
		"Vn", "Vs", "Vt":
			# Some records consist entirely of a field reference. Missing
			# mission variables should stay visibly unknown.
			return str(state.vars.get(kind + str(slot), "—"))
		"Sh": return state.ship
		"Zz": return ""
		"Rf": return "Captain"
		"Co": return "Medusa"
		"Cr": return "Argent"
		"Fm": return MASCULINE[pick % MASCULINE.size()]
		"Ff": return FEMININE[pick % FEMININE.size()]
		"Oo", "Sl":
			if kind == "Oo" and param.contains("Fm"):
				return MASCULINE[pick % MASCULINE.size()] if pick % 2 == 0 else FEMININE[pick % FEMININE.size()]
			return words[pick % words.size()].strip_edges().trim_prefix('"').trim_suffix('"')
		"Sy", "Pl", "Ci":
			var place: Array = PLACES.get(param.left(1), PLACES.C)
			return place[["Sy", "Pl", "Ci"].find(kind)]
		"Nu", "Dr", "Da":
			var lo := int(words[0])
			var hi := int(words[-1])
			var value := lo + pick % maxi(1, hi - lo + 1)
			if kind == "Nu":
				return str(state.vars.get("Nu:" + param, value)) if seed == 462 else str(value)
			if kind == "Da":
				value = -hi
			var when := int(Calendar.START_UNIX + state.epoch) + 86400 * value
			return Time.get_date_string_from_unix_time(when)
		"Mi":
			var key := param.to_lower()
			var module := int(_load_data().mi_modules.get(key, -1))
			if module >= 0 and state.vars.has(module):
				return str(state.vars[module])
			if state.vars.has(key):
				return str(state.vars[key])
			if key in ["current sector", "system", "tj system name"]:
				return state.system
			if key in ["system id", "tj system co-ordinates"]:
				return state.system_id
			if key in ["city", "home"] or key.ends_with(" home"):
				return state.city
			if key == "tj planet name":
				return state.planet
			# Wiccan Ware, module 72. Prefer actual fields 63 and 65.
			# The archive has no DOS world RNG state, so use one stable
			# pilot-derived word for both papers and the two messages.
			if key in ["start cash", "start small cash"]:
				var prize := int(state.vars.get(63, state.vars.get("start cash", _race_prize(String(state.pilot).hash()))))
				return str(prize if key == "start cash" else floori(prize / 100.0))
			# Other cash fields belong to missions, never the wallet.
			if key == "cash" or key.ends_with(" cash") or key in ["pn or start npc", "start id", "start ship"]:
				return "?"
			if key.ends_with(" id"):
				return state.registration
			if key.contains("ship"):
				return state.ship
			if key == "treq":
				return Calendar.stamp(state.get("requiem", state.epoch), state.watch)
			if key.contains("date"):
				return Calendar.stamp(state.epoch, state.watch).get_slice(" · ", 0)
			if key.ends_with("time"):
				return Calendar.stamp(state.epoch, state.watch).get_slice(" · ", 1)
			if key.ends_with("done"):
				return ""
			return state.pilot
	return "…"


static func _patterns() -> RegEx:
	if _matchers == null:
		_matchers = RegEx.new()
		_matchers.compile("\\[([A-Za-z]{2})([GLR]?)([0-9]*)(?:\\(([^()]*)\\))?")
	return _matchers


static func render(line: String, seed: int, state: Dictionary) -> String:
	if not line.contains("["):
		return line
	# One source line spells the system marker as a doubled prefix.
	var raw := line.replace("[PlSyL3(A)", "[SyL3(A)")
	var text := ""
	var start := 0
	var slot := 0
	for token in _patterns().search_all(raw):
		state.ordinal = slot
		slot += 1
		text += raw.substr(start, token.get_start() - start)
		text += _replace(token, seed, state)
		start = token.get_end()
	return (text + raw.substr(start)).strip_edges()


static func voice(sim: RefCounted, id: int, variables: Dictionary = {}) -> String:
	if _voices.is_empty():
		_voices = JSON.parse_string(FileAccess.get_file_as_string(VOICES))
	var state := _context(sim)
	state.vars.merge(variables, true)
	return render(str(_voices.get(str(id), "")), id, state)


static func voice_ru(sim: RefCounted, id: int, variables: Dictionary = {}) -> String:
	if _voices_ru.is_empty():
		_voices_ru = JSON.parse_string(FileAccess.get_file_as_string(VOICES_RU))
	var state := _context(sim)
	state.vars.merge(variables, true)
	return render(str(_voices_ru.get(str(id), "")), id, state)


static func article(number: int, russian := true) -> Array:
	var id := str(number)
	var source: Array = _load_data().articles[id]
	if not russian:
		return source
	if _articles_ru.is_empty():
		_articles_ru = JSON.parse_string(FileAccess.get_file_as_string(PRESS_RU))
	var translated: Array = _articles_ru[id]
	return [source[0], translated[0], translated[1]]


# Index immutable source records only. Rendered pilot names and balances
# must never leak across pilots or appear as searchable template syntax.
static var _search_terms := {}
static var _previous_filter := ""
static var _results: Array = []


static func _fold(line: String) -> String:
	return line.to_lower().replace("ё", "е").replace("’", "'").replace("\n", " ")


static func _numbers(id: String, extra: bool, query := "") -> Array:
	var data := _load_data()
	var rows: Array = data.archive if extra else data.feeds[COLUMNS[id]]
	var q := _fold(query.strip_edges())
	if q.is_empty():
		return rows
	var signature := ("story" if extra else id) + "|" + q
	if signature == _previous_filter:
		return _results
	var found := []
	var number := q.trim_prefix("№").trim_prefix("#").strip_edges()
	for n in rows:
		var key := int(n)
		if number.is_valid_int() and (q.begins_with("№") or q.begins_with("#")):
			if key == int(number):
				found.append(key)
			continue
		if not _search_terms.has(key):
			var en := article(key, false)
			var ru := article(key)
			var text := "%s %s %s %s %s %s" % [key, en[0], en[1], en[2], ru[1], ru[2]]
			_search_terms[key] = _fold(_patterns().sub(text, " ", true))
		if String(_search_terms[key]).contains(q):
			found.append(key)
	_previous_filter = signature
	_results = found
	return found


static func _access(sim: RefCounted, id: String) -> bool:
	if not COLUMNS.has(id):
		return false
	for offer: Dictionary in sim.news_publications():
		if offer.id == id:
			return bool(offer.archive_access)
	return false


static func index(sim: RefCounted, id: String, extra: bool, query := "") -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	if not _access(sim, id):
		return groups
	var count := _numbers(id, extra, query).size()
	for begin in range(0, count, PAGE):
		var last := mini(begin + PAGE, count)
		var caption := "Статьи %d–%d" % [begin + 1, last]
		if not query.strip_edges().is_empty():
			caption = "Найдено %d · %d–%d" % [count, begin + 1, last]
			if count == 1:
				caption = "Найдена одна статья"
		groups.append({"published_at": begin, "caption": caption})
	return groups


static func issue(sim: RefCounted, id: String, extra: bool, begin: int, russian := true, query := "") -> Dictionary:
	if not _access(sim, id) or begin < 0 or begin % PAGE != 0:
		return {}
	var numbers := _numbers(id, extra, query)
	if begin >= numbers.size():
		return {}
	var items: Array[Dictionary] = []
	var state := _context(sim)
	var title := "Сюжетные материалы" if extra else str(PAPERS[COLUMNS[id]])
	for pos in range(begin, mini(begin + PAGE, numbers.size())):
		var number := int(numbers[pos])
		var item := article(number, russian)
		items.append({"id": "ffe-%d" % number, "source": "%s   /   %s   /   № %d" % [title, item[0], number],
			"title": render(item[1], number, state), "text": render(item[2], number, state),
			"action": "", "related_available": false})
	return {"title": title, "articles": items, "published_at": begin}
