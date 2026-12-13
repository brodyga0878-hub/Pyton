extends RefCounted
## Local diagnostics only. Count foreground game-loop intervals rather than
## simulation time, which changes during pause or accelerated flight.

const AndroidThermal := preload("res://scripts/android_thermal.gd")
const SECOND := 1000000
const WINDOW := 15 * SECOND
const STATUS_NAMES := ["норма", "лёгкий", "умеренный", "сильный", "критический", "аварийный", "отключение"]

var _sensor := AndroidThermal.new()
var _previous := -1
var _elapsed := 0
var _frames := 0
var _long_frames := 0
var _longest := 0
var _window_elapsed := 0
var _window_frames := 0
var _lowest_fps := -1.0
var _next_sample := SECOND
var _thermal_samples := 0
var _last_level := -1
var _peak_level := -1


func interrupt() -> void:
	_previous = -1


func frame(now_usec: int) -> void:
	var start := _previous
	_previous = now_usec
	if start < 0 or now_usec <= start:
		return
	var interval := now_usec - start
	_elapsed += interval
	_frames += 1
	_longest = maxi(_longest, interval)
	if interval > 50000:
		_long_frames += 1
	_window_elapsed += interval
	_window_frames += 1
	if _window_elapsed >= WINDOW:
		var fps := _window_frames * 1000000.0 / _window_elapsed
		if _lowest_fps < 0.0 or fps < _lowest_fps:
			_lowest_fps = fps
		_window_elapsed = 0
		_window_frames = 0
	if _elapsed >= _next_sample:
		_next_sample = _elapsed + WINDOW
		var level := _sensor.read_level()
		if level >= 0 and level < STATUS_NAMES.size():
			_last_level = level
			_peak_level = maxi(_peak_level, level)
			_thermal_samples += 1


func summary() -> Dictionary:
	if _elapsed < SECOND:
		return {}
	var result := {"active_ms": roundi(_elapsed / 1000.0), "frames": _frames,
		"mean_fps": snappedf(_frames * 1000000.0 / _elapsed, 0.1),
		"over_50ms": _long_frames, "max_frame_ms": snappedf(_longest / 1000.0, 0.1)}
	if _lowest_fps > 0.0:
		result["slowest_15s_fps"] = snappedf(_lowest_fps, 0.1)
	if _thermal_samples > 0:
		result["android_thermal"] = {"samples": _thermal_samples, "latest": _last_level, "peak": _peak_level}
	return result


func caption() -> String:
	var data := summary()
	if data.is_empty():
		return ""
	var line := "За сеанс %.1f FPS · дольше 50 мс — %d" % [data.mean_fps, _long_frames]
	if _thermal_samples > 0:
		line += "\nНагрев Android за сеанс · максимум — %s" % STATUS_NAMES[_peak_level]
	return line
