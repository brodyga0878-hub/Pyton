extends RefCounted
## Historical catalogue entries are descriptive only. Navigation, trading and
## personal observations continue to use campaign IDs, never DOS row indices.

const Policy := preload("res://scripts/ffe_systems/dos_policy.gd")
const Profile := preload("res://scripts/dos_system_profile.gd")
const KIND := {
	"barycenter": "центр масс",
	"star": "звезда",
	"planet": "планета",
	"moon": "спутник",
	"orbital_port": "орбитальный порт",
	"surface_port": "наземный порт",
}


static func read(reference: Dictionary) -> Dictionary:
	if reference.is_empty():
		return {}
	var profile := Profile.read(reference.id)
	if profile.is_empty() or profile.rows.is_empty() or profile.id != reference.id:
		return {}
	var title := "Архив DOS · %s" % str(reference.name).strip_edges()
	var counts := "Звёзд %d · спутников %d\nПланет и малых тел %d" % [profile.stars, profile.moons, profile.planets]
	var ports := "Портов на орбите %d · на поверхности %d" % [profile.orbital_ports, profile.surface_ports]
	var summary := PackedStringArray([title, counts, ports])
	if profile.barycenters > 0:
		summary.append("Центров масс в записи · %d" % profile.barycenters)
	if profile.name == "Sol":
		summary.append("Плутон и Церера включены в общий счёт планет и малых тел.")
	if profile.corrected:
		summary.append("Для безопасного расчёта скорректированы параметры генератора.")
	var address := "Сектор DOS %d / %d · запись %d" % [reference.x, reference.y, reference.slot + 1]
	return {"id": reference.id, "information": Policy.information(reference.id), "summary": "\n".join(summary), "address": address, "rows": profile.rows}


static func archive(briefing: Dictionary) -> String:
	if not briefing.has("dos"):
		return ""
	var data: Dictionary = briefing.dos
	var counts: Dictionary = briefing.bodies
	var current := "В рейсе · звёзд %d · планет %d · спутников %d" % [
		briefing.star_count, int(counts.planet) + int(counts.gas), counts.moon]
	if int(counts.dwarf) > 0:
		current += "\nКарликовых планет в рейсе · %d" % counts.dwarf
	current += "\nДействующих портов в рейсе · %d" % briefing.support.size()
	var lines := PackedStringArray([data.summary, data.address])
	var info: Dictionary = data.get("information", {})
	for key in ["short", "long", "demography", "location", "trade"]:
		var value := str(info.get(key, ""))
		if not value.is_empty():
			lines.append("")
			lines.append(value)
	lines.append_array(PackedStringArray(["", current,
		"Для полёта и стыковки выбирайте доступные цели на карте системы.", "",
		"Объекты DOS · %d" % data.rows.size(),
		"В скобках указан номер родительского объекта. Параметры рассчитаны по модели DOS.",
	]))
	# Group each branch while retaining the original numbers. Several
	# unrelated bodies or settlements may share a name.
	var children := {}
	for row: Dictionary in data.rows:
		if not children.has(row.parent):
			children[row.parent] = []
		children[row.parent].append(row)
	var stack: Array = children.get(0, []).duplicate()
	stack.reverse()
	while not stack.is_empty():
		var row: Dictionary = stack.pop_back()
		var margin := "  ".repeat(clampi(int(row.depth), 0, 4))
		if row.kind in ["star", "planet", "barycenter"]:
			lines.append("")
		var label := str(row.name).strip_edges()
		var english := str(row.name_en).strip_edges()
		if not english.is_empty() and english != label:
			label = english if label.is_empty() else "%s / %s" % [label, english]
		var parent := " (№%d)" % row.parent if row.parent > 0 else ""
		var kind: String = KIND[row.kind]
		if row.kind == "planet" and row.type_code >= 13 and row.type_code <= 16:
			kind = "газовый гигант"
		lines.append("%s№%d  %s · %s%s" % [margin, row.index, label, kind, parent])
		if row.kind in ["planet", "moon", "star", "orbital_port"]:
			lines.append(margin + Profile.TYPES[row.type_code])
		var parameters := _parameters(row)
		if not parameters.is_empty():
			lines.append(margin + parameters)
		var descendants: Array = children.get(row.index, [])
		for i in range(descendants.size() - 1, -1, -1):
			stack.append(descendants[i])
	return "\n".join(lines)


static func _parameters(row: Dictionary) -> String:
	if row.kind not in ["star", "planet", "moon"]:
		return ""
	var parts := PackedStringArray()
	if row.kind == "star" and row.mass_solar > 0.0:
		parts.append("Масса в долях массы Солнца · " + _number(row.mass_solar))
	if row.kind != "star" and row.temperature_c > -273:
		parts.append("%d °C" % row.temperature_c)
	if row.a_au > 0.0:
		if row.a_au < 0.01:
			parts.append("Орбита %s км" % _number(row.a_au * Profile.AU_METRES / 1000.0))
		else:
			parts.append("Орбита %s а. е." % _number(row.a_au))
	if row.period_days > 0.0:
		if row.period_days < 1.0:
			parts.append("Период %s ч" % _number(row.period_days * 24.0))
		else:
			parts.append("Период %s сут." % _number(row.period_days))
	return " · ".join(parts)


static func _number(value: float) -> String:
	if value < 0.0005:
		return "< 0,0005"
	return String.num(value, 3 if value < 1.0 else 2).trim_suffix(".0").replace(".", ",")
