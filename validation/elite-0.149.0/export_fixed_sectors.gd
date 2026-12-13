extends SceneTree
const C := preload("res://scripts/sector_catalog.gd")
func _initialize():
	for id in range(C.SYSTEM_COUNT):
		var p := C.sector_coordinates(id)
		print("%d %d" % [p.x,p.y])
	quit()
