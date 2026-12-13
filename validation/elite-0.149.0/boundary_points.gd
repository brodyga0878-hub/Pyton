extends SceneTree
# Export actual campaign star positions only at edges of disconnected regions.
const C := preload("res://scripts/sector_catalog.gd")
const S := preload("res://scripts/streamed_galaxy.gd")
const D := preload("res://scripts/sector_density.gd")


func _initialize() -> void:
	var directory := OS.get_cmdline_user_args()[0]
	var keys := FileAccess.get_file_as_bytes(directory.path_join("boundary.keys")).to_int32_array()
	var file := FileAccess.open(directory.path_join("boundary.xyz"), FileAccess.WRITE)
	var buffer := PackedVector3Array()
	var n := 0
	var max_local := 0.0
	var max_fixed := 0.0
	for id in range(C.SYSTEM_COUNT):
		var sector := C.sector_coordinates(id)
		var anchors := S.sector_ordinals(sector)
		if anchors.is_empty():
			printerr("No campaign anchor at ", sector)
			quit(1)
			return
		var point := C.system_position3(id)
		var anchor := C.system_position3(C.SYSTEM_COUNT + anchors[0])
		max_fixed = maxf(max_fixed, point.distance_to(anchor))
	if max_fixed > C.GENERATED_SCAN_RANGE:
		printerr("Unexpected fixed system distance ", max_fixed)
		quit(1)
		return
	for key: int in keys:
		var cell := Vector2i(key & 8191, key >> 13) - D.OFFSET
		var size := S.sector_count(cell)
		# There are no fixed targets or HYG entries on the boundary of this field.
		if size < 1 or size != C.galaxy_sector_count(cell) or D.LOCAL.has_point(cell):
			printerr("Unexpected populated boundary ", cell)
			quit(1)
			return
		var origin := S.position_at(0, cell, 0)
		if origin != Vector3(cell.x * 8 + 4, cell.y * 8 + 4, 0):
			printerr("Missing anchor ", cell)
			quit(1)
			return
		for slot in range(size):
			# Outside LOCAL, position_at depends only on cell and slot.
			var p := S.position_at(0, cell, slot)
			max_local = maxf(max_local, origin.distance_to(p))
			buffer.append(p)
		n += size
		if buffer.size() >= 32768:
			file.store_buffer(buffer.to_byte_array())
			buffer.clear()
	file.store_buffer(buffer.to_byte_array())
	file.close()
	print(JSON.stringify({"boundary_cells": keys.size(), "boundary_points": n, "max_local": max_local, "max_fixed": max_fixed,
		"radius": C.GENERATED_SCAN_RANGE, "hash": FileAccess.get_sha256(directory.path_join("boundary.xyz"))}))
	quit(int(max_local > C.GENERATED_SCAN_RANGE))
