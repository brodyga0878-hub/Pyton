extends SceneTree

const Stats := preload("res://scripts/session_performance.gd")
const Sensor := preload("res://scripts/android_thermal.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Game := preload("res://main.tscn")


class SampleSensor extends Sensor:
	var calls := 0

	func read_level() -> int:
		calls += 1
		return [1, 4, -1, 0][mini(3, calls - 1)]


var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_sampling()
	_check_archive()
	await _check_game()
	print("Session performance: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _check_sampling() -> void:
	var stats := Stats.new()
	var probe := SampleSensor.new()
	stats._sensor = probe
	for i in range(50):
		stats.frame(i * 20000)
	_expect(stats.summary().is_empty() and stats.caption().is_empty() and probe.calls == 0,
		"Ignore incomplete first second without contacting Android")
	stats.frame(1000000)
	var first := stats.summary()
	_expect(first.frames == 50 and first.active_ms == 1000 and first.mean_fps == 50.0
		and first.max_frame_ms == 20.0 and first.over_50ms == 0, "Base the rate on elapsed time and intervals")
	_expect(first.android_thermal == {"latest": 1, "peak": 1, "samples": 1}
		and not first.has("slowest_15s_fps"), "Report actual Android status and only complete windows")
	stats.interrupt()
	var now := 200000000
	stats.frame(now)
	stats.frame(now)
	_expect(first == stats.summary(), "Neither app suspension nor duplicate timestamps add game time")
	for segment: Array in [[20000, 700], [40000, 375], [50000, 300], [100000, 10]]:
		for i in range(segment[1]):
			now += int(segment[0])
			stats.frame(now)
	var result := stats.summary()
	_expect(result.active_ms == 46000 and result.frames == 1435 and result.over_50ms == 10
		and result.max_frame_ms == 100.0, "Slow frames strictly over 50 ms survive varying cadence")
	_expect(result.slowest_15s_fps == 20.0 and is_equal_approx(result.mean_fps, 31.2),
		"Measure the slowest complete window and a time-weighted average across speeds")
	_expect(probe.calls == 4 and result.android_thermal == {"latest": 0, "peak": 4, "samples": 3},
		"Sample at most once per 15 active seconds after the first second and ignore failed reads")
	_expect("критический" in stats.caption() and "FPS" in stats.caption(), "The report preview discloses the measurements")
	stats.frame(now + 60000000)
	_expect(probe.calls == 5, "A long stall does not poll Android in a catch-up loop")
	var other := Stats.new()
	other.frame(0)
	other.frame(1200000)
	_expect(not other.summary().has("android_thermal") and not "Android" in other.caption(),
		"An unavailable sensor never fabricates a healthy Android status")


func _check_archive() -> void:
	var pilot := Flight.new()
	pilot._advance_world_calendar(7200.0)
	var log := Session.new()
	_expect(not log._report_summary("live").has("session_performance"), "A fresh session has no invented performance measurements")
	log.performance._sensor = SampleSensor.new()
	for i in range(901):
		log.performance.frame(i * 50000)
	var path := "user://probe.zip"
	var result := log.export_report(pilot.snapshot(), path)
	var archive := ZIPReader.new()
	if not _expect(result.ok and archive.open(path) == OK, "Archive measurements alongside an active trading world"):
		return
	var meta := archive.read_file("report.json")
	var data := Session._parse_save(meta)
	var saved := Session._parse_save(archive.read_file("flight.json"))
	archive.close()
	_expect(meta.size() <= Import.ENTRY_LIMITS["report.json"] and data.has("industrial_trade")
		and data.session_performance.android_thermal.peak == 4 and data.session_performance.mean_fps == 20,
		"Diagnostic fields coexist within the existing metadata size limit")
	var cold := Flight.new()
	_expect(not saved.has("session_performance") and Import.load_report(path, cold.restore) == OK
		and cold.industrial_development_status() == pilot.industrial_development_status(),
		"Frame counters never become simulation state or change restored production")


func _check_game() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	await process_frame
	game.set_process(false)
	game.set_physics_process(false)
	var stats: Stats = game._io.performance
	stats._sensor = SampleSensor.new()
	stats.interrupt()
	stats.frame(0)
	stats.frame(1000000)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var old := stats.summary()
	game._process(0.25)
	_expect(stats.summary() == old and stats._previous == -1, "Focus loss interrupts performance recording")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	game._process(0.25)
	_expect(stats.summary() == old and stats._previous >= 0, "The first active frame establishes a fresh clock")
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game._process(0.25)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	game._process(0.25)
	_expect(stats.summary() == old, "Pause and resume are not counted as a long game frame")
	game._open_report()
	game._process(0.25)
	_expect(stats._previous == -1 and stats.summary() == old and "FPS" in game._report_text.text,
		"Report menu previews existing measurements and does not sample the menu itself")
	game.queue_free()
	await process_frame


func _expect(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr(message)
	return condition
