extends RefCounted
## Android's system thermal status, not a sensor temperature. -1 means unavailable.

const Share := preload("res://scripts/android_report_share.gd")
const STATUS_METHOD := "getCurrentThermalStatus"

var _platform: Share.AndroidPlatform
var _power: Variant


func _init(platform: Share.AndroidPlatform = null) -> void:
	_platform = Share.AndroidPlatform.new() if platform == null else platform


func read_level() -> int:
	if _power == null:
		if not _platform.available() or _platform.sdk_int() < 29:
			return -1
		var service: Variant = _platform._call(_platform.context, "getSystemService", ["power"], "power_unavailable")
		if not service is Object or not _supports_status(service):
			return -1
		_power = service
	var level: Variant = _platform._call(_power, STATUS_METHOD, [], "thermal_status_failed")
	if not level is int or level < 0 or level > 6:
		_power = null
		return -1
	return level


static func _supports_status(service: Object) -> bool:
	# JavaObject dispatches Java methods dynamically. They may not appear in
	# Object.has_method(), so check the wrapped class before calling the method.
	if service.has_method(STATUS_METHOD):
		return true
	if service.has_method("get_java_class"):
		var java_class: Variant = service.call("get_java_class")
		if java_class is Object and java_class.has_method("get_java_method_list"):
			for method: Dictionary in java_class.get_java_method_list():
				if method.get("name") == STATUS_METHOD:
					return true
	return false
