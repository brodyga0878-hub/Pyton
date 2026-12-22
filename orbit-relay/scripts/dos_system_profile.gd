extends RefCounted
## Read-only historical FFE catalogue. Its local indices must never be used
## as campaign destinations. Loading a profile cannot modify a pilot's save.
const Gravity := preload("res://scripts/ffe_systems/source_gravity.gd")
const Definition := preload("res://scripts/ffe_systems/source_system_definition.gd")
const Builder := preload("res://scripts/ffe_systems/source_system_builder.gd")
const Numbers := preload("res://scripts/ffe_systems/ffe_math.gd")
const TRANSLATIONS := "res://data/ffe_systems/world_names_ru.json"
const CACHE_LIMIT := 32
const SOL_PACKED_MASS := 0x005b5f5e
const METRES_PER_UNIT := 16785.0 / 16777216.0
const AU_METRES := 149597870700.0
const COUNTS := {"barycenter": "barycenters", "star": "stars", "planet": "planets",
	"moon": "moons", "orbital_port": "orbital_ports", "surface_port": "surface_ports"}

# Original information string order 6947–6981, plus the surface class.
const TYPES := [
	"Центр масс", "Астероидное тело", "Небольшое безжизненное каменистое тело", "Каменистый планетоид",
	"Каменистая планета с разреженной атмосферой", "Мир с высокой вулканической активностью",
	"Аммиачные осадки и агрессивная атмосфера", "Метановые осадки и агрессивная атмосфера",
	"Водяные осадки и агрессивная атмосфера", "Малый мир с искусственно поддерживаемыми условиями",
	"Кислородная атмосфера и местная жизнь", "Терраформированный мир с завезённой жизнью",
	"Каменистый мир с плотной агрессивной атмосферой", "Малый газовый гигант", "Средний газовый гигант",
	"Большой газовый гигант", "Газовый гигант особо крупного размера", "Коричневый карлик",
	"Вспыхивающая звезда класса M", "Тусклая красная звезда класса M", "Красная звезда класса M",
	"Оранжевая звезда класса K", "Жёлтая звезда класса G", "Белая звезда класса F",
	"Горячая белая звезда класса A", "Белый карлик", "Красный гигант", "Яркий гигант",
	"Горячая голубая звезда класса B", "Сверхгигант", "Голубой сверхгигант", "Контактная двойная звезда",
	"Орбитальная торговая станция", "Орбитальная станция", "Орбитальный город", "Наземный порт",
]

static var _builder := Builder.new()
static var _translations := {}
static var _cache: Dictionary[int, Dictionary] = {}
static var _recent: Array[int] = []


static func read(packed_id: int) -> Dictionary:
	if _cache.has(packed_id):
		_recent.erase(packed_id)
		_recent.append(packed_id)
		return _cache[packed_id]
	var header := Definition.header(packed_id)
	if header.is_empty():
		return {}
	var profile := _generate(header)
	if _recent.size() == CACHE_LIMIT:
		_cache.erase(_recent.pop_front())
	profile.make_read_only()
	_cache[packed_id] = profile
	_recent.append(packed_id)
	return profile


static func _generate(header: Dictionary) -> Dictionary:
	# Two exceptional input domains follow the same explicit corrections
	# as PlanetarySystem.normalize_source_parameters in the reference project.
	var corrected := false
	if header.seed_a != 0 and header.mass == 0xffffffff:
		header.mass = 0xfffffffe
		corrected = true
	if Builder.root_radius_would_not_advance(header):
		for step in range(64):
			header.seed_a = maxi(1, (int(header.seed_a) + 1) & 0xffffffff)
			if not Builder.root_radius_would_not_advance(header):
				break
		if Builder.root_radius_would_not_advance(header):
			return {}
		corrected = true
	var result := _builder.build(header)
	if not result.get("ok", false) or result.record_count < 1 or result.record_count >= Builder.CAPACITY:
		return {}
	if result.records[result.record_count].decode_u32(0) != 0:
		return {}
	if _translations.is_empty():
		var names: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRANSLATIONS))
		if names is Dictionary:
			_translations = names
	var profile := {"id": header.system_id, "name": str(header.system_name).strip_edges(), "corrected": corrected,
		"barycenters": 0, "stars": 0, "planets": 0, "moons": 0, "orbital_ports": 0, "surface_ports": 0}
	var rows: Array[Dictionary] = []
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for record: PackedByteArray in result.records:
		hash.update(record)
	for index in range(result.record_count):
		var row := _decode(result.records[index], rows)
		if row.is_empty():
			return {}
		profile[COUNTS[row.kind]] += 1
		row.make_read_only()
		rows.append(row)
	rows.make_read_only()
	profile.rows = rows
	profile.bank_sha256 = hash.finish().hex_encode()
	return profile


static func _kind(type_code: int, parent: String) -> String:
	if type_code == 35:
		return "surface_port"
	if type_code >= 32:
		return "orbital_port"
	if type_code >= 17:
		return "star"
	if type_code == 0:
		return "barycenter"
	return "moon" if parent in ["planet", "moon"] else "planet"


static func _decode(record: PackedByteArray, rows: Array[Dictionary]) -> Dictionary:
	var parent := record.decode_u16(8)
	var code := record.decode_u16(10)
	if record.decode_u32(0) == 0 or parent > rows.size() or code > 35 or code == 31:
		return {}
	if code >= 32 and parent == 0:
		return {}
	var owner := rows[parent - 1] if parent > 0 else {}
	var parent_kind := str(owner.get("kind", ""))
	if parent_kind in ["surface_port", "orbital_port"]:
		return {}
	var kind := _kind(code, parent_kind)
	var label := ""
	for offset in range(38, 62):
		var glyph := record[offset]
		if glyph == 0:
			break
		label += String.chr(glyph) if glyph >= 32 and glyph <= 126 else "�"
	label = label.strip_edges()
	var body := code < 32
	var orbit := Numbers.real(record.decode_u32(14)) if body and parent != 0 else 0.0
	var mass := Numbers.real(record.decode_u32(0)) if body else 0.0
	var period := Numbers.real(record.decode_u32(20)) if body and parent != 0 else 0.0
	if not is_finite(orbit) or not is_finite(mass) or not is_finite(period) or orbit < 0 or mass < 0 or period < 0:
		return {}
	return {"index": rows.size() + 1, "parent": parent, "depth": int(owner.get("depth", -1)) + 1,
		"name": str(_translations.get(label, label)), "name_en": label, "kind": kind, "type_code": code,
		"model_index": record.decode_u16(12), "temperature_c": record.decode_u16(36) - 273 if body else -273,
		"period_days": period / 86400.0, "a_au": orbit * METRES_PER_UNIT / AU_METRES,
		"gravity_word": int(Gravity.coefficient(record).get("a4_u32", 0)) if body else 0,
		"phase_rad": record.decode_u16(18) * TAU / 65536.0 if body else 0.0,
		"inclination_rad": record.decode_s16(34) * TAU / 65536.0 if body else 0.0,
		"mass_solar": mass / Numbers.real(SOL_PACKED_MASS)}
