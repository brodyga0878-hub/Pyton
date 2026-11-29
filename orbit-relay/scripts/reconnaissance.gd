extends RefCounted
## A contract credits the recorded exposure after returning to its issuing dock.

const Catalog := preload("res://scripts/sector_catalog.gd")

const CAMERA_PRICE := 85
const WINDOW := 720.0
const MIN_SCORE := 55
const MIN_DISTANCE := 30.0
const MAX_DISTANCE := 340.0
const MAX_SPEED := 40.0
const MAX_ANGLE := 18.0
const VELAR_PORT := 10
const LUNAR_PORT := 1
const LUNAR_SYSTEM := 921125
const LUNAR_TARGET := Catalog.FIRST_STREAMED_GAS_MOON_SITE + 2396
const LUNAR_WINDOW := 1200.0
const ORDERS := {
	0: {"target": VELAR_PORT, "reward": 230},
	VELAR_PORT: {"target": 1, "reward": 265},
	LUNAR_PORT: {"target": LUNAR_TARGET, "reward": 620, "window": LUNAR_WINDOW},
}

var fitted := false
var _issuer := -1
var _started := 0.0
var _photo := {}
var _surface_at := -1.0
var _completed: Array[int] = []


func deadline() -> float:
	return _started + _order_window(_issuer) if _issuer >= 0 else INF


func status(sim: RefCounted) -> Dictionary:
	var at: int = sim.docked
	var active := _issuer >= 0
	var issuer := _issuer if active else at
	var offer: Dictionary = ORDERS.get(issuer, {})
	var target := int(offer.get("target", -1))
	var lunar := issuer == LUNAR_PORT
	var target_system := Catalog.system_of_site(target)
	var target_known: bool = target >= 0 and sim.system_known(target_system)
	var window := _order_window(issuer)
	var exposure := _measure(sim, target) if active else {"ok": false, "reason": "Сначала возьмите заказ."}
	var at_port: bool = sim.station_services_available()
	var score := int(_photo.get("score", 0))
	var surface_done := lunar and _surface_at >= 0.0
	var survey_reason := _survey_reason(sim, target) if lunar else "Для этого заказа обследование поверхности не требуется."
	var can_survey := lunar and survey_reason.is_empty()
	var can_report: bool = at_port and active and at == _issuer and score >= MIN_SCORE
	can_report = can_report and (not lunar or surface_done) and sim.orbit_time < deadline()
	var accept_hint := ""
	if lunar and not target_known:
		accept_hint = "Откройте «Галактика → Радиоскан» рядом с Гелионом, чтобы найти систему «%s»." % Catalog.system(LUNAR_SYSTEM).name
	return {
		"fitted": fitted, "cost": CAMERA_PRICE, "active": active, "issuer": _issuer,
		"issuer_name": str(Catalog.site(_issuer).get("name", "")), "target": target,
		"target_name": str(Catalog.site(target).get("name", "")), "available": not offer.is_empty(),
		"completed": at in _completed, "score": score, "minimum_score": MIN_SCORE,
		"lunar": lunar, "target_known": target_known,
		"target_system_name": str(Catalog.system(target_system).get("name", "")), "window": window,
		"can_survey": can_survey, "surface_done": surface_done, "accept_hint": accept_hint,
		"survey_hint": "Можно записать обследование с поверхности." if can_survey else survey_reason,
		"remaining": maxf(0.0, deadline() - sim.orbit_time) if active else 0.0,
		"reward": int(offer.get("reward", 0)) + maxi(0, score - MIN_SCORE) * 2,
		"can_buy": at_port and not fitted and sim.credits >= CAMERA_PRICE,
		"can_accept": at_port and fitted and not active and ORDERS.has(at) and at not in _completed and (not lunar or target_known),
		"can_photo": exposure.ok, "photo_hint": exposure.reason,
		"can_plot": active, "can_report": can_report,
		"can_cancel": at_port and active and at == _issuer,
	}


func action(sim: RefCounted, command: String) -> Dictionary:
	var state := status(sim)
	match command:
		"buy":
			if state.can_buy:
				fitted = true
				return _result("recon_camera_installed", "Камера установлена. Списано %d кр." % CAMERA_PRICE, -CAMERA_PRICE)
		"accept":
			if state.can_accept:
				_issuer = sim.docked
				_started = sim.orbit_time
				_photo.clear()
				_surface_at = -1.0
				return _result("recon_accepted", "Заказ принят. Сделайте орбитальный снимок луны, сядьте и запишите обследование, затем вернитесь в порт выдачи." if state.lunar else "Заказ принят. Сделайте снимок цели и вернитесь в порт выдачи.")
			if not str(state.accept_hint).is_empty():
				return _result("recon_denied", str(state.accept_hint))
		"photo":
			var exposure := _measure(sim, int(state.target))
			if not exposure.ok:
				return _result("recon_denied", exposure.reason)
			var score := _score(exposure.distance, exposure.angle, exposure.speed)
			if score > int(state.score):
				_photo = {"at": sim.orbit_time, "distance": exposure.distance, "angle": exposure.angle,
					"speed": exposure.speed, "score": score}
			return _result("recon_captured", "Снимок сделан. Качество %d из 100. Лучший результат %d." % [score, maxi(score, int(state.score))])
		"survey":
			if not state.can_survey:
				return _result("recon_denied", str(state.survey_hint))
			var known: bool = sim.body_dossier(int(state.target)).get("known", false)
			if not known and not sim.survey_action(int(state.target)):
				return _result("recon_denied", "Не удалось записать обследование луны. Проверьте посадку и повторите попытку.")
			_surface_at = float(sim.orbit_time)
			return _result("recon_surface_recorded", "Снимок и обследование луны готовы. Вернитесь в «Тихий порт».")
		"report":
			if state.can_report and sim.credits <= 1000000000 - int(state.reward):
				_completed.append(_issuer)
				_completed.sort()
				_clear_order()
				return _result("recon_paid", "Материалы проверены. Получено %d кр." % int(state.reward), int(state.reward))
		"cancel":
			if state.can_cancel:
				_clear_order()
				return _result("recon_cancelled", "Заказ отменён. Снимок больше не числится в заказе.")
	return _result("recon_denied", "Команда недоступна в текущем состоянии рейса.")


func advance(epoch: float) -> Dictionary:
	if _issuer < 0 or epoch < deadline():
		return {}
	_clear_order()
	return _result("recon_expired", "Срок задания на съёмку истёк. Заказ можно взять заново.")


func course() -> int:
	if not ORDERS.has(_issuer):
		return -1
	var ready := int(_photo.get("score", 0)) >= MIN_SCORE and (_issuer != LUNAR_PORT or _surface_at >= 0.0)
	return _issuer if ready else int(ORDERS[_issuer].target)


func lunar_complete() -> bool:
	return LUNAR_PORT in _completed


func snapshot() -> Dictionary:
	var saved := {"fitted": fitted, "issuer": _issuer, "started": _started,
		"photo": _photo.duplicate(), "completed": _completed.duplicate()}
	if _surface_at >= 0.0:
		saved["surface_at"] = _surface_at
	return saved


func restore(raw: Variant, epoch: float, legacy := false) -> bool:
	if not is_finite(epoch) or epoch < 0.0:
		return false
	if not raw is Dictionary or not raw.get("fitted") is bool:
		return false
	if legacy and raw.size() != 5:
		return false
	if raw.size() != 5 and (raw.size() != 6 or not raw.has("surface_at")):
		return false
	if not _number(raw.get("issuer"), -1, Catalog.DESTINATION_COUNT - 1) or floorf(raw.issuer) != raw.issuer:
		return false
	if not _number(raw.get("started"), 0.0, epoch) or not raw.get("photo") is Dictionary or not raw.get("completed") is Array:
		return false
	var issuer := int(raw.issuer)
	var started := float(raw.started)
	var surface_at := -1.0
	if raw.has("surface_at"):
		if legacy or not _number(raw.surface_at, 0.0, epoch):
			return false
		surface_at = float(raw.surface_at)
	if legacy and issuer == LUNAR_PORT:
		return false
	if issuer == -1:
		if started != 0.0 or not raw.photo.is_empty() or surface_at >= 0.0:
			return false
	elif not ORDERS.has(issuer) or not raw.fitted or epoch >= started + _order_window(issuer) or not _valid_photo(raw.photo, started, epoch):
		return false
	if surface_at >= 0.0 and (issuer != LUNAR_PORT or raw.photo.is_empty() or int(raw.photo.get("score", 0)) < MIN_SCORE or surface_at < float(raw.photo.get("at", INF))):
		return false
	var completed: Array[int] = []
	for entry: Variant in raw.completed:
		if not _number(entry, 0, Catalog.DESTINATION_COUNT - 1) or floorf(entry) != entry:
			return false
		if not ORDERS.has(int(entry)) or int(entry) == issuer or (not completed.is_empty() and int(entry) <= completed[-1]):
			return false
		if legacy and int(entry) == LUNAR_PORT:
			return false
		completed.append(int(entry))
	if not completed.is_empty() and not raw.fitted:
		return false
	fitted = raw.fitted
	_issuer = issuer
	_started = started
	_photo = raw.photo.duplicate()
	_surface_at = surface_at
	_completed = completed
	return true


func _measure(sim: RefCounted, target: int) -> Dictionary:
	if not fitted or _issuer < 0 or target < 0:
		return {"ok": false, "reason": "Нет камеры или активного задания."}
	if sim.orbit_time >= deadline():
		return {"ok": false, "reason": "Срок съёмки истёк."}
	if _issuer == LUNAR_PORT and _surface_at >= 0.0:
		return {"ok": false, "reason": "Материалы готовы. Вернитесь в «Тихий порт» для отчёта."}
	if sim.docked >= 0 or sim.landed or sim.jump_seconds_left > 0.0:
		return {"ok": false, "reason": "Съёмка доступна после выхода из дока, взлёта или завершения прыжка."}
	if Catalog.system_of_site(target) != sim.system_id:
		return {"ok": false, "reason": "Сначала войдите в систему цели."}
	var offset: Vector3 = sim.target_position(target) - sim.position
	var radius := float(Catalog.site(target).radius)
	var range_to_surface := offset.length() - radius
	if range_to_surface < MIN_DISTANCE or range_to_surface > MAX_DISTANCE:
		return {"ok": false, "reason": "Для снимка держитесь в 30–340 м от поверхности цели."}
	var sight: Vector3 = sim.attitude() * Vector3.FORWARD
	var angle := rad_to_deg(sight.angle_to(offset))
	if angle > MAX_ANGLE:
		return {"ok": false, "reason": "Наведите нос на цель. Допустимое отклонение до 18°."}
	var speed: float = sim.speed_relative_to(target)
	if speed > MAX_SPEED:
		return {"ok": false, "reason": "Снизьте скорость относительно цели до 40 м/с."}
	var image_edge: Vector3 = sim.target_position(target) - offset.normalized() * (radius + 8.0)
	if not sim.combat_line_clear(sim.position, image_edge):
		return {"ok": false, "reason": "Цель закрыта препятствием."}
	return {"ok": true, "reason": "Съёмка доступна. Точный ракурс и малая скорость повышают качество.",
		"distance": range_to_surface, "angle": angle, "speed": speed}


func _clear_order() -> void:
	_issuer = -1
	_started = 0.0
	_photo.clear()
	_surface_at = -1.0


func surface_evidence() -> Dictionary:
	return {"target": LUNAR_TARGET, "epoch": _surface_at} if _issuer == LUNAR_PORT and _surface_at >= 0.0 else {}


func _survey_reason(sim: RefCounted, target: int) -> String:
	if _issuer != LUNAR_PORT or not fitted:
		return "Сначала возьмите лунный заказ с установленной камерой."
	if sim.orbit_time >= deadline():
		return "Срок задания истёк."
	if _surface_at >= 0.0:
		return "Обследование записано. Вернитесь в «Тихий порт»."
	if int(_photo.get("score", 0)) < MIN_SCORE:
		return "Сначала сделайте орбитальный снимок луны качеством не ниже %d." % MIN_SCORE
	if sim.system_id != LUNAR_SYSTEM or sim.docked >= 0 or not sim.landed or sim.landed_site != target or sim.jump_seconds_left > 0.0:
		return "Сядьте на нужную луну, затем запишите обследование."
	if sim.orbit_time < float(_photo.get("at", INF)):
		return "Обследование должно следовать за орбитальным снимком."
	return ""


static func _order_window(issuer: int) -> float:
	return float(ORDERS.get(issuer, {}).get("window", WINDOW))


static func _valid_photo(photo: Dictionary, start: float, epoch: float) -> bool:
	if photo.is_empty():
		return true
	if photo.size() != 5 or not _number(photo.get("at"), start, epoch):
		return false
	if not _number(photo.get("distance"), MIN_DISTANCE, MAX_DISTANCE) or not _number(photo.get("angle"), 0.0, MAX_ANGLE):
		return false
	if not _number(photo.get("speed"), 0.0, MAX_SPEED) or not _number(photo.get("score"), 1, 100):
		return false
	return photo.score == _score(float(photo.distance), float(photo.angle), float(photo.speed))


static func _score(distance: float, angle: float, speed: float) -> int:
	var distance_penalty := inverse_lerp(MIN_DISTANCE, MAX_DISTANCE, distance) * 30.0
	return roundi(100.0 - distance_penalty - angle * 35.0 / MAX_ANGLE - speed * 25.0 / MAX_SPEED)


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high


static func _result(event: String, message: String, credits := 0) -> Dictionary:
	return {"ok": event != "recon_denied", "event": event, "message": message, "credits": credits}
