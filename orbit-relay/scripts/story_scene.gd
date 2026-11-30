extends Control
## Original animated diagrams of the beacon incident, field observation and resolution.

const FRAME := Vector2(300, 247)
const AMBER := Color("f6a67d")
const MINT := Color("9be6c9")
const SAPPHIRE := Color("8ebef1")
const VIOLET := Color("bba6ed")
var _lane := PackedVector2Array([Vector2(27, 177), Vector2(119, 138), Vector2(162, 113), Vector2(264, 77)])
var _safe_lane := PackedVector2Array([Vector2(27, 177), Vector2(96, 186), Vector2(195, 172), Vector2(264, 77)])
var _relay_lane := PackedVector2Array([Vector2(27, 177), Vector2(76, 87), Vector2(174, 57), Vector2(264, 77)])

var stage := ""
var branch := ""
var elapsed := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	visibility_changed.connect(_watch_visibility)
	_watch_visibility()


func present(next_stage: String, next_branch: String) -> void:
	if next_stage == stage and next_branch == branch:
		return
	stage = next_stage
	branch = next_branch
	elapsed = 0.0
	queue_redraw()


func caption_key() -> String:
	match stage:
		"choice": return "STORY_SCENE_DECISION"
		"verify": return "STORY_SCENE_FIELD"
		"finale": return "STORY_SCENE_HANDOVER"
		"complete":
			return "STORY_SCENE_MIRROR_END" if branch == "mirror" else "STORY_SCENE_REGISTRY_END"
		_: return "STORY_SCENE_BEACON"


func _watch_visibility() -> void:
	set_process(is_visible_in_tree())


func _process(delta: float) -> void:
	elapsed += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0a151e"))
	var fit := minf(size.x / FRAME.x, size.y / FRAME.y)
	draw_set_transform((size - FRAME * fit) * 0.5, 0.0, Vector2.ONE * fit)
	draw_rect(Rect2(10, 10, 280, 227), Color("101e29"))
	for x in range(25, 290, 20):
		draw_line(Vector2(x, 11), Vector2(x, 236), Color("172c3a"))
	for y in range(22, 237, 20):
		draw_line(Vector2(11, y), Vector2(289, y), Color("172c3a"))
	match stage:
		"verify": _draw_observation()
		"finale": _draw_handover()
		_: _draw_beacon_lanes()
	draw_rect(Rect2(10, 10, 280, 227), Color("38596c"), false, 2.0)


func _draw_beacon_lanes() -> void:
	var world := Vector2(146, 127)
	draw_circle(world, 56, Color("426270"), false, 1.0, true)
	draw_circle(world, 40, Color("203947"), true, -1, true)
	draw_arc(world, 37, 3.62, 6.17, 25, Color("718a80"), 2.3, true)
	draw_arc(world + Vector2(4, 3), 23, 1.6, 3.7, 22, Color("375b66"), 5.0, true)
	for route: PackedVector2Array in [_lane, _safe_lane, _relay_lane]:
		draw_polyline(route, Color("334852"), 1.0, true)
	_beacon(_lane[0], MINT)
	_beacon(_lane[3], MINT)
	if stage == "complete":
		_draw_path(_relay_lane if branch == "mirror" else _safe_lane, MINT, 0.75)
		return
	if stage == "choice":
		_draw_path(_safe_lane, SAPPHIRE, 0.8)
		_draw_path(_relay_lane, VIOLET, 0.6)
	elif branch == "registry":
		_draw_path(_safe_lane, SAPPHIRE, 0.63)
	elif branch == "mirror":
		_draw_path(_relay_lane, VIOLET, 0.63)
	var at := Vector2(154, 119)
	draw_circle(at, 5.5, AMBER, true, -1.0, true)
	draw_circle(at, 9.0 + fposmod(elapsed * 13.0, 16.0), AMBER, false, 1.2, true)


func _draw_observation() -> void:
	var body := Vector2(201, 126)
	var tint := VIOLET if branch == "mirror" else SAPPHIRE
	if branch == "mirror":
		draw_colored_polygon(PackedVector2Array([body + Vector2(-43, 3), body + Vector2(-28, -36),
			body + Vector2(16, -41), body + Vector2(45, -16), body + Vector2(32, 27),
			body + Vector2(-18, 36)]), Color("454159"))
	else:
		draw_circle(body, 43, Color("25495c"), true, -1.0, true)
		draw_arc(body, 40, 2.8, 5.7, 25, tint.darkened(0.3), 2.2, true)
	var probe := Vector2(64, 164)
	_beacon(probe, tint)
	draw_line(probe, body, tint.darkened(0.4), 1.2, true)
	var progress := fposmod(elapsed * 0.75, 1.0)
	draw_circle(probe.lerp(body, progress), 3.5, tint, true, -1.0, true)
	draw_arc(body, 55, -PI + progress * PI, -PI + progress * PI + 0.75, 24, tint, 2.0, true)


func _draw_handover() -> void:
	var hub := Vector2(210, 104)
	var tint := VIOLET if branch == "mirror" else SAPPHIRE
	draw_circle(hub, 49, tint.darkened(0.5), false, 4.0, true)
	var arm := Vector2.from_angle(elapsed * 0.32) * 45.0
	draw_line(hub - arm, hub + arm, tint, 3.0, true)
	_beacon(hub, tint)
	_beacon(Vector2(43, 182), MINT)
	_draw_path(PackedVector2Array([Vector2(43, 182), Vector2(97, 182), Vector2(125, 140), hub]), MINT, 0.5)


func _draw_path(path: PackedVector2Array, tint: Color, rate: float) -> void:
	draw_polyline(path, tint, 1.8, true)
	var segment := fposmod(elapsed * rate, 1.0) * (path.size() - 1)
	var index := mini(floori(segment), path.size() - 2)
	var at := path[index].lerp(path[index + 1], segment - index)
	draw_circle(at, 4.0, tint, true, -1.0, true)


func _beacon(at: Vector2, tint: Color) -> void:
	draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), Color("142532"))
	draw_rect(Rect2(at - Vector2(6, 6), Vector2(12, 12)), tint, false, 1.4)
	draw_circle(at, 2.0, tint, true, -1.0, true)
