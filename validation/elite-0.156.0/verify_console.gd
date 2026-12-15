extends SceneTree
## Pass an absolute FIRSTENC.EXE path after --. This test reads only the supplied
## bytes. It compares the asset reader, then four selected sets of DOS buttons
## drawn on the GPU at 4x. The phone HUD also has independent controls and text.

const Art := preload("res://scripts/console_art.gd")
const SOURCE := "d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"
const SCALE := 4
const SIZE := Vector2i(320, 42)
const BANKS := [15, 26, 0, 44]
const TABS := [14, 12, 13, 11]

var _art := Art.new()
var _source := PackedByteArray()
var _pixels := 0
var _padding := 0
var _images: Dictionary[int, Image] = {}


func _initialize() -> void:
	_run.call_deferred()


func _button(id: int) -> int:
	return 0xbe570 + id * 62


func _frame(id: int, down: bool) -> int:
	var start := _button(id) + 8
	var frame := _source.decode_u32(start + 4 * int(down))
	return frame if frame else _source.decode_u32(start)


func _pos(id: int) -> Vector2i:
	return Vector2i(_source.decode_u32(_button(id)), _source.decode_u32(_button(id) + 4) - 158)


func _decode(id: int, region: Image) -> bool:
	var start := _source.decode_u32(0x19a29c + id * 4) - 0x416400
	var height := _source[start + 1]
	var width := _source.decode_u16(start + 2)
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	var extent := Vector2i.ZERO
	for y in height:
		for x in width:
			var code := _source[start + 8 + y * width + x]
			var key := _source[start] == 1 and code == 0
			var p := 0xeb590 + code * 3
			var expected := Color8(_source[p] * 4, _source[p + 1] * 4, _source[p + 2] * 4, 0 if key else 255)
			image.set_pixel(x, y, expected)
			if not key:
				extent = extent.max(Vector2i(x + 1, y + 1))
			if x >= region.get_width() or y >= region.get_height():
				if not key:
					return false
				_padding += 1
			else:
				if region.get_pixel(x, y) != expected:
					return false
				_pixels += 1
	_images[id] = image
	return region.get_size() == extent


func _selected(page: int, id: int) -> bool:
	return ((id >= 11 and id <= 14) or (id >= BANKS[page] and id < BANKS[page] + 11)
			or (id >= 38 and id <= 43) or id in [55, 56, 57, 70, 72, 73, 80])


func _active(page: int, id: int) -> bool:
	return id in [39, TABS[page], 56, 70] or (page == 0 and id == 24)


func _paint(control: Control) -> void:
	for page in 4:
		control.draw_set_transform(Vector2(0, page * SIZE.y * SCALE), 0.0, Vector2(SCALE, SCALE))
		var rect := Rect2(Vector2.ZERO, SIZE)
		control.draw_texture_rect_region(_art.texture(43), rect, rect)
		control.draw_texture(_art.texture(254), Vector2(101, 17))
		for id in 82:
			if _selected(page, id):
				control.draw_texture(_art.texture(_art.sprite(id, _active(page, id))), _art.position(id))


func _expected(page: int) -> Image:
	var strip := _images[43].get_region(Rect2i(Vector2i.ZERO, SIZE))
	var disk := _images[254]
	strip.blend_rect(disk, Rect2i(Vector2i.ZERO, disk.get_size()), Vector2i(101, 17))
	for id in 82:
		if _selected(page, id):
			var source := _images[_frame(id, _active(page, id))]
			strip.blend_rect(source, Rect2i(Vector2i.ZERO, source.get_size()), _pos(id))
	strip.resize(SIZE.x * SCALE, SIZE.y * SCALE, Image.INTERPOLATE_NEAREST)
	return strip


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [1, 2] or FileAccess.get_sha256(args[0]) != SOURCE:
		printerr("Supply -- /absolute/path/to/FIRSTENC.EXE for the supported DOS release.")
		quit(2)
		return
	_source = FileAccess.get_file_as_bytes(args[0])
	if _art.size() != 171 or _art.texture(43) == null:
		printerr("Missing console pack")
		quit(1)
		return
	var atlas: Image = _art.texture(43).atlas.get_image()
	for id in 347:
		var texture := _art.texture(id) as AtlasTexture
		if texture and not _decode(id, atlas.get_region(texture.region)):
			printerr("Mismatch in sprite ", id)
			quit(1)
			return
	for id in 82:
		for down in [false, true]:
			if _art.position(id) != Vector2(_pos(id)) or _art.sprite(id, down) != _frame(id, down):
				printerr("Mismatch in button ", id)
				quit(1)
				return
	print("DOS artwork. ", _images.size(), " textures, ", _pixels, " matching RGBA pixels, ",
		_padding, " transparent pixels removed, 82 button records checked.")
	if DisplayServer.get_name() == "headless":
		print("Headless. GPU comparison omitted.")
		quit()
		return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(SIZE.x, SIZE.y * 4) * SCALE
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var display := Control.new()
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	display.draw.connect(_paint.bind(display))
	viewport.add_child(display)
	await process_frame
	await RenderingServer.frame_post_draw
	var actual := viewport.get_texture().get_image()
	actual.convert(Image.FORMAT_RGBA8)
	for page in 4:
		var rect := Rect2i(Vector2i(0, page * SIZE.y * SCALE), SIZE * SCALE)
		if actual.get_region(rect).get_data() != _expected(page).get_data():
			printerr("Blit mismatch on page ", page)
			quit(1)
			return
	if args.size() == 2 and actual.save_png(args[1]) != OK:
		printerr("Could not save reference image")
		quit(1)
		return
	print("Four button banks at 4x. All ", actual.get_width() * actual.get_height(), " screen pixels match.")
	quit()
