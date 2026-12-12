extends RefCounted
## Historical measured star records, not procedurally invented planetary systems.
## HYG data attribution and reproducible import: data/stellar_catalog/README.md.

const Data := preload("res://scripts/stellar_catalog_data.gd")
const COUNT := Data.COUNT
const SOURCE := "HYG Database 4.1"
const SOURCE_URL := "https://github.com/astronexus/HYG-Database/blob/c7f7f883fe678cc7680169a50ccd7dcc49b060ce/hyg/CURRENT/hygdata_v41.csv"
const SOURCE_LICENSE := "CC-BY-SA-4.0"
# These are explicitly game-local reference dimensions, not catalog measurements.
const LOCAL_RADIUS := 220.0
const LOCAL_GRAVITY_PARAMETER := 8000.0
const SECTOR_SIZE := 8.0
const NEARBY_CATALOG_PREFIXES := ["gj", "gl", "wo"]
const SEARCH_ALIASES := {
	70666: ["Проксима", "Проксима Центавра", "Proxima"],
	71456: ["Альфа Центавра", "Альфа Центавра A", "Alpha Centauri A", "α Cen A"],
	71453: ["Альфа Центавра B", "Alpha Centauri B", "Толиман", "α Cen B"],
	87665: ["Звезда Барнарда", "Барнард", "Barnard"],
	32263: ["Сириус", "Сириус A", "Sirius A"],
	118720: ["Вольф 359", "Wolf359"],
	53879: ["Лаланд 21185", "Lalande21185"],
	16496: ["Эпсилон Эридана", "Epsilon Eridani"],
	8087: ["Тау Кита", "Tau Ceti"],
}
static var _search_entries: Array[Dictionary] = []
static var _reference_keys: Dictionary[String, Array] = {}
static var _nearby_catalog_pattern := RegEx.create_from_string(
	"^(gj|gl|wo)\\h*[:-]?\\h*([1-9][0-9]{0,3}(?:\\.[0-9]+)?)\\h*([a-z-]?)$")


static func aliases_at(index: int) -> PackedStringArray:
	var aliases := PackedStringArray()
	if index < 0 or index >= COUNT:
		return aliases
	var row: Array = Data.ROWS[index]
	for field: int in [Data.NAME, Data.LABEL, Data.PROPER, Data.BAYER_FLAMSTEED, Data.GLIESE]:
		var label := str(row[field]).strip_edges()
		if not label.is_empty() and label not in aliases:
			aliases.append(label)
	var nearby_alias := _alternate_nearby_designation(str(row[Data.GLIESE]))
	if not nearby_alias.is_empty() and nearby_alias not in aliases:
		aliases.append(nearby_alias)
	aliases.append("HYG %d" % int(row[Data.HYG_ID]))
	aliases.append("HYG-4.1:%d" % int(row[Data.HYG_ID]))
	for pair: Array in [["HIP", Data.HIP], ["HD", Data.HD], ["HR", Data.HR]]:
		if int(row[pair[1]]) > 0:
			aliases.append("%s %d" % [pair[0], int(row[pair[1]])])
	for label: String in SEARCH_ALIASES.get(int(row[Data.HYG_ID]), []):
		if label not in aliases: aliases.append(label)
	return aliases


static func normalize_search(value: String) -> String:
	var result := ""
	for character: String in value.to_lower().replace("ё", "е").strip_edges():
		if character not in [" ", "\t", "-", "_", ".", "'", "’", ":"]:
			result += character
	return result


static func _nearby_catalog_match(value: String) -> RegExMatch:
	return _nearby_catalog_pattern.search(value.strip_edges().to_lower())


static func _looks_like_nearby_reference(value: String) -> bool:
	var prefix := value.left(2).to_lower()
	var next := value.substr(2, 1).to_lower()
	return prefix in NEARBY_CATALOG_PREFIXES and not (next >= "a" and next <= "z")


static func _alternate_nearby_designation(value: String) -> String:
	var match_record := _nearby_catalog_match(value)
	if match_record == null:
		return ""
	var prefix := match_record.get_string(1)
	var number := match_record.get_string(2)
	var suffix := match_record.get_string(3).to_upper()
	if prefix == "gl":
		return "GJ %s%s" % [number, suffix]
	# HYG v4.1 replaced deprecated Woolley designations with GJ in the 9000 series.
	# Preserve the alias only for existing records of that series; no new records are added.
	if prefix == "gj" and number.to_int() >= 9001 and number.to_int() <= 9850 and not "." in number:
		return "Wo %s%s" % [number, suffix]
	return ""


static func _search_key(value: String) -> String:
	var match_record := _nearby_catalog_match(value)
	if match_record != null:
		return match_record.get_string(1) + match_record.get_string(2) + match_record.get_string(3)
	return normalize_search(value)


static func search(query: String, limit := 32) -> Array[int]:
	var result: Array[int] = []
	if query.length() > 96 or limit <= 0:
		return result
	var text := query.strip_edges()
	if text.length() > 2 and _looks_like_nearby_reference(text) and _nearby_catalog_match(text) == null:
		return result
	var key := _search_key(text)
	if key.is_empty(): return result
	_ensure_search_entries()
	var matches: Array[Dictionary] = []
	for entry: Dictionary in _search_entries:
		var rank := 3
		for alias: String in entry.keys:
			if alias == key: rank = 0
			elif alias.begins_with(key): rank = mini(rank, 1)
			elif key in alias: rank = mini(rank, 2)
		if rank < 3: matches.append({"index": int(entry.index), "rank": rank})
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.rank != b.rank: return a.rank < b.rank
		var left := float(Data.ROWS[a.index][Data.DISTANCE_PC])
		var right := float(Data.ROWS[b.index][Data.DISTANCE_PC])
		return a.index < b.index if left == right else left < right)
	for match_record: Dictionary in matches.slice(0, mini(limit, 100)): result.append(match_record.index)
	return result


static func _ensure_search_entries() -> void:
	if not _search_entries.is_empty():
		return
	for index in range(COUNT):
		var keys := PackedStringArray()
		for alias: String in aliases_at(index):
			var key := _search_key(alias)
			keys.append(key)
			if not _reference_keys.has(key):
				_reference_keys[key] = []
			if _reference_keys[key].is_empty() or _reference_keys[key].back() != index:
				_reference_keys[key].append(index)
		_search_entries.append({"index": index, "keys": keys})


static func resolve_reference(text: String) -> Dictionary:
	var result := {"status": "empty", "matches": [], "is_reference": false, "reason": "Введите название или каталожный номер звезды."}
	var query := text.strip_edges()
	if query.is_empty():
		return result
	if query.length() > 256 or "\n" in query or "\r" in query:
		result.status = "invalid"
		result.reason = "Ссылка должна быть одной строкой длиной до 256 знаков."
		return result
	if query.begins_with("{") or query.begins_with("["):
		result.is_reference = true
		var parser := JSON.new()
		var parsed := parser.parse(query)
		var object: Variant = parser.data if parsed == OK else null
		if not object is Dictionary or object.size() != 2 or not object.has_all(["catalog", "id"]) or not object.catalog is String:
			result.status = "invalid"
			result.reason = "Ссылка принимает только поля catalog и id; координаты не импортируются."
			return result
		var number: Variant = object.id
		if not (number is int or number is float) or not is_finite(float(number)) or float(number) != floorf(float(number)) or number <= 0 or number > 2147483647:
			result.status = "invalid"
			result.reason = "Номер звезды должен быть положительным целым числом."
			return result
		var catalog := str(object.catalog).to_upper()
		if catalog not in ["HIP", "HD", "HR", "HYG", "HYG-4.1"]:
			result.status = "invalid"
			result.reason = "Поддерживаются только HIP, HD, HR и HYG-4.1."
			return result
		query = ("HYG-4.1:%d" if catalog in ["HYG", "HYG-4.1"] else catalog + " %d") % int(number)
	elif query.length() > 96:
		result.status = "invalid"
		result.reason = "Название или номер ограничены 96 знаками."
		return result
	elif _looks_like_nearby_reference(query):
		result.is_reference = true
		if _nearby_catalog_match(query) == null:
			result.status = "invalid"
			result.reason = "Введите обозначение Gl, GJ или Wo, каталожный номер и компоненту, если она указана."
			return result
	else:
		var upper := query.to_upper()
		for prefix: String in ["HYG-4.1:", "HIP", "HD", "HR", "HYG"]:
			if not upper.begins_with(prefix):
				continue
			result.is_reference = true
			var suffix := query.substr(prefix.length())
			var digits := suffix.strip_edges()
			if not prefix.ends_with(":") and (digits.begins_with(":") or suffix.begins_with("-")):
				digits = digits.substr(1).strip_edges()
			var valid := not digits.is_empty() and digits.length() <= 10
			for character: String in digits:
				valid = valid and character >= "0" and character <= "9"
			if not valid or digits.to_int() <= 0 or digits.to_int() > 2147483647:
				result.status = "invalid"
				result.reason = "После обозначения каталога нужен целый номер без дроби или дополнительных полей."
				return result
			query = ("HYG-4.1:%d" if prefix.begins_with("HYG") else prefix + " %d") % digits.to_int()
			break
	var key := _search_key(query)
	# A generic Alpha Centauri label does not select a component silently.
	# These are references to the existing A/B records, not a new system.
	var matches: Array[int] = []
	if key in [normalize_search("Альфа Центавра"), "alphacentauri", "alphacen", "αcen"]:
		for hyg: int in [71456, 71453]:
			var index := index_for_hyg(hyg)
			if index >= 0:
				matches.append(index)
	else:
		_ensure_search_entries()
		matches.assign(_reference_keys.get(key, []))
		var nearby := _nearby_catalog_match(query) if matches.is_empty() and _looks_like_nearby_reference(query) else null
		if nearby != null and nearby.get_string(3).is_empty():
			var components: Array[int] = []
			for suffix: String in ["a", "b", "c", "d"]:
				components.append_array(_reference_keys.get(key + suffix, []))
			if components.size() > 1:
				matches = components
	result.matches = matches
	result.status = "resolved" if matches.size() == 1 else "ambiguous" if matches.size() > 1 else "not_found"
	result.reason = "Каталожная запись определена." if matches.size() == 1 else "Найдено несколько звёздных записей: укажите компоненту или HIP/HYG." if matches.size() > 1 else "Точной записи нет. Уточните название или каталожный номер."
	if matches.size() == 1:
		result.canonical_reference = JSON.stringify({"catalog": "HYG-4.1", "id": hyg_id_at(matches[0])})
	return result


static func position_at(index: int) -> Vector3:
	if index < 0 or index >= COUNT:
		return Vector3.ZERO
	var point: Array = Data.ROWS[index][Data.GALACTIC_LY]
	return Vector3(point[0], point[1], point[2])


static func name_at(index: int) -> String:
	return str(Data.ROWS[index][Data.NAME]) if index >= 0 and index < COUNT else ""


static func hyg_id_at(index: int) -> int:
	return int(Data.ROWS[index][Data.HYG_ID]) if index >= 0 and index < COUNT else -1


static func index_for_hyg(hyg_id: int) -> int:
	var low := 0
	var high := COUNT
	while low < high:
		@warning_ignore("integer_division")
		var middle := (low + high) / 2
		var candidate := int(Data.ROWS[middle][Data.HYG_ID])
		if candidate < hyg_id:
			low = middle + 1
		else:
			high = middle
	return low if low < COUNT and int(Data.ROWS[low][Data.HYG_ID]) == hyg_id else -1


static func metadata_at(index: int) -> Dictionary:
	if index < 0 or index >= COUNT:
		return {}
	var row: Array = Data.ROWS[index]
	var equatorial: Array = row[Data.EQUATORIAL_PC].duplicate()
	var galactic: Array = row[Data.GALACTIC_LY].duplicate()
	var group_ids: Array = row[Data.GROUP_IDS].duplicate()
	for values: Array in [equatorial, galactic, group_ids]:
		values.make_read_only()
	var result := {
		"catalog": SOURCE, "catalog_id": "HYG-4.1:%d" % int(row[Data.HYG_ID]),
		"hyg_id": int(row[Data.HYG_ID]), "source_url": SOURCE_URL, "source_sha256": Data.SOURCE_SHA256,
		"source_author": "David Nash / Astronexus", "license": SOURCE_LICENSE,
		"license_url": "https://creativecommons.org/licenses/by-sa/4.0/",
		"record_type": "individual_star_record", "epoch": "J2000.0",
		"source_label": row[Data.LABEL], "proper_name": row[Data.PROPER],
		"bayer_flamsteed": row[Data.BAYER_FLAMSTEED], "gliese": row[Data.GLIESE],
		"hip_id": row[Data.HIP] if int(row[Data.HIP]) > 0 else null,
		"hd_id": row[Data.HD] if int(row[Data.HD]) > 0 else null,
		"hr_id": row[Data.HR] if int(row[Data.HR]) > 0 else null,
		"right_ascension_hours": row[Data.RA_HOURS], "declination_degrees": row[Data.DEC_DEGREES],
		"distance_pc": row[Data.DISTANCE_PC], "distance_ly": float(row[Data.DISTANCE_PC]) * Data.PARSEC_TO_LY,
		"equatorial_xyz_pc": equatorial, "galactic_xyz_ly": galactic,
		"coordinate_axes": "heliocentric Galactic +X(l=0), +Y(l=90), +Z(north); right-handed",
		"coordinate_policy": "Original HYG xyz rotated to Galactic; not rescaled to independent dist column",
		"spectral_class": row[Data.SPECTRUM], "color_index_bv": row[Data.COLOR_INDEX],
		"apparent_magnitude": row[Data.APPARENT_MAGNITUDE], "absolute_magnitude": row[Data.ABSOLUTE_MAGNITUDE],
		"luminosity_solar": row[Data.LUMINOSITY_SOLAR],
		"luminosity_basis": "HYG catalog photometric lum; not a verified bolometric measurement",
		"constellation": row[Data.CONSTELLATION],
		"source_comp": row[Data.COMP], "source_comp_primary": row[Data.COMP_PRIMARY], "source_base": row[Data.BASE],
		"same_hyg_group_record_ids": group_ids, "binary_orbits_modelled": false,
		"proper_motion_ra_mas_per_year": row[Data.PROPER_MOTION_RA],
		"proper_motion_dec_mas_per_year": row[Data.PROPER_MOTION_DEC], "radial_velocity_km_per_sec": row[Data.RADIAL_VELOCITY],
		"motion_propagated": false, "zero_rv_may_mean_unknown": true,
		"russian_display_alias": row[Data.NAME_LOCALIZED], "unofficial_hyg_companion_name": row[Data.UNOFFICIAL_COMPANION_NAME],
		"distance_uncertainty_available": false, "mass_solar": null, "radius_solar": null,
		"planetary_data_available": false, "local_dimensions_are_simulation_references": true,
	}
	result.make_read_only()
	return result


static func build(index: int, first_site: int, position: Vector3) -> Dictionary:
	if index < 0 or index >= COUNT or first_site < 0 or not position.is_finite():
		return {}
	var row: Array = Data.ROWS[index]
	var astronomy := metadata_at(index)
	var name := name_at(index)
	var accent := _accent(str(row[Data.SPECTRUM]))
	var spectral := str(row[Data.SPECTRUM])
	var description := "Звёздная запись HYG 4.1. Расстояние от Солнца по каталогу: %s св. л." % _decimal(float(astronomy.distance_ly))
	if not spectral.is_empty():
		description += " Спектр: %s." % spectral
	var group: Array = row[Data.GROUP_IDS]
	if group.size() > 1:
		description += " Группа %s содержит %d записей; здесь представлена одна компонента." % [str(row[Data.BASE]), group.size()]
	if bool(row[Data.UNOFFICIAL_COMPANION_NAME]):
		description += " Имя вторичной компоненты — неофициальная метка HYG."
	description += " Планетных данных в этом каталоге нет."
	var targets: Array[int] = [first_site]
	var empty: Array[int] = []
	targets.make_read_only()
	empty.make_read_only()
	var system := {
		"name": name, "position": Vector2(position.x, position.y), "position_3d": position,
		"sector": Vector2i(floori(position.x / SECTOR_SIZE), floori(position.y / SECTOR_SIZE)),
		"accent": accent, "description": description, "arrival_port": -1, "arrival_target": first_site,
		"star": first_site, "stars": targets, "targets": targets, "ports": empty, "mines": empty, "survey_sites": empty,
		"stellar_heat": 1.0, "gravity_parameter": LOCAL_GRAVITY_PARAMETER, "astronomy": astronomy,
		"stellar_catalog_index": index, "catalog_star_record": true,
	}
	var star := {
		"name": name, "kind": "star", "center": Vector3.ZERO, "radius": LOCAL_RADIUS,
		"pad_offset": 310.0, "gate_offset": 470.0, "accent": accent,
		"cool_star": _spectral_group(spectral) in ["O", "B", "A", "D", "W"],
		"mu": LOCAL_GRAVITY_PARAMETER, "stellar_heat": 1.0, "spectral_class": spectral, "astronomy": astronomy,
	}
	star.make_read_only()
	system.make_read_only()
	var sites: Array[Dictionary] = [star]
	sites.make_read_only()
	return {"system": system, "sites": sites}


static func _spectral_group(spectrum: String) -> String:
	var value := spectrum.strip_edges()
	for prefix: String in ["usd", "esd", "sd"]:
		if value.begins_with(prefix):
			value = value.substr(prefix.length())
	return value.left(1).to_upper()


static func _accent(spectrum: String) -> Color:
	# Chart symbols indicate broad catalog spectral families, not measured RGB.
	match _spectral_group(spectrum):
		"O": return Color("#a8c6ff")
		"B", "W": return Color("#bdd7ff")
		"A", "D": return Color("#e2ebff")
		"F": return Color("#fff0d7")
		"G": return Color("#ffe2ad")
		"K": return Color("#ffbb85")
		"M", "L", "T", "Y", "C", "N", "R", "S": return Color("#ff9975")
	return Color("#dedfd9")


static func _decimal(value: float) -> String:
	return ("%.2f" % value).replace(".", ",")
