extends RefCounted
## English archive of the supplied DOS edition. F78 records are unpacked by
## tools/extract_ffe_story.py, substitutions happen here on the pilot's device.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const COLUMNS := {"frontier": 0, "dispatch": 1, "navigation": 2, "cargo": 3, "science": 4}
const PAPERS := ["Frontier News", "Federal Times", "Imperial Herald", "RIG", "Universal Scientist"]
const DOS_DATA := "res://data/ffe_story/press.json"
const VOICES := "res://data/ffe_story/voices.json"
const PAGE := 20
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


static func _context(sim: RefCounted) -> Dictionary:
	var hull: Dictionary = Ships.profile(sim.ship.hull_id)
	return {"pilot": _pilot(sim), "system": str(Catalog.system(sim.system_id).name),
		"ship": str(hull.name), "registration": str(hull.id), "funds": int(sim.credits),
		"epoch": float(sim.orbit_time), "watch": bool(sim.watch_calendar),
		"city": sim.target_name(sim.docked) if sim.docked >= 0 else "—",
		"system_id": str(sim.system_id), "planet": sim.target_name(sim.target), "vars": {}}


static func _replace(token: RegExMatch, seed: int, state: Dictionary) -> String:
	var kind := token.get_string(1)
	var scope := token.get_string(2)
	var slot := int(token.get_string(3))
	var param := token.get_string(4)
	# Repeated local slots agree inside the story. Global slots also
	# agree between issues (e.g. the parties to the corporate lawsuit).
	var pick := (0 if scope == "G" else seed) + slot
	if scope == "R":
		pick += token.get_start()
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
				return str(value)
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
			if key == "cash" or key.ends_with(" cash"):
				return str(state.funds)
			if key.ends_with(" id"):
				return state.registration
			if key.contains("ship"):
				return state.ship
			if key.contains("date") or key == "treq":
				return Calendar.stamp(state.epoch, state.watch).get_slice(" · ", 0)
			if key.ends_with("time"):
				return Calendar.stamp(state.epoch, state.watch).get_slice(" · ", 1)
			if key.ends_with("done"):
				return ""
			return state.pilot
	return "…"


static func render(line: String, seed: int, state: Dictionary) -> String:
	if not line.contains("["):
		return line
	if _matchers == null:
		_matchers = RegEx.new()
		_matchers.compile("\\[([A-Za-z]{2})([GLR]?)([0-9]*)(?:\\(([^()]*)\\))?")
	# One source line spells the system marker as a doubled prefix.
	var raw := line.replace("[PlSyL3(A)", "[SyL3(A)")
	var text := ""
	var start := 0
	for token in _matchers.search_all(raw):
		text += raw.substr(start, token.get_start() - start)
		text += _replace(token, seed, state)
		start = token.get_end()
	return (text + raw.substr(start)).strip_edges()


static func voice(sim: RefCounted, id: int, variables: Dictionary = {}) -> String:
	if _voices.is_empty():
		_voices = JSON.parse_string(FileAccess.get_file_as_string(VOICES))
	var state := _context(sim)
	state.vars = variables
	return render(str(_voices.get(str(id), "")), id, state)


static func _numbers(id: String, extra: bool) -> Array:
	var data := _load_data()
	return data.archive if extra else data.feeds[COLUMNS[id]]


static func _access(sim: RefCounted, id: String) -> bool:
	if not COLUMNS.has(id):
		return false
	for offer: Dictionary in sim.news_publications():
		if offer.id == id:
			return bool(offer.archive_access)
	return false


static func index(sim: RefCounted, id: String, extra: bool) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	if not _access(sim, id):
		return groups
	var count := _numbers(id, extra).size()
	for begin in range(0, count, PAGE):
		var last := mini(begin + PAGE, count)
		groups.append({"published_at": begin, "caption": "Статьи %d–%d" % [begin + 1, last]})
	return groups


static func issue(sim: RefCounted, id: String, extra: bool, begin: int) -> Dictionary:
	if not _access(sim, id) or begin < 0 or begin % PAGE != 0:
		return {}
	var numbers := _numbers(id, extra)
	if begin >= numbers.size():
		return {}
	var items: Array[Dictionary] = []
	var state := _context(sim)
	var title := "Сюжетные материалы" if extra else str(PAPERS[COLUMNS[id]])
	for pos in range(begin, mini(begin + PAGE, numbers.size())):
		var number := int(numbers[pos])
		var item: Array = _data.articles[str(number)]
		items.append({"id": "ffe-%d" % number, "source": "%s   /   %s   /   № %d" % [title, item[0], number],
			"title": render(item[1], number, state), "text": render(item[2], number, state),
			"action": "", "related_available": false})
	return {"title": title, "articles": items, "published_at": begin}
