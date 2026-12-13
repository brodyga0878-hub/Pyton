extends SceneTree

const Commander := preload("res://scripts/commander_record.gd")
const FIRST_DAY := 0x121cf7
const DAY_END := 4294944000
const LAST_WORD := 0xffffffff

var _checks := 0
var _failures := 0


func _initialize() -> void:
	# Reference dates and display boundaries from F1357 and F1363.
	_expect_date(FIRST_DAY, 0, "01.01.3250 · 00:00:00")
	_expect_date(FIRST_DAY, 49709, "01.01.3250 · 00:00:00")
	_expect_date(FIRST_DAY, 49710, "01.01.3250 · 00:00:01")
	_expect_date(FIRST_DAY, 0x80000000, "01.01.3250 · 12:00:00")
	_expect_date(FIRST_DAY, DAY_END - 1, "01.01.3250 · 23:59:59")
	_expect_date(FIRST_DAY, DAY_END, "01.01.3250 · 24:00:00")
	_expect_date(FIRST_DAY, LAST_WORD, "01.01.3250 · 24:00:00")
	_expect_date(FIRST_DAY + 1, 0, "02.01.3250 · 00:00:00")
	_expect_date(59, 0, "29.02.0000 · 00:00:00")
	_expect_date(365, LAST_WORD, "31.12.0000 · 24:00:00")
	_expect_date(366, 0, "01.01.0001 · 00:00:00")
	_expect_date(1461, 0, "01.01.0004 · 00:00:00")
	_expect_date(FIRST_DAY + 50 * 365 + 12 + 59, 0, "29.02.3300 · 00:00:00")
	_expect_date(LAST_WORD, LAST_WORD, "04.08.11758979 · 24:00:00")
	print("Commander record dates: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _expect_date(day: int, tick: int, expected: String) -> void:
	var record := Commander.normalize({"version": Commander.VERSION, "pilot": "A", "balance_decicredits": 0,
		"combat": 0, "federal": 0, "imperial": 0, "day": day, "tick": tick})
	_checks += 1
	var text := Commander.describe(record, true)
	if not text.ends_with("\n" + expected) or expected in Commander.describe(record):
		_failures += 1
		printerr("day=%d tick=%d, expected %s, got %s" % [day, tick, expected, text])
