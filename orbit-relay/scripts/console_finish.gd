extends RefCounted
## High-resolution skin for the flight controls. The stamped plate and the
## optical layers are baked by tools/forge_console.cpp. All controls, LEDs,
## roll marks, scanner contacts and gauges still follow the simulation.

const Symbols := preload("res://scripts/console_symbols.gd")
const SURFACE := "res://data/cockpit/titanium.bin"
const SHEET := Vector2i(2560, 656)
const HELM := Rect2(8, 176, 144, 144)
const GRIP := Rect2(162, 180, 48, 48)
const SLIDER := Rect2(226, 186, 32, 36)
const PLATE := Rect2(0, 0, 1280, 168)
const RADAR := Vector2(588, 123)
const CYAN := Color("58ecff")
const BLUE := Color("9bd7ff")
const BRASS := Color("ffc062")
const IVORY := Color("e6f4ff")
const RUBY := Color("ff7558")
const MINT := Color("69ffd8")
const SCREEN := Color("06141c")
const X := [232,300,368,436,504,572,640,708,776,844,912,980,1055,1130,1205,1280]

static var _sheet: Texture2D
var _symbols := Symbols.new()


func _init() -> void:
	if not _sheet:
		var data := FileAccess.get_file_as_bytes(SURFACE).decompress(SHEET.x * SHEET.y * 4, FileAccess.COMPRESSION_ZSTD)
		if data.size() != SHEET.x * SHEET.y * 4:
			push_error("Повреждена текстура панели HD")
			return
		var image := Image.create_from_data(SHEET.x, SHEET.y, false, Image.FORMAT_RGBA8, data)
		image.generate_mipmaps()
		_sheet = ImageTexture.create_from_image(image)


static func _slice(rect: Rect2) -> Rect2:
	return Rect2(rect.position * 2.0, rect.size * 2.0)


static func draw_pad(pad: Control, axis: Vector2, horizontal: bool) -> void:
	if not _sheet:
		return
	var center := pad.size * 0.5
	var unit := minf(pad.size.x / 160.0, pad.size.y / 168.0)
	var crop := SLIDER if horizontal else GRIP
	var knob := center
	if horizontal:
		unit = pad.size.y / 48.0
		knob.x += pad.size.x * 0.352 * axis.x
	else:
		var extent := HELM.size * unit
		pad.draw_texture_rect_region(_sheet, Rect2(center - extent * 0.5, extent), _slice(HELM))
		knob += Vector2(axis.x, -axis.y) * 43.0 * unit
	var size := crop.size * unit
	var frame := Rect2(knob - size * 0.5, size)
	pad.draw_texture_rect_region(_sheet, Rect2(frame.position + Vector2(0, 3), size), _slice(crop), Color(0, 0, 0, 0.75))
	pad.draw_texture_rect_region(_sheet, frame, _slice(crop))


static func _top(i: int) -> float:
	var offset: float = 0.5 * (X[i] + X[i + 1]) - 601.0
	return 10.0 + offset * offset * 0.00029 if i < 11 else 81.0


# Draw and hit rectangles use a reference plate of 1280 × 168. Touch areas
# fill the gaps between neighbouring bevels, including at the curved ends.
static func layout(console: Control, row: Array) -> void:
	for i in 15:
		var action: String = "tab%d" % i if i < 4 else row[i - 4]
		var y: float = 80 if i >= 11 else maxf(0, _top(i) - 9)
		var bottom := 168 if i >= 11 else 116 if i < 2 or i >= 8 else 81
		console.keys[action] = console._cell(Rect2(X[i] * 0.25, y * 0.25, (X[i + 1] - X[i]) * 0.25, (bottom - y) * 0.25))
	console.keys.time = console._cell(Rect2(40, 0, 17, 26))
	console.keys.time_pause = console._cell(Rect2(40, 26, 17, 16))
	console.keys.scope = console._cell(Rect2(100, 20.25, 94, 21.75))
	console.keys.flight_menu = console._cell(Rect2(194, 29, 25.5, 13))
	console.keys.target = console._cell(Rect2(219.5, 29, 25.5, 13))
	for i in 4:
		console.keys[console.METAL[i]] = console._cell(Rect2(261 + 14.75 * i, 0, 14.75, 20))


func paint(p: Control, down: Array) -> void:
	if p._reverse:
		p.draw_set_transform(Vector2(p.size.x, 0), 0.0, Vector2(-1, 1))
	p.draw_texture_rect_region(_sheet, Rect2(Vector2.ZERO, p.size), _slice(PLATE))
	p.draw_set_transform(Vector2.ZERO, 0.0)
	for i in 15:
		var action: String = "tab%d" % i if i < 4 else p._row[i - 4]
		var rect: Rect2 = p.keys[action]
		var height := 82 if i >= 11 else 64
		var y := (_top(i) + height * 0.5) * p.size.y / 168.0
		var center := Vector2(rect.get_center().x, y)
		var angle: float = (X[i] + X[i + 1] - 1202) * 0.00029 * (p._unit.y / p._unit.x) if i < 11 else 0.0
		var tint := BRASS if i < 4 else MINT if i == 14 else IVORY
		_button(p, action, down, Rect2(center, Vector2(rect.size.x, height * p.size.y / 168.0)),
			tint, -angle if p._reverse else angle, i == p.page, i < 4)
	for action: String in p.METAL:
		var rect: Rect2 = p.keys[action]
		var tint := RUBY if action == "brake" else BRASS if action == "boost" else BLUE
		_button(p, action, down, Rect2(rect.get_center() + Vector2.DOWN * 2, rect.size - Vector2(0, 6)), tint)
	for action: String in ["time", "time_pause", "flight_menu", "target"]:
		var rect: Rect2 = p.keys[action]
		var pad := 8 if action == "time" else 3
		_button(p, action, down, Rect2(rect.get_center() + Vector2.DOWN * 0.35 * pad, rect.size - Vector2(2, pad)),
			BRASS if action == "time_pause" else BLUE, 0, action == "time_pause" and p._paused)
	for action: String in p._extra:
		var rect: Rect2 = p.keys[action]
		_button(p, action, down, Rect2(rect.get_center(), rect.size), BRASS)
	_gauges(p)
	_radar(p, down.has("scope"))
	_strip(p)


func _icon(p: Control, action: String, center: Vector2, side: float, color: Color) -> void:
	var extent := Vector2.ONE * roundf(side)
	var texture := _symbols.texture(action)
	var at := (center - extent * 0.5).round()
	p.draw_texture_rect(texture, Rect2(at + Vector2(0, 1.4), extent), false, Color("000710cf"))
	p.draw_texture_rect(texture, Rect2(at, extent), false, color)


func _centered(p: Control, value: String, center: Vector2, width: float, px: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	while px > 11 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var at := center + Vector2(-width * 0.5, font.get_ascent(px) - 0.5 * font.get_height(px))
	p.draw_string(font, at.round(), value, HORIZONTAL_ALIGNMENT_CENTER, width, px, color)


func _button(p: Control, action: String, down: Array, frame: Rect2, tint: Color, angle := 0.0, selected := false, tab := false) -> void:
	# Here frame.position denotes the centre (pivot) rather than the top left.
	var held := down.has(action)
	var lit: bool = selected or p._light(action)
	var off: bool = p.disabled(action)
	var highlight := BRASS if tab or held else CYAN
	var center := frame.position
	var size := frame.size
	var active := lit or held
	p.draw_set_transform(center, angle)
	var area := Rect2(-size * 0.5, size)
	var top := 404 if active else 304
	p.draw_texture_rect_region(_sheet, area, _slice(Rect2(top, 180, 92, 80)))
	if active:
		p.draw_texture_rect_region(_sheet, area, _slice(Rect2(504, 180, 92, 80)), Color(highlight, 1.0 if held else 0.84))
	var color := Color("718492") if off else highlight.lightened(0.24) if active else tint
	var at := Vector2(0, size.y * (-0.014 if held else -0.045))
	var side := clampf(minf(size.x * 0.56, size.y * 0.56), 22, 38)
	if action in ["flight_menu", "target"]:
		var text := "МЕНЮ" if action == "flight_menu" else "ЦЕЛЬ"
		if size.x >= 93:
			_icon(p, action, at - Vector2(size.x * 0.292, 0), 19, color)
			at.x += 11
		_centered(p, text, at, size.x - 20, 15, color)
	elif action == "time":
		_icon(p, action, at - Vector2(0, size.y * 0.13), side, color)
		_centered(p, "×%s" % p._scale, at + Vector2(0, size.y * 0.19), size.x - 10, 16, color)
	elif _symbols.has_symbol(action):
		_icon(p, action, at, side, color)
	else:
		_centered(p, "СТОП" if action == "brake" else p.caption(action), at, size.x - 12, 16, color)
	p.draw_set_transform(Vector2.ZERO, 0.0)


func _gauges(p: Control) -> void:
	var unit := p.size / PLATE.size
	var values := [p._cabin_heat, p._weapon_heat, p._fuel]
	for i in 3:
		var amount: float = clampf(values[i], 0, 1)
		var hot := amount > 0.82 if i < 2 else amount < 0.2
		var tint := RUBY if hot else [BRASS, CYAN, MINT][i] as Color
		var x := 1012 + (i - 1) * 17
		var pos := Vector2(1280 - x if p._reverse else x, 20) * unit
		_icon(p, ["cabin_heat", "weapon_heat", "fuel_gauge"][i], pos, minf(16 * unit.x, 17), tint)
		for j in 9:
			var start := Vector2(pos.x - 5.5 * unit.x, (66 - j * 4.5) * unit.y)
			var extent := Vector2(11 * unit.x, 3.0 * unit.y)
			p.draw_rect(Rect2(start.round(), extent.round()), tint if j < roundi(amount * 9.0) else Color("273e4e"))


func _radar(p: Control, tapped: bool) -> void:
	var unit := p.size / PLATE.size
	var pos := Vector2(1280 - RADAR.x if p._reverse else RADAR.x, RADAR.y) * unit
	var radius := Vector2(169, 32) * unit
	# Rotate in the circular scope plane before projecting onto the ellipse.
	var sweep := Transform2D(float(p._scan_phase), Vector2.ZERO).scaled(radius / 72.0)
	sweep.origin = pos
	p.draw_set_transform_matrix(sweep)
	p.draw_texture_rect_region(_sheet, Rect2(-72, -72, 144, 144), _slice(Rect2(608, 176, 144, 144)))
	p.draw_set_transform(Vector2.ZERO, 0.0)
	# Roll rotates the bearing reference, never the positions of contacts.
	var ref := Vector2.from_angle(p._roll - PI / 2.0) * radius
	for side in [1.0, -1.0]:
		var start: Vector2 = pos + ref * side
		p.draw_line(start, pos + ref * side * 0.64, Color("ffbd69"), 2, true)
		p.draw_circle(start, 2.8, Color("fff5cb"), true, -1, true)
	var tri := PackedVector2Array([pos + Vector2(0, -6), pos + Vector2(6, 4), pos + Vector2(0, 2), pos + Vector2(-6, 4)])
	p.draw_colored_polygon(tri, IVORY if tapped else Color("ffdca2"))
	for contact: Dictionary in p.contacts:
		var rel: Vector3 = contact.relative / p._range
		var base := pos + Vector2(rel.x, rel.z) * radius
		var tip := base - Vector2(0, rel.y * 48.0 * unit.y)
		var marked: bool = contact.id == p._lock
		var color := BRASS if marked else Color("ff8555") if contact.attackable else MINT
		p.draw_line(base, tip, SCREEN, 3.8, true)
		p.draw_line(base, tip, color, 1.65, true)
		p.draw_circle(base, 2.1, color, true, -1, true)
		p.draw_circle(tip, 6.0, SCREEN, true, -1, true)
		p.draw_circle(tip, 4.3, color, true, -1, true)
		if marked:
			p.draw_arc(tip, 9.0, 0, TAU, 28, BRASS, 1.8, true)


func _strip(p: Control) -> void:
	# Make the three existing readouts legible against bright surfaces.
	var w := p.size.x
	p.draw_rect(Rect2(0, -31, w, 31), Color("03111be8"))
	p.draw_line(Vector2(0, -31), Vector2(w, -31), Color("385972"), 1)
	for x in [9.0, w - 9.0]:
		p.draw_rect(Rect2(x - 1.5, -23, 3, 15), CYAN)
	for x in [w * 0.325, w * 0.675]:
		p.draw_line(Vector2(x - 5, -1), Vector2(x + 5, -30), Color("395266"), 1.4, true)
