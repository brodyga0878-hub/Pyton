extends RefCounted
## Resolve factual references into existing addresses. No discovery, route or save mutation.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Stars := preload("res://scripts/stellar_catalog.gd")
const GROUP_PREFIX := "группа "

static func resolve(text: String) -> Dictionary:
	var query := text.strip_edges()
	if query.to_lower().begins_with(GROUP_PREFIX):
		return _resolve_group(query.substr(GROUP_PREFIX.length())) if text.length() <= 256 else _invalid_group()
	return _resolve_star(text)


static func _resolve_star(text: String) -> Dictionary:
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


static func _resolve_group(query: String) -> Dictionary:
	var anchor := _resolve_star(query)
	if anchor.system_ids.is_empty():
		return _invalid_group()
	var group := group_for_system(int(anchor.system_ids[0]))
	for id: int in anchor.system_ids:
		if not id in group.get("system_ids", []):
			return _invalid_group()
	return group


static func _invalid_group() -> Dictionary:
	return {"status": "invalid", "system_ids": [], "is_reference": true,
		"reason": "Укажите звезду из одной каталожной группы HYG."}


static func group_for_system(id: int) -> Dictionary:
	var reference := for_system(id)
	var member_ids: Array[int] = []
	for hyg_id: int in reference.get("hyg_group", []):
		var index := Stars.index_for_hyg(hyg_id)
		if index >= 0:
			member_ids.append(Catalog.FIRST_ASTRONOMICAL_STAR + index)
	if member_ids.size() < 2:
		return {}
	var label := str(reference.hyg_group_label)
	return {"status": "group", "is_reference": true, "system_ids": member_ids,
		"group_anchor": id, "group_label": label, "group_query": "Группа HYG-4.1:%d" % int(reference.hyg_id),
		"reason": "Группа HYG %s · записей %d. Выберите компоненту." % [label, member_ids.size()]}


static func for_system(id: int) -> Dictionary:
	if not Catalog.is_astronomical_system(id):
		return {"status": "invalid", "system_ids": [], "reason": "Нужна звёздная запись астрономического каталога."}
	if id == Catalog.SOLAR_SYSTEM:
		return {"status": "resolved", "system_ids": [id], "system_id": id, "name": "Солнце",
			"identifier": "Sol", "canonical_reference": "Sol", "distance_pc": 0.0,
			"galactic_xyz_ly": [0.0, 0.0, 0.0], "epoch": "J2000.0", "is_reference": true,
			"composition": "NASA/JPL · звезда и 8 планет",
			"source_url": str(Catalog.system(id).astronomy.sources[0]),
			"footer": "Начало гелиоцентрических координат; Солнце сохраняет прежний адрес игры."}
	var index := id - Catalog.FIRST_ASTRONOMICAL_STAR
	var facts := Stars.metadata_at(index)
	if facts.is_empty():
		return {"status": "invalid", "system_ids": [], "reason": "Нет измеренной записи по этому адресу."}
	var identifier := str(facts.catalog_id)
	if facts.hip_id != null:
		identifier = "HIP %d · %s" % [int(facts.hip_id), identifier]
	var group: Array = facts.same_hyg_group_record_ids
	return {"status": "resolved", "system_ids": [id], "system_id": id, "name": Stars.name_at(index),
		"identifier": identifier, "canonical_reference": JSON.stringify({"catalog": "HYG-4.1", "id": int(facts.hyg_id)}),
		"distance_pc": float(facts.distance_pc), "right_ascension_hours": float(facts.right_ascension_hours),
		"declination_degrees": float(facts.declination_degrees), "galactic_xyz_ly": facts.galactic_xyz_ly,
		"epoch": str(facts.epoch), "source_url": Stars.SOURCE_URL, "is_reference": true,
		"hyg_id": int(facts.hyg_id), "hyg_group": group, "hyg_group_label": str(facts.source_base).strip_edges(),
		"composition": "HYG · записей в группе %d" % group.size() if group.size() > 1 else "HYG · одна звёздная запись",
		"footer": "HYG 4.1 · J2000.0 · CC BY-SA 4.0. Галактические координаты от Солнца: X к l=0°, Y к l=90°, Z на север; собственное движение не перенесено на текущую дату. Импорт ссылки не открывает систему для полёта."}


static func compare(origin_id: int, target_id: int) -> Dictionary:
	if origin_id == target_id:
		return {}
	var origin := for_system(origin_id)
	var target := for_system(target_id)
	if origin.status != "resolved" or target.status != "resolved":
		return {}
	var origin_xyz: Array = origin.galactic_xyz_ly
	var target_xyz: Array = target.galactic_xyz_ly
	var dx := float(target_xyz[0]) - float(origin_xyz[0])
	var dy := float(target_xyz[1]) - float(origin_xyz[1])
	var dz := float(target_xyz[2]) - float(origin_xyz[2])
	return {"origin": origin, "target": target, "delta_ly": [dx, dy, dz],
		"distance_ly": sqrt(dx * dx + dy * dy + dz * dz), "epoch": origin.epoch,
		"same_hyg_group": origin.get("hyg_group", []).has(target.get("hyg_id", -1))}
