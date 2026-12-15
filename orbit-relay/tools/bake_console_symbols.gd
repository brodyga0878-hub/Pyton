extends SceneTree
## Run with Godot 4.6.3 from the project directory.
## godot --headless --path . --script res://tools/bake_console_symbols.gd
## Append -- --check to compare the bundled bytes without writing any files.

const Symbols := preload("res://scripts/console_symbols.gd")
# Outline, solid detail, translucent inlay. The extra paths are optional.
const _PATHS := {
	# Permanent selectors: ship, instruments, charts and messages.
	"tab0": [
		"M16 2.5L19 9V12L29 21V24L19 21L18 25H14L13 21L3 24V21L13 12V9Z M13 28.5H19",
		"M16 3L16 24H14L13 21L3 24V21L13 12V9Z",
		"M16 3L19 9V12L29 21V24L19 21L18 25H16Z"],
	"tab1": [
		"M3 23V8L7 4H25L29 8V23L25 27H7Z", "M8 14H11.5V22H8Z M14.25 9H17.75V22H14.25Z M20.5 12H24V22H20.5Z",
		"M4 8L8 4H24L28 8V10H4Z"],
	"tab2": [
		"M3 7L11 3L21 7L29 3V25L21 29L11 25L3 29Z M11 4V25M21 7V28",
		"", "M3 7L11 3V25L3 29Z M21 7L29 3V25L21 29Z"],
	"tab3": [
		"M29 9V20L25 24H15L7 29V24H6L3 21V9L7 5H25Z",
		"M8 13H11V16H8Z M14.5 13H17.5V16H14.5Z M21 13H24V16H21Z",
		"M4 9L7 5H25L28 9V10H4Z"],

	# Flight and views.
	"scanner": [
		"M27.5 10A13 13 0 1 1 19 3.35 M23 14A7.3 7.3 0 1 1 15 8.8 M16 16L26.5 4",
		"M13.3 16A2.7 2.7 0 1 1 18.7 16A2.7 2.7 0 1 1 13.3 16 M8 18H11V21H8Z",
		"M16 16L24.5 6A13 13 0 0 1 29 16Z"],
	"camera_cockpit": [
		"M3 25V17A13 13 0 0 1 29 17V25L23 22H9Z M8 7L13 17H19L24 7 M3 16L9 22M29 16L23 22 M12 27H20",
		"", "M8 7Q16 1 24 7L19 17H13Z M9 22L13 17H19L23 22Z"],
	"camera_rear": [
		"M3 13V8L6 5H26L29 8V13L25 17H7Z M9 10H15 M10 24H26 M15 19L10 24L15 29",
		"", "M17 5H26L29 8V13L25 17H10Z"],
	"camera_observer": [
		"M2.5 16Q16 -3 29.5 16Q16 35 2.5 16Z",
		"M10.8 16A5.2 5.2 0 1 1 21.2 16A5.2 5.2 0 1 1 10.8 16",
		"M3 16Q16 -3 29 16Q16 10 3 16"],
	"camera_exterior": [
		"M3 17L11 8H21L29 17L25 21H7Z M8 17H13M19 17H24 M10 25V28 M22 25V28",
		"M13 6L14.5 3H17.5L19 6Z",
		"M6 14L11 8H21L26 14Z"],
	"camera_orbit": [
		"M9 17A7.3 7.3 0 1 1 17 23 M4.5 17C-1 27 9 28.5 20 21S31.5 5.5 24 7 M28 20L20 21L22 28",
		"", "M9 16A7 7 0 1 1 20.5 21L12 22Z"],
	"camera_turret_top": [
		"M9 11L16 5L23 11 M16 6V16 M8 24A8 8 0 0 1 24 24 M4 27H28",
		"M9 24A7 7 0 0 1 23 24Z"],
	"camera_turret_bottom": [
		"M9 21L16 27L23 21 M16 26V16 M8 8A8 8 0 0 0 24 8 M4 5H28",
		"M9 8A7 7 0 0 0 23 8Z"],
	"combat_computer": [
		"M5 11V5H11 M21 5H27V11 M27 21V27H21 M11 27H5V21 M16 8L24 16L16 24L8 16Z",
		"M14 14H18V18H14Z"],
	"flight_assist": [
		"M6 10A12 12 0 0 1 26 10 M6 22A12 12 0 0 0 26 22 M2 15H11L16 20L21 15H30",
		"M13.5 12.5L16 10L18.5 12.5L16 15Z", "M11 16H21L16 21Z"],
	"dock": [
		"M4 16V23L9 28H23L28 23V16 M16 3V20 M9 13L16 20L23 13",
		"M8 23H24L21 27H11Z"],
	"navigation_toggle": [
		"M16 3L28 28L16 21L4 28Z",
		"M16 3V21L4 28Z", "M16 3L28 28L16 21Z"],
	"object_labels": [
		"M3 9L8 4H16L29 17L17 29L3 15Z M13 20L20 13 M17 23L23 17",
		"M7.3 10.5A2.2 2.2 0 1 1 11.7 10.5A2.2 2.2 0 1 1 7.3 10.5",
		"M4 15L15 4L19 8L8 19Z"],
	"autopilot": [
		"M11 7L16 2.5L21 7 M3 14L9 19 M29 14L23 19 M9 27L16 11L23 27 M12 22H20",
		"M2 8L10 13.5L9 16L2 11Z M30 8L22 13.5L23 16L30 11Z",
		"M16 11L20 22H12Z"],

	# Instruments, shipboard functions and maps.
	"fuel": [
		"M4 28H22 M7 28V6L10 3H19V28 M19 15H21L23 17V22C23 25 28 25 28 22V11L24 7",
		"M10 7H16V13H10Z M25 9L28 11V15H25Z",
		"M7 17H19V28H7Z"],
	"settings": [
		"M13 3H19L20 7L22 8L26 7L29 12L26 15V17L29 20L26 25L22 24L20 25L19 29H13L12 25L10 24L6 25L3 20L6 17V15L3 12L6 7L10 8L12 7Z M11 16A5 5 0 1 1 21 16A5 5 0 1 1 11 16Z",
		"", "M13 3H19L20 7L22 8L26 7L29 12L26 15H21Q16 7 11 15H6L3 12L6 7L10 8L12 7Z"],
	"report": [
		"M14.2 4.5Q16 1.5 17.8 4.5L29 24.5Q30.5 27 27.5 27H4.5Q1.5 27 3 24.5Z",
		"M14.3 10.5H17.7L17.3 19H14.7Z M14.5 21H17.5V24H14.5Z",
		"M4 26L14 7L11 26Z"],
	"journal": [
		"M7 7L10 4H26V28H10L7 25Z M4 10H9M4 16H9M4 22H9 M14 11H21M14 16H21M14 21H18",
		"", "M8 6H11V26H8Z"],
	"frontier": [
		"M3 26Q16 17 29 26 M10 22V4 M10 5C16 1 20 10 25 5V15C20 20 16 11 10 15Z",
		"M10 5C16 1 20 10 25 5V10C20 15 16 6 10 10Z",
		"M3 26Q16 17 29 26Z M10 10C16 6 20 15 25 10V15C20 20 16 11 10 15Z"],
	"recon": [
		"M3 12L6 9H10L13 5H19L22 9H26L29 12V24L26 27H6L3 24Z M10 18A6 6 0 1 1 22 18A6 6 0 1 1 10 18",
		"M23 12H26V15H23Z", "M12 18Q16 11 20 18Q16 16 12 18Z"],
	"speed_hold": [
		"M4 24A13 13 0 1 1 28 24 M8 12L10 14 M16 9V12 M12 26H20",
		"M13 20Q13 17 16 17L24 10L19 20Q19 23 16 23T13 20",
		"M21 5Q29 9 29 19L25 19Q25 12 19 9Z"],
	"frame": [
		"M5 10L16 3L27 10V22L16 29L5 22Z M5 10L16 17L27 10 M16 17V29",
		"", "M5 10L16 17L27 10L16 3Z M16 29V17L27 10V22Z"],
	"map": [
		"M16 7A9 9 0 1 1 7 16 M16 3A13 13 0 1 0 29 16",
		"M12 16A4 4 0 1 1 20 16A4 4 0 1 1 12 16 M5.5 9.5A2.7 2.7 0 1 1 10.9 9.5A2.7 2.7 0 1 1 5.5 9.5 M23 7.5A2.8 2.8 0 1 1 28.6 7.5A2.8 2.8 0 1 1 23 7.5"],
	"galaxy": [
		"M4 23C-2 9 23 2 21 14 M28 9C34 23 9 30 11 18 M9 27C5 23 5 15 12 12 M23 5C27 9 27 17 20 20",
		"M13 16A3 3 0 1 1 19 16A3 3 0 1 1 13 16 M4 5L6 3L8 5L6 7Z M24 27L26 25L28 27L26 29Z"],
	"navigation_corridor": [
		"M8 4H24L29 9V23L24 28H8L3 23V9Z M13 11H19L21 13V19L19 21H13L11 19V13Z M4 8L11 13 M21 13L28 8 M4 24L11 19M21 19L28 24",
		"M14.5 14.5H17.5V17.5H14.5Z"],
	"ship_markers": [
		"M5 21H2V7H7 M25 7H30V21H27",
		"M16 5L22 16L16 13L10 16Z M9 16L15 27L9 24L3 27Z M23 16L29 27L23 24L17 27Z"],
	"comms": [
		"M5 10L22 27Q4 29 5 10Z M13 18L18 13 M18 4A10 10 0 0 1 28 14 M18 8.5A5.5 5.5 0 0 1 23.5 14 M8 23L4 28H13",
		"M15.7 13.5A2.5 2.5 0 1 1 20.7 13.5A2.5 2.5 0 1 1 15.7 13.5",
		"M5 10L22 27Q4 29 5 10Z"],
	"voyages": [
		"M4 4H22L28 10V28H4Z M10 4V13H21V4 M10 28V19H22V28",
		"M16 4H19V10H16Z", "M10 19H22V28H10Z"],

	# Secondary keys and indicators.
	"throttle_up": ["", "M14 4H18V14H28V18H18V28H14V18H4V14H14Z"],
	"throttle_down": ["", "M4 14H28V18H4Z"],
	"boost": ["", "M4 5H10L19 16L10 27H4L13 16Z M15 5H21L30 16L21 27H15L24 16Z"],
	"time_pause": ["", "M6 4H13V28H6Z M19 4H26V28H19Z"],
	"target": [
		"M6 16A10 10 0 1 1 26 16A10 10 0 1 1 6 16 M16 2V9 M16 23V30 M2 16H9 M23 16H30",
		"M13.5 16A2.5 2.5 0 1 1 18.5 16A2.5 2.5 0 1 1 13.5 16"],
	"flight_menu": ["", "M3 6H29V10H3Z M3 14H29V18H3Z M3 22H22V26H3Z"],
	"time": [
		"M11 5A12 12 0 1 1 11 27 M3 11H9 M2 16H8 M3 21H9 M17 9V16L22 19",
		"M15 16A2 2 0 1 1 19 16A2 2 0 1 1 15 16"],
	"fuel_gauge": [
		"M16 3C14 7 6 14 6 20A10 10 0 0 0 26 20C26 14 18 7 16 3Z M11 20Q11 24 15 25",
		"", "M16 3C14 7 6 14 6 20A10 10 0 0 0 26 20C26 14 18 7 16 3Z"],
	"cabin_heat": [
		"M7 17V6A4 4 0 1 1 15 6V17A7 7 0 1 1 7 17Z M20 6H26 M20 11H24 M20 16H26",
		"M9.7 11H12.3V20A3 3 0 1 1 9.7 20Z"],
	"weapon_heat": [
		"M4 27H28 M6 22H26",
		"M16 2H23L17.5 9H24L10 20L14.5 13H8Z"],
}


func _initialize() -> void:
	var image := _rasterize()
	if not image or image.generate_mipmaps() != OK:
		printerr("Could not rasterize console symbols")
		quit(1)
		return

	# Store all mip levels together. Compressed RGBA avoids a PNG decoder,
	# alpha correction and mip generation during the pilot's first flight.
	var pixels := image.get_data()
	var payload := ("%s\n%s\n" % [Symbols.FORMAT, ",".join(_PATHS.keys())]).to_ascii_buffer()
	var offset := payload.size()
	payload.resize(offset + 4)
	payload.encode_u32(offset, pixels.size())
	payload.append_array(pixels.compress(FileAccess.COMPRESSION_ZSTD))
	if "--check" in OS.get_cmdline_user_args():
		if payload != FileAccess.get_file_as_bytes(Symbols.PATH):
			printerr("Console symbols need rebuilding")
			quit(1)
			return
	else:
		var file := FileAccess.open(Symbols.PATH, FileAccess.WRITE)
		if not file or not file.store_buffer(payload):
			printerr("Could not write ", Symbols.PATH)
			quit(1)
			return
		file.close()
	print("%d symbols, %d mip levels plus base, %d bytes, SHA256 %s" % [
		_PATHS.size(), image.get_mipmap_count(), payload.size(), FileAccess.get_sha256(Symbols.PATH)])
	quit()


func _rasterize() -> Image:
	var rows := ceili(float(_PATHS.size()) / Symbols.COLUMNS)
	var width := Symbols.COLUMNS * Symbols.STRIDE
	var height := rows * Symbols.STRIDE
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [width, height]
	var i := 0
	for action: String in _PATHS:
		var cell := Symbols.cell(i)
		i += 1
		var paths: Array = _PATHS[action]
		svg += '<g transform="translate(%d,%d) scale(%s)" fill="#fff">' % [
			cell.position.x, cell.position.y, Symbols.GLYPH / 32.0]
		if paths.size() > 2:
			svg += '<path fill-opacity=".29" d="%s"/>' % paths[2]
		if paths.size() > 1 and not paths[1].is_empty():
			svg += '<path d="%s"/>' % paths[1]
		if not paths[0].is_empty():
			svg += '<path fill="none" stroke="#fff" stroke-width="2.35" stroke-linecap="round" stroke-linejoin="round" d="%s"/>' % paths[0]
		svg += "</g>"
	var image := Image.new()
	if image.load_svg_from_string(svg + "</svg>") != OK:
		return null
	image.fix_alpha_edges()
	return image
