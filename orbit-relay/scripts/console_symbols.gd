extends RefCounted
## Etched symbols from tools/bake_console_symbols.gd. One shared white atlas
## includes transparent gutters and prefiltered scales for small, tinted keys.

const PATH := "res://data/cockpit/symbols.bin"
const FORMAT := "ES01"
const GLYPH := 96
const STRIDE := 128
const COLUMNS := 8
const BORDER := (STRIDE - GLYPH) / 2

static var _textures: Dictionary[String, AtlasTexture] = {}


func _init() -> void:
	if _textures.is_empty() and not _load_atlas():
		push_error("Не удалось прочитать значки приборной панели")


func has_symbol(action: String) -> bool:
	return _textures.has(action)


func texture(action: String) -> Texture2D:
	return _textures.get(action)


static func cell(index: int) -> Rect2i:
	return Rect2i(index % COLUMNS * STRIDE + BORDER, index / COLUMNS * STRIDE + BORDER, GLYPH, GLYPH)


static func _load_atlas() -> bool:
	var file := FileAccess.open(PATH, FileAccess.READ)
	if not file or file.get_line() != FORMAT:
		return false
	var actions := file.get_line().split(",", false)
	if actions.is_empty() or actions.size() > COLUMNS * COLUMNS:
		return false
	var width := COLUMNS * STRIDE
	var height := ceili(float(actions.size()) / COLUMNS) * STRIDE
	var length := file.get_32()
	if length < width * height * 4 or length > width * height * 6:
		return false
	var packed := file.get_buffer(file.get_length() - file.get_position())
	var data := packed.decompress(length, FileAccess.COMPRESSION_ZSTD)
	if data.size() != length:
		return false
	var image := Image.create_from_data(width, height, true, Image.FORMAT_RGBA8, data)
	if not image or image.is_empty():
		return false
	var atlas := ImageTexture.create_from_image(image)
	for index in actions.size():
		var tile := AtlasTexture.new()
		tile.atlas = atlas
		tile.region = cell(index)
		tile.filter_clip = true
		_textures[actions[index]] = tile
	return true
