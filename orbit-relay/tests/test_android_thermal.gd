extends SceneTree

const Thermal := preload("res://scripts/android_thermal.gd")
const Share := preload("res://scripts/android_report_share.gd")

var checks := 0
var failures: Array[String] = []


class Bridge:
	extends RefCounted
	var exception: Variant

	func get_exception() -> Variant:
		return exception


class PowerManager:
	extends RefCounted
	var bridge: Bridge
	var level: Variant = 0
	var fail := false
	var calls := 0

	func getCurrentThermalStatus() -> Variant:
		calls += 1
		bridge.exception = RefCounted.new() if fail else null
		return level


class AppContext:
	extends RefCounted
	var bridge: Bridge
	var service: Variant
	var fail := false
	var requests: Array[String] = []

	func getSystemService(name: String) -> Variant:
		requests.append(name)
		bridge.exception = RefCounted.new() if fail else null
		return service


class Platform extends Share.AndroidPlatform:
	var ready := true
	var sdk := 29
	var power := PowerManager.new()

	func _init() -> void:
		bridge = Bridge.new()
		power.bridge = bridge
		context = AppContext.new()
		context.bridge = bridge
		context.service = power

	func available() -> bool:
		return ready

	func sdk_int() -> int:
		return sdk


class JavaMetadata:
	extends RefCounted
	var methods: Array[Dictionary] = []

	func get_java_class() -> Object:
		return self

	func get_java_method_list() -> Array[Dictionary]:
		return methods


func _init() -> void:
	if not OS.has_feature("android"):
		_expect(Thermal.new().read_level() == -1, "Desktop has no Android thermal status")
	var platform := Platform.new()
	var thermal := Thermal.new(platform)
	platform.ready = false
	_expect(thermal.read_level() == -1 and platform.context.requests.is_empty(), "Missing runtime")
	platform.ready = true
	platform.sdk = 28
	_expect(thermal.read_level() == -1 and platform.context.requests.is_empty(), "API 28 never requests power")
	platform.sdk = 29
	platform.context.service = null
	_expect(thermal.read_level() == -1, "Missing power service")
	var metadata := JavaMetadata.new()
	platform.context.service = metadata
	_expect(thermal.read_level() == -1, "Service without thermal API")
	metadata.methods.append({"name": "getCurrentThermalStatus"})
	_expect(Thermal._supports_status(metadata), "Dynamic Java methods are discoverable")
	platform.context.service = platform.power
	platform.context.fail = true
	_expect(thermal.read_level() == -1 and platform.power.calls == 0, "Service lookup exception")
	platform.context.fail = false
	platform.context.requests.clear()
	for level in range(7):
		platform.power.level = level
		_expect(thermal.read_level() == level, "Android thermal status %d" % level)
	_expect(platform.context.requests == ["power"] and platform.power.calls == 7, "Reuse service, refresh status")
	platform.power.fail = true
	platform.power.level = 0
	_expect(thermal.read_level() == -1, "A Java exception must not look like a cool device")
	platform.power.fail = false
	platform.sdk = 37
	platform.power.level = 3
	_expect(thermal.read_level() == 3, "Retry after bridge recovery")
	for invalid: Variant in [-1, 7, 100, null, false, "2", 2.5]:
		platform.power.level = invalid
		_expect(thermal.read_level() == -1, "Reject malformed status %s" % str(invalid))
	print("Android thermal status: %d checks, %d failures" % [checks, failures.size()])
	for failure: String in failures:
		printerr(failure)
	quit(int(not failures.is_empty()))


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
