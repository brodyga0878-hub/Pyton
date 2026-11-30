extends RefCounted
## Resolve factual references into existing addresses. No discovery, route or save mutation.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Stars := preload("res://scripts/stellar_catalog.gd")

static func resolve(text: String) -> Dictionary:
	if text.length() <= 96 and Stars.normalize_search(text) in ["sol", "sun", "солнце", "солнечнаясистема"]:
		return for_system(Catalog.SOLAR_SYSTEM)
	var result := Stars.resolve_reference(text)
	var ids: Array[int] = []
	for index: int in result.matches:
		ids.append(Catalog.FIRST_ASTRONOMICAL_STAR + index)
	result["system_ids"] = ids
	if ids.size() == 1:
		result.merge(for_system(ids[0]), true)
	return result

static func for_system(id: int) -> Dictionary:
	if not Catalog.is_astronomical_system(id):
		return {"status": "invalid", "system_ids": [], "reason": "Нужна звёздная запись астрономического каталога."}
	if id == Catalog.SOLAR_SYSTEM:
		return {"status": "resolved", "system_ids": [id], "system_id": id, "name": "Солнце",
			"identifier": "Sol", "canonical_reference": "Sol", "distance_pc": 0.0,
			"galactic_xyz_ly": [0.0, 0.0, 0.0], "epoch": "J2000.0", "is_reference": true,
			"footer": "Начало гелиоцентрических координат; Солнце сохраняет прежний адрес игры."}
	var index := id - Catalog.FIRST_ASTRONOMICAL_STAR
	var facts := Stars.metadata_at(index)
	if facts.is_empty():
		return {"status": "invalid", "system_ids": [], "reason": "Нет измеренной записи по этому адресу."}
	var identifier := str(facts.catalog_id)
	if facts.hip_id != null:
		identifier = "HIP %d · %s" % [int(facts.hip_id), identifier]
	return {"status": "resolved", "system_ids": [id], "system_id": id, "name": Stars.name_at(index),
		"identifier": identifier, "canonical_reference": JSON.stringify({"catalog": "HYG-4.1", "id": int(facts.hyg_id)}),
		"distance_pc": float(facts.distance_pc), "right_ascension_hours": float(facts.right_ascension_hours),
		"declination_degrees": float(facts.declination_degrees), "galactic_xyz_ly": facts.galactic_xyz_ly,
		"epoch": str(facts.epoch), "source_url": Stars.SOURCE_URL, "is_reference": true,
		"footer": "HYG 4.1 · J2000.0 · CC BY-SA 4.0. Галактические координаты от Солнца: X к l=0°, Y к l=90°, Z на север; собственное движение не перенесено на текущую дату. Импорт ссылки не открывает систему для полёта."}
