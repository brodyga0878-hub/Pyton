extends Control
## Animated receiver for the FFE text channel. No video files are needed.
const ICE := Color("78d8ea")
const AMBER := Color("ffc772")
const GREEN := Color("96f8c5")
const ROSE := Color("ff838e")
var _scene := ""
var _clock := 0.0
var _tick := -1


func _ready() -> void:
	custom_minimum_size = Vector2(158, 100)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(_refresh)
	_refresh()


func tune(stage: String) -> void:
	if _scene != stage:
		_scene = stage
		_clock = 0.0
		_tick = -1
		queue_redraw()


func _refresh() -> void:
	set_process(is_visible_in_tree())


func _process(delta: float) -> void:
	_clock += delta
	var tick := floori(_clock * 24)
	if _tick != tick:
		_tick = tick
		queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	var ink := ICE
	var title := "AAAI"
	if _scene in ["clones", "offer_aid", "done_refused", "return", "reward", "service", "done_service", "done_trade", "stolen", "pursuit", "debris", "safe", "construction", "homecoming", "done_failed", "confession"]:
		ink = GREEN
		title = "MIACKCE"
	elif _scene in ["rendezvous", "roses", "agent_call", "destination", "warning", "done_arrested", "evacuation"]:
		ink = GREEN if _scene == "evacuation" else ROSE
		title = "WERNER"
	elif _scene in ["proposal", "container", "terms", "done_strike"]:
		ink = AMBER
		title = "INRA"
	elif _scene in ["delivery", "armed", "strike_flight", "quarantine"]:
		ink = ROSE
		title = "MIACKCE"
	elif _scene in ["photograph", "wreck", "recorder", "polaris", "inra", "done_inra"]:
		ink = AMBER
		title = "PLEIONE" if _scene in ["photograph", "wreck", "recorder"] else "POLARIS"
	elif _scene in ["breach", "missile", "excavate", "defence", "ultimatum"]:
		title = "HOTICE 1"
	draw_rect(Rect2(Vector2.ZERO, size), Color("06141c"))
	for n in range(32):
		var star := Vector2(fposmod(n * 67.7 - _clock * (1 + n % 3), size.x), fposmod(n * 31.7, size.y))
		draw_circle(star, 0.7, Color(ink, 0.25 + 0.12 * sin(n + _clock)))
	var dial := center + Vector2.UP * 4
	draw_arc(dial, 33, 0.0, TAU, 56, Color(ink, 0.18), 1.0, true)
	draw_arc(dial, 37, _clock, _clock + 1.6, 24, ink, 1.2, true)
	draw_line(dial + Vector2(-60, 0), dial + Vector2(60, 0), Color(ink, 0.18))
	if title == "MIACKCE":
		for index in range(8):
			var angle := index * PI / 4.0 + _clock * 0.4
			var wing := PackedVector2Array([dial + Vector2.from_angle(angle) * 11,
				dial + Vector2.from_angle(angle + 0.18) * 29,
				dial + Vector2.from_angle(angle + 0.77) * 21, dial + Vector2.from_angle(angle + 0.63) * 11])
			draw_colored_polygon(wing, Color(ink, 0.45 + 0.24 * sin(_clock * 2.0 + index)))
		draw_circle(dial, 9.0, ink, false, 1.2, true)
		draw_circle(dial, 4.0 + sin(_clock * 3.2), ink)
	elif title == "WERNER":
		for n in range(10):
			var angle := n * PI / 5.0 + _clock * 0.3
			var petal := dial + Vector2.from_angle(angle) * (15.0 if n % 2 == 0 else 8.0)
			var radius := 13.0 if n % 2 == 0 else 8.0
			draw_circle(petal, radius, Color(ink, 0.14))
			draw_arc(petal, radius, angle - 1.5, angle + 2.2, 20, ink, 1.1, true)
		draw_circle(dial, 3.0, ink)
	elif title == "HOTICE 1":
		var level := dial.y + 8
		for i in range(-4, 5):
			var x := dial.x + i * 7
			draw_line(Vector2(x, level + sin(i) * 2.5), Vector2(x, level + 19 - abs(i) * 3.0), Color(ink, 0.3), 5.0)
		var altitude := 16.0 if _scene == "breach" else 15.0 * absf(cos(_clock * 1.6))
		var drill := dial - Vector2(0, altitude)
		draw_rect(Rect2(drill - Vector2(12, 6), Vector2(24, 12)), ink)
		draw_line(drill, Vector2(drill.x, level + 10), AMBER, 2.3)
		draw_circle(Vector2(drill.x, level + 10), 3 + sin(_clock * 5), AMBER)
	elif title == "AAAI":
		draw_circle(dial, 19, Color(ink, 0.18))
		draw_circle(dial, 19, ink, false, 1.25, true)
		for y in [-12, 0, 12]:
			var span := sqrt(361.0 - y * y)
			draw_line(dial + Vector2(-span, y), dial + Vector2(span, y), Color(ink, 0.56))
		var satellite := Vector2(cos(_clock) * 28, sin(_clock) * 9)
		draw_circle(dial + satellite, 3.0, AMBER)
		draw_circle(dial - satellite, 2.0, AMBER)
	else:
		var arm := Vector2.from_angle(0.7 * _clock)
		for side: int in [-1, 1]:
			var p := dial + arm * (side * 19)
			draw_line(dial, p, Color(ink, 0.7), 2)
			draw_line(p - 9 * arm.orthogonal(), p + 9 * arm.orthogonal(), ink, 9)
		draw_circle(dial, 7.0, ink)
		var pulse := fmod(_clock, 1.2) / 1.2
		draw_circle(dial, 9.0 + 21.0 * pulse, Color(ink, 1.0 - pulse), false, 1, true)
	for y in range(2, int(size.y), 4):
		draw_line(Vector2(0, y), Vector2(size.x, y), Color("01121742"))
	draw_string(ThemeDB.fallback_font, Vector2(7, size.y - 5), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, ink)
	for n in range(8):
		var x := size.x - 6 - n * 4
		draw_line(Vector2(x, size.y - 6), Vector2(x, size.y - 12 - sin(_clock * 4 + n * 0.7) * 3), ink, 2)
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(ink, 0.45), false, 1)
